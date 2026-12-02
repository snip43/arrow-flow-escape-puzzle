"""Exercise the Coins shop on the disposable 720x1280 ArrowFlow1F1 emulator."""
import argparse
import hashlib
import json
from pathlib import Path
import time

import android_shared_rush as shared
import android_rush_boosters as qa

BASE = "4ad64528ee107905a62824aa9a790c552c4577b1b9c9694d9789c784190d6b71"


def verify_migrated_win(d,out,starting):
    """Finish the eraser attempt bought in the pre-album APK."""
    def album():
        names=d.shell("run-as",qa.PKG,"ls","files/preferences").split()
        rows=[json.loads(d.raw("exec-out","run-as",qa.PKG,"cat","files/preferences/"+name))
              for name in names if name in ("stickers_arrow_flow_0.json","stickers_arrow_flow_1.json")]
        return max(rows,key=lambda row:row["revision"])
    initial=album()
    assert initial["values"]["rush_sequence"]==1 and initial["values"]["rush_finished"]==0
    snapshot=starting["inventory"]["rush_use"]["board"]
    assert snapshot["remaining"]==["A","C"] and snapshot["lives"]==3
    d.switch_rows=(420,504,590)
    d.press(400,65)
    d.ready(d.settings_switches,"Rush header settings")
    d.shell("input","keyevent","4")
    d.screen(d.patrol,"Resumed inherited board after settings")
    assert d.latest()==starting
    for arrow,x,y in (("A",360,560),("C",544,840)):
        for _ in range(3):
            d.screen(lambda p:qa.q.RED in p[850*qa.q.ROW:977*qa.q.ROW],"Patrol clear for "+arrow)
            before=d.latest()["inventory"]["rush_use"]["board"]
            d.tap(x,y)
            qa.WAIT(lambda:d.latest()["inventory"]["rush_use"]["board"]!=before,"Durable paid turn "+arrow)
            after=d.latest()["inventory"]["rush_use"]["board"]
            if arrow not in after["remaining"]: break
            assert after["lives"]==before["lives"]-1 and after["lives"]>0
            d.screen(lambda p:qa.q.RED not in p[850*qa.q.ROW:977*qa.q.ROW],"Patrol leaves lane")
        else: raise RuntimeError("Could not complete inherited paid attempt")
    qa.WAIT(lambda:d.progress()==["perimeter_01"] and album()["values"]["rush_finished"]==1,"Campaign and album committed")
    earned=album()
    assert earned["values"]["rush_streak"]==1 and earned["values"]["unassisted"]==0
    assert earned["values"]["clean"]==int(after["lives"]==3)
    assert starting["wallet"]==d.latest()["wallet"]
    pid=d.pid()
    slots=qa.profiles(d)
    (out/"inherited-win.png").write_bytes(d.frame())
    d.shell("am","force-stop",qa.PKG)
    d.start_activity()
    qa.WAIT(lambda:d.focused() and d.pid().isdigit() and d.pid()!=pid,"Independent victory process")
    d.screen(d.patrol,"Restored tutorial perimeter")
    assert album()==earned and slots==qa.profiles(d) and starting["wallet"]==d.latest()["wallet"]
    (out/"inherited-win.json").write_text(json.dumps(dict(before=initial,after=earned,pid=pid,cold_pid=d.pid(),slots=slots),indent=2))

