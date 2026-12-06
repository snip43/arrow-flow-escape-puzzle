"""Physical FIX2 acceptance. Set ARROW_ADB and ARROW_USB_SERIAL to the USB Huawei."""
import argparse
import base64
import hashlib
import json
import os
import re
import shlex
import subprocess
import time
import uuid
from pathlib import Path

import android_fix1_physical as phone


ITEMS = ("hint", "portal", "eraser", "freeze", "slow", "shield", "reverse", "ghost", "pulse")
LOCAL = Path("build/stage2/completion/fix2")
NIGHT04 = "afb2dd6d6aaeeb555bac077a4d81439893a2e407ecf49f630d64101615d25527"


def original_verified():
    roots = json.loads((phone.PRIVATE / "roots.json").read_bytes())
    saved = json.loads((phone.PRIVATE / "manifest.json").read_bytes())
    assert phone.manifest((phone.PRIVATE / "original.tar").read_bytes(), roots) == saved
    assert phone.manifest(phone.archive(roots, phone.VAULT + "/original"), roots) == saved


def fresh_fixture():
    original_verified()
    phone.shell("am", "force-stop", phone.PKG)
    dest = phone.VAULT + "/cases/" + uuid.uuid4().hex
    phone.runas(f"mkdir -p {dest}/files")
    for folder in phone.GAME:
        assert phone.runas(f"find {folder} -name write.lock") == "", "Unresolved profile writer"
        phone.runas(f"mv {folder} {dest}/{folder} && cp -R {phone.VAULT}/original/{folder} {folder}")
    # The independent Rush writer lease is deliberately left in place.


def probe():
    # A child that has been waited for gives a real retired PID without a
    # guessed timeout. All commands execute under the installed game's UID.
    output = phone.runas("""
        export LC_ALL=C
        check() {
            msg=$(/system/bin/sh -c "export LC_ALL=C; builtin kill -0 $2" arrow-flow 2>&1)
            rc=$?
            printf '%s|%s|%s|%s\\n' "$1" "$2" "$rc" "$msg"
        }
        sleep 2 & child=$!
        check self $$
        check live "$child"
        check occupied_old_token "$child"
        check foreign 1
        wait "$child" || exit 1
        check retired "$child"
        msg=$(/system/bin/sh -c 'command_that_does_not_exist_arrowflow' arrow-flow 2>&1)
        printf 'unknown|%s|%s|%s\\n' "$child" "$?" "$msg"
    """)
    (phone.PRIVATE / "uid-probe.log").write_text(output + "\n", encoding="utf8")
    rows = {}
    for line in output.splitlines():
        name, pid, status, diagnostic = line.split("|", 3)
        rows[name] = dict(pid=int(pid), status=int(status), diagnostic=diagnostic)
    assert set(rows) == {"self", "live", "occupied_old_token", "foreign", "retired", "unknown"}
    assert all(rows[n]["status"] == 0 for n in ("self", "live", "occupied_old_token"))
    assert rows["retired"]["pid"] == rows["live"]["pid"]
    dead = rows["retired"]
    assert dead["status"] == 1 and dead["diagnostic"] == f"arrow-flow: kill: {dead['pid']}: No such process"
    assert rows["foreign"]["status"] == 1 and "Operation not permitted" in rows["foreign"]["diagnostic"]
    assert rows["unknown"]["status"] == 127 and rows["unknown"]["diagnostic"] != dead["diagnostic"]
    phone.write(phone.OUT / "uid-probe.json", rows)


def lease():
    token = phone.runas(f"ls -1 {phone.LEASE}/write.lock")
    assert re.fullmatch(r"[1-9][0-9]*-[0-9a-f]{32}", token), token
    return token


def write_fixture_file(name, raw):
    assert re.fullmatch(r"save_[ab]\.json|rush_[0-9a-f]{24}\.clock", name)
    cmd = shlex.join(["run-as", phone.PKG, "sh", "-c", "base64 -d > files/arrow_flow/"+name])
    phone.adb("shell", "-T", cmd, data=base64.b64encode(raw)+b"\n")


