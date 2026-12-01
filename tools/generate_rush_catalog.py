"""Build deterministic Rush boards backwards from the empty grid."""
import json
import random
import argparse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DIRECTIONS = [(1, 0), (-1, 0), (0, 1), (0, -1)]
COUNTS = [6, 7, 8, 9, 10, 11, 11, 12, 13, 14, 15, 16, 17, 18, 18, 19, 20]


def arrow_count(number):
    if number <= 20:
        return COUNTS[number - 4]
    if number <= 50:
        return 20 + (number - 21) // 4
    return 27 + (number - 51) // 6


def generate(number, count):
    width = 7 + (number - 4) // 4
    height = width + 1
    rng = random.Random(20261201 + number)
    target = .43 + .018 * (number - 4)
    lap = 8.0 - (number - 4) * .12
    body = 3.1 + (number - 4) * .10
    if number > 20:
        # Keep the playable width close to board 20. Use the extra portrait
        # height for longer exit paths instead of continually shrinking cells.
        width = 11 + number % 2
        height = 13 + (number - 21) // 10 + number % 3
        target = .70 + .015 * ((number - 21) // 10)
        lap = 6.75 + .12 * (height - 13)
        body = 4.8 + .06 * (number - 21)
    if number > 50:
        width = 12 + int(number % 4 == 0)
        height = 16 + (number - 51) // 17 + number % 2
        target = .72 + (number - 51) * .0009
        body = 6.1 + (number - 51) * .038
        lap = 7.05 if number % 5 else 12.0
    for _ in range(500):
        occupied = set()
        paths = []
        for index in range(count):
            cells_left = round(target * width * height) - len(occupied)
            length = max(2, min(8, round(cells_left / (count - index)) + rng.choice([-1, 0, 1])))
            for _ in range(300):
                x, y = rng.randrange(width), rng.randrange(height)
                dx, dy = rng.choice(DIRECTIONS)
                ray = set()
                rx, ry = x + dx, y + dy
                while 0 <= rx < width and 0 <= ry < height:
                    ray.add((rx, ry))
                    rx, ry = rx + dx, ry + dy
                if ray & occupied or (x, y) in occupied:
                    continue
                path = [(x, y)]
                for step in range(1, length):
                    directions = [(-dx, -dy)] if step == 1 else rng.sample(DIRECTIONS, 4)
                    choices = [(path[-1][0]+u, path[-1][1]+v) for u, v in directions]
                    valid = [c for c in choices if 0 <= c[0] < width and 0 <= c[1] < height and c not in occupied and c not in path and c not in ray]
                    if not valid:
                        break
                    path.append(valid[0])
                if len(path) == length:
                    paths.append(path[::-1])
                    occupied.update(path)
                    break
            else:
                break
        if len(paths) == count and abs(len(occupied)/(width*height)-target) < .021:
            board = dict(id=f'perimeter_{number:02}', size=[width,height], lap=lap,
                        length=body, phase=round(rng.random(),4), radius=.095,
                        paths={chr(65+i) if i<26 else f'A{chr(65+i-26)}':p for i,p in enumerate(reversed(paths))})
            if number > 50 and number % 5 == 0:
                board["second_phase"] = round((board["phase"] + .5) % 1, 4)
            return board
    raise ValueError(number)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--through', type=int, choices=(20, 50, 100), default=100)
    parser.add_argument('--output', type=Path, default=ROOT/'levels/data/rush.json')
    args = parser.parse_args()
    rows = [generate(i, arrow_count(i)) for i in range(4, args.through + 1)]
    args.output.write_bytes(('[' + ',\n'.join(json.dumps(r,separators=(',',':')) for r in rows) + ']\n').encode())
