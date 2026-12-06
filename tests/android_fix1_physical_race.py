"""Physical scheduling probes and uninterrupted runs, using only the installed game's Activity."""
from contextlib import contextmanager
import json
import os
import re
import shlex
import subprocess
import time
from pathlib import Path
from android_fix1_physical import (
    ACT, EXPECTED, GAME, OUT, PKG, PRIVATE, archive, digest, installed, manifest,
    runas, shell, tap, write,
)
from android_fix1_physical_host import wait_screen, pid, interact, proof
from android_fix1_physical_live import capture

MAIN=("am","start","-a","android.intent.action.MAIN","-c","android.intent.category.LAUNCHER","-n",ACT)


def until(fn, timeout=14):
    start=time.monotonic()
    while time.monotonic()-start<timeout:
        answer=fn()
        if answer: return answer
        time.sleep(.08)
    raise RuntimeError("Timed out: "+fn.__name__)


def tokens(lines, marker, p):
    return {s.split("[",1)[1].split(",")[0] for s in lines if marker in s and "com.godot.game.GodotApp," in s and s.split()[2]==p}


@contextmanager
def rec(enabled,folder):
    if not enabled:
        yield lambda: True
        return
    # This firmware omits /system/bin/screenrecord. Use the device MediaCodec
    # through scrcpy, without input control, audio, playback or UI on the host.
    tool=Path(os.environ.get("ARROW_SCRCPY",PRIVATE/"recorder/scrcpy-win64-v5.0.1/scrcpy.exe"))
    assert tool.is_file()
    name=folder.parent.name+"-"+folder.name
    env=dict(os.environ,ADB=os.environ["ARROW_ADB"])
    original_pid=pid()
    for attempt in (1,2):
        output=PRIVATE/(name+f"-{attempt}.mp4")
        log=PRIVATE/(name+f"-{attempt}-recorder.log")
        assert not output.exists()
        with log.open("wb") as stream:
            proc=subprocess.Popen([str(tool.resolve()),"--serial",env["ARROW_USB_SERIAL"],"--no-control","--no-audio",
                "--no-playback","--no-window","--max-size=640","--video-bit-rate=800K","--max-fps=24","--time-limit=12",
                "--record="+str(output.resolve())],stdout=stream,stderr=subprocess.STDOUT,env=env)
            try:
                until(lambda:"Recording started" in log.read_text(errors="replace") and proc.poll() is None,12)
            except RuntimeError:
                proc.terminate()
                proc.wait(timeout=6)
                # The transition has not started. Retrying only the recorder
                # requires the same game PID, with no intervening activity restart.
                assert pid()==original_pid
                if attempt==2: raise
                write(folder/"recorder-start-retry.json",dict(game_pid=original_pid,before_home=True))
                continue
            try:
                yield lambda:proc.poll() is None
            finally:
                proc.wait(timeout=24)
            break
    data=output.read_bytes()
    assert proc.returncode==0 and data[4:8]==b"ftyp" and b"moov" in data and len(data)>2000
    write(folder/"recording.json",dict(method="scrcpy 5.0.1, Android MediaCodec, video only",
                                      size=len(data),sha256=digest(data),private_clip=True))