def legacy_busy_pid():
    """Represent a legacy token whose numeric PID is now occupied by another process."""
    import android_fix1_physical_game as game
    from android_fix1_physical_host import launch, pid
    from android_rush_boosters import clock

    fresh_fixture()
    # Start a real paid board first, then leave normally to release its lease.
    after, _ = game.commit_rush_item("freeze")
    use = after["inventory"]["rush_use"]
    canonical = json.dumps(use["board"],sort_keys=True,separators=(",",":"))
    clock_name = "rush_" + hashlib.sha256((use["receipt"]+"/"+canonical).encode()).hexdigest()[:24] + ".clock"
    saved_clock = phone.adb("exec-out","run-as",phone.PKG,"cat","files/arrow_flow/"+clock_name)
    assert len(saved_clock) == 80
    phone.shell("input","keyevent","4")
    wait_until(lambda: game.latest()["inventory"]["rush_use"]["board"] == {} and
               phone.runas(f"test ! -d {phone.LEASE}/write.lock; echo $?") == "0")
    assert game.latest()["inventory"]["rush_use"]["receipt"] == use["receipt"]
    phone.shell("am","force-stop",phone.PKG)
    after["revision"] = game.latest()["revision"] + 1
    game.payload("files/arrow_flow/save_a.json", after)
    write_fixture_file(clock_name, saved_clock)
    # Only this process exists for the fixture. The old-style marker carries
    # a different token with its live numeric PID. EOF lets the holder exit.
    old_identity = uuid.uuid4().hex
    command = (f"mkdir -p {phone.LEASE} && mkdir {phone.LEASE}/write.lock && "
               f"touch {phone.LEASE}/write.lock/$$-{old_identity} && echo $$ && read done")
    with subprocess.Popen([os.environ["ARROW_ADB"], "-s", os.environ["ARROW_USB_SERIAL"], "shell","-T",
                           shlex.join(["run-as",phone.PKG,"sh","-c",command])],
                          stdin=subprocess.PIPE,stdout=subprocess.PIPE) as holder:
        try:
            owner = holder.stdout.readline().decode().strip()
            assert owner.isdigit()
            marker = lease()
            assert marker == f"{owner}-{old_identity}"
            launch()
            wait_until(phone.focus)
            # Require a rendered board before sampling the live writer lock.
            wait_until(lambda: classic_or_rush_board(game))
            assert lease() == marker and owner != pid()
            assert game.latest() == after
            phone.shell("am","force-stop",phone.PKG)
        finally:
            holder.stdin.write(b"done\n")
            holder.stdin.close()
            holder.wait(timeout=10)
    assert holder.returncode == 0 and lease() == marker
    launch()
    wait_until(lambda: lease_owner_is_current())
    first = clock(game.Phone(), use)
    wait_until(lambda: clock(game.Phone(), use) > first)
    assert game.latest() == after
    phone.write(phone.OUT/"legacy-busy.json", dict(held_while_pid_occupied=True, old_marker=marker,
                automatic_reap_after_exit=True, new_marker=lease(), numeric_pid_collision_fixture=True))


def classic_or_rush_board(game):
    try:
        return bool(game.board(phone.frame()))
    except AssertionError:
        return False


def lease_owner_is_current():
    from android_fix1_physical_host import pid
    try:
        return lease().split("-")[0] == pid()
    except (AssertionError, RuntimeError):
        return False


def visual_effect(item, before, after):
    """Compare rendered field and effect glyphs across a real process boundary."""
    def pixels(raw):
        im = phone.thumb(raw)
        field = list(im.crop((18,175,342,660)).getdata())
        arrows = {i for i,(r,g,b) in enumerate(field) if r < 180 and min(g,b)>185 and g-r>45}
        gold = {i for i,(r,g,b) in enumerate(field) if r>190 and 115<g<235 and b<145}
        patrol = {i for i,(r,g,b) in enumerate(field) if r>200 and g<125 and b<150}
        hud = im.crop((5,138,355,157))
        ink = {(x,y) for y in range(hud.height) for x in range(hud.width) if max(hud.getpixel((x,y)))>150}
        if ink:
            left = min(x for x,y in ink)
            ink = {(x-left,y) for x,y in ink}
        return arrows,gold,patrol,ink
    a,g,r,h = pixels(before)
    b,j,s,k = pixels(after)
    def overlap(x,y):
        return len(x & y) / max(1,len(x | y))
    similarity = overlap(a,b)
    assert len(a)>70 and similarity>.94, (item, similarity)
    if item == "hint":
        assert len(j)>20 and overlap(g,j)>.90
    if item == "freeze":
        assert len(r)>30 and overlap(r,s)>.94
    elif item == "pulse":
        assert not r and not s
    if item in ("reverse","shield","slow","freeze","pulse"):
        # Text is centered and timed digits can change width. Compare its
        # left-aligned effect glyph/name independently from the countdown.
        width = 10 if item in ("slow","freeze") else 30
        signature = {v for v in h if v[0]<width}
        rendered = {v for v in k if v[0]<width}
        assert len(signature)>8 and overlap(signature,rendered)>.63, (item,"effect glyph")
    return dict(arrow_mask_overlap=round(similarity,4),hint_pixels=len(j),patrol_pixels=len(s))


