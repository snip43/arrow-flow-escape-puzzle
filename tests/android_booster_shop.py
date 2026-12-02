"""Exercise the Coins shop on the disposable 720x1280 ArrowFlow1F1 emulator."""
import argparse
import hashlib
import json
from pathlib import Path
import time

import android_shared_rush as shared
import android_rush_boosters as qa

BASE = "4ad64528ee107905a62824aa9a790c552c4577b1b9c9694d9789c784190d6b71"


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
    p.add_argument("--apk", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    run(p.parse_args())
