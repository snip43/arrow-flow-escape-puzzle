"""Measure ordinary and paid Rush 55/100 on the already installed candidate."""
import argparse
import hashlib
import json
import re
import shutil
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
import android_rush_boosters as qa


def disk_guard():
    free = shutil.disk_usage(ROOT.anchor).free
    if free < 15 * 1024**3:
        print(f"DISK STOP: {free} bytes available on {ROOT.anchor}", flush=True)
        raise SystemExit(75)


def frame_metrics(log):
    windows = []
    for line in log.splitlines():
        match = re.search(r"app_time_stats: avg=([\d.]+)ms min=([\d.]+)ms max=([\d.]+)ms count=(\d+)", line)
        if match:
            mean, minimum, maximum, count = match.groups()
            windows.append((float(mean), float(minimum), float(maximum), int(count)))
    count = sum(w[3] for w in windows)
    if not count:
        raise RuntimeError("No fresh EGL frame timing samples")
    mean = sum(w[0] * w[3] for w in windows) / count
    return dict(frames=count, mean_ms=mean, fps=1000/mean, min_ms=min(w[1] for w in windows),
                max_ms=max(w[2] for w in windows))


def sample(d, out, label, paid=None):
    disk_guard()
    pid = d.pid()
    time.sleep(3)
    if not d.focused():
        raise RuntimeError("App does not have focus before timing "+label)
    previous = d.shell("logcat", "-d", "--pid="+pid, "-s", "EGL_emulation:D").splitlines()
    start = time.monotonic()
    initial = qa.clock(d, paid) if paid else None
    for _ in range(10):
        time.sleep(2)
        disk_guard()
    end = qa.clock(d, paid) if paid else None
    elapsed = time.monotonic()-start
    lines = d.shell("logcat", "-d", "--pid="+pid, "-s", "EGL_emulation:D").splitlines()
    if lines[:len(previous)] != previous or d.pid() != pid:
        raise RuntimeError("Log rotated or PID changed during sampling")
    raw = "\n".join(lines[len(previous):])
    (out/(label+".log")).write_text(raw, encoding="utf8")
    result = frame_metrics(raw)
    result.update(seconds=elapsed, pid=pid)
    if paid:
        result.update(first_tick=initial, last_tick=end, ticks_per_second=(end-initial)/elapsed)
    (out/(label+".png")).write_bytes(d.frame())
    if not d.focused(): raise RuntimeError("App lost focus during timing "+label)
    (out/(label+"-timing.json")).write_text(json.dumps(result,indent=2),encoding="utf8")
    start = time.monotonic()
    panel(d)
    result["tap_to_panel_observed_ms"] = (time.monotonic()-start)*1000
    if hasattr(d, "booster_menu_point"):
        d.shell("input", "keyevent", "4")
    else:
        d.press(360,882)
    d.screen(d.patrol, "Back to measured board")
    (out/(label+".json")).write_text(json.dumps(result, indent=2), encoding="utf8")


def panel(d):
    d.press(*getattr(d, "booster_menu_point", (570, 64)))
    if hasattr(d, "booster_menu_point"):
        d.screen(lambda p: qa.q.color(p, 10, 300) in (qa.BG,d.game_background) and
                 all(qa.q.color(p, 95, y) not in (qa.BG,d.game_background,bytes(3)) for y in (557,669,780,882))
                 and not d.patrol(p),
                 "Rush panel and four button faces")
    else:
        d.screen(lambda p: qa.q.color(p, 95, 882)==qa.BUTTON and qa.q.color(p, 95, 780) in (qa.BUTTON, bytes.fromhex("192c37")), "Rush panel")


def run(args):
    disk_guard()
    digest=hashlib.sha256(args.apk.read_bytes()).hexdigest()
    if args.neon:
        from android_neon_target import NeonTarget
        d=NeonTarget(args.adb,args.serial,args.server_port)
        d.booster_menu_point=(575,180)
    else:
        d=qa.q.Campaign(args.adb,args.serial,args.server_port)
    assert qa.installed(d)==digest
    out=args.output
    out.mkdir(parents=True,exist_ok=False)
    (out/"device.json").write_text(json.dumps({"installed_sha256":digest,"avd":d.shell("getprop","ro.boot.qemu.avd_name")}))
    d.shell("run-as",qa.PKG,"mkdir","-p","files")
    for board in (55,100):
        disk_guard()
        qa.archive(d, out/(str(board)+"-archives"))
        qa.seed(d, dict(schema_version=3, revision=10, campaign=dict(completed_count=1), wallet=dict(coins=100)))
        ids = [f"perimeter_{n:02d}" for n in range(1,board)]
        d.shell("run-as",qa.PKG,"mkdir","-p","files/rush")
        d.raw("shell","-T","run-as",qa.PKG,"tee","files/rush/progress_0.json",
              data=json.dumps(dict(version=1, revision=len(ids), completed=ids)).encode())
        d.start_activity()
        d.menu_ready()
        d.hub()
        d.press(360,1048)
        d.screen(d.patrol,"Ordinary board")
        sample(d,out,f"{board}-ordinary")
        panel(d)
        d.press(360,780)
        if args.neon:
            d.screen(lambda p:qa.q.color(p,95,590) in (qa.BG,d.game_background) and
                     qa.q.color(p,95,669) not in (qa.BG,d.game_background,bytes(3)), "Shield quote")
        else:
            d.screen(lambda p:qa.q.color(p,95,590)==qa.BG and qa.q.color(p,95,669)==qa.BUTTON,"Shield quote")
        d.press(360,669)
        qa.WAIT(lambda:d.latest()["inventory"]["stock"]["shield"]==1,"Shield purchase")
        d.screen(d.patrol,"Return after purchase")
        panel(d)
        d.press(360,780)
        qa.WAIT(lambda:d.latest()["inventory"].get("rush_use",{}).get("item")=="shield","Paid attempt")
        record=d.latest()["inventory"]["rush_use"]
        assert record["board"]["board"]==f"perimeter_{board:02d}" and record["board"]["shield"]
        d.screen(d.patrol,"Return after activation")
        sample(d,out,f"{board}-paid",record)
    (out/"exit-info.txt").write_text(d.shell("dumpsys","activity","exit-info",qa.PKG),encoding="utf8")
    print(out)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb",required=True)
    parser.add_argument("--serial",required=True)
    parser.add_argument("--server-port",required=True,type=int)
    parser.add_argument("--apk",required=True,type=Path)
    parser.add_argument("--neon",action="store_true")
    parser.add_argument("--output",required=True,type=Path)
    run(parser.parse_args())
