"""Transaction, touch and compositor evidence from the physical device's isolated QA copy."""
import math
import statistics
import uuid
import base64
import io
import json
import os
import re
import shlex
import tarfile
import time
from pathlib import Path
from PIL import Image, ImageChops
from android_fix1_physical import (
    EXPECTED, GAME, LEASE, OUT, PKG, PRIVATE, SHOTS, VAULT, adb, archive,
    focus, frame, installed, manifest, runas, shell, snap, tap, thumb, write,
)
from android_fix1_physical_host import wait_screen, proof, launch, pid, close_to, stable_proof
from android_rush_boosters import clock
from android_stage_1f_1 import Emulator


def reset_clone():
    # Guard against running any fixture action after the original has been restored.
    roots=json.loads((PRIVATE/"roots.json").read_bytes())
    assert manifest(archive(roots,VAULT+"/original"),roots)==json.loads((PRIVATE/"manifest.json").read_bytes())
    shell("am","force-stop",PKG)
    label=uuid.uuid4().hex
    runas(f"mkdir -p {VAULT}/cases/{label}/files && if test -d {LEASE}; then mv {LEASE} {VAULT}/cases/{label}/; fi")
    for root in GAME:
        runas(f"mkdir -p {VAULT}/cases/{label}/files && mv {root} {VAULT}/cases/{label}/{root} && cp -R {VAULT}/original/{root} {root}")


def payload(path,info):
    assert path in ("files/arrow_flow/save_a.json","files/rush/progress_0.json")
    cmd=shlex.join(["run-as",PKG,"sh","-c","base64 -d > "+path])
    adb("shell","-T",cmd,data=base64.b64encode(json.dumps(info).encode())+b"\n")


def latest():
    raw=archive(["files/arrow_flow"])
    with tarfile.open(fileobj=io.BytesIO(raw)) as f:
        return max((json.load(f.extractfile(n)) for n in f.getmembers() if n.name.endswith(("save_a.json","save_b.json"))),key=lambda x:x["revision"])


class Phone:
    command=[os.environ["ARROW_ADB"],"-s",os.environ["ARROW_USB_SERIAL"]]
    shell=staticmethod(shell)
    raw=staticmethod(adb)
    run=staticmethod(adb)


def board(raw,patrol=True):
    im=thumb(raw)
    roi=im.crop((15,175,345,650))
    cyan=sum(n for n,(r,g,b) in roi.getcolors(roi.width*roi.height) if g>180 and b>180 and r<180 and g-r>45)
    red=sum(n for n,(r,g,b) in roi.getcolors(roi.width*roi.height) if r>175 and g<145 and b<160)
    assert cyan>70 and (red>12 if patrol else red==0),(cyan,red)
    return {"arrow_pixels":cyan,"patrol_pixels":red}


def hub_to_board(level=1):
    launch()
    wait_screen("dark-home")
    tap(245,494)
    wait_screen("dark-rush-hub")
    if level==1:
        tap(180,755)
        wait_screen("dark-rush-levels")
        tap(49,206)
    else:
        tap(180,686)
    time.sleep(.7)
    raw=frame()
    board(raw)
    return raw


def buy(reset=reset_clone):
    reset()
    launch()
    wait_screen("dark-home")
    tap(181,742)
    wait_screen("dark-shop")
    before=latest()
    tap(90,228)
    time.sleep(.35)
    proof("purchase-quote",frame())
    tap(180,526)
    time.sleep(.5)
    after=latest()
    assert after["wallet"]["coins"]==before["wallet"]["coins"]-30
    assert after["inventory"]["stock"]["hint"]==before["inventory"]["stock"]["hint"]+1
    # The purchase notice moves the card grid. The shop title stays in place.
    raw=frame()
    assert focus()
    proof("shop-purchased",raw)
    shell("am","force-stop",PKG)
    launch()
    wait_screen("dark-home")
    assert latest()==after
    write(OUT/"purchase.json",dict(item="hint",coins_delta=-30,stock_delta=1,cold_preserved=True,fixture=False))
    tap(85,493)
    wait_screen("dark-classic-levels")
    tap(52,209)
    wait_screen("dark-classic")
    tap(53,709)
    paid=latest()
    assert paid["checkpoint"]["assist"]["item"]=="hint" and paid["checkpoint"]["hint"]
    assert paid["inventory"]["stock"]["hint"]==before["inventory"]["stock"]["hint"]
    assert paid["wallet"]==after["wallet"]
    old=pid()
    shell("am","force-stop",PKG)
    launch()
    raw=wait_screen("dark-classic")
    assert pid()!=old and latest()==paid
    pixels=thumb(raw).crop((16,150,344,675))
    gold=sum(n for n,(r,g,b) in pixels.getcolors(pixels.width*pixels.height) if r>190 and 115<g<231 and b<145)
    assert gold>25
    proof("classic-paid-restored",raw)
    write(OUT/"classic-paid.json",dict(item="hint",wallet_and_stock_identical=True,target_preserved=True,
          old_pid=old,new_pid=pid(),visible_hint_pixels=gold))