def paid(item, trial):
    import android_fix1_physical_game as game
    from android_fix1_physical_host import launch, pid, proof
    from android_fix1_physical_live import capture
    from android_rush_boosters import clock

    dest = phone.OUT / f"paid-{item}-{trial}"
    dest.mkdir(exist_ok=False)
    with capture(dest):
        fresh_fixture()
        after, _ = game.commit_rush_item(item)
        receipt = after["inventory"]["rush_use"]
        if item in ("ghost","portal","eraser"):
            time.sleep(1)
        initial_frame = phone.frame()
        assert proof(dest.name+"-committed", initial_frame)
        old = pid()
        token = lease()
        assert token.split("-")[0] == old
        if trial == 2:
            time.sleep(.65)
        phone.shell("am", "force-stop", phone.PKG)
        assert not phone.shell("sh", "-c", f"pidof {phone.PKG} || true")
        assert lease() == token
        stopped = clock(game.Phone(), receipt)
        launch()
        deadline = time.monotonic() + 15
        while time.monotonic() < deadline:
            if phone.focus() and clock(game.Phone(), receipt) > stopped:
                raw = phone.frame()
                try:
                    geometry = game.board(raw, item != "pulse")
                except AssertionError:
                    continue
                break
            time.sleep(.1)
        else:
            raise AssertionError("Ordinary cold launch failed to resume paid board and clock")
        new = pid()
        new_token = lease()
        assert new != old and new_token.split("-")[0] == new
        tick = clock(game.Phone(), receipt)
        board = receipt["board"]
        duration = {"freeze": "freeze", "slow": "slow", "pulse": "pulse", "hint": "hint_ticks"}.get(item)
        if duration:
            assert tick < board["tick"] + board[duration]
        assert game.latest() == after
        appearance = visual_effect(item, initial_frame, raw)
        assert proof(dest.name, raw), "Notification obscures proof"
        # With zero stock a second tap must not create a new receipt, reset
        # the effect or rewrite the checkpoint, even after a cold start.
        x,y = game.RUSH_BUTTONS[item]
        phone.tap(x,y)
        time.sleep(.25)
        assert game.latest() == after and clock(game.Phone(), receipt) >= tick and lease() == new_token
        previous = phone.OUT / f"paid-{item}-{3-trial}/result.json"
        if previous.exists():
            assert receipt["receipt"] != json.loads(previous.read_bytes())["receipt"]
        phone.write(dest / "result.json", dict(item=item, trial=trial, receipt=receipt["receipt"],
                    old_pid=old, new_pid=new, retired_marker=token, current_marker=new_token,
                    stopped_tick=stopped, resumed_tick=tick, geometry=geometry,
                    rendered=appearance, one_debit=True, wallet_unchanged=True, snapshot_identical=True))


