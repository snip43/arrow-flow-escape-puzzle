"""Generate historic fixtures from tracked code. Kill only this test's own Godot process."""
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import time
import uuid
import zipfile
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1]
OUT = PROJECT / "build/stage2k-2"
RUNTIME = PROJECT / "build/stage2/runtime"
EXE = PROJECT / "build/fix1/editor/Godot_v4.3-stable_win64.exe"
BASES = {"night04": "8e5a09161844a0247da8fb09cf493406c60bebe4",
         "fix2": "31aff8eb5d987e046a1c63007e929521de4cb1c3",
         "j3": "eab63cac0c2db43b22b900ed0658c840e20066a6"}
SCRIPT = "tests/stage2k2_process.gd"


def stage(rev, work):
    splash = subprocess.check_output(["git","ls-tree","-r","--name-only",rev,"ui/neon/assets/branding/studio_logo.png"],cwd=PROJECT).decode().splitlines()
    archive = subprocess.check_output(["git", "archive", "--format=zip", rev, "game", "levels", "project.godot", *splash], cwd=PROJECT)
    with zipfile.ZipFile(io.BytesIO(archive)) as z:
        for name in z.namelist():
            if not name.endswith("/"):
                dest = work / name
                if not dest.resolve().is_relative_to(work):
                    raise ValueError(name)
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(z.read(name))
    (work / "tests").mkdir()
    shutil.copyfile(PROJECT / SCRIPT, work / SCRIPT)


def run(work, case, phase, action):
    log = OUT / f"{case}-{action}.log"
    boundary = action == "write" and phase != "legacy"
    ready = OUT / (case + ".ready")
    cmd = [str(EXE), "--path", str(work), "--headless", "--audio-driver", "Dummy",
           "--log-file", str(log), "--script", "res://"+SCRIPT, "--", case, phase, action]
    with subprocess.Popen(cmd, env=dict(os.environ, APPDATA=str(OUT), K2=str(OUT)),
                          creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0), stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT) as p:
        try:
            until = time.monotonic()+40
            while p.poll() is None:
                if boundary and ready.exists() and ready.read_text() == str(p.pid):
                    p.kill()
                    p.wait(10)
                    print(case, phase, "forced termination", p.pid, flush=True)
                    return p.pid
                if time.monotonic() > until:
                    raise TimeoutError(case)
                time.sleep(.04)
            text = log.read_text(encoding="utf8")
            if boundary or p.returncode or "success=true" not in text or "ERROR:" in text:
                raise RuntimeError(text[-1400:])
            print(text.strip().splitlines()[-1], flush=True)
        finally:
            if p.poll() is None:
                p.kill()


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True, parents=True)
    for name in sys.argv[1:] or [*BASES, "accepted", "torn", "before", "published"]:
        if name not in {*BASES, "accepted", "torn", "before", "published"}:
            raise ValueError(name)
        if shutil.disk_usage(OUT).free < 5.2*2**30:
            raise OSError("disk reserve")
        case = f"k2_{name}_{uuid.uuid4().hex[:8]}"
        phase = "legacy_group" if name=="j3" else "legacy" if name in BASES else name
        work = RUNTIME
        if name in BASES:
            work = OUT / ("writer_"+case)
            stage(BASES[name], work)
        killed = run(work, case, phase, "write")
        run(RUNTIME, case, phase, "read")
        proof = OUT / (case+"-expected.json")
        (OUT / (name+"-process.json")).write_text(json.dumps(dict(
            case=case, source=BASES.get(name, "v2"), killed_pid=killed,
            expected_sha256=hashlib.sha256(proof.read_bytes()).hexdigest(), restored_twice=True)))
