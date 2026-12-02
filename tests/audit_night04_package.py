"""Verify the tested APK's packaged catalogs, Android host and audio."""
import argparse
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile


BASELINE = "4ad64528ee107905a62824aa9a790c552c4577b1b9c9694d9789c784190d6b71"
ROOT = Path(__file__).resolve().parents[1]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def audit(previous, candidate):
    assert sha(previous.read_bytes()) == BASELINE, "Expected original Gate B APK"
    with ZipFile(previous) as accepted, ZipFile(candidate) as checked:
        libraries = [path for path in accepted.namelist() if path.startswith("lib/") and path.endswith(".so")]
        dex = [path for path in accepted.namelist() if path.startswith("classes") and path.endswith(".dex")]
        assert libraries and dex
        protected = {}
        for path in libraries + dex + ["assets/levels/data/catalog.json", "assets/levels/data/rush.json",
                                       "assets/game/rush_boards.gdc"]:
            data = checked.read(path)
            assert data == accepted.read(path), path
            protected[path] = sha(data)
            if path.endswith("catalog.json"):
                assert len(json.loads(data)) == 100
            if path.endswith("rush.json"):
                # The first three boards are embedded in rush_boards.gdc.
                assert [row["id"] for row in json.loads(data)] == [f"perimeter_{n:02d}" for n in range(4,101)]
        sounds = {}
        for cue in ("hint","portal","eraser","freeze","slow","shield","reverse","ghost","pulse","achievement"):
            relative = "audio/" + cue + ".res"
            sample = checked.read("assets/" + relative)
            assert sample == (ROOT / relative).read_bytes(), relative
            sounds[relative] = sha(sample)
        assert len(set(sounds.values())) == len(sounds)
    return dict(baseline_sha256=BASELINE, candidate_sha256=sha(candidate.read_bytes()),
                classic_levels=100,rush_levels=100,protected_entries=protected,audio=sounds)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("previous",type=Path)
    parser.add_argument("candidate",type=Path)
    args = parser.parse_args()
    print(json.dumps(audit(args.previous,args.candidate),indent=2))