def vibration_log():
    return [line.strip() for line in shell("dumpsys","vibrator_manager").splitlines()
            if "opPkg: "+PKG+"," in line and "duration=12" in line and "status: finished" in line]


RUSH_BUTTONS = {"hint":(45,721),"portal":(117,721),"eraser":(180,721),"freeze":(244,721),"slow":(313,721),
                "shield":(51,779),"reverse":(137,779),"ghost":(221,779),"pulse":(307,779)}


def commit_rush_item(item):
    state=latest()
    state["revision"]+=10
    state["inventory"]["stock"][item]=1
    payload("files/arrow_flow/save_a.json",state)
    first=hub_to_board()
    before=latest()
    assert before["inventory"]["stock"][item]==1
    prior_vibrations=set(vibration_log())
    point=RUSH_BUTTONS[item]
    for _ in range(8):
        tap(*point)
        if item in ("eraser","ghost"):
            im=thumb(first)
            lane=110 if item=="eraser" else 180
            ys=[y for y in range(320,540) if (lambda c:c[1]>180 and c[2]>180 and c[0]<180)(im.getpixel((lane,y)))]
            assert ys,"Arrow shaft missing"
            tap(lane,ys[len(ys)//2])
        time.sleep(.15)
        after=latest()
        if after["inventory"].get("rush_use",{}).get("item")==item: break
    if "rush_use" not in after["inventory"]:
        snap("no-receipt-"+item)
        raise RuntimeError("No committed receipt for "+item)
    use=after["inventory"]["rush_use"]
    assert use["item"]==item and after["inventory"]["stock"][item]==0 and after["wallet"]==before["wallet"]
    s=use["board"]
    assert s["board"]=="perimeter_01" and s["lives"]==3
    if item in ("eraser","portal","ghost"):
        assert len(s["remaining"])==2 and use["target"] not in s["remaining"]
    elif item=="hint": assert s["hint_ticks"]==600 and s["hint_id"]==use["target"]
    else: assert s[item]==dict(freeze=600,slow=1800,shield=True,reverse=True,pulse=1200)[item]
    return after, prior_vibrations


def action(item):
    reset_clone()
    after, prior_vibrations = commit_rush_item(item)
    use = after["inventory"]["rush_use"]
    s = use["board"]
    old=pid()
    shell("am","force-stop",PKG)
    held=clock(Phone(),use)
    launch()
    recovered_normally=True
    deadline=time.monotonic()+10
    while time.monotonic()<deadline:
        if focus() and clock(Phone(),use)>held:
            raw=frame()
            try: geometry=board(raw,item!="pulse")
            except AssertionError: continue
            break
    else:
        observed=snap("cold-diagnostic-"+item)
        stopped=clock(Phone(),use)
        owner=runas(f"ls {LEASE}/write.lock")
        assert owner.split("-")[0]==old and stopped==held and after==latest()
        assert shell("sh","-c",f"test ! -d /proc/{old}; echo $?")=="0"
        probe=runas(f"/system/bin/toybox kill -0 {old} 2>&1; echo exit=$?")
        assert "Unknown signal" in probe
        recover_pid=pid()
        stable_proof("blocked-restore-"+item,observed)
        # Diagnostic control on the test copy only. No save bytes or receipts are changed.
        shell("am","force-stop",PKG)
        runas(f"test -d {VAULT}/original/files/arrow_flow && mv {LEASE} {VAULT}/cases/control_{item}_{old}")
        launch()
        for _ in range(15):
            if focus() and clock(Phone(),use)>held:
                raw=frame()
                try: geometry=board(raw,item!="pulse")
                except AssertionError: continue
                break
            time.sleep(.1)
        else: raise RuntimeError("Control did not recover paid board")
        recovered_normally=False
        write(OUT/("stale-lease-"+item+".json"),dict(retired_pid=old,blocked_pid=recover_pid,
              confirmed_process_gone=True,lease_owner_pid=int(old),clock_stopped=held,
              clock_on_ordinary_restore=stopped,toybox=probe,save_unchanged=True,
              only_intervention="moved stale lease from disposable QA copy while app stopped",
              control_pid=pid(),control_clock=clock(Phone(),use)))
    assert latest()==after and pid()!=old
    duration={"hint":"hint_ticks","freeze":"freeze","slow":"slow","pulse":"pulse"}.get(item)
    tick=clock(Phone(),use)
    if duration: assert tick<s["tick"]+s[duration]
    vibration=[line for line in vibration_log() if line not in prior_vibrations]
    if vibration:
        (OUT/("vibration-"+item+".log")).write_text("\n".join(vibration)+"\n",encoding="utf8")
    proof("paid-"+item,raw)
    write(OUT/("paid-"+item+".json"),dict(item=item,initial_stock_fixture=1,one_debit=True,
          unchanged_wallet=True,receipt_and_save_identical=True,ordinary_cold_restore=recovered_normally,old_pid=old,new_pid=pid(),
          verified_board=s["board"],tick_before=held,tick_after=tick,geometry=geometry))


def performance(level, motion_only=False):
    reset_clone()
    payload("files/rush/progress_0.json",dict(version=1,revision=level-1,completed=["perimeter_%02d"%i for i in range(1,level)]))
    raw=hub_to_board(level)
    assert stable_proof("rush-"+str(level),raw), "Need unobscured board"
    vertices=level_geometry(level,SHOTS/("rush-"+str(level)+".png"))
    def patrol_mask(png):
        pixels=thumb(png).crop((16,192,344,664))
        return {i for i,(r,g,b) in enumerate(pixels.getdata()) if r>200 and g<125 and b<150}
    p0=patrol_mask(raw)
    time.sleep(.32)
    p1=patrol_mask(frame())
    assert len(p0)>100 and len(p1)>100 and len(p0 ^ p1)>100
    write(OUT/("motion-"+str(level)+".json"),dict(level=level,matching_path_vertices=vertices,
          patrol_pixels_before=len(p0),patrol_pixels_after=len(p1),changed_patrol_pixels=len(p0 ^ p1)))
    if motion_only:
        return
    layers=[s for s in shell("dumpsys","SurfaceFlinger","--list").splitlines() if PKG in s and "SurfaceView" in s]
    layers.sort(key=lambda layer: "BLAST" not in layer)
    rows={}
    active=None
    for i in range(12):
        time.sleep(.65)
        for layer in ([active] if active else layers):
            log=shell("dumpsys","SurfaceFlinger","--latency",layer)
            values=[tuple(map(int,s.split())) for s in log.splitlines() if re.fullmatch(r"\s*\d+\s+\d+\s+\d+\s*",s)]
            valid=[v for v in values if 0<v[1]<2**62]
            if len(valid)>2:
                active=layer
                rows.update({v[1]:v for v in valid})
                break
    assert len(rows)>60,"No physical layer presentation timestamps"
    times=sorted(rows)
    dt=[(b-a)/1e6 for a,b in zip(times,times[1:])]
    assert times[-1]-times[0]>4e9
    dest=OUT/("perf-"+str(level))
    dest.mkdir(exist_ok=True)
    (dest/"surface.tsv").write_text("\n".join("\t".join(map(str,rows[t])) for t in times)+"\n")
    write(dest/"metrics.json",dict(level=level,matching_path_vertices=vertices,progress_fixture=True,layer=active,presented=len(times),
          seconds=(times[-1]-times[0])/1e9,fps=1000/statistics.mean(dt),p95_ms=sorted(dt)[math.ceil(.95*len(dt))-1],
          max_ms=max(dt),over_33ms=sum(x>33.34 for x in dt)))


def level_geometry(level, path):
    row=next(r for r in json.loads(Path("levels/data/rush.json").read_bytes()) if r["id"]==f"perimeter_{level:02}")
    im=Image.open(path).convert("RGB").resize((360,804),Image.Resampling.NEAREST)
    bounds=[y for y in range(155,681) if sum(im.getpixel((x,y))==(16,29,53) for x in range(22,338,4))>25]
    a,b=min(bounds),max(bounds)
    w,h=row["size"]
    step=min(328/(w+2.1),(b-a-1)/(h+2.1))
    vertices=0
    for cells in row["paths"].values():
        for x,y in cells:
            cx=round(180+(x+.5-w/2)*step)
            cy=round((a+b)/2+(y+.5-h/2)*step)
            assert any(im.getpixel((cx+dx,cy+dy))==(141,248,246) for dx in range(-2,3) for dy in range(-2,3)), (level,x,y)
            vertices+=1
    return vertices


def zoom():
    reset_clone()
    launch()
    wait_screen("dark-home")
    tap(85,493)
    wait_screen("dark-classic-levels")
    tap(52,209)
    initial=wait_screen("dark-classic")
    before=latest()
    with Emulator.two_contact_driver(Phone()) as remote:
        result=shell("uiautomator","runtest",remote,"/system/framework/android.test.base.jar",
                     "/system/framework/android.test.runner.jar","-c","arrowflow.qa.TwoPointerTest",
                     "-e","x","638","-e","y","1400","-e","gesture","pinch")
        assert "ARROW_FLOW_PINCH_INJECTED" in result and "OK (1 test)" in result,result
    updated=frame()
    delta=ImageChops.difference(thumb(initial),thumb(updated)).convert("L")
    changed=sum(delta.crop((20,160,340,660)).histogram()[40:])
    panel=sum(delta.crop((20,687,340,736)).histogram()[40:])
    assert changed>1100 and panel<120 and latest()==before
    proof("classic-pinch",updated)
    write(OUT/"zoom.json",dict(two_pointer_contacts=True,board_changed_pixels=changed,toolbar_changed_pixels=panel))


def latency():
    reset_clone()
    launch()
    wait_screen("dark-home")
    samples=[]
    def measured(x,y,ref,box):
        assert focus() and close_to(frame(),ref,box)>2
        w,h=map(int,re.findall(r"(\d+)x(\d+)",shell("wm","size"))[-1])
        start=time.perf_counter()
        shell("input","tap",str(round(w*x/360)),str(round(h*y/804)))
        sent=(time.perf_counter()-start)*1000
        last=0
        while time.perf_counter()-start<10:
            begin=(time.perf_counter()-start)*1000
            raw=adb("exec-out","screencap","-p")
            done=(time.perf_counter()-start)*1000
            if close_to(raw,ref,box)<2 and focus():
                samples.append(dict(screen=ref,dispatch_return_ms=round(sent,2),lower_ms=round(last,2),upper_ms=round(done,2)))
                return
            last=begin
        raise RuntimeError("Rendered title not seen")
    measured(317,742,"dark-settings",(80,140,280,177))
    for _ in range(3):
        measured(180,457,"settings-en",(80,140,280,177))
        measured(180,457,"settings-zh-1",(80,140,280,177))
        measured(180,457,"dark-settings",(80,140,280,177))
    write(OUT/"touch-latency.json",dict(method="Bounds from dispatch to complete Android PNG containing matching rendered title; includes USB latency.",samples=samples))


def run(mode):
    assert installed()==EXPECTED
    if mode=="base":
        reset_clone()
        launch()
        wait_screen("dark-home")
    elif mode=="latency": latency()
    elif mode=="buy": buy()
    elif mode=="zoom": zoom()
    elif mode.startswith("motion"): performance(int(mode.removeprefix("motion")),motion_only=True)
    elif mode.isdigit(): performance(int(mode))
    else: action(mode)
