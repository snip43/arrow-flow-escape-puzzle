"""Run against the dedicated 720x1280 ArrowFlow1F1 AVD only."""
import argparse
import hashlib
import json
import subprocess
import time
import tempfile
from pathlib import Path

import android_stage_1f_1 as classic
import android_stage_1e_3a as settings

ROOT = classic.ROOT
OUT = ROOT / "docs/screenshots/stage_1e_3b_2"
LOG = ROOT / "build/qa_b2"
APK = ROOT / "build/android/arrow-flow-debug.apk"
RED = bytes.fromhex("ff625fff")
MINT = bytes.fromhex("a7f2dd")
ROW = 720 * 4


def color(pixels, x, y):
    pos = y * ROW + x * 4
    return pixels[pos:pos + 3]


def primary(pixels, x, y):
    return color(pixels, x, y)[1] > 155


class Campaign(settings.Device):
    def focused(self):
        return any("mCurrentFocus=" in line and classic.PACKAGE in line
                   for line in self.shell("dumpsys", "window").splitlines())

    def ready(self, predicate, label):
        # A launch or configuration change can temporarily display Android's
        # snapshot of the previous surface. Wait for focus and stable app pixels.
        def stable():
            if not self.focused():
                return False
            frames = [self.game_pixels(1280) for _ in range(2)]
            return frames[0] == frames[1] and predicate(frames[1]) and self.focused()
        classic.wait_for(stable, label)

    def menu_ready(self):
        self.ready(lambda p: primary(p, 100, 1048) and self.mark(p), "Focused Classic menu")

    def start_activity(self):
        result = self.shell("am", "start", "-a", "android.intent.action.MAIN", "-c",
                            "android.intent.category.LAUNCHER", "-f", "0x10200000", "-n", classic.ACTIVITY)
        classic.require("Error:" not in result, result)

    def screen(self, predicate, label):
        classic.wait_for(lambda: predicate(self.game_pixels(1280)), label)

    def cold(self):
        old = self.pid()
        self.shell("am", "force-stop", classic.PACKAGE)
        self.start_activity()
        self.menu_ready()
        new = self.pid()
        classic.require(new.isdigit() and old != new, "Cold process identity")
        return new

    def home(self):
        self.shell("input","keyevent","3")

    def assert_no_crash(self,pid):
        exits=self.shell("dumpsys","activity","exit-info",classic.PACKAGE)
        for group in exits.split("ApplicationExitInfo #"):
            if "pid="+pid+" " in group:
                classic.require("APP CRASH" not in group and "(ANR)" not in group,"App crash/ANR for PID "+pid)

    def pid(self):
        # pidof exits 1 for an absent process.
        return self.shell("sh", "-c", "'pidof " + classic.PACKAGE + " || true'")

    @staticmethod
    def mark(p):
        # Require the solid mint in the logo, excluding antialiased caption text.
        return bytes.fromhex("55d9b9ff") in p[295*ROW:439*ROW] and color(p,48,175)==bytes.fromhex("213641")

    @staticmethod
    def patrol(p):
        return RED in p[335*ROW:977*ROW]

    def press(self, x, y):
        self.shell("input", "tap", str(x), str(y))

    def hub(self):
        self.press(125,185)
        heading = ((48,207), (180,221), (147,242), (103,249))
        self.ready(lambda p: primary(p,100,1048) and not self.mark(p) and
                   all(color(p,x,y) == bytes.fromhex("f1f8f7") for x,y in heading), "Rush hub heading")

    def levels(self):
        self.press(360,1198)
        heading = ((224,207), (257,221), (389,221), (378,228))
        self.ready(lambda p: not primary(p,100,1048) and color(p,100,510)[1] > 35 and
                   all(color(p,x,y) == bytes.fromhex("f1f8f7") for x,y in heading), "Rush levels heading")

    def board_one(self):
        self.hub()
        self.levels()
        self.press(360,516)
        self.screen(self.patrol, "Rush board 1")

    def classic_board(self):
        self.press(360,1048)
        classic.wait_for(lambda: self.has_arrow(1,"B"), "Classic Tutorial")

    def settings_switches(self,p):
        _,sfx,vibration = getattr(self,"switch_rows",settings.ROWS)
        return primary(p,551,sfx) and primary(p,551,vibration)

    def configure_night04_matrix(self):
        # Retain the historical English heading and enabled-switch pixel checks.
        # Configure a fresh synthetic profile through the actual Settings screen.
        self.switch_rows = (420,504,590)
        self.cold()
        self.press(120,79)
        self.ready(self.settings_switches,"Night04 settings rows")
        self.press(360,758)
        def english():
            names = self.shell("run-as",classic.PACKAGE,"ls","files/preferences").split()
            records = [json.loads(self.raw("exec-out","run-as",classic.PACKAGE,"cat","files/preferences/"+name))
                       for name in names if name in ("display_0.json","display_1.json")]
            return records and max(records,key=lambda row:row["revision"])["values"]=={"appearance":"dark","language":"en"}
        classic.wait_for(english,"English baseline for historical heading probes")
        self.shell("input","keyevent","4")
        self.menu_ready()

    def settings(self, mode):
        self.press(215 if mode == "classic" else 360,1198)
        self.screen(self.settings_switches, "Settings switches")

    def frame_to(self, name):
        OUT.mkdir(parents=True,exist_ok=True)
        (OUT / (name+".png")).write_bytes(self.frame())

    def classic_bytes(self):
        names=self.shell("run-as",classic.PACKAGE,"ls","files").split()
        if "arrow_flow" not in names: return {}
        slots=self.shell("run-as",classic.PACKAGE,"ls",classic.PROFILE).split()
        return {name:self.raw("exec-out","run-as",classic.PACKAGE,"cat",classic.PROFILE+name) for name in slots}

    def progress(self):
        dirs = self.shell("run-as",classic.PACKAGE,"ls","files").split()
        if "rush" not in dirs: return []
        names = self.shell("run-as",classic.PACKAGE,"ls","files/rush").split()
        rows = [json.loads(self.shell("run-as",classic.PACKAGE,"cat","files/rush/"+n)) for n in names if n.endswith(".json")]
        return max(rows,key=lambda r:r["revision"])["completed"] if rows else []


