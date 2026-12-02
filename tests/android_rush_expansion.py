"""Upgrade the accepted v6 APK and exercise the new Rush items on ArrowFlow1F1."""
import argparse
import hashlib
from io import BytesIO
import json
from pathlib import Path
import re
import time
from PIL import Image

import android_rush_boosters as qa
from android_rush_restore_frame import inspect_frame

PREVIOUS = "01dbce1ebd5a48f18b520f618658697aebbcd42e098f064342e6cae7fa8bada7"


def wait_menu(d, out):
    try:
        d.menu_ready()
    except RuntimeError:
        (out / "menu-timeout.png").write_bytes(d.frame())
        focus = [line.strip() for line in d.shell("dumpsys", "window").splitlines() if "mCurrentFocus=" in line]
        (out / "menu-timeout-focus.txt").write_text("\n".join(focus), encoding="utf8")
        # A cold emulator may present the Android System UI wait dialog.
        # A crash or ANR in the game must still fail the acceptance run.
        if any("Application Not Responding:" in line for line in focus):
            if not all(re.search(r"Application Not Responding: (?:com\.android\.systemui|android)\}", line)
                       for line in focus if "Application Not Responding:" in line):
                raise
            # uiautomator can itself time out while System UI is busy. Verify
            # the complete title, both choices and their positions on this AVD.
            observed = Image.open(BytesIO(d.frame())).convert("RGB")
            dialog = observed.crop((88,510,636,780))
            if observed.size != (720,1280) or hashlib.sha256(dialog.tobytes()).hexdigest() != "406f681f8f62b49764d78cc766d40e040312511d667f72538f6a0649391bfde1":
                raise
            d.press(245,738)  # Wait in the positively identified system dialog.
        elif not d.pid().isdigit():
            raise
        d.menu_ready()


def restored_frames(d, item, use, stopped, night04=False):
    board = use["board"]
    assert board["board"] == "perimeter_01" and board["state"] == 0 and board["lives"] == 3
    assert board["reverse"] == (item == "reverse")
    assert board["remaining"] == (["B", "C"] if item == "ghost" else ["A", "B", "C"])
    assert board["pulse"] == (1200 if item == "pulse" else 0)
    frames = []
    deadline = time.monotonic() + 45
    last_tick = stopped
    while time.monotonic() < deadline:
        begin = qa.clock(d, use)
        png = d.frame()
        end = qa.clock(d, use)
        assert stopped <= last_tick <= begin <= end
        last_tick = end
        visible = inspect_frame(png, item, night04=night04)
        if visible and begin > stopped:
            digest = hashlib.sha256(png).hexdigest()
            valid = not frames or (digest != frames[0][1]["sha256"] and begin > frames[0][1]["tick_after"])
            if item == "pulse":
                low = max(0, board["pulse"] - (end - board["tick"]))
                high = max(0, board["pulse"] - (begin - board["tick"]))
                seconds = visible["displayed_seconds"]
                valid = valid and (low + 119) // 120 <= seconds <= (high + 119) // 120
                if frames: valid = valid and seconds < frames[0][1]["displayed_seconds"]
                visible.update(remaining_ticks_min=low, remaining_ticks_max=high)
            if valid:
                visible.update(tick_before=begin, tick_after=end, sha256=digest)
                frames.append((png, visible))
                if len(frames) == 2:
                    return frames
        if item == "pulse" and end - board["tick"] >= board["pulse"]:
            break
        time.sleep(.08)
    raise RuntimeError(f"{item}: missing two verified live board frames; stop={stopped}, last={last_tick}")


def main(args):
    d = qa.q.Campaign(args.adb, args.serial, args.server_port)
    out = args.output
    out.mkdir(parents=True, exist_ok=False)
    digest = hashlib.sha256(args.apk.read_bytes()).hexdigest()
    if args.exercise_only:
        assert qa.installed(d)==digest
        try:
            exercise(d,out,{"installed_sha256":digest,"effects":{}},args.night04)
        except Exception:
            # Keep the original screen and system context even for failures
            # before the first paid action, without overwriting earlier runs.
            (out/"failure.png").write_bytes(d.frame())
            focus = [line.strip() for line in d.shell("dumpsys","window").splitlines() if "mCurrentFocus=" in line]
            (out/"failure.json").write_text(json.dumps(dict(installed_sha256=digest,pid=d.pid(),focus=focus),indent=2))
            (out/"exit-info.txt").write_text(d.shell("dumpsys","activity","exit-info",qa.PKG),encoding="utf8")
            raise
        return
    old = d.latest()
    record = old["inventory"]["rush_use"]
    assert old["schema_version"] == 6 and record["board"]["shield"]
    assert qa.installed(d) == PREVIOUS
    previous_slots = qa.profiles(d)
    (out/"before-update.json").write_text(json.dumps({"apk_sha256":PREVIOUS,"slots":previous_slots,"receipt":record["receipt"]},indent=2),encoding="utf8")
    assert "Success" in d.run("install", "-r", str(args.apk.resolve()))
    assert qa.installed(d) == digest and digest != PREVIOUS
    d.start_activity()
    d.screen(d.patrol, "Restored accepted paid Rush")
    assert d.latest() == old and qa.profiles(d) == previous_slots
    (out/"upgrade.png").write_bytes(d.frame())
    results = {"previous_sha256": PREVIOUS, "installed_sha256": digest, "v6_slots": previous_slots, "effects": {}}
    exercise(d,out,results)
    print("Paid v6 upgrade and three v7 cold restorations passed")


