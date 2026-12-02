"""Upgrade the accepted v6 APK and exercise the new Rush items on ArrowFlow1F1."""
import argparse
import hashlib
import json
from pathlib import Path

import android_rush_boosters as qa

PREVIOUS = "01dbce1ebd5a48f18b520f618658697aebbcd42e098f064342e6cae7fa8bada7"


def main(args):
    d = qa.q.Campaign(args.adb, args.serial, args.server_port)
    out = args.output
    out.mkdir(parents=True, exist_ok=False)
    digest = hashlib.sha256(args.apk.read_bytes()).hexdigest()
    if args.exercise_only:
        assert qa.installed(d)==digest
        exercise(d,out,{"installed_sha256":digest,"effects":{}})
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


def exercise(d,out,results):
    for item, price, y in (("reverse",50,557),("ghost",125,669),("pulse",200,780)):
        qa.archive(d, out/(item+"-previous-profile"))
        qa.seed(d, dict(schema_version=3,revision=10,campaign=dict(completed_count=1),wallet=dict(coins=price)))
        d.start_activity()
        d.menu_ready()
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
        d.start_activity()
        qa.WAIT(lambda:d.pid().isdigit() and d.pid()!=old_pid and d.focused(),"Independent cold process")
        qa.WAIT(lambda:qa.clock(d,use)>frozen_tick,"Resumed saved clock")
        assert d.latest()==paid
        (out/(item+"-restored.png")).write_bytes(d.frame())
        results["effects"][item]={"spent":price,"receipt":use["receipt"],"board":use["board"],"stock":0,"tick_at_stop":frozen_tick,"pid_before":old_pid,"pid_after":d.pid()}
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
    parser.add_argument("--exercise-only",action="store_true")
    main(parser.parse_args())