def row(**fields):
    with (LOG/"matrix.jsonl").open("a",encoding="utf-8") as out:
        out.write(json.dumps(fields,ensure_ascii=False)+"\n")
    print(fields,flush=True)


def diagnostic(d,label):
    folder = LOG / label
    if folder.exists(): folder = LOG / (label+"-"+str(time.time_ns()))
    folder.mkdir(parents=True)
    for name,args in {
        "exit-info":("shell","dumpsys","activity","exit-info",classic.PACKAGE),
        "crash":("logcat","-b","crash","-d","-v","threadtime"),
        "events":("logcat","-b","events","-d","-v","threadtime"),
        "lifecycle-logcat":("logcat","-b","main","-b","system","-d","-v","threadtime",
                            "godot:V","Godot:V","ArrowFlowHost:I","Process:I","AndroidRuntime:V","ActivityManager:I",
                            "ActivityTaskManager:I","ActivityThread:I","libc:F","*:S"),
        "activities":("shell","dumpsys","activity","activities"),
        "space":("shell","df","-h","/data"),
        "memory":("shell","cat","/proc/meminfo"),
        "tombstones":("shell","ls","-l","/data/tombstones"),
        "dropbox":("shell","dumpsys","dropbox","--print","data_app_native_crash"),
        "system-tombstones":("shell","dumpsys","dropbox","--print","SYSTEM_TOMBSTONE"),
    }.items():
        with (folder/(name+".txt")).open("wb") as out:
            subprocess.run(d.command+list(args),stdout=out,stderr=subprocess.STDOUT,timeout=120)
    (folder/"frame.png").write_bytes(d.frame())
    installed=d.shell("pm","path",classic.PACKAGE).removeprefix("package:")
    info={"host_free_bytes":__import__("shutil").disk_usage(ROOT).free,
          "apk_sha256":d.shell("sha256sum",installed).split()[0]}
    for prop in ("ro.product.model","ro.build.fingerprint","ro.product.cpu.abi","ro.boot.qemu.avd_name"):
        info[prop]=d.shell("getprop",prop)
    info["geometry"]=[d.shell("wm","size"),d.shell("wm","density")]
    (folder/"device.json").write_text(json.dumps(info,indent=2),encoding="utf-8")


