"""Real Classic booster UI and an old paid board on the isolated ArrowFlow1F1 AVD."""
import argparse
import hashlib
import json
from pathlib import Path
import time

import android_stage_1e_3b_2 as q
from android_stage_1e_3b_2_fix2 import installed, profiles
from archive_android_qa_profile import archive

BASE = "8aa89124a88048f88a072438b11dc2177c03d0bf0312874314b03f77c694723b"
PKG = q.classic.PACKAGE

def seed(d, row):
    d.shell("run-as", PKG, "mkdir", "-p", "files/arrow_flow")
    d.raw("shell", "run-as", PKG, "tee", "files/arrow_flow/save_a.json",
          data=json.dumps(row,separators=(",",":")).encode())

def fixture(d, out):
    assert installed(d)==BASE, "Gate B1 must create this legacy receipt"
    archive(d,out/"archives")
    seed(d,dict(schema_version=3,revision=10,campaign=dict(completed_count=1),wallet=dict(coins=85)))
    d.start_activity()
    d.menu_ready()
    d.press(120,79)
    d.ready(lambda p:q.primary(p,551,656),"Settings")
    d.press(360,1082)
    q.classic.wait_for(lambda:d.latest()["schema_version"]==4,"Real B1 starter")
    d.cold()
    d.press(360,1048)
    first=q.classic.CATALOG[1]["solution"][0]
    q.classic.wait_for(lambda:d.has_arrow(2,first),"Old level 2")
    d.press(610,1197)
    q.classic.wait_for(lambda:d.latest().get("checkpoint",{}).get("kind")=="hint","Old paid hint")
    (out/"old-paid-hint.png").write_bytes(d.frame())
    d.press(*d.arrow(2,first))
    q.classic.wait_for(lambda:d.latest()["checkpoint"]["removed"]==[first],"Finish one ordinary exit")
    raw=d.latest()
    assert raw["wallet"]["coins"]==55 and raw["checkpoint"]["hint"]=="" and raw["checkpoint"]["used_hint"]
    name=next(n for n,s in d.slots().items() if s["revision"]==raw["revision"])
    (out/"legacy-hint.json").write_bytes(d.raw("exec-out","run-as",PKG,"cat","files/arrow_flow/"+name))
    return dict(apk=BASE,slots=profiles(d),old_revision=raw["revision"],
                fixture_sha256=hashlib.sha256((out/"legacy-hint.json").read_bytes()).hexdigest())

def restore_legacy_input(d, raw):
    """Restore only a synthetic Classic folder; preserve the current Rush and settings bytes."""
    old=d.latest()
    record=json.loads(raw)
    assert old["wallet"]["coins"]==record["wallet"]["coins"]==55
    assert record["checkpoint"]["removed"]==[q.classic.CATALOG[1]["solution"][0]]
    before=profiles(d)
    d.shell("am","force-stop",PKG)
    path="files/acceptance_backup_classic_"+str(time.time_ns())
    d.shell("run-as",PKG,"mv","files/arrow_flow",path)
    d.shell("run-as",PKG,"mkdir","files/arrow_flow")
    d.raw("shell","run-as",PKG,"tee","files/arrow_flow/save_a.json",data=raw)
    d.launch()
    q.classic.wait_for(lambda:d.has_arrow(2,q.classic.CATALOG[1]["solution"][1]),"Migrated Classic board")
    assert d.latest()==record and {k:v for k,v in profiles(d).items() if not k.startswith("arrow_flow/")}=={k:v for k,v in before.items() if not k.startswith("arrow_flow/")}

