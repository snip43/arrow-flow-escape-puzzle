"""Verify paid Rush on the dedicated Android emulator, including its binary game clock."""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import time

import android_stage_1e_3b_2 as q
from android_classic_boosters import seed
from android_stage_1e_3b_2_fix2 import installed, profiles
from archive_android_qa_profile import archive

BASE="f6189c37658403b24237fc4e41869335c49ee8ef7f15fe6e94ef8615b0e73111"
PKG=q.classic.PACKAGE
WAIT=q.classic.wait_for
Y={"freeze":557,"slow":669,"shield":780}
BUTTON=bytes.fromhex("213641")
BG=bytes.fromhex("101d27")

def upgrade(d,apk,out):
    old=d.latest()
    assert installed(d)==BASE and old["schema_version"]==5 and old["checkpoint"]["assist"]["item"]=="eraser"
    before=profiles(d)
    assert "Success" in d.run("install","-r",str(apk.resolve()))
    digest=hashlib.sha256(apk.read_bytes()).hexdigest()
    assert installed(d)==digest
    d.launch()
    remaining=next(a["id"] for a in q.classic.CATALOG[1]["arrows"] if a["id"] not in old["checkpoint"]["removed"])
    WAIT(lambda:d.has_arrow(2,remaining),"Actual B2 Classic attempt on C")
    assert old==d.latest() and profiles(d)==before
    (out/"restored-classic.png").write_bytes(d.frame())
    return dict(previous=BASE,installed=digest,before=before,after=profiles(d),classic=old["checkpoint"])

def clock(d,record):
    board=record["board"]
    canonical=json.dumps(board,sort_keys=True,separators=(",",":"))
    key=hashlib.sha256((record["receipt"]+"/"+canonical).encode()).hexdigest()
    path="files/arrow_flow/rush_"+key[:24]+".clock"
    raw=d.raw("exec-out","run-as",PKG,"cat",path)
    assert len(raw)==80
    ticks=[]
    for i in (0,40):
        tick=struct.unpack("<q",raw[i:i+8])[0]
        if hashlib.sha256((key+"/"+str(tick)).encode()).digest()==raw[i+8:i+40]:
            ticks.append(tick)
    assert ticks and max(ticks)>=board["tick"]
    return max(ticks)