def run_stress(d, subset=None):
    # Cold-launch and resume are separate assertions. Split cycles across
    # active board and Settings. Compare an actual HUD or overlay after Home.
    failed = []
    for n in range(10):
        for mode in ("classic","rush"):
            if subset is not None and (mode,n) not in subset: continue
            try:
                pid = d.cold()
                (d.classic_board if mode=="classic" else d.board_one)()
                row(case="cold",n=n,mode=mode,pid=pid,result="PASS")
                for k in range(1+n%2):
                    overlay = (n+k)%2 == 0
                    if overlay: d.settings(mode)
                    before = d.game_pixels(950 if overlay else 182)
                    d.home()
                    d.start_activity()
                    classic.wait_for(lambda: d.game_pixels(950 if overlay else 182)==before,"Resume HUD/Settings")
                    classic.require(d.pid()==pid,"Unexpected replacement PID")
                    if overlay:
                        d.shell("input","keyevent","4")
                        if mode=="rush": d.screen(d.patrol,"Return from Rush Settings")
                        else: classic.wait_for(lambda:d.has_arrow(1,"B"),"Return from Classic Settings")
                    row(case="home",n=n,k=k,mode=mode,settings=overlay,pid=pid,result="PASS")
            except Exception as exc:
                label=f"stress-{mode}-{n}"
                row(case=label,result="FAIL",error=str(exc))
                diagnostic(d,label)
                failed.append(label)
    classic.require(not failed,"Failed cycles "+str(failed))


