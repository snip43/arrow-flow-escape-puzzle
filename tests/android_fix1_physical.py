"""Physical FIX1 acceptance. ARROW_USB_SERIAL must identify the dedicated USB target."""
import base64
import hashlib
import io
import json
import os
import re
import shlex
import subprocess
import sys
import tarfile
import time
from pathlib import Path, PurePosixPath

from PIL import Image

PKG = "com.romiqolab.arrowflow"
ACT = PKG + "/com.godot.game.GodotApp"
APK = Path("build/stage2/completion/release/arrow-flow-neon-2i-fix1.apk")
EXPECTED = "53a07b3e10bef52563650e7b3cde6567e04e54e12cdf85e15dd8d53c6174a2b2"
PRIVATE = Path("build/stage2/completion/physical-fix1")
OUT = PRIVATE / "evidence/diagnostics"
SHOTS = PRIVATE / "evidence/screenshots"
REF = Path("docs/screenshots/stage_2i_completion/arm64-final")
GAME = ["files/arrow_flow", "files/preferences", "files/rush"]
VAULT = "qa_arrowflow_2i_fix1_original"
LEASE = "files/rush_session_3423195ad137315c"
digest = lambda data: hashlib.sha256(data).hexdigest()


def adb(*args, data=None, timeout=120):
    serial = os.environ["ARROW_USB_SERIAL"]
    assert serial and not serial.startswith("emulator-") and ":" not in serial
    try:
        proc = subprocess.run([os.environ["ARROW_ADB"], "-s", serial, *args], input=data,
                              capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        raise RuntimeError(f"Device operation {args[0]} timed out") from None
    if proc.returncode:
        raise RuntimeError(f"Device operation {args[0]} failed ({proc.returncode})")
    return proc.stdout


def shell(*args):
    return adb("shell", shlex.join(args)).decode().strip()


def runas(command):
    return shell("run-as", PKG, "sh", "-c", command)


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n", encoding="utf8")


def archive(roots, at="."):
    return adb("exec-out", "run-as", PKG, "tar", "-C", at, "-cf", "-", *roots)


def manifest(raw, roots):
    result = {}
    with tarfile.open(fileobj=io.BytesIO(raw)) as bundle:
        for item in bundle:
            name = PurePosixPath(item.name)
            assert not name.is_absolute() and ".." not in name.parts
            assert any(str(name) == root or root in map(str, name.parents) for root in roots)
            assert (item.isdir() or item.isfile()) and str(name) not in result
            result[str(name)] = digest(bundle.extractfile(item).read()) if item.isfile() else "dir"
    assert all(root in result for root in roots)
    return result


def installed():
    path = shell("pm", "path", PKG).removeprefix("package:")
    assert path.startswith("/data/app/") and path.endswith("/base.apk")
    return shell("sha256sum", path).split()[0]


def device():
    props = {p: shell("getprop", "ro." + p) for p in
             ("product.model", "product.manufacturer", "product.cpu.abi", "build.version.release",
              "build.version.sdk", "hardware", "soc.model")}
    assert props["product.model"] == "LMR-LX9" and shell("getprop", "ro.kernel.qemu") != "1"
    return dict(props, display=shell("wm", "size"), density=shell("wm", "density"),
                memory=shell("cat", "/proc/meminfo").splitlines()[0],
                version=re.findall(r"\bversion(?:Code|Name)=\S+", shell("dumpsys", "package", PKG))[:2])


def prepare(whole_files=False):
    PRIVATE.mkdir(parents=True,exist_ok=True)
    assert not (PRIVATE / "original.tar").exists()
    assert runas(f"test ! -e {VAULT}; echo $?") == "0"
    if not whole_files:
        assert runas(f"test ! -e {LEASE}; echo $?") == "0", "Back up any existing Rush lease first"
    meta = device()
    previous = installed()
    shell("am", "force-stop", PKG)
    extras = set(runas("ls -1").splitlines()) - {"files", "cache", "code_cache"}
    assert extras <= {"shared_prefs", "databases", "no_backup"}
    roots = (["files"] if whole_files else GAME) + sorted(extras)
    raw = archive(roots)
    before = manifest(raw, roots)
    assert all(any(k.startswith(r + "/") and v != "dir" for k, v in before.items()) for r in GAME)
    with (PRIVATE / "original.tar").open("xb") as f:
        f.write(raw)
    write(PRIVATE / "manifest.json", before)
    write(PRIVATE / "roots.json", roots)
    assert manifest((PRIVATE / "original.tar").read_bytes(), roots) == manifest(archive(roots), roots)
    parent = "" if whole_files else "/files"
    runas(f"mkdir {VAULT} && mkdir -p {VAULT}/trial{parent} {VAULT}/original{parent} {VAULT}/after{parent}")
    if whole_files:
        extract_full_backup(raw)
    else:
        cmd = shlex.join(["run-as", PKG, "sh", "-c", f"cd {VAULT}/trial && base64 -d | tar -xf -"])
        adb("shell", "-T", cmd, data=base64.b64encode(raw) + b"\n")
    assert manifest(archive(roots, VAULT + "/trial"), roots) == before
    write(PRIVATE / "pre-install.json", dict(device=meta, previous=previous))
    finish_upgrade(meta, previous, roots, before)


def extract_full_backup(raw, trial="trial"):
    # Some Huawei ADB transports truncate a large shell stdin on close.
    # Transfer bounded blocks to an app-private regular file and verify it
    # before extracting. A failed transfer can never pass as a backup.
    target = f"{VAULT}/restore-{time.time_ns()}.tar"
    assert runas(f"test ! -e {target}; echo $?") == "0"
    cmd = shlex.join(["run-as", PKG, "sh", "-c", f"umask 077; base64 -d >> {target}"])
    for offset in range(0, len(raw), 8192):
        adb("shell", "-T", cmd, data=base64.b64encode(raw[offset:offset+8192]) + b"\n")
    assert runas("sha256sum " + target).split()[0] == digest(raw)
    runas(f"tar -xf {target} -C {VAULT}/{trial}")


def finish_upgrade(meta, previous, roots, before):
    assert manifest(archive(roots), roots) == manifest(archive(roots, VAULT + "/trial"), roots) == before
    assert digest(APK.read_bytes()) == EXPECTED
    if installed() != EXPECTED:
        result = adb("install", "-r", str(APK), timeout=240).decode()
        if "Success" not in result:
            raise RuntimeError("Update failed: " + str(re.findall(r"INSTALL_[A-Z_]+", result)))
    assert installed() == EXPECTED and manifest(archive(roots), roots) == before
    for root in roots:
        runas(f"mv {root} {VAULT}/original/{root} && mv {VAULT}/trial/{root} {root}")
    assert manifest(archive(roots), roots) == manifest(archive(roots, VAULT + "/original"), roots) == before
    write(OUT / "upgrade.json", dict(device=meta, installed_version=device()["version"], prior_sha256=previous,
          installed_sha256=EXPECTED, verified_files=sum(v != "dir" for v in before.values()),
          manifest_sha256=digest(json.dumps(before, sort_keys=True).encode()), extraction_verified=True,
          upgrade_preserved_all_slots=True, original_directories_isolated=True))
    print("Physical upgrade and verified test copy ready", flush=True)


def restore():
    roots = json.loads((PRIVATE / "roots.json").read_bytes())
    before = json.loads((PRIVATE / "manifest.json").read_bytes())
    assert manifest((PRIVATE / "original.tar").read_bytes(), roots) == before
    assert runas(f"test -d {VAULT}/original/files; echo $?") == "0", "No active QA vault"
    shell("am", "force-stop", PKG)
    if "files" not in roots:
        runas(f"if test -d {LEASE}; then mv {LEASE} {VAULT}/after/; fi")
    for root in roots + [r for r in ["shared_prefs", "databases", "no_backup"] if r not in roots]:
        if runas(f"test -e {VAULT}/original/{root}; echo $?") == "0":
            runas(f"if test -e {root}; then test ! -e {VAULT}/after/{root} && mv {root} {VAULT}/after/{root} || exit 1; fi; mv {VAULT}/original/{root} {root}")
        elif root not in roots:
            runas(f"if test -e {root}; then test ! -e {VAULT}/after/{root} && mv {root} {VAULT}/after/{root}; fi")
    after = manifest(archive(roots), roots)
    assert after == before
    # Preserve the unique diagnostics produced by the QA copy before removing its
    # private working directory. Never clean a directory that holds an original.
    assert not runas(f"find {VAULT}/original -type f -print")
    assert runas("pwd").endswith("/" + PKG)
    assert not runas(f"find {VAULT} -type l -print")
    raw = archive([VAULT])
    target = PRIVATE / "post-test-vault.tar"
    with target.open("xb") as f:
        f.write(raw)
    assert manifest(target.read_bytes(), [VAULT]) == manifest(archive([VAULT]), [VAULT])
    runas(f"rm -r ./{VAULT}")
    assert runas(f"test ! -e {VAULT}; echo $?") == "0"
    assert manifest(archive(roots), roots) == before
    write(OUT / "restore.json", dict(byte_identical=True, installed_sha256=installed(),
           private_qa_backup_verified=True, phone_scratch_removed=True,
           manifest_sha256=digest(json.dumps(after, sort_keys=True).encode()),
           files=sum(v != "dir" for v in after.values()), extra_profile_directories=
           sorted(set(runas("ls -1").splitlines()) - {VAULT, "cache", "code_cache", "files", *roots})))
    print("Original profile restored and re-read")


def focus():
    return any("mCurrentFocus=" in line and PKG + "/" in line for line in shell("dumpsys", "window").splitlines())


def frame():
    assert focus(), "Game does not own focused window"
    raw = adb("exec-out", "screencap", "-p")
    assert focus(), "Focus lost during capture"
    return raw


def thumb(raw):
    return Image.open(io.BytesIO(raw)).convert("RGB").resize((360, 804))


def snap(name):
    raw = frame()
    (PRIVATE / (name + ".png")).write_bytes(raw)
    thumb(raw).save(PRIVATE / "preview.png")
    return raw


def tap(x, y):
    assert focus(), "Game is not interactive"
    w,h = map(int, re.findall(r"(\d+)x(\d+)", shell("wm", "size"))[-1])
    shell("input", "tap", str(round(w*x/360)), str(round(h*y/804)))


def start():
    print(shell("am", "start", "-W", "-n", ACT))


if __name__ == "__main__":
    assert not sys.flags.optimize and device()["product.cpu.abi"] == "arm64-v8a"
    cmds = iter(sys.argv[1:])
    for cmd in cmds:
        if cmd == "prepare": prepare()
        elif cmd == "restore": restore()
        elif cmd == "game":
            from android_fix1_physical_game import run
            run(next(cmds))
        elif cmd == "race":
            from android_fix1_physical_race import run
            run(next(cmds))
        elif cmd == "suite":
            from android_fix1_physical_suite import run
            run(next(cmds))
        elif cmd == "host":
            from android_fix1_physical_host import duplicated, keyboard_clear
            assert installed()==EXPECTED and keyboard_clear()
            duplicated()
        elif cmd == "start": start()
        elif cmd == "snap": snap(next(cmds))
        elif cmd == "tap": tap(int(next(cmds)), int(next(cmds))); time.sleep(.4)
        elif cmd == "back":
            assert focus()
            shell("input", "keyevent", "4")
            time.sleep(.5)
        else: raise ValueError(cmd)
