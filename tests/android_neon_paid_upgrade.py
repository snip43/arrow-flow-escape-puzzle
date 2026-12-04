"""Finish a genuine Night 04 paid Rush attempt after an in-place update on ArrowFlow1F1."""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image

import android_rush_boosters as qa
import android_shared_rush as shared
from android_neon_target import NeonTarget, PINK


def album(d):
    names=d.shell("run-as",qa.PKG,"ls","files/preferences").split()
    records=[json.loads(d.raw("exec-out","run-as",qa.PKG,"cat","files/preferences/"+name))
             for name in names if name in ("stickers_arrow_flow_0.json","stickers_arrow_flow_1.json")]
    return max(records,key=lambda row:row["revision"])


def run(args):
    d=NeonTarget(args.adb,args.serial,args.server_port)
    final=hashlib.sha256(args.apk.read_bytes()).hexdigest()
    old_hash=hashlib.sha256(args.previous.read_bytes()).hexdigest()
    assert qa.installed(d)==final and old_hash=="afb2dd6d6aaeeb555bac077a4d81439893a2e407ecf49f630d64101615d25527"
    out=args.output
    out.mkdir(parents=True,exist_ok=False)
    qa.archive(d,out/"before-old-install")
    assert "Success" in d.run("install","-r",str(args.previous.resolve())) and qa.installed(d)==old_hash
    old=qa.q.Campaign(args.adb,args.serial,args.server_port)
    shared.board(old,out,"night04",500)
    shared.panel(old,2)
    old.press(360,780)
    old.screen(old.patrol,"Night 04 eraser selection")
    old.press(175,706)
    qa.WAIT(lambda:old.latest()["inventory"].get("rush_use",{}).get("item")=="eraser","Night 04 eraser receipt")
    before=old.latest()
    use=before["inventory"]["rush_use"]
    assert use["target"]=="B" and use["board"]["remaining"]==["A","C"] and use["board"]["lives"]==3
    (out/"night04-paid.png").write_bytes(old.frame())
    old.shell("am","force-stop",qa.PKG)
    original=qa.profiles(old)
    stopped=qa.clock(old,use)
    old_album=album(old)
    assert "Success" in d.run("install","-r",str(args.apk.resolve())) and qa.installed(d)==final
    assert qa.profiles(d)==original and qa.clock(d,use)==stopped
    d.start_activity()
    d.screen(d.patrol,"Night 04 paid attempt in Neon")
    (out/"neon-restored.png").write_bytes(d.frame())
    assert d.latest()==before and qa.clock(d,use)>=stopped
    migrated=album(d)
    for field in ("rush","rush_sequence","rush_finished","rush_streak","unassisted","clean"):
        assert old_album["values"][field]==migrated["values"][field]
    d.settings("rush")
    d.shell("input","keyevent","4")
    d.screen(d.patrol,"Paid board after Back from settings")
    for key in ("A","C"):
        for _ in range(3):
            xy=d.tutorial_arrow(key)
            def safe(pixels):
                return PINK+b"\xff" in pixels[846*qa.q.ROW:995*qa.q.ROW]
            d.screen(safe,"Patrol on bottom edge")
            previous=d.latest()["inventory"]["rush_use"]["board"]
            d.tap(*xy)
            qa.WAIT(lambda:d.latest()["inventory"]["rush_use"]["board"]!=previous,"Durable turn "+key)
            board=d.latest()["inventory"]["rush_use"]["board"]
            if key not in board["remaining"]: break
            assert board["lives"]==previous["lives"]-1 and board["lives"]>0
            d.screen(lambda p:not safe(p),"Patrol leaves lower lane")
        else: raise RuntimeError("Paid arrow did not exit "+key)
    qa.WAIT(lambda:d.progress()==["perimeter_01"] and album(d)["values"]["rush_finished"]==1,"Album and unlock published")
    earned=album(d)
    assert earned["values"]["rush_streak"]==1 and earned["values"]["unassisted"]==0
    assert earned["values"]["clean"]==int(board["lives"]==3) and d.latest()["wallet"]==before["wallet"]
    (out/"paid-victory.png").write_bytes(d.frame())
    slots=qa.profiles(d)
    pid=d.pid()
    (out/"before-cold.json").write_text(json.dumps(dict(pid=pid,slots=slots,album=earned,wallet=d.latest()["wallet"]),indent=2))
    d.shell("am","force-stop",qa.PKG)
    d.start_activity()
    def victory(pixels):
        if qa.q.color(pixels,116,851)!=bytes.fromhex("22e6f5"): return False
        region=Image.frombytes("RGBA",(720,1280),pixels).convert("RGB").crop((70,320,650,730))
        gold=sum(n for n,c in region.getcolors(region.width*region.height) if c[0]>=210 and 120<=c[1]<=240 and c[2]<120)
        return gold>8000
    qa.WAIT(lambda:d.pid().isdigit() and d.pid()!=pid and d.focused(),"New focused victory process")
    d.ready(victory,"Restored live victory screen")
    restored_slots=qa.profiles(d)
    restored_album=album(d)
    (out/"after-cold.json").write_text(json.dumps(dict(pid=d.pid(),slots=restored_slots,album=restored_album,wallet=d.latest()["wallet"]),indent=2))
    assert restored_slots==slots, {k for k in restored_slots.keys()|slots.keys() if restored_slots.get(k)!=slots.get(k)}
    assert restored_album==earned,"Victory credited again during cold start"
    assert d.latest()["wallet"]==before["wallet"]
    d.assert_no_crash(pid)
    (out/"cold-victory.png").write_bytes(d.frame())
    (out/"result.json").write_text(json.dumps(dict(previous=old_hash,installed=final,original_slots=original,
        receipt=use["receipt"],original_tick=stopped,wallet=before["wallet"],night04_album=old_album,
        migrated_album=migrated,earned_album=earned,winning_board=board,cold_slots=slots,pids=[pid,d.pid()]),indent=2)+"\n")


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for key in ("adb","serial"):p.add_argument("--"+key,required=True)
    p.add_argument("--server-port",type=int,required=True)
    for key in ("output","apk","previous"):p.add_argument("--"+key,required=True,type=Path)
    run(p.parse_args())