def exercise(d,out,contact):
    archive(d,out/"archives")
    seed(d,dict(schema_version=3,revision=10,campaign=dict(completed_count=1),wallet=dict(coins=275)))
    prefix=[f"perimeter_{i:02d}" for i in range(1,55)]
    d.shell("run-as",PKG,"mkdir","-p","files/rush")
    d.raw("shell","-T","run-as",PKG,"tee","files/rush/progress_0.json",data=json.dumps(dict(version=1,revision=54,completed=prefix)).encode())
    d.start_activity()
    d.menu_ready()
    d.hub()
    d.press(360,1048)
    d.screen(d.patrol,"Real double-patrol board")
    log=[]
    def snap(label):
        log.append(dict(label=label,profile=d.latest()))
        (out/"actions.json").write_text(json.dumps(log,indent=2)+"\n")
        (out/(label+".png")).write_bytes(d.frame())
    def panel():
        d.press(570,64)
        d.screen(lambda p:q.color(p,95,882)==BUTTON and q.color(p,95,780) in (BUTTON,bytes.fromhex("192c37")),"Rush stock panel")
    def quote(item):
        d.press(360,Y[item])
        d.screen(lambda p:q.color(p,95,590)==BG and q.color(p,95,669)==BUTTON,"Purchase quote")
    def buy(item,price):
        panel()
        wallet=d.latest()["wallet"]["coins"]
        quote(item)
        assert d.latest()["wallet"]["coins"]==wallet
        d.press(360,669)
        WAIT(lambda:d.latest()["inventory"]["stock"][item]==1,"Purchased "+item)
        assert d.latest()["wallet"]["coins"]==wallet-price
        d.screen(d.patrol,"Purchase closed without applying")
    def use(item):
        panel()
        if item=="shield":
            before=d.latest()
            pixels=d.game_pixels(1280)
            assert all(q.color(pixels,95,y)==bytes.fromhex("192c37") for y in (557,669))
            d.press(360,Y["freeze"])
            assert d.latest()==before
        d.press(360,Y[item])
        WAIT(lambda:d.latest()["inventory"].get("rush_use",{}).get("item")==item,"Committed "+item)
        d.screen(d.patrol,"Real board after "+item)
        rec=d.latest()["inventory"]["rush_use"]
        assert rec["board"]["board"]=="perimeter_55" and len(rec["board"]["phases"])==2
        assert d.latest()["inventory"]["stock"][item]==0
        return rec
    panel()
    snap("rush-stock")
    quote("freeze")
    snap("rush-quote")
    d.shell("input","keyevent","4")
    d.ready(lambda p:q.color(p,95,562)==BUTTON,"Back returns to the stock panel")
    d.shell("input","keyevent","4")
    d.screen(d.patrol,"Cancelled Rush quote")
    for item,price in (("freeze",50),("slow",75),("shield",100)):buy(item,price)
    freeze=use("freeze")
    assert freeze["board"]["freeze"]==600
    snap("freeze")
    d.press(360,1197)
    d.screen(d.settings_switches,"Rush Settings")
    held=clock(d,freeze)
    time.sleep(.7)
    assert clock(d,freeze)==held
    saved=d.latest()
    oldpid=d.pid()
    d.shell("am","force-stop",PKG)
    d.start_activity()
    d.screen(d.patrol,"Cold Rush restore")
    assert d.pid()!=oldpid and d.latest()==saved and clock(d,freeze)>=held
    WAIT(lambda:clock(d,freeze)-freeze["board"]["tick"]>=600,"Freeze expired on active clock")
    slow=use("slow")
    assert slow["board"]["slow"]==1800
    snap("slow")
    pid=d.pid()
    d.home()
    WAIT(lambda:not d.focused(),"Rush on Home")
    time.sleep(.6)
    home_tick=clock(d,slow)
    time.sleep(.8)
    assert clock(d,slow)==home_tick
    d.start_activity()
    d.screen(d.patrol,"Rejoin slow Rush")
    assert d.pid()==pid
    shield=use("shield")
    assert shield["board"]["shield"] and d.latest()["wallet"]["coins"]==50
    snap("shield-ready")
    base=shield["board"]
    WAIT(lambda:clock(d,shield)-base["tick"]>=base["slow"],"Slow expired without a phase jump")
    lag=base["phase_delay"]+base["slow"]
    period=contact["period"]
    hits=set(contact["hit_ticks"])
    def conservative_window():
        phase=(clock(d,shield)-lag/2)%period
        return all((int(phase)+dt)%period in hits for dt in range(-7,73))
    WAIT(conservative_window,"Wide actual collision window")
    data=json.loads((q.ROOT/"levels/data/rush.json").read_bytes())[51]
    target=contact["target"]
    w,h=data["size"]
    x,y=data["paths"][target][0]
    step=min(984/(w+2.1),1122/(h+2.1))
    coord=(round((540+(x+.5-w/2)*step)*2/3),round((983+(y+.5-h/2)*step)*2/3))
    d.press(*coord)
    WAIT(lambda:target not in d.latest()["inventory"]["rush_use"]["board"]["remaining"],"Protected exit recorded")
    after=d.latest()
    board=after["inventory"]["rush_use"]["board"]
    assert not board["shield"] and board["lives"]==3 and len(board["remaining"])==len(base["remaining"])-1
    d.shell("am","force-stop",PKG)
    d.launch()
    d.screen(d.patrol,"Post-contact board restored")
    assert d.latest()==after and q.color(d.game_pixels(1280),*coord)!=q.MINT
    snap("shield-restored")
    d.press(595,1197)
    WAIT(lambda:d.latest()["inventory"]["rush_use"]["board"]=={},"Explicit Restart clears receipt board")
    assert d.latest()["inventory"]["stock"]["shield"]==0 and d.latest()["wallet"]["coins"]==50 and d.progress()==prefix
    return dict(phase="PASS",freeze_pause_tick=held,slow_home_tick=home_tick,matched_target=target,
                before_shield=base,after_contact=board,final=d.latest(),rush_completed=len(prefix))

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("phase",choices=["upgrade","exercise"])
    for name in ("adb","serial"):p.add_argument("--"+name,required=True)
    p.add_argument("--server-port",type=int,required=True)
    p.add_argument("--apk",type=Path)
    p.add_argument("--night04",action="store_true")
    p.add_argument("--contact-map",type=Path)
    p.add_argument("--output",type=Path,required=True)
    args=p.parse_args()
    args.output.mkdir(parents=True,exist_ok=False)
    dev=q.Campaign(args.adb,args.serial,args.server_port)
    if args.night04:
        assert args.apk is not None and installed(dev)==hashlib.sha256(args.apk.read_bytes()).hexdigest()
        dev.switch_rows=(420,504,590)
    result=upgrade(dev,args.apk,args.output) if args.phase=="upgrade" else exercise(dev,args.output,json.loads(args.contact_map.read_bytes()))
    (args.output/"result.json").write_text(json.dumps(result,indent=2)+"\n")
