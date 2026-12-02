"""Exercise the first v4 inventory migration on the named, isolated ArrowFlow AVD."""
import argparse
import hashlib
import json
from pathlib import Path

import android_stage_1e_3b_2 as q
from android_stage_1e_3b_2_fix2 import installed, profiles
from archive_android_qa_profile import archive


def check(d, apk, out):
    previous = installed(d)
    assert previous == "d141bbc5dca39cd2ca531f5ee23ef60daf95dc64b9a89eb68a89b2033113714f"
    archive(d, out/"qa-backups")
    def put(folder, name, obj):
        path = "files/" + folder
        d.shell("run-as", q.classic.PACKAGE,"mkdir","-p",path)
        d.raw("shell","run-as",q.classic.PACKAGE,"tee",path+"/"+name,
              data=json.dumps(obj,separators=(",",":")).encode())

    for i,coins in enumerate([150,185]):
        put("arrow_flow",["save_a.json","save_b.json"][i],dict(schema_version=3,revision=9+i,
            campaign=dict(completed_count=17),wallet=dict(coins=coins)))
    put("rush","progress_1.json",dict(version=1,revision=20,completed=[f"perimeter_{i:02}" for i in range(1,21)]))
    d.start_activity()
    d.menu_ready()
    before = profiles(d)
    (out/"old-menu.png").write_bytes(d.frame())
    assert "Success" in d.run("install","-r",str(apk))
    digest=hashlib.sha256(apk.read_bytes()).hexdigest()
    assert installed(d)==digest
    d.start_activity()
    d.menu_ready()
    assert profiles(d)==before
    (out/"updated-menu.png").write_bytes(d.frame())
    pid = d.pid()
    assert pid.isdigit()
    lock = "files/arrow_flow/write.lock"
    d.shell("run-as",q.classic.PACKAGE,"mkdir",lock)
    d.shell("run-as",q.classic.PACKAGE,"touch",lock+"/"+pid+"-"+"a"*32)
    def open_inventory():
        d.press(120,79)
        d.ready(lambda p: q.primary(p,551,477) or q.color(p,100,1198)[1]>40,"Settings")
        d.press(360,1082)
    open_inventory()
    d.ready(lambda p: q.color(p,100,1198)[1]>40 and not q.primary(p,551,640),"Inventory page")
    assert d.latest()["schema_version"]==3 and profiles(d)==before
    (out/"writer-busy.png").write_bytes(d.frame())
    d.cold()
    assert d.pid()!=pid
    open_inventory()
    q.classic.wait_for(lambda: d.latest()["schema_version"]==4,"Verified v4 slot")
    after=d.latest()
    assert after["revision"]==11 and after["wallet"]["coins"]==185 and after["campaign"]["completed_count"]==17
    bag=after["inventory"]
    assert bag["starter_claimed"] and bag["stock"]=={i:int(i in ("hint","portal","eraser"))
           for i in ("hint","portal","eraser","freeze","slow","shield","reverse","ghost","pulse")}
    (out/"inventory-starter.png").write_bytes(d.frame())
    committed=profiles(d)
    assert committed["rush/progress_1.json"]==before["rush/progress_1.json"]
    d.cold()
    open_inventory()
    assert d.latest()==after and profiles(d)==committed
    (out/"inventory-reopened.png").write_bytes(d.frame())
    return dict(previous=previous,apk=digest,base_revision=10,result=after,hashes_before=before,
                hashes_after=committed,live_owner_refused=True,cold_recovery=True,reopen_byte_equal=True)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb",required=True)
    parser.add_argument("--serial",required=True)
    parser.add_argument("--server-port",type=int,required=True)
    parser.add_argument("--apk",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    args.output.mkdir(parents=True,exist_ok=False)
    device=q.Campaign(args.adb,args.serial,args.server_port)
    try:
        result=check(device,args.apk,args.output)
        (args.output/"result.json").write_text(json.dumps(result,indent=2)+"\n")
    except Exception:
        (args.output/"failure.png").write_bytes(device.frame())
        raise
