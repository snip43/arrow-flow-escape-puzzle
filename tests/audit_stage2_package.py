"""Compare a Neon candidate with the accepted Night 04 Android package."""
import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path
from zipfile import ZipFile

BASELINE = "afb2dd6d6aaeeb555bac077a4d81439893a2e407ecf49f630d64101615d25527"
ROOT = Path(__file__).resolve().parents[1]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def certificate(path, signer):
    result = subprocess.run([str(signer), "verify", "--verbose", "--print-certs", str(path)],
                            check=True, capture_output=True, text=True)
    matches = re.findall(r"certificate SHA-256 digest: ([a-fA-F0-9]{64})", result.stdout)
    assert len(matches) == 1, "Expected one verified signer"
    for scheme in ("v1", "v2", "v3"):
        assert re.search(rf"Verified using {scheme} scheme .*: true", result.stdout)
    return matches[0].lower()


def audit(old, apk, signer):
    assert digest(old.read_bytes()) == BASELINE
    cert = certificate(old, signer)
    assert certificate(apk, signer) == cert
    art = {}
    with ZipFile(old) as prev, ZipFile(apk) as current:
        names = set(current.namelist())
        assert current.testzip() is None, "APK CRC failure"
        missing = []
        remaps = 0
        for name in names:
            if name.endswith((".import", ".remap")):
                for target in re.findall(r'^path(?:\.\w+)?="res://([^"]+)"', current.read(name).decode(), re.M):
                    remaps += 1
                    if "assets/" + target not in names:
                        missing.append((name,target))
        assert not missing, f"Missing exported resources: {missing}"
        assert not any(n.endswith((".tmp", ".bak")) for n in names), "Temporary export file inside package"
        libraries = sorted(n for n in prev.namelist() if n.startswith("lib/") and n.endswith(".so"))
        protected = libraries + ["assets/levels/data/catalog.json", "assets/levels/data/rush.json"]
        protected += sorted(n for n in prev.namelist() if n.startswith("assets/audio/") and n.endswith(".res"))
        for entry in protected:
            assert current.read(entry) == prev.read(entry), entry
        assert len(json.loads(current.read(protected[len(libraries)]))) == 100
        rush = json.loads(current.read("assets/levels/data/rush.json"))
        assert [x["id"] for x in rush] == [f"perimeter_{n:02d}" for n in range(4, 101)]
        for path in sorted((ROOT / "ui/neon/assets").rglob("*.png")):
            relative = path.relative_to(ROOT).as_posix()
            imported = current.read("assets/" + relative + ".import").decode()
            targets = re.findall(r'^path(?:\.\w+)?="res://([^"]+)"', imported, re.M)
            assert targets and all("assets/" + target in names for target in targets), relative
            art[relative] = {target: digest(current.read("assets/" + target)) for target in targets}
        assert len(art) == 37
        assert any("studio_launch" in n for n in names) and any("romiqo_studio" in n for n in names)
        assert not any(n.startswith(("assets/tests/", "assets/docs/", "assets/tools/")) for n in names)
        dex = {n: current.read(n) == prev.read(n) for n in prev.namelist() if re.fullmatch(r"classes\d*\.dex", n)}
    return dict(previous_sha256=BASELINE, candidate_sha256=digest(apk.read_bytes()),
                signing_certificate_sha256=cert, verified_schemes=["v1", "v2", "v3"],
                validated_resource_remaps=remaps, identical_entries=protected, dex_byte_identical=dex, original_art_remaps=art)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for param in ("previous", "candidate", "signer"):
        parser.add_argument(param, type=Path)
    args = parser.parse_args()
    print(json.dumps(audit(args.previous, args.candidate, args.signer), indent=2))
