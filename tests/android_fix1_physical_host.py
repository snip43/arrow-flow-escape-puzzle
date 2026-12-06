"""Exercise the installed FIX1 from the real Neon menu on the physical test copy."""
import os
import re
import subprocess
import time
from PIL import ImageChops, ImageStat
from android_fix1_physical import (
    ACT, EXPECTED, OUT, PKG, PRIVATE, REF, SHOTS, adb, focus, frame,
    installed, shell, tap, thumb, write,
)


def stamp():
    return shell("date", "+%m-%d %H:%M:%S.%3N")


def logs(since, tag, *filters):
    return adb("logcat", "-b", tag, "-v", "threadtime", "-d", "-T", since, *filters).decode(errors="replace").splitlines()


def host_logs(since, dest):
    events = [s for s in logs(since, "events") if (PKG in s or "com.godot.game.GodotApp" in s)
              and re.search(r"wm_on_|am_proc_|am_anr|am_crash|wm_(create|destroy)_activity", s)]
    pids = {s.split()[2] for s in events if "wm_on_" in s and len(s.split()) > 3}
    host = [s for s in logs(since, "main", "ArrowFlowHost:I", "Godot:V", "godot:V", "*:S")
            if "ArrowFlowHost" in s or (len(s.split()) > 3 and s.split()[2] in pids and
            any(v in s for v in ("Godot Engine v", "GodotFragment", "OnGodot", "OnCreate", "OnDestroy")))]
    dest.mkdir(parents=True, exist_ok=True)
    (dest / "events.log").write_text("\n".join(events)+"\n", encoding="utf8")
    (dest / "host.log").write_text("\n".join(host)+"\n", encoding="utf8")
    return events, host


def keyboard_clear():
    policy = shell("dumpsys", "window", "policy")
    return not re.search(r"^\s*showing=true\s*$", policy, re.M)


def pid():
    return shell("pidof", PKG)


def close_to(raw, ref, box=(0,45,360,785)):
    live = thumb(raw).crop(box)
    target = thumb((REF / (ref + ".png")).read_bytes()).crop(box)
    return sum(ImageStat.Stat(ImageChops.difference(live,target)).mean)/3


def wait_screen(name, timeout=12):
    start_time = time.monotonic()
    while time.monotonic()-start_time < timeout:
        if focus():
            raw = frame()
            if close_to(raw, name) < 8:
                return raw
        time.sleep(.1)
    raise RuntimeError("Rendered screen did not match " + name)


def clear_game_header(raw):
    # The OEM heads-up banner floats over the focused game. This conservative
    # mask rejects gray notification surfaces in the top band of either theme.
    im=thumb(raw).crop((10,30,350,138))
    colors=im.getcolors(im.width*im.height)
    banner=sum(n for n,(r,g,b) in colors if 96<r<219 and 95<g<225 and max(r,g,b)-min(r,g,b)<52)
    return banner < 2100


def proof(name, raw):
    if not clear_game_header(raw):
        # Keep the original instant of a timed test private; never substitute a
        # later frame as evidence of the same instant without recording it.
        (PRIVATE/("overlay-"+name+".png")).write_bytes(raw)
        return False
    SHOTS.mkdir(parents=True, exist_ok=True)
    (SHOTS / (name+".png")).write_bytes(raw)
    return True


def stable_proof(name, raw):
    # For a stationary screen only. An Android banner can outlive the tap.
    start=time.monotonic()
    while not clear_game_header(raw) and time.monotonic()-start<12:
        time.sleep(.35)
        raw=frame()
    return proof(name,raw)


def interact():
    tap(317,742)
    wait_screen("dark-settings")
    shell("input","keyevent","4")
    return wait_screen("dark-home")


def launch():
    return shell("am","start","-W","-a","android.intent.action.MAIN","-c",
                 "android.intent.category.LAUNCHER","-n",ACT)


def duplicated():
    dest=OUT/"duplicate-live"
    dest.mkdir(parents=True,exist_ok=True)
    sink=PRIVATE/"host-live.log"
    with sink.open("wb") as stream:
        proc=subprocess.Popen([os.environ["ARROW_ADB"],"-s",os.environ["ARROW_USB_SERIAL"],"logcat","-b","main","-v","threadtime","-T","1","ArrowFlowHost:I","Godot:V","godot:V","*:S"],stdout=stream,stderr=subprocess.DEVNULL)
        try:
            time.sleep(.3)
            return duplicate_case(dest,sink)
        finally:
            proc.terminate()
            proc.wait(timeout=5)


def duplicate_case(dest,sink):

    since = stamp()
    shell("am","force-stop",PKG)
    ts = time.monotonic()
    launch()
    home = wait_screen("dark-home")
    visible = time.monotonic()-ts
    first = pid()
    proof("home",home)
    shell("am","start","-W","-n",ACT,"-a","android.intent.action.MAIN","-c",
          "android.intent.category.LAUNCHER","-f","0x18000000")
    time.sleep(1)
    try:
        wait_screen("dark-home")
        proof("after-duplicate-back",interact())
    finally:
        events,host=host_logs(since,dest)
    pids={s.split()[2] for s in events if "wm_on_" in s}
    host=[s for s in sink.read_text(encoding="utf8",errors="replace").splitlines() if len(s.split())>4 and s.split()[2] in pids and any(m in s for m in ("Claiming native engine","Closing duplicate","Godot Engine v","OnGodotMainLoopStarted","Replacing retired","OnCreate: GodotFragment"))]
    (dest/"host.log").write_text("\n".join(host)+"\n",encoding="utf8")
    tokens=sorted({s.split("[",1)[1].split(",")[0] for s in events if "wm_on_create_called" in s and s.split()[2]==first and "GodotApp," in s})
    markers={m:sum(m in s and s.split()[2]==first for s in host) for m in ("Claiming native engine","Godot Engine v4.","OnGodotMainLoopStarted","Closing duplicate Activity while engine owner is live")}
    starts=sum("am_proc_start" in s and ","+PKG+"," in s for s in events)
    result=dict(pid=first,final_pid=pid(),tokens=tokens,markers=markers,starts=starts,
                menu_upper_s=visible,back_and_input=True)
    result["pass"]=len(tokens)==2 and all(v==1 for v in markers.values()) and starts==1 and result["final_pid"]==first and not any("Replacing retired" in s for s in host) and not any("am_crash" in s or "am_anr" in s for s in events)
    write(dest/"result.json",result)
    print(result,flush=True)


if __name__=="__main__":
    assert installed()==EXPECTED and keyboard_clear()
    duplicated()