def upgrade(d, apk, out):
    assert installed(d)==BASE
    original=d.latest()
    expected=json.loads((q.ROOT/"docs/diagnostics/stage_1e_4a_2/fixtures/legacy-hint.json").read_text())
    assert original==expected
    hashes=profiles(d)
    assert "Success" in d.run("install","-r",str(apk.resolve()))
    actual=hashlib.sha256(apk.read_bytes()).hexdigest()
    assert installed(d)==actual
    d.launch()
    arrows=q.classic.CATALOG[1]["solution"]
    q.classic.wait_for(lambda:d.has_arrow(2,arrows[1]),"Real old board after update")
    assert profiles(d)==hashes and original==d.latest()
    (out/"old-board-after-update.png").write_bytes(d.frame())
    return dict(previous=BASE,installed=actual,before=hashes,after=profiles(d))

def exercise(d,out,check_pauses=False):
    original=d.latest()
    assert original["schema_version"]==4 and original["checkpoint"]["removed"]==["a00"]
    rows=[]
    def record(label):
        rows.append((label,d.latest()))
        (out/"journal.json").write_text(json.dumps(rows,indent=2)+"\n")
        (out/(label+".png")).write_bytes(d.frame())
    def panel(legacy=False):
        d.press(610,1080 if legacy else 1197)
        d.screen(lambda p:q.color(p,95,562)==bytes.fromhex("213641"),"Stock panel")
    def applied(item):
        q.classic.wait_for(lambda:d.latest().get("checkpoint",{}).get("assist",{}).get("item")==item,item+" receipt")
        return d.latest()
    panel(True)
    record("stock-panel")
    d.press(360,556)
    hint=applied("hint")
    target=hint["checkpoint"]["hint"]
    assert hint["wallet"]==original["wallet"] and hint["inventory"]["stock"]["hint"]==0
    def gold():
        return q.color(d.game_pixels(),*d.arrow(2,target))==bytes.fromhex("ffd175")
    def settled_board(snapshot, label):
        removed=snapshot["checkpoint"]["removed"]
        arrows=q.classic.CATALOG[1]["arrows"]
        def matches(pixels):
            for arrow in arrows:
                color=q.color(pixels,*d.arrow(2,arrow["id"]))
                if arrow["id"] in removed:
                    if color==q.MINT: return False
                elif color!=q.MINT: return False
            return True
        d.ready(matches,label)
    q.classic.wait_for(gold,"Active bulb")
    record("bulb")
    if check_pauses:
        # A cold opening may replay this same paid target for up to five seconds.
        # Start both pause checks from that known snapshot.
        for where in ("settings","home"):
            d.shell("am","force-stop",PKG)
            d.start_activity()
            q.classic.wait_for(lambda:d.focused() and gold(),"Same paid target before "+where)
            pid=d.pid()
            if where=="settings":
                d.press(215,1197)
                d.screen(lambda p:q.primary(p,551,656) and q.primary(p,551,796),"Settings entered")
            else:
                d.home()
                q.classic.wait_for(lambda:not d.focused(),"Home reached")
            start=time.monotonic()
            time.sleep(5.5)
            if where=="settings": d.shell("input","keyevent","4")
            else: d.start_activity()
            q.classic.wait_for(lambda:d.focused() and gold(),"Paid bulb survived "+where)
            assert d.pid()==pid and d.latest()==hint
            (out/("pause-"+where+".json")).write_text(json.dumps(dict(pid=pid,seconds=time.monotonic()-start,target=target,revision=hint["revision"]))+"\n")
    q.classic.wait_for(lambda:d.has_arrow(2,target),"Bulb expiry")
    panel()
    d.press(360,556)
    record("empty-confirmation")
    d.shell("input","keyevent","4")
    d.shell("input","keyevent","4")
    assert d.latest()["wallet"]["coins"]==55
    panel()
    d.press(360,556)
    d.press(360,669)
    q.classic.wait_for(lambda:d.latest()["wallet"]["coins"]==25,"Distinct purchase")
    assert d.latest()["inventory"]["stock"]["hint"]==1
    panel()
    d.press(360,669)
    portal=applied("portal")
    assert portal["checkpoint"]["removed"]==["a00",target] and portal["inventory"]["stock"]["portal"]==0
    settled_board(portal,"Visible board after full portal exit")
    record("portal")
    d.shell("am","force-stop",PKG)
    d.launch()
    assert d.latest()==portal
    panel()
    d.press(360,780)
    d.shell("input","keyevent","4")
    assert d.latest()==portal
    panel()
    d.press(360,780)
    board=q.classic.CATALOG[1]
    remaining=[a for a in board["arrows"] if a["id"] not in portal["checkpoint"]["removed"]]
    cells={tuple(p):a["id"] for a in remaining for p in a["path"]}
    def blocked(a):
        path=a["path"]
        x,y=path[-1]
        dx,dy=x-path[-2][0],y-path[-2][1]
        while 0<=x+dx<board["width"] and 0<=y+dy<board["height"]:
            x,y=x+dx,y+dy
            if (x,y) in cells and cells[x,y]!=a["id"]: return True
        return False
    chosen=next(a["id"] for a in remaining if blocked(a))
    d.press(*d.arrow(2,chosen))
    erased=applied("eraser")
    assert erased["checkpoint"]["assist"]["erased"]==[chosen] and erased["checkpoint"]["lives"]==3
    assert erased["wallet"]["coins"]==25 and erased["inventory"]["stock"]["eraser"]==0
    settled_board(erased,"Visible board after eraser fade")
    record("erased")
    d.shell("am","force-stop",PKG)
    d.launch()
    assert not d.has_arrow(2,chosen) and d.latest()==erased
    panel()
    d.press(360,780)
    d.press(360,669)
    assert d.latest()==erased
    record("insufficient-coins")
    return dict(cases=[s for s,_ in rows],hint=target,blocked_erased=chosen,final=erased)

