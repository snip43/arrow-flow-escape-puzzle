"""Verify the tested APK's packaged catalogs, Android host and audio."""
import argparse
import ctypes
import ctypes.util
import hashlib
import json
import shutil
import struct
from pathlib import Path
from zipfile import ZipFile


BASELINE = "4ad64528ee107905a62824aa9a790c552c4577b1b9c9694d9789c784190d6b71"
ROOT = Path(__file__).resolve().parents[1]


def sha(data):
    return hashlib.sha256(data).hexdigest()

def tokenizer_payload(raw):
    # Godot 4.3 GDScriptTokenizerBuffer uses the first 12 bytes for its
    # format, version and unpacked size. The inner header does not read
    # or initialize offsets 12..15 (gdscript_tokenizer_buffer.cpp).
    magic,version,size = struct.unpack_from("<4sII",raw)
    assert magic == b"GDSC" and version == 100 and 20 < size < 1024*1024
    name = ctypes.util.find_library("zstd")
    if not name:
        name = str(Path(shutil.which("git")).resolve().parents[1] / "mingw64/bin/libzstd.dll")
    codec = ctypes.CDLL(name)
    codec.ZSTD_decompress.argtypes = [ctypes.c_void_p,ctypes.c_size_t,ctypes.c_void_p,ctypes.c_size_t]
    codec.ZSTD_decompress.restype = ctypes.c_size_t
    buffer = ctypes.create_string_buffer(size)
    assert codec.ZSTD_decompress(buffer,size,raw[12:],len(raw)-12) == size
    return buffer.raw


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
            old = accepted.read(path)
            if path.endswith(".gdc"):
                original, current = tokenizer_payload(old), tokenizer_payload(data)
                assert len(original) == len(current)
                differences = [i for i,(a,b) in enumerate(zip(original,current)) if a != b]
                assert set(differences) <= {12,13,14,15}, (path,differences[:16])
                tokens = dict(accepted_gdc=sha(old),candidate_gdc=sha(data),unpacked_bytes=len(current),
                              differences= differences,used_bytes_sha256=sha(current[:12]+current[16:]))
            else:
                assert data == old, path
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
                classic_levels=100,rush_levels=100,protected_entries=protected,rush_tokenizer=tokens,audio=sounds)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("previous",type=Path)
    parser.add_argument("candidate",type=Path)
    args = parser.parse_args()
    print(json.dumps(audit(args.previous,args.candidate),indent=2))
