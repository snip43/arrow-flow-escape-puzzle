"""Build deterministic Rush boards backwards from the empty grid."""
import json
import random
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DIRECTIONS = [(1, 0), (-1, 0), (0, 1), (0, -1)]
COUNTS = [6, 7, 8, 9, 10, 11, 11, 12, 13, 14, 15, 16, 17, 18, 18, 19, 20]


def generate(number, count):
    width = 7 + (number - 4) // 4
    height = width + 1
    rng = random.Random(20261201 + number)
    target = .43 + .018 * (number - 4)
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
            return dict(id=f'perimeter_{number:02}', size=[width,height], lap=8.0-(number-4)*.12,
                        length=3.1+(number-4)*.10, phase=round(rng.random(),4), radius=.095,
                        paths={chr(65+i):p for i,p in enumerate(reversed(paths))})
    raise ValueError(number)


if __name__ == '__main__':
    rows = [generate(i,n) for i,n in enumerate(COUNTS,4)]
    (ROOT/'levels/data/rush.json').write_bytes(('[' + ',\n'.join(json.dumps(r,separators=(',',':')) for r in rows) + ']\n').encode())
