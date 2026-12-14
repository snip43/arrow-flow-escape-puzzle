"""Deterministic offline selection. Reads v1 and the 2K.1 fixtures, writes v2 only."""
import json
import random
from pathlib import Path
from itertools import groupby
from stage2k_metrics import geometry

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "levels/data"
PILOT = ROOT / "tests/fixtures/stage2k1"
BANDS = [(5, "Tutorial", .50, .70, 2, 3), (20, "Easy", .45, .65, 3, 4),
         (40, "Normal", .30, .45, 4, 5), (60, "Hard", .20, .32, 5, 7),
         (80, "Very hard", .16, .28, 6, 8), (100, "Expert", .12, .23, 7, 9)]
RUSH = [(20, "Easy", .45, .72, 3, 4), (50, "Normal", .35, .50, 4, 5),
        (74, "Hard", .32, .48, 5, 6), (100, "Expert", .28, .42, 5, 7)]


def options(paths, w, h):
    for k, path in paths.items():
        occupied = {p for j, route in paths.items() if k != j for p in route}
        candidates = [path[::-1]]
        for route in [path, path[::-1]]:
            for core in [route[:-1], route[:-1][::-1]]:
                x, y = core[-1]
                for dx, dy in [(1, 0), (0, 1), (-1, 0), (0, -1)]:
                    p = x+dx, y+dy
                    if 0 <= p[0] < w and 0 <= p[1] < h and p not in core:
                        candidates.append(core+[p])
        yield k, [q for q in candidates if q != path and not occupied.intersection(q)]


def choose(level, rush, w, h, original):
    band = next(b for b in (RUSH if rush else BANDS) if level <= b[0])
    end, tier, low, high, lo, hi = band
    n = len(original)
    keys = sorted(original)
    cells = sum(map(len, original.values()))
    rng = random.Random(270000 + level + 100*rush + int(rush and level == 24))
    # Follow a peak by a shorter set of dependencies.
    target = lo if level % 5 == 1 else hi if level % 5 == 0 else (hi+lo)/2

    def rate(paths):
        occupied, deps, dist, shapes, dirs = geometry(dict(paths=paths, w=w, h=h))
        if len(occupied) != cells or len(dirs) < 3:
            return None
        turns = [sum((x-a, y-b) != (u-x, v-y) for (a,b),(x,y),(u,v) in zip(p,p[1:],p[2:]))
                 for p in paths.values()]
        if not rush and level > 1:
            if sum(t > 0 for t in turns)/n < (.25 if level <= 20 else .35 if level <= 60 else .45):
                return None
            if level > 60 and sum(t > 1 for t in turns) < 2:
                return None
        ready = [k for k in keys if not deps[k]]
        initial = len(ready)
        children = {k: [] for k in keys}
        for k in keys:
            for parent in deps[k]:
                children[parent].append(k)
        waves, forced, widths, order = 0, [], [], []
        while ready:
            waves += 1
            layer, ready = ready, []
            for i,k in enumerate(layer):
                widths.append(len(layer)-i+len(ready))
                forced.append(widths[-1] == 1)
                order.append(k)
                for child in children[k]:
                    deps[child].remove(k)
                    if not deps[child]:
                        ready.append(child)
        if len(order) != n:
            return None
        near = []
        free = set(order[:initial])
        left = {k: 0 for k in keys}
        for children_of_k in children.values():
            for child in children_of_k:
                left[child] += 1
        for k in order:
            near.append(any(dist[x] <= 1 for x in free))
            free.remove(k)
            for child in children[k]:
                left[child] -= 1
                if not left[child]:
                    free.add(child)
        def run(bits):
            return max((len(list(g)) for hit,g in groupby(bits) if hit), default=0)
        score = (17*max(lo-waves,0,waves-hi) + 12*max(low*n-initial,0,initial-high*n)
                 + abs(waves-target)*1.6 + abs(initial-n*(low+high)/2)
                 + 5*max(0,run(forced)-1) + 2*max(0,sum(forced)-n*.18)
                 + 4*(4-len(dirs)) + .18*(n-len(shapes)) + .32*sum(paths[k]!=original[k] for k in keys)
                 + .55*max(0,run(near)-n*.39) + .29*abs(sum(near)-n*(.65 if level<=20 else .42)))
        if level > 20:
            score += max(0,3-sum(widths)/n)*1.5
        if initial < 2 or (not rush and level>60 and waves<5):
            score += 100
        return score, order, [initial,waves,sum(map(len,children.values())),sum(forced)], run(near)

    best = rate(original)
    routes = original
    pilot = PILOT / f"{'rush' if rush else 'classic'}-{level}.json"
    if pilot.exists():
        routes = {p["id"]:list(map(tuple,p["path"])) for p in json.loads(pilot.read_text())["arrows"]}
        best = rate(routes)
    elif level > 1 and not (low*n <= best[2][0] <= high*n and lo <= best[2][1] <= hi
                           and best[3] <= n*.56 and best[2][3] <= n*.25):
        variants = dict(options(original,w,h))
        for step in range(280 if level<=40 else 540):
            trial = routes.copy()
            count = rng.choice([1,1,1,2,2,3])
            for _ in range(count):
                k = rng.choice(best[1][:best[2][0]] if rng.random()<.5 else keys)
                trial[k] = rng.choice([original[k]]+variants[k])
            if trial == routes:
                continue
            candidate = rate(trial)
            if candidate and candidate[0] < best[0]:
                best, routes = candidate, trial
    return routes, tier, best[1], best[2]


def build(rush):
    rows = json.loads((DATA / ("rush.json" if rush else "catalog.json")).read_text())
    records = []
    for level, row in enumerate(rows, 4 if rush else 1):
        w,h = row["size"] if rush else (row["width"],row["height"])
        source = row["paths"] if rush else {a["id"]:a["path"] for a in row["arrows"]}
        original = {k:list(map(tuple,p)) for k,p in source.items()}
        paths,tier,solution,stats = choose(level,rush,w,h,original)
        if rush:
            # Insertion order is the historical legal order on unchanged boards.
            order = original if paths==original else solution
            records.append(dict(row,paths={k:paths[k] for k in order}))
        else:
            deps = geometry(dict(w=w,h=h,paths=paths))[1]
            witness = []
            while len(witness)<len(paths):
                witness.append(max(k for k in paths if k not in witness and deps[k]<=set(witness)))
            records.append(dict(level_id=level, width=w, height=h, tier=tier, solution=solution,
                                witness=witness, structure=stats,
                                arrows=[dict(id=k,path=p) for k,p in paths.items()]))
    return records


def render(rush):
    obj = dict(revision=2, levels=build(rush))
    if rush:
        obj["intro_laps"] = [12,8,7.6]
    return (json.dumps(obj,ensure_ascii=False,separators=(',',':')).replace('},{"level_id"', '},\n{"level_id"').replace('},{"id":"perimeter_', '},\n{"id":"perimeter_')+'\n').encode()


if __name__ == "__main__":
    for mode,name in [(True,"rush_v2.json"),(False,"classic_v2.json")]:
        raw = render(mode)
        if render(mode)!=raw:
            raise ValueError("Nondeterministic generation")
        (DATA/name).write_bytes(raw)
        print("deterministic",name,len(raw),flush=True)
