"""Summarize the read-only stage2k_audit.gd output. Python 3, standard library."""
import argparse
import csv
import hashlib
import json
from collections import Counter
from itertools import groupby
from pathlib import Path
from statistics import mean


def pct(n, total=1):
    return round(100 * n / total, 2)


def digest(value):
    return hashlib.sha256(repr(value).encode("ascii")).hexdigest()[:16]


def geometry(board):
    w, h = board["w"], board["h"]
    paths = board["paths"]
    cells = {tuple(p): key for key, path in paths.items() for p in path}
    preds, distances, shapes, headings = {}, {}, set(), set()
    for key, path in paths.items():
        steps = [(b[0]-a[0], b[1]-a[1]) for a, b in zip(path, path[1:])]
        dx, dy = steps[-1]
        headings.add((dx, dy))
        # Relative turns preserve lengths, merge reflected paths and rotations.
        turns = tuple(x*v-y*u for (x, y), (u, v) in zip(steps, steps[1:]))
        shapes.add(min(turns, tuple(-t for t in turns)))
        x, y = path[-1]
        preds[key] = set()
        distances[key] = 0
        x, y = x+dx, y+dy
        while 0 <= x < w and 0 <= y < h:
            distances[key] += 1
            if (x, y) in cells:
                preds[key].add(cells[x, y])
            x, y = x+dx, y+dy
    return cells, preds, distances, shapes, headings


def spatial(board):
    cells, preds, distance, shapes, headings = geometry(board)
    g = board["graph"]
    n = len(preds)
    depth, labels, removed = {}, {}, set()
    choices, obvious, edge_first = [], [], []
    for key in g["solution"]:
        ready = [k for k in preds if k not in removed and preds[k] <= removed]
        if key not in ready:
            raise ValueError("illegal solution")
        choices.append(len(ready))
        obvious.append(min(distance[k] for k in ready) <= 1)
        depth[key] = 1 + max((depth[p] for p in preds[key]), default=0)
        labels[key] = digest(sorted(labels[p] for p in preds[key]))
        removed.add(key)
    removed.clear()
    for _ in range(n):
        key = min((k for k in preds if k not in removed and preds[k] <= removed),
                  key=lambda k: (distance[k], k))
        edge_first.append(distance[key] <= 1)
        removed.add(key)
    edges = sum(map(len, preds.values()))
    observed = (len(choices), choices[0], choices.count(1), max(depth.values()), edges)
    if observed != (n, g["initial"], g["forced"], g["waves"], g["edges"]):
        raise ValueError((board["mode"], board["id"], observed, g))
    return dict(width=board["w"], height=board["h"], arrows=n,
                fill_pct=pct(len(cells), board["w"]*board["h"]),
                edges=edges, initial=choices[0], initial_pct=pct(choices[0], n),
                depth=g["waves"], widest_wave=max(Counter(depth.values()).values()),
                choices_avg=round(mean(choices), 2), forced_pct=pct(g["forced"], n),
                near_pct=pct(sum(obvious), n), near_first_pct=pct(sum(edge_first), n),
                near_run=max((len(list(run)) for hit, run in groupby(obvious) if hit), default=0),
                shapes=len(shapes), directions=len(headings),
                topology=digest(sorted(labels.values())))


def windows(mask):
    if "0" not in mask:
        return [len(mask)]
    i = mask.index("0")
    return [len(s) for s in (mask[i:]+mask[:i]).split("0") if s]


def timing(b):
    lap, masks = b["lap"], b["masks"]
    widths = [[lap*k/len(mask) for k in windows(mask)] for mask in masks]
    if not all(widths):
        raise ValueError(f"No sampled window on {b['id']}")
    serial, parallel = b["serial"], b["parallel"]
    return dict(patrols=1+int("second_phase" in b), phase=b["phase"],
                phase2=b.get("second_phase", ""), lap_s=lap, body=b["length"], radius=b["radius"],
                safe_pct=pct(mean(sum(row) for row in widths), lap),
                windows_per_lap=round(mean(map(len, widths)), 3),
                window_s=round(mean(t for row in widths for t in row), 3),
                min_best_s=round(min(map(max, widths)), 3),
                serial_s=round(serial["seconds"], 3), parallel_s=round(parallel["seconds"], 3),
                idle_serial_s=serial["idle"], idle_parallel_s=parallel["idle"],
                peak=parallel["peak"])


def summarize(boards):
    rows, seen = [], {}
    for i, b in enumerate(boards):
        mode, level = ("Classic" if i < 100 else "Rush"), i % 100 + 1
        if (b["mode"], b["id"]) != (mode, level):
            raise ValueError("unexpected catalog order")
        if b["signature"] in seen:
            print("D4 duplicate", seen[b["signature"]], mode, level)
        seen[b["signature"]] = (mode, level)
        tier = b.get("tier") or next(name for end, name in
            [(3, "Tutorial"), (20, "Easy"), (50, "Normal"), (74, "Hard"), (100, "Expert")]
            if level <= end)
        row = dict(mode=mode, level=level, tier=tier, **spatial(b))
        if mode == "Rush":
            row.update(timing(b))
        rows.append(row)
    if len(rows) != 200:
        raise ValueError("incomplete audit")
    print("200 boards, unique D4 signatures", len(seen))
    for subset in (rows[:100], rows[100:]):
        print(subset[0]["mode"], "distinct predecessor fingerprints", len({r["topology"] for r in subset}))
    return rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("measured", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    results = summarize(json.loads(args.measured.read_text(encoding="utf-8")))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(results[-1]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(results)
