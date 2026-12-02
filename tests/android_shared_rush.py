"""In-place update from the accepted Gate A binary and shared Rush item acceptance."""
import argparse
import hashlib
import json
import time
from pathlib import Path

import android_rush_boosters as qa

GATE_A = "4650874e65bf6dd5c5498235e0ff4e44e0c6d3ae03bf1cabffb1096d022a42ce"


def board(d,out,name,coins):
    qa.archive(d,out/(name+"-archives"))
    qa.seed(d,dict(schema_version=3,revision=10,campaign=dict(completed_count=1),wallet=dict(coins=coins)))
    d.start_activity()
    d.menu_ready()
    d.hub()
    d.press(360,1048)
    d.screen(d.patrol,"Rush board one")


def panel(d,page):
    d.press(570,64)
    d.screen(lambda pixels:qa.q.color(pixels,95,882)==qa.BUTTON,"Rush inventory")
    for _ in range(page):
        d.press(626,383)
        time.sleep(.25)


def run(args):
    d=qa.q.Campaign(args.adb,args.serial,args.server_port)
    out=args.output
    out.mkdir(parents=True,exist_ok=False)
    digest=hashlib.sha256(args.apk.read_bytes()).hexdigest()
    if not args.exercise_only:
        assert qa.installed(d)==GATE_A
        board(d,out,"upgrade",50)
        panel(d,1)
        d.press(360,557)
        d.screen(lambda p:qa.q.color(p,95,590)==qa.BG and qa.q.color(p,95,669)==qa.BUTTON,"Reverse quote")
        d.press(360,669)
        qa.WAIT(lambda:d.latest()["inventory"]["stock"]["reverse"]==1,"Old APK purchase")
        d.screen(d.patrol,"Return after purchase")
        panel(d,1)
        d.press(360,557)
        qa.WAIT(lambda:d.latest()["inventory"].get("rush_use",{}).get("item")=="reverse","Old paid reverse")
        old=d.latest()
        slots=qa.profiles(d)
        assert old["schema_version"]==7 and old["inventory"]["rush_use"]["board"]["reverse"]
        (out/"v7.png").write_bytes(d.frame())
        assert "Success" in d.run("install","-r",str(args.apk.resolve()))
        assert qa.installed(d)==digest
        d.start_activity()
        d.screen(d.patrol,"Restored paid reverse")
        assert old==d.latest() and slots==qa.profiles(d)
        (out/"v7-restored.png").write_bytes(d.frame())
        (out/"upgrade.json").write_text(json.dumps(dict(previous=GATE_A,installed=digest,slots=slots),indent=2))
    assert qa.installed(d)==digest
    records={}
    for item,y in (("hint",557),("portal",669),("eraser",780)):
        board(d,out,item,150)
        panel(d,2)
        d.screen(lambda p:qa.q.color(p,95,882)==qa.BUTTON,"Shared stock")
        (out/(item+"-stock.png")).write_bytes(d.frame())
        before=d.latest()
        assert before["inventory"]["stock"][item]==1
        if item=="portal":
            for _ in range(6):
                if qa.q.color(d.game_pixels(1280),95,y)==qa.BUTTON: break
                d.press(360,882)
                d.screen(d.patrol,"Wait for an ordinary safe exit")
                time.sleep(.7)
                panel(d,2)
        d.press(360,y)
        if item=="eraser":
            d.screen(d.patrol,"Eraser target selection")
            (out/"eraser-selection.png").write_bytes(d.frame())
            d.shell("input","keyevent","4")
            assert d.latest()==before
            panel(d,2)
            d.press(360,y)
            d.screen(d.patrol,"Select blocked B")
            d.press(175,706)
        qa.WAIT(lambda:d.latest()["inventory"].get("rush_use",{}).get("item")==item,"Committed shared "+item)
        paid=d.latest()
        use=paid["inventory"]["rush_use"]
        state=use["board"]
        assert paid["schema_version"]==8 and paid["wallet"]["coins"]==150 and paid["inventory"]["stock"][item]==0
        assert state["lives"]==3 and use["target"] in ("A","B","C")
        if item=="hint": assert state["hint_ticks"]==600 and use["target"]==state["hint_id"] and len(state["remaining"])==3
        else: assert use["target"] not in state["remaining"] and len(state["remaining"])==2
        if item=="eraser": assert use["target"]=="B" and state["erased"][0]["receipt"]==use["receipt"]
        (out/(item+"-active.png")).write_bytes(d.frame())
        pid=d.pid()
        d.shell("am","force-stop",qa.PKG)
        held=qa.clock(d,use)
        d.start_activity()
        d.screen(d.patrol,"Cold restore "+item)
        qa.WAIT(lambda:qa.clock(d,use)>held,"Saved clock advanced")
        assert pid!=d.pid() and paid==d.latest()
        (out/(item+"-restored.png")).write_bytes(d.frame())
        d.assert_no_crash(pid)
        d.assert_no_crash(d.pid())
        records[item]=dict(target=use["target"],wallet=150,stock=0,receipt=use["receipt"],pid_before=pid,pid_after=d.pid(),tick=held)
        (out/"result.json").write_text(json.dumps(dict(apk_sha256=digest,effects=records),indent=2))


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--adb",required=True)
    p.add_argument("--serial",required=True)
    p.add_argument("--server-port",type=int,required=True)
    p.add_argument("--apk",type=Path,required=True)
    p.add_argument("--output",type=Path,required=True)
    p.add_argument("--exercise-only",action="store_true")
    run(p.parse_args())