def dual_upgrade():
    """Carry a real pair of desktop crash-test checkpoints through both installed APKs."""
    import android_fix1_physical_game as game
    from android_fix1_physical_host import launch, pid, proof
    from android_rush_boosters import clock

    fresh_fixture()
    def released():
        return phone.runas(f"test ! -d {phone.LEASE}/write.lock; echo $?") == "0"
    if not released():
        assert phone.installed() == phone.EXPECTED
        game.commit_rush_item("freeze")
        phone.shell("input","keyevent","4")
        wait_until(released)
        fresh_fixture()
    old = Path("build/night04/arrow-flow-night04-final.apk")
    old_hash = NIGHT04
    assert phone.digest(old.read_bytes()) == old_hash
    case = LOCAL / "rush/freeze-clock"
    rows = [json.loads(line) for line in (case/"read.log").read_text().splitlines() if line.startswith("{")]
    row = rows[0]
    assert row["ok"] and len(row["hashes"]) == 3
    for name, sha in row["hashes"].items():
        assert re.fullmatch(r"save_[ab]\.json|rush_[a-f0-9]{24}\.clock", name)
        raw = (case / f"read-{row['pid']}-{name}").read_bytes()
        assert phone.digest(raw) == sha
        write_fixture_file(name, raw)
    state = game.latest()
    use = state["inventory"]["rush_use"]
    assert state["checkpoint"]["assist"]["item"] == "eraser" and use["item"] == "freeze"
    level = int(use["board"]["board"].removeprefix("perimeter_"))
    game.payload("files/rush/progress_0.json", dict(version=1, revision=level-1,
                 completed=[f"perimeter_{i:02}" for i in range(1, level)]))
    try:
        if phone.installed() != old_hash:
            assert "Success" in phone.adb("install", "-r", "-d", str(old), timeout=240).decode()
        assert phone.installed() == old_hash
        launch()
        baseline = clock(game.Phone(), use)
        wait_until(lambda: clock(game.Phone(), use) > baseline)
        before_pid = pid()
        phone.shell("am", "force-stop", phone.PKG)
        stopped = clock(game.Phone(), use)
        token = lease()
        assert token.split("-")[0] == before_pid and game.latest() == state
    finally:
        if phone.installed() == old_hash:
            assert "Success" in phone.adb("install", "-r", str(phone.APK), timeout=240).decode()
    assert phone.installed() == phone.EXPECTED and game.latest() == state and lease() == token
    launch()
    wait_until(lambda: clock(game.Phone(), use) > stopped)
    assert game.latest() == state and lease().split("-")[0] == pid() != before_pid
    raw = phone.frame()
    game.board(raw)
    assert proof("night04-paid-upgrade", raw)
    phone.shell("input","keyevent","4")
    wait_until(lambda: game.latest()["inventory"]["rush_use"]["board"] == {})
    classic = game.latest()
    assert classic["inventory"]["rush_use"]["receipt"] == use["receipt"]
    assert classic["checkpoint"] == state["checkpoint"] and classic["wallet"] == state["wallet"]
    assert classic["inventory"]["stock"] == state["inventory"]["stock"]
    assert proof("dual-return-classic", phone.frame())
    phone.write(phone.OUT / "dual-upgrade.json", dict(old=old_hash, new=phone.EXPECTED,
                old_pid=before_pid, new_pid=pid(), stopped=stopped, receipt=use["receipt"],
                rush_restored=True, classic_restored=True, stock_and_wallet_identical=True))


def wait_until(check):
    end = time.monotonic() + 15
    while time.monotonic() < end:
        if check():
            return
        time.sleep(.15)
    raise AssertionError("Physical device did not reach the expected state")


def paid_continue():
    import android_fix1_physical_game as game
    from android_fix1_physical_host import launch, pid, proof
    fresh_fixture()
    state = json.loads((LOCAL/"rush/freeze-clock/legacy.json").read_bytes())
    state["revision"] = max(state["revision"], game.latest()["revision"]) + 1
    state["wallet"]["coins"] = 150
    state["checkpoint"].update(errors=3, lives=0, state="failed")
    game.payload("files/arrow_flow/save_a.json", state)
    launch()
    wait_until(phone.focus)
    # Only INPUT on the disposable clone can make the paid transition.
    def purchase():
        if game.latest()["checkpoint"]["kind"] == "continue":
            return True
        phone.tap(180, 551)
        time.sleep(.4)
        return False
    wait_until(purchase)
    paid_state = game.latest()
    assert paid_state["wallet"]["coins"] == 75 and paid_state["checkpoint"]["lives"] == 1
    assert paid_state["checkpoint"]["removed"] == state["checkpoint"]["removed"]
    old = pid()
    phone.shell("am","force-stop",phone.PKG)
    launch()
    wait_until(phone.focus)
    wait_until(classic_ready)
    assert old != pid() and game.latest() == paid_state and proof("continue-restored", phone.frame())
    phone.write(phone.OUT/"continue.json", dict(cost=75, lives=1, old_pid=old, new_pid=pid(),
                                               cold_save_identical=True))


def classic_ready():
    from android_fix1_physical_game import board
    try:
        return bool(board(phone.frame(), patrol=False))
    except AssertionError:
        return False