def play(d):
    neon=hasattr(d, "control_points")
    board_one=(103,359) if neon else (360,516)
    board_two=(270,359) if neon else (360,650)
    restart=(180,65) if neon else (605,1198)
    arrow_a=(360,572) if neon else (360,560)
    arrow_b=(175,747)
    arrow_c=(544,840)
    mint=bytes.fromhex("8df8f6") if neon else MINT
    red=bytes.fromhex("ff496dff") if neon else RED
    d.cold()
    classic.require(not d.progress(),"Fresh Rush campaign required")
    classic_before=d.classic_bytes()
    d.frame_to("10_android_main")
    d.hub()
    d.frame_to("11_android_hub")
    d.levels()
    initial=d.game_pixels()
    d.press(*board_two)
    def locked_card_unchanged():
        current=d.game_pixels()
        # Android gives the tapped disabled card a focus outline. Compare the
        # heading and all three card labels, excluding that outline.
        if neon:
            # A disabled card can acquire a focus border. Verify the active tab,
            # the labels of the first three cards, and the unchanged campaign.
            return (color(current,470,245)==color(initial,470,245) and
                    all(current[(y*720+x-23)*4:(y*720+x+23)*4]==initial[(y*720+x-23)*4:(y*720+x+23)*4]
                        for x in (103,270,433) for y in range(340,390)) and not d.progress())
        if current[195*ROW:432*ROW]!=initial[195*ROW:432*ROW]:
            return False
        for center in (516,647,775):
            for y in range(center-12,center+13):
                region=slice(y*ROW+200*4,y*ROW+520*4)
                if current[region]!=initial[region]: return False
        return color(current,100,645)==color(initial,100,645)
    classic.wait_for(locked_card_unchanged,"Locked board opened")
    d.frame_to("12_android_levels_locked")
    d.press(*board_one)
    d.screen(d.patrol,"Tutorial")
    if neon:
        arrow_a=d.tutorial_arrow("A")
        arrow_b=d.tutorial_arrow("B")
        arrow_c=d.tutorial_arrow("C")
    d.frame_to("13_android_tutorial")
    def hud():
        if neon:
            pixels=d.game_pixels(204)
            return b"".join(pixels[(y*720+44)*4:(y*720+448)*4] for y in range(126,204))
        return d.game_pixels(182)[110*ROW:]
    baseline=hud()
    d.tap(177,747) # B has a logical blocker, providing a one-life HUD reference.
    classic.wait_for(lambda:hud()!=baseline,"Blocked move did not cost one life")
    lost_one=hud()
    for delay in (0.45,0.8,0.15,1.1,0.0,1.6,0.3,2.0,0.65):
        d.press(*restart)
        d.shell("sleep",str(delay))
        d.tap(*arrow_a)
        classic.wait_for(lambda:hud()!=baseline,"Arrow did not settle")
        if hud()==lost_one and color(d.game_pixels(),*arrow_a)==mint:
            d.frame_to("14_android_patrol_hit")
            break
    else: raise RuntimeError("Did not observe a patrol collision")
    d.press(*restart)
    classic.wait_for(lambda:hud()==baseline,"Fresh retry")
    lives=3
    def solve_arrow(key,x,y):
        nonlocal lives
        if neon:
            x,y=d.tutorial_arrow(key)
        def away(p):
            if key=="B": return any(red in p[i*ROW:(i*ROW+150*4)] for i in range(390,931,3))
            return red in p[850*ROW:977*ROW]
        classic.require(color(d.game_pixels(),x,y)==mint,"Expected arrow "+key)
        for trial in range(3):
            d.screen(away,"Patrol away from exit "+key)
            prior=hud()
            d.tap(x,y)
            classic.wait_for(lambda:hud()!=prior,"No confirmed outcome for arrow "+key)
            time.sleep(0.6)
            pixel=color(d.game_pixels(),x,y)
            if pixel not in (mint,red[:3]):
                return True
            row(case="campaign-tap",arrow=key,trial=trial+1,outcome="patrol-hit",result="OBSERVED")
            if hud()==prior: raise RuntimeError("HUD reverted after tap "+key)
            lives-=1
            if lives==0: return False
            # Wait for the next safe half-lap before launching again.
            d.screen(lambda p:not away(p),"Patrol leaves sampled lane")
        return False
    for attempt in range(3):
        lives=3
        if all(solve_arrow(key,x,y) for key,x,y in (("A",*arrow_a),("B",*arrow_b),("C",*arrow_c))):
            break
        d.press(*restart)
        classic.wait_for(lambda:hud()==baseline,"Free board retry")
    else: raise RuntimeError("Board did not clear using real taps and free retries")
    classic.wait_for(lambda:d.progress()==["perimeter_01"],"Board 1 was not published")
    d.frame_to("15_android_victory")
    d.cold()
    d.hub()
    d.levels()
    classic.require(d.progress()==["perimeter_01"],"Cold durable prefix")
    d.frame_to("16_android_cold_unlock")
    d.press(*board_two)
    d.screen(d.patrol,"Actually opened newly unlocked board")
    d.shell("input","keyevent","4")
    d.screen(lambda p:not d.patrol(p),"Back to selector")
    d.press(*board_one)
    d.screen(d.patrol,"Replay board one")
    d.frame_to("17_android_replay")
    d.settings("rush")
    pid=d.pid()
    overlay=d.game_pixels()
    d.home()
    d.start_activity()
    classic.wait_for(lambda:d.pid()==pid and d.game_pixels()==overlay,"Settings after Home")
    d.cold()
    d.classic_board()
    d.frame_to("18_android_classic")
    classic.require(d.classic_bytes()==classic_before,"Rush changed Classic save bytes")
    row(case="campaign",result="PASS",completed=d.progress())


