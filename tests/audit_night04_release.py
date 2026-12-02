"""Audit the published evidence in a fresh checkout against the supplied Night 04 APK."""
import argparse
import hashlib
import json
from pathlib import Path

from audit_android_activity_gate import audit as audit_matrix


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def audit_release(apk):
    root = Path(__file__).resolve().parents[1]
    proofs = root / "docs/diagnostics/night04/final"
    screens = root / "docs/screenshots/night04/android-final"
    index = read(proofs / "evidence.json")
    receipt = read(proofs / "acceptance.json")
    actual = audit_matrix(proofs / "matrix", apk)
    assert actual == receipt["matrix"], "Saved matrix differs from reconstructed evidence"
    assert actual["apk_sha256"] == index["apk_sha256"] == read(proofs / "release.json")["sha256"]
    assert index["phases"] == receipt["completed"]
    for name, expected in index["files"].items():
        path = proofs / "audit.json" if name == "audit" else (root / name).resolve()
        assert path.is_relative_to(proofs) or path.is_relative_to(screens), name
        with path.open("rb") as handle:
            assert hashlib.file_digest(handle, "sha256").hexdigest() == expected, name
    for image in screens.rglob("*.png"):
        assert image.relative_to(root).as_posix() in index["files"], image
    return {"sha256": actual["apk_sha256"], "files": len(index["files"]),
            "android_png": sum(1 for _ in screens.rglob("*.png")),
            "matrix_phases": actual["phases"]}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    print(json.dumps(audit_release(parser.parse_args().apk), indent=2))
