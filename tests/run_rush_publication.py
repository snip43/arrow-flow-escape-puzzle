"""Kill actual Godot writers directly on either side of the atomic rename."""
import argparse
from pathlib import Path
import subprocess
import tempfile
import time
import uuid

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("godot",type=Path)
args = parser.parse_args()
engine = args.godot.resolve()
if engine.stem.endswith("_console"):
    raise SystemExit("Use the Godot executable directly.")
root = Path(__file__).resolve().parents[1]
for boundary in ("before","after"):
    profile="af_test_"+uuid.uuid4().hex
    with tempfile.TemporaryDirectory(prefix="rush-publication-") as tmp:
        marker=Path(tmp)/"marker"
        def command(phase):
            return [engine,"--headless","--path",root,"--log-file",Path(tmp)/(phase+".log"),"--script",
                    "res://tests/rush_publication.gd","--",phase,profile,boundary,marker]
        writer=subprocess.Popen(command("writer"))
        try:
            deadline=time.monotonic()+60
            while not marker.exists() and writer.poll() is None and time.monotonic()<deadline:
                time.sleep(.03)
            assert marker.read_text()==str(writer.pid)
            writer.kill()
            assert writer.wait(timeout=10)!=0
            for _ in range(2):
                subprocess.run(command("read"),check=True,timeout=40)
            print("PASS",boundary,"writer",writer.pid,"killed; two cold reads",flush=True)
        finally:
            if writer.poll() is None:
                writer.kill()
                writer.wait()
            subprocess.run(command("cleanup"),check=True,timeout=40)
