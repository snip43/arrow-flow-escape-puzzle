"""Kill the actual game at publication of a solved board, then cold launch twice."""
import argparse
import json
from pathlib import Path
import subprocess
import time
import uuid


def run(engine, project, output, replay=False):
    if engine.name.lower().endswith("_console.exe"):
        raise ValueError("Use the game executable directly to retain the writer PID.")
    output.mkdir(parents=True, exist_ok=False)
    results = []
    for mode in ("classic", "rush"):
        for boundary in ("before", "renamed"):
            case = output / (mode + "-" + boundary)
            case.mkdir()
            profile = "af_test_" + uuid.uuid4().hex
            def command(phase):
                return [engine, "--headless", "--path", project, "--script", "res://tests/sticker_process.gd",
                        "--", phase, profile, mode, boundary, case] + (["replay"] if replay else [])
            with (case / "writer.log").open("wb") as log:
                writer = subprocess.Popen(command("writer"), stdout=log, stderr=log)
                try:
                    marker = case / "ready"
                    deadline = time.monotonic() + 60
                    while time.monotonic() < deadline and writer.poll() is None:
                        if marker.exists() and marker.read_text().strip() == str(writer.pid):
                            break
                        time.sleep(.05)
                    else:
                        raise RuntimeError(f"No publication marker in {case}")
                    writer.kill()
                    assert writer.wait(timeout=10) != 0
                    reads = []
                    for i in range(2):
                        reader = subprocess.run(command("read"), capture_output=True, timeout=45)
                        (case / f"read-{i}.log").write_bytes(reader.stdout + reader.stderr)
                        assert reader.returncode == 0 and b"SCRIPT ERROR" not in reader.stderr, case
                        row = json.loads(next(line for line in reader.stdout.splitlines() if line.startswith(b"{")))
                        assert row["ok"] and row["pid"] != writer.pid
                        reads.append(row)
                    assert reads[0]["files"] == reads[1]["files"] and reads[0]["pid"] != reads[1]["pid"]
                    results.append(dict(mode=mode,boundary=boundary,writer=writer.pid,exit=writer.returncode,reads=reads))
                    (output / "results.json").write_text(json.dumps(results,indent=2))
                finally:
                    if writer.poll() is None:
                        writer.kill()
                        writer.wait(timeout=10)
    print(f"{len(results)} sticker crash cases passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("engine", "project", "output"):
        parser.add_argument(name, type=Path)
    parser.add_argument("--replay",action="store_true")
    args = parser.parse_args()
    run(args.engine.resolve(), args.project.resolve(), args.output.resolve(),args.replay)