def exercise(d,out,results,night04=False):
    for item, price, y in (("reverse",50,557),("ghost",125,669),("pulse",200,780)):
        qa.archive(d, out/(item+"-previous-profile"))
        qa.seed(d, dict(schema_version=3,revision=10,campaign=dict(completed_count=1),wallet=dict(coins=price)))
        d.start_activity()
        wait_menu(d, out)
        d.hub()
        d.press(360,1048)
        d.screen(d.patrol,"Rush board 1")

        def panel():
            d.press(570,64)
            d.screen(lambda p:qa.q.color(p,95,882)==qa.BUTTON,"Open stock")
            d.press(626,383)
            d.press(360,y)

        panel()
        d.screen(lambda p:qa.q.color(p,95,590)==qa.BG and qa.q.color(p,95,669)==qa.BUTTON,"Quote")
        (out/(item+"-quote.png")).write_bytes(d.frame())
        d.press(360,669)
        qa.WAIT(lambda:d.latest()["inventory"]["stock"][item]==1,"Purchased "+item)
        bought=d.latest()
        assert bought["wallet"]["coins"]==0 and bought["schema_version"]==7
        d.screen(d.patrol,"Board after purchase")
        panel()
        if item=="ghost":
            d.screen(d.patrol,"Ghost target selection")
            (out/"ghost-selection.png").write_bytes(d.frame())
            d.shell("input","keyevent","4")
            assert d.latest()==bought
            panel()
            d.screen(d.patrol,"Select free arrow")
            d.press(360,560)
        def applied():
            return d.latest()["inventory"].get("rush_use",{}).get("item")==item
        qa.WAIT(applied,"Committed "+item)
        paid=d.latest()
        use=paid["inventory"]["rush_use"]
        assert paid["wallet"]["coins"]==0 and paid["inventory"]["stock"][item]==0 and use["board"]["lives"]==3
        if item=="reverse": assert use["board"]["reverse"]
        if item=="pulse": assert use["board"]["pulse"]==1200
        if item=="ghost": assert use["target"]=="A" and use["target"] not in use["board"]["remaining"]
        (out/(item+"-applied.png")).write_bytes(d.frame())
        old_pid=d.pid()
        d.shell("am","force-stop",qa.PKG)
        frozen_tick=qa.clock(d,use)
        slots = qa.profiles(d)
        d.start_activity()
        qa.WAIT(lambda:d.pid().isdigit() and d.pid()!=old_pid and d.focused(),"Independent cold process")
        pid = d.pid()
        frames = restored_frames(d, item, use, frozen_tick,night04)
        after = d.latest()
        restored_slots = qa.profiles(d)
        assert d.focused() and d.pid() == pid and pid != old_pid and after == paid and restored_slots == slots
        for (png, proof), suffix in zip(frames, ("-restored.png", "-restored-next.png")):
            path = out / (item + suffix)
            path.write_bytes(png)
            assert hashlib.sha256(path.read_bytes()).hexdigest() == proof["sha256"]
        results["effects"][item]={"spent":price,"receipt":use["receipt"],"board":use["board"],"stock":0,"tick_at_stop":frozen_tick,"pid_before":old_pid,"pid_after":pid,
            "frames":[proof for _, proof in frames], "slots_before":slots, "slots_after":restored_slots,
            "wallet":after["wallet"], "revision":after["revision"], "target":use.get("target"),
            "schema_version":after["schema_version"], "inventory_stock":after["inventory"]["stock"],
            "profile_sha256":hashlib.sha256(json.dumps(paid, sort_keys=True, separators=(",", ":")).encode()).hexdigest()}
        (out/"results.json").write_text(json.dumps(results,indent=2),encoding="utf8")
        d.assert_no_crash(old_pid)
        d.assert_no_crash(d.pid())


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb",required=True)
    parser.add_argument("--serial",required=True)
    parser.add_argument("--server-port",type=int,required=True)
    parser.add_argument("--apk",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    parser.add_argument("--night04",action="store_true",help="Read active effects above the compact strip on the Night04 APK")
    parser.add_argument("--exercise-only",action="store_true")
    main(parser.parse_args())