def old_board(d,out):
    archive(d,out/"archives")
    raw=(q.ROOT/"docs/diagnostics/stage_1e_4a_2/fixtures/legacy-hint.json").read_bytes()
    d.shell("run-as",PKG,"mkdir","-p","files/arrow_flow")
    d.raw("shell","-T","run-as",PKG,"tee","files/arrow_flow/save_a.json",data=raw)
    d.launch()
    assert d.latest()==json.loads(raw)

def low_funds_legacy(d,out):
    old_board(d,out)
    d.tap(610,1197)
    q.classic.wait_for(lambda:d.latest()["wallet"]["coins"]==25,"Direct legacy Hint, 55 -> 25")
    target=d.latest()["checkpoint"]["hint"]
    d.tap(*d.arrow(2,target))
    q.classic.wait_for(lambda:d.latest()["checkpoint"]["hint"]=="","Ordinary exit cleared legacy highlight")
    before=profiles(d)
    state=d.latest()
    assert state["wallet"]["coins"]==25 and state["checkpoint"]["state"]=="active"
    d.tap(610,1197)
    assert profiles(d)==before and d.latest()==state
    (out/"low-funds-legacy.png").write_bytes(d.frame())
    return dict(balance=25,price=30,target=target,before=before,after=profiles(d),state=state)

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("phase",choices=["fixture","upgrade","exercise","replay","low-funds-legacy"])
    parser.add_argument("--apk",type=Path)
    parser.add_argument("--adb",required=True)
    parser.add_argument("--serial",required=True)
    parser.add_argument("--server-port",required=True,type=int)
    parser.add_argument("--output",required=True,type=Path)
    args=parser.parse_args()
    args.output.mkdir(parents=True,exist_ok=False)
    d=q.Campaign(args.adb,args.serial,args.server_port)
    if args.phase=="upgrade": result=upgrade(d,args.apk,args.output)
    elif args.phase=="exercise": result=exercise(d,args.output)
    elif args.phase=="replay":
        old_board(d,args.output)
        result=exercise(d,args.output,check_pauses=True)
    elif args.phase=="low-funds-legacy": result=low_funds_legacy(d,args.output)
    else: result=fixture(d,args.output)
    (args.output/"result.json").write_text(json.dumps(result,indent=2)+"\n")
