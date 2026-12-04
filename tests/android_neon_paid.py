"""Cold-restore all nine paid Rush effects on the named AVD from real kill fixtures."""
import argparse
import base64
import hashlib
from io import BytesIO
import json
from pathlib import Path
import time

from PIL import Image
from android_neon_target import NeonTarget
import android_rush_boosters as qa

LEVEL_55=next(row for row in json.loads((Path(__file__).resolve().parents[1]/"levels/data/rush.json").read_bytes())
              if row["id"]=="perimeter_55")

def board_evidence(png, item, tick, initial, first):
    im=Image.open(BytesIO(png)).convert("RGB")
    assert im.size==(720,1280)
    field=im.crop((36,322,684,1010))
    colors=dict((rgb,n) for n,rgb in field.getcolors(field.width*field.height))
    cyan=colors.get((141,248,246),0)
    red=colors.get((255,73,109),0)
    # Require actual board content, the colored board frame and the separate effect HUD.
    header=im.crop((32,212,688,299))
    bright=sum(n for n,rgb in header.getcolors(header.width*header.height) if min(rgb)>145)
    edge=sum(n for n,rgb in im.crop((25,270,37,1010)).getcolors(10000) if rgb[0]>115 and rgb[2]>130 and rgb[1]<130)
    if cyan<250 or edge<10 or bright<20:
        return None
    rows=[y for y in range(245,1040) if im.getpixel((51,y))==(16,29,53)]
    if not rows or max(rows)-min(rows)<440:
        return None
    top,bottom=min(rows),max(rows)
    width,height=LEVEL_55["size"]
    step=min(656/(width+2.1),(bottom-top-4)/(height+2.1))
    duration={"freeze":"freeze","slow":"slow","hint":"hint_ticks","pulse":"pulse"}.get(item)
    ticks_left=max(0,initial["tick"]+initial[duration]-tick) if duration else None
    if ticks_left==0 and (first or item=="pulse"):
        return None
    shown=set()
    for name,path in LEVEL_55["paths"].items():
        a,b=path[0]
        x=round(360+(a+.5-width/2)*step)
        y=round((top+bottom)/2+(b+.5-height/2)*step)
        colors={im.getpixel((x+dx,y+dy)) for dx in (-2,0,2) for dy in (-2,0,2)}
        expected=(255,198,75) if item=="hint" and ticks_left and name==initial["hint_id"] else (141,248,246)
        if expected in colors:
            shown.add(name)
    if shown!=set(initial["remaining"]):
        return None
    if item=="pulse":
        if tick>=initial["tick"]+initial["pulse"] or red:
            return None
    elif red<50:
        return None
    return dict(arrow_pixels=cyan,patrol_pixels=red,frame_pixels=edge,hud_pixels=bright,
                visible_arrows=sorted(shown),field_rows=[top,bottom],remaining_ticks=ticks_left)


def run(args):
    d=NeonTarget(args.adb,args.serial,args.server_port)
    digest=hashlib.sha256(args.apk.read_bytes()).hexdigest()
    assert qa.installed(d)==digest
    out=args.output
    out.mkdir(parents=True,exist_ok=False)
    report={}
    previous=None
    for item in args.items:
        suite="a-v6-kills" if item in ("freeze","slow","shield") else ("a-expanded-kills" if item in ("reverse","ghost","pulse") else "b-shared-kills")
        proof=args.proof/suite
        row=next(r for r in json.loads((proof/"results.json").read_bytes()) if r["item"]==item and r["boundary"]=="clock")
        case=proof/(item+"-clock")
        qa.archive(d,out/("archive-"+item))
        d.shell("run-as",qa.PKG,"mkdir","-p","files/arrow_flow","files/rush")
        for name,expected in row["first"]["hashes"].items():
            blob=(case/("read-%d-%s"%(row["first"]["pid"],name))).read_bytes()
            assert hashlib.sha256(blob).hexdigest()==expected
            dest="files/arrow_flow/"+name
            assert name in ("save_a.json","save_b.json") or (name.startswith("rush_") and name.endswith(".clock") and name[5:-6].isalnum())
            # adb shell on Windows can truncate binary stdin at a DOS EOF byte.
            d.raw("shell","-T","run-as",qa.PKG,"sh","-c",f"'base64 -d > {dest}'",data=base64.b64encode(blob)+b"\n")
            assert d.shell("run-as",qa.PKG,"sha256sum",dest).split()[0]==expected
        prefix=[f"perimeter_{n:02d}" for n in range(1,55)]
        d.raw("shell","-T","run-as",qa.PKG,"tee","files/rush/progress_0.json",data=json.dumps(dict(version=1,revision=54,completed=prefix)).encode())
        before=d.latest()
        use=before["inventory"]["rush_use"]
        board=use["board"]
        expected_stock=1 if item in ("hint","portal") else 0
        assert use["item"]==item and board["board"]=="perimeter_55" and before["inventory"]["stock"][item]==expected_stock
        stopped=qa.clock(d,use)
        assert stopped==board["tick"]+41
        slots={name:d.shell("run-as",qa.PKG,"sha256sum","files/arrow_flow/"+name).split()[0] for name in ("save_a.json","save_b.json")}
        assert all(row["first"]["hashes"][name]==value for name,value in slots.items())
        evidence=[]
        for cold in (1,2):
            d.start_activity()
            end=time.monotonic()+55
            while time.monotonic()<end:
                begin=qa.clock(d,use)
                shot=d.frame()
                finish=qa.clock(d,use)
                observation=board_evidence(shot,item,finish,board,cold==1)
                if begin>stopped and finish>=begin and observation and d.focused():break
            else:
                (out/(item+"-failed.png")).write_bytes(shot)
                raise RuntimeError("Missing live paid field and HUD for "+item)
            pid=d.pid()
            assert pid.isdigit() and pid!=previous
            d.shell("am","force-stop",qa.PKG)
            assert d.latest()==before
            assert all(d.shell("run-as",qa.PKG,"sha256sum","files/arrow_flow/"+name).split()[0]==value for name,value in slots.items())
            (out/(item+"-"+str(cold)+".png")).write_bytes(shot)
            stopped=qa.clock(d,use)
            assert stopped>=finish
            d.assert_no_crash(pid)
            evidence.append(dict(pid=pid,tick_before=begin,tick_after=finish,stopped_tick=stopped,png_sha256=hashlib.sha256(shot).hexdigest(),**observation))
            (out/(item+"-starts.json")).write_text(json.dumps(evidence,indent=2)+"\n")
            previous=pid
        report[item]=dict(receipt=use["receipt"],wallet=before["wallet"],stock=before["inventory"]["stock"][item],state=board,slots=slots,cold_starts=evidence)
        (out/"result.json").write_text(json.dumps(dict(installed_sha256=digest,effects=report),indent=2)+"\n")
        print("PASS",item,flush=True)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for key in ("adb","serial"):p.add_argument("--"+key,required=True)
    p.add_argument("--server-port",type=int,required=True)
    for key in ("apk","proof","output"):p.add_argument("--"+key,type=Path,required=True)
    p.add_argument("--items",nargs="+",default=["hint","portal","eraser","freeze","slow","shield","reverse","ghost","pulse"])
    run(p.parse_args())
