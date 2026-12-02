"""Kill the process holding an inventory write, then check the same profile twice."""
import argparse
import json
from pathlib import Path
import subprocess
import time
import uuid


def run(engine, project, out, shop=False):
    if engine.name.lower().endswith("_console.exe"):
        raise ValueError("Pass the Godot executable itself. The Windows console launcher has a different PID.")
    out.mkdir(parents=True, exist_ok=False)
    results = []
    for action in (("shop",) if shop else ("starter", "buy", "reward")):
        for boundary in ("before", "renamed", "confirmed"):
            case = out / (action + "-" + boundary)
            case.mkdir()
            profile = "af_test_" + uuid.uuid4().hex
            base = [str(engine), "--headless", "--path", str(project), "--script",
                    "res://tests/shop_process.gd" if shop else "res://tests/inventory_process.gd", "--"]
            def command(phase):
                return base + [phase, profile, action, boundary, str(case)]

            def child(phase):
                proc = subprocess.run(command(phase), capture_output=True, timeout=60)
                log = proc.stdout + proc.stderr
                with (case / (phase + ".log")).open("ab") as file:
                    file.write(log)
                assert proc.returncode == 0 and b"SCRIPT ERROR" not in log, (phase, log)
                return json.loads(next(x for x in proc.stdout.splitlines() if x.startswith(b"{")))

            seed = child("seed")
            with (case / "writer.log").open("wb") as writer_log:
                writer = subprocess.Popen(command("write"), stdout=writer_log, stderr=writer_log)
                try:
                    marker = case / "ready"
                    deadline = time.monotonic() + 55
                    while time.monotonic() < deadline and writer.poll() is None:
                        if marker.exists() and marker.read_text().strip() == str(writer.pid):
                            break
                        time.sleep(.05)
                    else:
                        raise RuntimeError(f"No {action}/{boundary} marker")
                    contender = child("contend") if boundary != "confirmed" else None
                    writer.kill()
                    assert writer.wait(10) != 0
                    first = child("read")
                    again = child("read")
                    assert first["slots"] == again["slots"] and first["pid"] != again["pid"]
                    if boundary == "before":
                        assert seed["slots"] == first["slots"]
                    assert child("upgrade")["ok"]
                    results.append(dict(action=action,boundary=boundary,writer=writer.pid,
                                        kill=writer.returncode,seed=seed,contender=contender,first=first,again=again))
                finally:
                    if writer.poll() is None:
                        writer.kill()
                        writer.wait(10)
                    child("cleanup")
            (out/"results.json").write_text(json.dumps(results, indent=2)+"\n")
    print(f"{len(results)} inventory crash cases passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("project", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--shop", action="store_true")
    args = parser.parse_args()
    run(args.engine.resolve(), args.project.resolve(), args.output.resolve(), args.shop)
