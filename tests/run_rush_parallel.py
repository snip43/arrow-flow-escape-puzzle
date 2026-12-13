"""Seed paid attempts with historical game sources and kill only our isolated writer."""
import argparse
import io
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import uuid
import zipfile


def run(engine, runtime, out):
    assert not engine.name.lower().endswith("_console.exe")
    out.mkdir(parents=True, exist_ok=False)
    script = "tests/rush_parallel_process.gd"
    seed_script = "tests/rush_parallel_seed.gd"
    results = []
    for ref, boundary in [("8e5a091", "before"), ("31aff8e", "renamed"), ("d7480f8", "presented"), ("d7480f8", "torn")]:
        assert shutil.disk_usage(out).free > 7 * 2**30
        case = out / boundary
        case.mkdir()
        ident = "af_test_" + uuid.uuid4().hex
        full = subprocess.check_output(["git", "rev-parse", ref], text=True).strip()
        archive = subprocess.check_output(["git", "archive", "--format=zip", full, "game", "levels",
                                           "tests/save_fixture.gd", "tests/inventory_process.gd"])
        # Historical projects are never imported. Use the same isolated user:// root.
        with tempfile.TemporaryDirectory(dir=case) as temp:
            old = Path(temp)
            with zipfile.ZipFile(io.BytesIO(archive)) as z:
                z.extractall(old)
            shutil.copyfile(runtime / "project.godot", old / "project.godot")
            logo = Path("ui/neon/assets/branding/studio_logo.png")
            (old / logo.parent).mkdir(parents=True)
            shutil.copyfile(runtime / logo, old / logo)
            shutil.copyfile(seed_script, old / seed_script)

            def cmd(phase):
                return [str(engine), "--headless", "--audio-driver", "Dummy", "--path",
                        str(old if phase == "seed" else runtime), "--log-file", str(case / (phase+".log")),
                        "--script", "res://" + (seed_script if phase == "seed" else script), "--", phase, ident, boundary, str(case)]

            def once(phase):
                proc = subprocess.run(cmd(phase), capture_output=True, timeout=90)
                log = (case / (phase+".log")).read_bytes()
                assert proc.returncode == 0 and b"ERROR:" not in log, (phase, log[-1400:], proc.stderr[-400:])
                row = json.loads(next(x for x in log.splitlines() if x.startswith(b"{")))
                assert row["ok"]
                return row

            seed = once("seed")
        p = subprocess.Popen(cmd("write"), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            end = time.monotonic() + 90
            while time.monotonic() < end and p.poll() is None:
                ready = case / "ready"
                if ready.exists() and ready.read_text() == str(p.pid):
                    break
                time.sleep(.05)
            else:
                raise RuntimeError((case / "write.log").read_text()[-1400:])
            contender = once("contend")
            p.kill()
            assert p.wait(10) != 0
        finally:
            if p.poll() is None:
                p.kill()
                p.wait(10)
        first, second = once("read"), once("final")
        assert first["board"] == second["board"] and first["revision"] == second["revision"]
        row = dict(source=full, boundary=boundary, seed=seed["pid"], killed=p.pid, contender=contender["pid"],
                   reads=[first["pid"], second["pid"]], revision=first["revision"], board=first["board"])
        print(json.dumps(row), flush=True)
        results.append(row)
        (out / "kills.json").write_text(json.dumps(results, indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    for key in ("engine", "runtime", "out"):
        parser.add_argument(key, type=lambda s: Path(s).resolve())
    args = parser.parse_args()
    run(args.engine, args.runtime, args.out)
