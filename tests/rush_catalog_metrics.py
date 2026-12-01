"""Check generator reproducibility and measure geometric dependencies in solution order."""
import argparse
import hashlib
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from generate_rush_catalog import arrow_count, generate


def metrics(board):
    width, height = board["size"]
    cells = {}
    paths = board["paths"]
    lengths = []
    for name, path in paths.items():
        lengths.append(len(path))
        for i, (x, y) in enumerate(path):
            assert type(x) is type(y) is int and 0 <= x < width and 0 <= y < height
            assert (x, y) not in cells
            if i:
                assert abs(x - path[i-1][0]) + abs(y - path[i-1][1]) == 1
            cells[x, y] = name
    depth = {}
    edges = 0
    open_at_start = 0
    for name, path in paths.items():
        (px, py), (x, y) = path[-2:]
        dx, dy = x - px, y - py
        blockers = set()
        x, y = x + dx, y + dy
        while 0 <= x < width and 0 <= y < height:
            if (x, y) in cells:
                blockers.add(cells[x, y])
            x, y = x + dx, y + dy
        assert blockers.issubset(depth), (board["id"], name, blockers - depth.keys())
        edges += len(blockers)
        open_at_start += not blockers
        depth[name] = 1 + max((depth[key] for key in blockers), default=0)
    geometry = json.dumps([board["size"], sorted(paths.values())], separators=(",", ":"))
    return dict(id=board["id"], arrows=len(paths), size=board["size"],
                geometry_sha256=hashlib.sha256(geometry.encode()).hexdigest(),
                density=len(cells)/(width*height), path_min=min(lengths), path_max=max(lengths),
                edges=edges, longest_dependency_chain=max(depth.values()), initially_open=open_at_start)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("traces", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    rows = json.loads((ROOT / "levels/data/rush.json").read_bytes())
    traces = json.loads(args.traces.read_bytes())
    assert len(rows) + 3 == len(traces)
    accepted = json.loads((ROOT / "docs/diagnostics/stage_1e_3b_3a/solutions.json").read_bytes())
    assert traces[:20] == accepted, "changed solution for an accepted board"
    results = []
    for i, (board, trace) in enumerate(zip(rows, traces[3:]), 4):
        assert json.loads(json.dumps(generate(i, arrow_count(i)))) == board
        assert list(board["paths"]) == [move["id"] for move in trace["moves"]]
        row = metrics(board)
        row.update(unsafe_fraction=trace["unsafe_fraction"], lap_seconds=board["lap"],
                   patrol_cells=board["length"], phase=board["phase"],
                   patrol_phases=[board["phase"]] + ([board["second_phase"]] if "second_phase" in board else []),
                   min_window_seconds=min((m["certified_ticks"][1]-m["certified_ticks"][0])/trace["tick_hz"]
                                          for m in trace["moves"]))
        assert row["min_window_seconds"] >= .5
        results.append(row)
    assert len({row["geometry_sha256"] for row in results}) == len(results)
    args.output.write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