def verify_paid_series():
    receipts = set()
    for item in ITEMS:
        for trial in (1, 2):
            data = json.loads((phone.OUT/f"paid-{item}-{trial}/result.json").read_bytes())
            assert data["item"] == item and data["trial"] == trial and data["snapshot_identical"]
            assert data["one_debit"] and data["wallet_unchanged"] and data["resumed_tick"] > data["stopped_tick"]
            assert data["receipt"] not in receipts
            receipts.add(data["receipt"])


def lifecycle():
    from audit_fix1_physical import audit_lifecycle
    from android_fix1_physical_host import duplicated, launch, wait_screen
    from android_fix1_physical_race import run as race
    from android_fix1_physical_suite import run as cycles
    verify_paid_series()
    # The historical upgrade has its own gate in the final offline audit.
    for filename in ("purchase", "classic-paid", "continue"):
        assert (phone.OUT / (filename + ".json")).is_file()
    fresh_fixture()
    launch()
    wait_screen("dark-home")
    duplicated()
    for action in ("natural", "early", "30", "60"):
        race(action)
    cycles("cold")
    cycles("home")
    results = {}
    def record(case, passed, **data):
        results[case] = dict(passed=bool(passed), **data)
    audit_lifecycle(phone.OUT, record)
    phone.write(phone.OUT/"lifecycle-audit.json", results)
    assert all(r["passed"] for r in results.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("all", "prepare", "resume-install", "probe", "legacy", "paid", "shop", "continue", "dual-upgrade", "lifecycle",
                                         "restore", "duplicate", "race", "cycles"))
    parser.add_argument("args", nargs="*")
    options = parser.parse_args()
    assert __debug__
    old_private = phone.PRIVATE
    os.environ.setdefault("ARROW_SCRCPY", str(old_private/"recorder/scrcpy-win64-v5.0.1/scrcpy.exe"))
    phone.PRIVATE = LOCAL / "physical"
    phone.OUT = phone.PRIVATE / "diagnostics"
    phone.SHOTS = phone.PRIVATE / "screenshots"
    phone.VAULT = "qa_arrowflow_2i_fix2_original"
    phone.APK = Path("build/stage2/completion/release/arrow-flow-neon-2i-fix2.apk")
    phone.EXPECTED = json.loads((LOCAL / "candidate.json").read_bytes())["sha256"]
    assert phone.digest(phone.APK.read_bytes()) == phone.EXPECTED
    assert phone.device()["product.cpu.abi"] == "arm64-v8a"
    if options.action == "prepare":
        phone.prepare(whole_files=True)
        return
    if options.action == "resume-install":
        roots = json.loads((phone.PRIVATE/"roots.json").read_bytes())
        backup = phone.manifest((phone.PRIVATE/"original.tar").read_bytes(),roots)
        assert backup == json.loads((phone.PRIVATE/"manifest.json").read_bytes())
        assert not phone.runas(f"find {phone.VAULT}/original -type f")
        info = json.loads((phone.PRIVATE/"pre-install.json").read_bytes())
        phone.finish_upgrade(info["device"], info["previous"], roots, backup)
        return
    if options.action == "all":
        from android_fix1_physical_game import buy
        phone.prepare(whole_files=True)
        try:
            original_verified()
            probe()
            dual_upgrade()
            legacy_busy_pid()
            for trial in (1, 2):
                for item in ITEMS:
                    paid(item, trial)
            buy(reset=fresh_fixture)
            paid_continue()
            lifecycle()
        finally:
            phone.restore()
        return
    if options.action == "restore":
        phone.restore()
        return
    original_verified()
    assert phone.installed() in ((phone.EXPECTED, NIGHT04) if options.action == "dual-upgrade" else (phone.EXPECTED,))
    if options.action == "probe":
        probe()
    elif options.action == "legacy":
        legacy_busy_pid()
    elif options.action == "paid":
        item, trial = options.args
        assert item in ITEMS and trial in ("1", "2")
        paid(item, int(trial))
    elif options.action == "shop":
        from android_fix1_physical_game import buy
        buy(reset=fresh_fixture)
    elif options.action == "dual-upgrade":
        dual_upgrade()
    elif options.action == "continue":
        paid_continue()
    elif options.action == "lifecycle":
        lifecycle()
    else:
        from android_fix1_physical_host import duplicated
        from android_fix1_physical_race import run as race
        from android_fix1_physical_suite import run as cycles
        verify_paid_series()
        if options.action == "duplicate":
            duplicated()
        elif options.action == "race":
            race(*options.args)
        else:
            cycles(*options.args)


if __name__ == "__main__":
    main()