def run(args):
    d = qa.q.Campaign(args.adb, args.serial, args.server_port)
    out = args.output
    out.mkdir(parents=True, exist_ok=False)
    digest = hashlib.sha256(args.apk.read_bytes()).hexdigest()
    assert d.shell("getprop", "ro.boot.qemu.avd_name").strip() == "ArrowFlow1F1"
    assert qa.installed(d) == BASE
    shared.board(d, out, "accepted-v8", 500)
    shared.panel(d, 2)
    d.press(360, 780)
    d.screen(d.patrol, "Eraser selection")
    d.press(175, 706)
    qa.WAIT(lambda: d.latest()["inventory"].get("rush_use", {}).get("item") == "eraser", "v8 paid on B")
    before = d.latest()
    slots = qa.profiles(d)
    assert "Success" in d.run("install", "-r", str(args.apk.resolve())) and qa.installed(d) == digest
    d.start_activity()
    d.screen(d.patrol, "Paid Rush after upgrade")
    upgraded_slots = qa.profiles(d)
    assert before == d.latest() and all(upgraded_slots.get(path)==digest for path,digest in slots.items())
    added = set(upgraded_slots)-set(slots)
    if added:
        # NIGHT 04 migrates the sticker album independently of the wallet.
        assert added == {"preferences/stickers_arrow_flow_0.json"}
        album = json.loads(d.raw("exec-out","run-as",qa.PKG,"cat","files/preferences/stickers_arrow_flow_0.json"))
        assert album["version"] == album["revision"] == 1
        assert album["values"]["classic"] == before["campaign"]["completed_count"] and album["values"]["daily"] == 1
    (out / "upgrade.png").write_bytes(d.frame())
    (out / "upgrade.json").write_text(json.dumps(dict(previous=BASE, installed=digest, slots=slots, after=upgraded_slots), indent=2))

    if args.verify_migrated_win: verify_migrated_win(d,out,before)

    def shop():
        d.screen(lambda p: qa.q.color(p, 85, 200) == qa.BUTTON and qa.q.color(p, 85, 1207) == qa.BUTTON, "Shop list")

    def quote(y):
        d.press(330, y)
        d.screen(lambda p: qa.q.primary(p, 96, 687), "Separate price confirmation")

    def paid(id, coins, quantity):
        d.press(360, 687)
        qa.WAIT(lambda: d.latest()["wallet"]["coins"] == coins and d.latest()["inventory"]["stock"][id] == quantity,
                "Committed purchase of " + id)

    qa.archive(d, out / "before-menu")
    qa.seed(d, dict(schema_version=3, revision=10, campaign=dict(completed_count=1), wallet=dict(coins=500)))
    d.start_activity()
    d.menu_ready()
    d.press(570, 183)
    shop()
    original = d.latest()
    (out / "menu-shop.png").write_bytes(d.frame())
    d.shell("input", "swipe", "310", "1000", "310", "280", "450")
    time.sleep(.5)
    assert original == d.latest()
    (out / "scrolled.png").write_bytes(d.frame())
    d.shell("input", "swipe", "310", "300", "310", "1100", "450")
    time.sleep(.5)
    quote(205)
    (out / "hint-quote.png").write_bytes(d.frame())
    d.shell("input", "keyevent", "4")
    shop()
    assert original == d.latest()
    quote(205)
    paid("hint", 470, 2)
    (out / "hint-purchased.png").write_bytes(d.frame())
    d.shell("input", "keyevent", "4")
    d.menu_ready()
    d.hub()
    d.press(360, 1048)
    d.screen(d.patrol, "Active Rush")
    shared.panel(d, 0)
    d.press(565, 1202)
    shop()
    quote(688)
    paid("freeze", 420, 1)
    d.shell("input", "keyevent", "4")
    d.screen(lambda p: qa.q.color(p, 95, 882) == qa.BUTTON, "Return to original Rush panel")
    (out / "rush-stock.png").write_bytes(d.frame())
    d.press(360, 557)
    qa.WAIT(lambda: d.latest()["inventory"].get("rush_use", {}).get("item") == "freeze", "Explicit use of purchased freeze")
    saved = d.latest()
    assert saved["wallet"]["coins"] == 420 and saved["inventory"]["stock"]["freeze"] == 0
    assert saved["inventory"]["stock"]["hint"] == 2
    pid = d.pid()
    d.shell("am", "force-stop", qa.PKG)
    d.start_activity()
    d.screen(d.patrol, "Cold paid Rush after shopping")
    assert saved == d.latest() and pid != d.pid()
    d.assert_no_crash(pid)
    d.assert_no_crash(d.pid())
    (out / "cold-rush.png").write_bytes(d.frame())
    (out / "result.json").write_text(json.dumps(dict(apk_sha256=digest, balance=420, hint=2, freeze=0,
                                                       pid_before=pid, pid_after=d.pid()), indent=2))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--adb", required=True)
    p.add_argument("--serial", required=True)
    p.add_argument("--server-port", type=int, required=True)
    p.add_argument("--verify-migrated-win",action="store_true")
    p.add_argument("--apk", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    run(p.parse_args())
