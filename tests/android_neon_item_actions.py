"""Exercise the nine Rush items through real stock, purchase and selection controls."""
import argparse
import hashlib
import json
from pathlib import Path
import time

import android_rush_boosters as qa
from android_neon_target import NeonTarget
from android_neon_paid import LEVEL_55
from android_night04_performance import panel as open_panel


def run(args):
    d=NeonTarget(args.adb,args.serial,args.server_port)
    d.booster_menu_point=(575,180)
    digest=hashlib.sha256(args.apk.read_bytes()).hexdigest()
    assert qa.installed(d)==digest
    out=args.output
    out.mkdir(parents=True,exist_ok=False)
    prices={"hint":0,"portal":0,"eraser":0,"freeze":50,"slow":75,"shield":100,"reverse":50,"ghost":125,"pulse":200}
    pages=(("freeze","slow","shield"),("reverse","ghost","pulse"),("hint","portal","eraser"))
    report={}

    def select(item):
        group=next(i for i,page in enumerate(pages) if item in page)
        open_panel(d)
        for _ in range(group):
            d.press(626,383)
            time.sleep(.25)
        y=(557,669,780)[pages[group].index(item)]
        if item in ("hint","portal"):
            for _ in range(10):
                p=d.game_pixels(1280)
                if qa.q.color(p,95,y)==qa.q.color(p,95,882): break
                d.shell("input","keyevent","4")
                d.screen(d.patrol,"Return to live board for safe exit")
                time.sleep(.7)
                open_panel(d)
                for _ in range(group): d.press(626,383)
        d.press(360,y)

    for item in args.items:
        qa.archive(d,out/(item+"-prior"))
        qa.seed(d,dict(schema_version=3,revision=10,campaign=dict(completed_count=1),wallet=dict(coins=250)))
        if item=="shield":
            d.shell("run-as",qa.PKG,"mkdir","-p","files/rush")
            progress=dict(version=1,revision=54,completed=[f"perimeter_{i:02d}" for i in range(1,55)])
            d.raw("shell","-T","run-as",qa.PKG,"tee","files/rush/progress_0.json",data=json.dumps(progress).encode())
        d.start_activity()
        d.menu_ready()
        d.hub()
        d.press(360,1048)
        d.screen(d.patrol,"Rush tutorial")
        select(item)
        price=prices[item]
        if price:
            before=d.latest()
            assert before["wallet"]["coins"]==250 and before["inventory"]["stock"][item]==0
            (out/(item+"-quote.png")).write_bytes(d.frame())
            d.press(360,669)
            qa.WAIT(lambda:d.latest()["inventory"]["stock"][item]==1,"Purchase "+item)
            bought=d.latest()
            assert bought["wallet"]["coins"]==250-price and not bought["inventory"].get("rush_use")
            d.screen(d.patrol,"Unapplied purchase")
            select(item)
        if item in ("eraser","ghost"):
            d.screen(d.patrol,"Target selection")
            before=d.latest()
            (out/(item+"-selection.png")).write_bytes(d.frame())
            d.shell("input","keyevent","4")
            assert before==d.latest()
            select(item)
            d.screen(d.patrol,"Target selection reopened")
            d.press(*d.tutorial_arrow("B" if item=="eraser" else "A"))
        qa.WAIT(lambda:d.latest()["inventory"].get("rush_use",{}).get("item")==item,"Receipt for "+item)
        paid=d.latest()
        use=paid["inventory"]["rush_use"]
        board=use["board"]
        assert paid["wallet"]["coins"]==250-price and paid["inventory"]["stock"][item]==0
        assert board["lives"]==3 and board["board"]==("perimeter_55" if item=="shield" else "perimeter_01")
        if item in ("ghost","eraser","portal"):
            assert len(board["remaining"])==2 and use["target"] not in board["remaining"]
            if item=="ghost": assert use["target"]=="A"
            if item=="eraser": assert use["target"]=="B" and board["erased"][0]["receipt"]==use["receipt"]
        elif item=="hint":
            assert board["hint_ticks"]==600 and board["hint_id"]==use["target"]
        else:
            assert board[item]=={"freeze":600,"slow":1800,"shield":True,"reverse":True,"pulse":1200}[item]
        (out/(item+"-active.png")).write_bytes(d.frame())
        if item=="freeze":
            d.settings("rush")
            held=qa.clock(d,use)
            time.sleep(1)
            assert qa.clock(d,use)==held
            d.shell("input","keyevent","4")
        if item=="slow":
            d.home()
            time.sleep(.6)
            held=qa.clock(d,use)
            time.sleep(1)
            assert qa.clock(d,use)==held
            d.start_activity()
            d.screen(d.patrol,"Slow after Home")
        old=d.pid()
        d.shell("am","force-stop",qa.PKG)
        stopped=qa.clock(d,use)
        slots=qa.profiles(d)
        d.start_activity()
        qa.WAIT(lambda:d.pid().isdigit() and d.pid()!=old and d.focused() and qa.clock(d,use)>stopped,"Cold paid board "+item)
        assert d.latest()==paid and qa.profiles(d)==slots
        d.assert_no_crash(old)
        report[item]=dict(price=price,receipt=use["receipt"],board=board,stock=0,wallet=250-price,
                          old_pid=old,pid=d.pid(),stopped_tick=stopped,slots=slots)
        if item=="shield":
            mapping=json.loads(Path("build/night02/c-contact.json").read_bytes())
            assert mapping["board"]==board["board"] and len(board["phases"])==2
            target=mapping["target"]
            p=d.game_pixels(1280)
            ys=[y for y in range(245,1040) if qa.q.color(p,51,y)==bytes.fromhex("101d35")]
            w,h=LEVEL_55["size"]
            step=min(656/(w+2.1),(max(ys)-min(ys)-4)/(h+2.1))
            x,y=LEVEL_55["paths"][target][0]
            coord=(round(360+(x+.5-w/2)*step),round((min(ys)+max(ys))/2+(y+.5-h/2)*step))
            assert qa.q.color(p,*coord)==bytes.fromhex("8df8f6")
            hits=set(mapping["hit_ticks"])
            def contact_window():
                tick=qa.clock(d,use)
                return all((tick+t)%mapping["period"] in hits for t in range(-7,73))
            qa.WAIT(contact_window,"Measured collision window on level 55")
            d.press(*coord)
            qa.WAIT(lambda:target not in d.latest()["inventory"]["rush_use"]["board"]["remaining"],"Protected exit")
            after=d.latest()
            saved=after["inventory"]["rush_use"]["board"]
            assert saved["lives"]==3 and not saved["shield"] and set(board["remaining"])-set(saved["remaining"])=={target}
            d.shell("am","force-stop",qa.PKG)
            d.start_activity()
            d.screen(d.patrol,"Cold restore after shield contact")
            assert d.latest()==after and qa.q.color(d.game_pixels(1280),*coord)!=bytes.fromhex("8df8f6")
            (out/"shield-contact-restored.png").write_bytes(d.frame())
            d.press(180,65)
            qa.WAIT(lambda:d.latest()["inventory"]["rush_use"]["board"]=={},"Restart clears receipt board")
            assert d.latest()["wallet"]["coins"]==250-price and d.progress()==progress["completed"]
            report[item]["after_contact"]=saved
        (out/"actions.json").write_text(json.dumps(dict(apk_sha256=digest,items=report),indent=2)+"\n")
        print("PASS",item,flush=True)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("adb","serial"): p.add_argument("--"+k,required=True)
    p.add_argument("--server-port",type=int,required=True)
    for k in ("output","apk"): p.add_argument("--"+k,type=Path,required=True)
    p.add_argument("--items",nargs="+",default=["freeze","slow","shield","reverse","ghost","pulse","hint","portal","eraser"])
    run(p.parse_args())
