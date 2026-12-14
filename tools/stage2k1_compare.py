"""Compare 2K.1 fixtures with the accepted 2K baseline. No profile or catalog writes."""
import csv
import json
from pathlib import Path
from itertools import groupby

from stage2k_metrics import geometry, spatial, timing

ROOT = Path(__file__).resolve().parents[1]
QA = ROOT / "build/stage2k-1"
DOCS = ROOT / "docs/diagnostics/stage2"
FIXTURES = ROOT / "tests/fixtures/stage2k1"
IDS = [12, 32, 40, 55, 70, 85, 120, 155, 200]


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def require(test, message):
    if not test:
        raise ValueError(message)


def extras(paths, solution, row):
    _, pred, dist, _, _ = geometry(dict(paths=paths, w=int(row["width"]), h=int(row["height"])))
    gone = set()
    only = []
    for key in solution:
        moves = [k for k in paths if k not in gone and pred[k] <= gone]
        require(key in moves, "invalid stored order")
        only.append(len(moves) == 1)
        gone.add(key)
    require(len(gone) == len(paths), "incomplete solution")
    return dict(near_initial=sum(not pred[k] and dist[k] <= 1 for k in paths),
                forced_run=max(len(list(g)) for hit, g in groupby(only) if hit),
                joins=sum(len(v) >= 2 for v in pred.values()))


def measured_windows(data, paths, patrols):
    require(set(data) == set(paths), "missing timing sample")
    for w in data.values():
        require(len(w["mask"]) == 240 and len(w["transitions"]) == 2*patrols, "boundary count")
    return round(min(w["best"] for w in data.values()), 5)


def targets(n, b):
    start, depth, run = b["initial"], b["depth"], b["near_run"]
    if n == 12:
        return start == 5 and depth == 3
    if n == 32:
        return start in (6, 7) and depth == 5 and b["joins"] >= 1
    if n == 40:
        return run <= 10 and depth >= 4
    if n == 55:
        return start in (4, 5) and depth == 6 and b["near_initial"] in (2, 3)
    if n == 70:
        return run <= 11 and start in (6, 7)
    if n == 85:
        return depth in (7, 8) and start in (5, 6)
    if n == 120:
        return start in (10, 11) and b["peak"] >= 3
    if n == 155:
        return b["idle_parallel_s"] <= 1.5 and b["fine_min_best_s"] >= 3.5
    if n == 200:
        return depth in (5, 6) and 12 <= start <= 14 and b["fine_min_best_s"] >= 3.4
    return False


def compare():
    with (DOCS / "2k/levels.csv").open(encoding="utf-8") as f:
        base = list(csv.DictReader(f))
    graphs = {row["topology"] for row in base}
    classic = read(ROOT / "levels/data/catalog.json")
    rush = {row["id"]: row for row in read(ROOT / "levels/data/rush.json")}
    old_masks = read(QA / "original-windows.json")
    new_masks = read(QA / "pilot-windows.json")
    boards = read(QA / "boards.json")
    require(len(boards) == len(IDS) and len(base) == 200, "catalog size")
    for n, board in zip(IDS, boards):
        level = board["id"]
        mode = board["mode"]
        old = base[n-1]
        require((mode, str(level)) == (old["mode"], old["level"]), "pair order")
        fixture = read(FIXTURES / f"{mode.lower()}-{level}.json")
        require({a["id"]: a["path"] for a in fixture["arrows"]} == board["paths"], "stale geometry")
        require(fixture["solution"] == board["graph"]["solution"], "stale solver order")
        new = dict(mode=mode, level=level, tier=old["tier"], **spatial(board))
        for key in ("width", "height", "arrows", "fill_pct"):
            require(float(old[key]) == new[key], f"{n} changed {key}")
        if mode == "Classic":
            original = classic[level-1]
            paths = {a["id"]: a["path"] for a in original["arrows"]}
            solution = original["solution"]
        else:
            paths = rush[fixture["board_id"]]["paths"]
            # Match the ID-sorted wave order from LevelSolver, not JSON insertion order.
            pred = geometry(dict(w=board["w"], h=board["h"], paths=paths))[1]
            solution = []
            ready = sorted(k for k in paths if not pred[k])
            while ready:
                batch, ready = ready, []
                for k in batch:
                    solution.append(k)
                    for other in sorted(paths):
                        if k in pred[other]:
                            pred[other].remove(k)
                            if not pred[other]:
                                ready.append(other)
            masks = new_masks[str(level)]
            board["masks"] = [m["mask"][::4] for m in masks.values()]
            new.update(timing(board))
            for k in ("serial", "parallel"):
                require(board[k]["lives"] == 3 and len(board[k]["launches"]) == new["arrows"], "Rush replay")
            for k in ("patrols", "lap_s", "phase", "body", "radius", "phase2"):
                require(str(old[k]) == str(new[k]), k)
            old["fine_min_best_s"] = measured_windows(old_masks[str(level)], paths, new["patrols"])
            new["fine_min_best_s"] = measured_windows(masks, board["paths"], new["patrols"])
        old.update(extras(paths, solution, old))
        new.update(extras(board["paths"], fixture["solution"], new))
        require(new["topology"] not in graphs, "review repeated graph fingerprint")
        graphs.add(new["topology"])
        require(targets(n, new), f"{mode} {level}: target missed")
        print(mode, level, "PASS", "starts", new["initial"], "depth", new["depth"],
              "near run", new["near_run"], "longest forced sequence", new["forced_run"])
        yield dict(variant="original", **old)
        yield dict(variant="2k1", **new)


if __name__ == "__main__":
    rows = list(compare())
    folder = DOCS / "2k-1"
    folder.mkdir(exist_ok=True)
    fields = list(dict.fromkeys(k for r in rows for k in r))
    with (folder / "comparison.csv").open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=fields, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