def recording_test(d):
    failures=[]
    for mode in ("classic","rush"):
        for capture in (False, True):
            label=f"steady-{mode}-{'capture' if capture else 'plain'}"
            try:
                pid=d.cold()
                (d.classic_board if mode=="classic" else d.board_one)()
                before=d.game_pixels(182)
                if capture:
                    dest="/data/local/tmp/b2-steady.mp4"
                    d.shell("screenrecord","--size","360x640","--time-limit","3",dest)
                    video=d.raw("exec-out","cat",dest)
                    classic.require(video[4:8]==b"ftyp" and b"moov" in video,"Incomplete video")
                else:
                    time.sleep(3)
                classic.require(d.pid()==pid and d.game_pixels(182)==before,"PID or HUD changed")
                if mode=="rush": d.screen(d.patrol,"Patrol after capture comparison")
                else: classic.require(d.has_arrow(1,"B"),"Classic board after capture comparison")
                row(case=label,result="PASS",pid=pid)
            except Exception as exc:
                row(case=label,result="FAIL",error=str(exc))
                diagnostic(d,label)
                failures.append(label)
    classic.require(not failures,str(failures))


def recreation(d):
    # CLEAR_TASK makes Android finish the existing Activity before launching
    # the replacement. Match the old token in the Android lifecycle journal.
    failures=[]
    for mode in ("classic","rush"):
        for capture in (False,True):
            label=f"recreate-{mode}-{'capture' if capture else 'plain'}"
            try:
                pid=d.cold()
                (d.classic_board if mode=="classic" else d.board_one)()
                prior=d.progress()
                events=d.run("logcat","-b","events","-d","-s","wm_on_create_called:I")
                creates=[line for line in events.splitlines() if "com.godot.game.GodotApp" in line and line.split()[2]==pid]
                classic.require(creates,"Missing original Activity creation")
                token=creates[-1].split("[")[-1].split(",")[0]
                if capture:
                    dest="/data/local/tmp/rush-b2-comparison.mp4"
                    d.shell("screenrecord","--size","360x640","--time-limit","3",dest)
                    video=d.raw("exec-out","cat",dest)
                    classic.require(video[4:8]==b"ftyp" and b"moov" in video,"Incomplete screen recording")
                start=d.shell("date","+%m-%d\\ %H:%M:%S.%3N")
                def instances(callback, process):
                    lines=d.run("logcat","-b","events","-d","-T",start,"-s",callback+":I").splitlines()
                    return {line.split("[",1)[1].split(",",1)[0] for line in lines
                            if "com.godot.game.GodotApp" in line and line.split()[2]==process}
                d.home()
                classic.wait_for(lambda:token in instances("wm_on_stop_called",pid),"Original Activity completed onStop")
                d.shell("am","start","-a","android.intent.action.MAIN","-c","android.intent.category.LAUNCHER",
                        "-f","0x10008000","-n",classic.ACTIVITY)
                classic.wait_for(lambda:token in instances("wm_on_destroy_called",pid),"No destruction of the original Activity")
                classic.wait_for(lambda:bool(instances("wm_on_create_called",d.pid())-{token}),"No replacement onCreate")
                d.menu_ready()
                d.assert_no_crash(pid)
                new_pid=d.pid()
                classic.require(new_pid.isdigit() and d.progress()==prior,"Progress or process lost on recreation")
                row(case=label,result="PASS",pid=pid,after=new_pid,old_activity=token)
            except Exception as exc:
                row(case=label,result="FAIL",error=str(exc))
                diagnostic(d,label)
                failures.append(label)
    classic.require(not failures,str(failures))