def run_one(folder,kind,mode,expected_pid=None,record=False):
    board_mode=mode.split("-")[0]
    if board_mode in ("classic","rush"):
        tap(85 if board_mode=="classic" else 245,492)
        wait_screen("dark-classic-levels" if board_mode=="classic" else "dark-rush-hub")
        if board_mode=="rush":
            tap(180,755)
            wait_screen("dark-rush-levels")
        tap(52,209)
        wait_screen("dark-classic" if board_mode=="classic" else "dark-rush-tutorial")
        if mode.endswith("-settings"):
            tap(38 if board_mode=="classic" else 226,60)
            wait_screen("dark-settings")
    elif mode in ("settings","menu-settings"):
        tap(317,742)
        wait_screen("dark-settings")
    old=pid()
    def profile():
        return {k:v for k,v in manifest(archive(GAME),GAME).items() if k.endswith(".json")}
    initial=profile()
    assert not expected_pid or old==expected_pid
    case_log=folder/"lifecycle.log"
    with capture(folder):
        def lines(): return case_log.read_text(encoding="utf8").splitlines()
        with rec(record,folder) as recording:
            if mode.endswith("-moving"):
                tap(180,383) if board_mode=="rush" else tap(45,268)
            shell("input","keyevent","3")
            old_tokens=until(lambda:tokens(lines(),"wm_on_stop_called",old))
            assert recording()
            watcher=None
            if kind=="early":
                # An ordinary untagged launcher request immediately after the retiring
                # process exits competes with the relay, without writing handoff state.
                cmd=f"i=0; while test -d /proc/{old} && test $i -lt 500; do sleep .01; i=$((i+1)); done; if test ! -d /proc/{old}; then "+shlex.join(MAIN)+"; fi"
                # The private relay often remains warm after its first delivery. Delay only
                # this app-owned helper to expose the alternate scheduler ordering.
                relay_pid=shell("pidof",PKG+":restartRelay")
                if relay_pid.isdigit():
                    assert runas(f"cat /proc/{relay_pid}/cmdline").rstrip("\x00")==PKG+":restartRelay"
                    # An on-device watchdog continues this PID even if the USB link drops.
                    delay=f"kill -STOP {relay_pid} || exit 1; sleep 1.8; kill -CONT {relay_pid}"
                    watcher_guard=subprocess.Popen([os.environ["ARROW_ADB"],"-s",os.environ["ARROW_USB_SERIAL"],"shell",shlex.join(["run-as",PKG,"sh","-c",delay])],stdout=subprocess.DEVNULL)
                watcher=subprocess.Popen([os.environ["ARROW_ADB"],"-s",os.environ["ARROW_USB_SERIAL"],"shell",cmd],stdout=subprocess.DEVNULL)
            try:
                shell(*MAIN,"-f","0x10008000")
                until(lambda:tokens(lines(),"wm_on_destroy_called",old)&old_tokens)
                wait_screen("dark-home",20)
                assert recording()
            finally:
                if watcher: watcher.wait(timeout=15)
                if kind=="early" and relay_pid.isdigit(): assert watcher_guard.wait(timeout=8)==0
        new=pid()
        raw=interact()
        assert pid()==new and old!=new and profile()==initial
        if kind!="series" or folder.name in ("01","30","60"):
            proof(folder.parent.name+"-"+folder.name,raw)
    rows=case_log.read_text(encoding="utf8").splitlines()
    starts=[s for s in rows if "am_proc_start" in s and ","+PKG+"," in s]
    counts={m:sum(m in s and s.split()[2]==new for s in rows) for m in
            ("Claiming native engine","OnCreate: GodotFragment","Godot Engine v4.","OnGodotMainLoopStarted")}
    relay=next((i for i,s in enumerate(rows) if "Returning to game after retired process exit" in s),None)
    wait=next((i for i,s in enumerate(rows) if "Waiting for handoff" in s and s.split()[2]==new),None)
    claim=next((i for i,s in enumerate(rows) if "Claiming native engine" in s and s.split()[2]==new),None)
    order="unknown"
    if relay is not None and claim is not None and relay<claim:
        if wait is not None and wait<relay: order="activity-first"
        elif wait is None: order="relay-first"
    new_tokens=tokens(rows,"wm_on_create_called",new)-old_tokens
    req=[s for s in rows if "Replacing retired Godot process" in s]
    # Some normal framework self-exits bypass Phoenix. Those require an exit record.
    exits=shell("dumpsys","activity","exit-info",PKG)
    info=next((b for b in exits.split("ApplicationExitInfo #") if re.search(r"\bpid="+old+r"\b",b)),"")
    sig9="status=9" in info and "(SIGNALED)" in info
    exit_fields=[line.strip() for line in info.splitlines() if re.search(r"^\s*(pid|reason|status|process|timestamp)=",line)]
    (folder/"exit.log").write_text("\n".join(exit_fields)+"\n",encoding="utf8")
    normal=not req and not any(":phoenix," in s for s in rows if "am_proc_start" in s) and sig9 and any("am_proc_died" in s and ","+old+","+PKG+"," in s for s in rows)
    ok=(len(starts)==1 and starts[0].split("[",1)[1].split(",")[1]==new and all(v==1 for v in counts.values())
        and ((len(req)==1 and req[0].split()[2]==old) or normal) and sig9 and bool(new_tokens)
        and not any("am_crash" in s or "am_anr" in s for s in rows))
    result=dict(old_pid=old,pid=new,old_tokens=sorted(old_tokens),new_tokens=sorted(new_tokens),
                starts=len(starts),host_requests=len(req),native=counts,order=order,exit_sig9=sig9,
                mode=mode,screen_record=record,interactive=True,all_profile_slots_equal=True,passed=ok)
    write(folder/"result.json",result)
    assert ok, result
    return result


def run(action):
    assert installed()==EXPECTED
    if action=="record-probe":
        folder=OUT/("record-probe-"+str(time.time_ns()))
        with capture(folder):
            with rec(True,folder) as active:
                wait_screen("dark-home")
                interact()
                assert active()
        return
    if action in ("natural","early"):
        from android_fix1_physical_host import launch
        launch()
        wait_screen("dark-home")
        parent=OUT/"orders"
        folder=parent/(action+"-"+str(time.time_ns()))
        run_one(folder,action,"menu")
        return
    assert json.loads((OUT/"duplicate-live/result.json").read_bytes())["pass"]
    orders={v["order"] for f in (OUT/"orders").glob("*/result.json") if (v:=json.loads(f.read_bytes()))["passed"]}
    assert orders=={"activity-first","relay-first"}, "Both scheduling paths must be proved first"
    count=int(action)
    assert count in (30,60)
    root=OUT/("series-"+action)
    if root.exists(): root=OUT/("series-"+action+"-"+str(time.time_ns()))
    root.mkdir(exist_ok=False)
    previous=None
    for i in range(count):
        modes=("menu","classic","rush","menu-settings","classic-settings","rush-settings","classic-moving","rush-moving")
        mode=modes[i%len(modes)]
        result=run_one(root/f"{i+1:02}","series",mode,previous,(i//len(modes)+i)%2==1)
        previous=result["pid"]