def menu_probe(d, label):
    # Isolate Activity replacement at the menu, before any game is selected.
    pid=d.cold()
    def created():
        events=d.run("logcat","-b","events","-d","-s","wm_on_create_called:I")
        return {line for line in events.splitlines() if "com.godot.game.GodotApp" in line}
    original=created()
    d.home()
    d.shell("am","start","-a","android.intent.action.MAIN","-c","android.intent.category.LAUNCHER",
            "-f","0x10008000","-n",classic.ACTIVITY)
    def settled():
        exits=d.shell("dumpsys","activity","exit-info",classic.PACKAGE)
        if any("APP CRASH" in group for group in exits.split("ApplicationExitInfo #") if "pid="+pid+" " in group):
            raise RuntimeError("Android recorded APP CRASH for PID "+pid)
        current=created()
        if not current-original: return False
        pixels=d.game_pixels(1280)
        return d.mark(pixels) and primary(pixels,100,1048)
    try:
        classic.wait_for(settled,"Menu after Activity replacement")
        time.sleep(2)
        d.assert_no_crash(pid)
        classic.require(d.pid().isdigit(),"No game process")
        row(case=label,result="PASS",pid=pid,after=d.pid())
    except Exception as exc:
        row(case=label,result="FAIL",pid=pid,error=str(exc))
        raise


def classic_regression(d):
    # The historical suite uses dedicated QA fixtures on this disposable AVD.
    # Keep legacy screenshot directories intact and verify Rush after the run.
    prefix=d.progress()
    original=(settings.SHOTS, classic.SHOTS)
    try:
        if hasattr(d, "control_points"):
            from contextlib import nullcontext
            folder_context=nullcontext(LOG / "legacy-screens")
        else:
            folder_context=tempfile.TemporaryDirectory(prefix="arrowflow-b2-legacy-")
        with folder_context as folder:
            settings.SHOTS=classic.SHOTS=Path(folder)
            d.cold()
            settings.settings_run(d)
            d.shell("am","force-stop",classic.PACKAGE)
            d.test_game()
    finally:
        settings.SHOTS,classic.SHOTS=original
    classic.require(d.progress()==prefix,"Classic changed Rush progress")
    row(case="legacy",result="PASS",rush_progress=prefix)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case",choices=["install","campaign","stress","recording","recreate","menu-probe","baseline-probe","legacy","evidence"])
    parser.add_argument("--retry-cases",nargs="+",help="Explicit failed stress cases, e.g. classic:0 rush:0")
    parser.add_argument("--adb",default="adb")
    parser.add_argument("--server-port",type=int,default=5037)
    parser.add_argument("--serial",required=True)
    args=parser.parse_args()
    d=Campaign(args.adb,args.serial,args.server_port)
    LOG.mkdir(parents=True,exist_ok=True)
    if args.case=="install":
        classic.require(not d.shell("pm","list","packages","-u",classic.PACKAGE),"New AVD required")
        classic.require("Success" in d.run("install",str(APK)),"Fresh installation")
        path=d.shell("pm","path",classic.PACKAGE).removeprefix("package:")
        digest=d.shell("sha256sum",path).split()[0]
        classic.require(digest==hashlib.sha256(APK.read_bytes()).hexdigest(),"Installed APK mismatch")
        d.shell("settings","put","secure","immersive_mode_confirmations","confirmed")
        d.shell("input","keyevent","KEYCODE_WAKEUP")
        d.shell("wm","dismiss-keyguard")
        row(case="install",sha256=digest,result="PASS")
        diagnostic(d,"initial")
    else:
        try:
            if args.case=="campaign": play(d)
            elif args.case=="stress":
                subset={(m,int(n)) for m,n in (s.split(":") for s in args.retry_cases)} if args.retry_cases else None
                run_stress(d,subset)
            elif args.case=="recording": recording_test(d)
            elif args.case=="recreate": recreation(d)
            elif args.case in ("menu-probe","baseline-probe"): menu_probe(d,args.case)
            elif args.case=="legacy": classic_regression(d)
            else: diagnostic(d,"final")
        except Exception as error:
            row(case=args.case,result="FAIL",error=str(error))
            diagnostic(d,args.case+"-failure")
            raise
