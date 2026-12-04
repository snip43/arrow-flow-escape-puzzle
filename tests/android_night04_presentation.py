"""Check the released candidate's display settings and album on the dedicated AVD."""
import argparse
import hashlib
import json
from io import BytesIO
from pathlib import Path

from PIL import Image
import android_rush_boosters as qa


def preferences(device):
    records = []
    for slot in ("display_0.json", "display_1.json"):
        path = "files/preferences/" + slot
        if slot in device.shell("run-as", qa.PKG, "ls", "files/preferences").split():
            records.append(json.loads(device.raw("exec-out", "run-as", qa.PKG, "cat", path)))
    return max(records, key=lambda row: row["revision"]) if records else {}


def run(args):
    from android_neon_target import NeonTarget
    d = (NeonTarget if args.neon else qa.q.Campaign)(args.adb, args.serial, args.server_port)
    assert d.shell("getprop","ro.boot.qemu.avd_name").strip() == "ArrowFlow1F1"
    digest = hashlib.sha256(args.apk.read_bytes()).hexdigest()
    assert qa.installed(d) == digest
    out = args.output
    out.mkdir(parents=True,exist_ok=False)
    qa.archive(d,out/"earlier-qa-profile")
    qa.seed(d,dict(schema_version=3,revision=10,campaign=dict(completed_count=1),wallet=dict(coins=271)))
    d.start_activity()
    d.menu_ready()
    snapshot = d.latest()
    slots = qa.profiles(d)
    frames = {}

    def capture(name, background, predicate):
        def is_screen():
            if not d.focused():
                return False
            png = d.frame()
            im = Image.open(BytesIO(png)).convert("RGB")
            if im.size!=(720,1280) or im.getpixel((10,300))!=background or not predicate(im):
                return False
            (out/(name+".png")).write_bytes(png)
            frames[name] = hashlib.sha256(png).hexdigest()
            return True
        qa.WAIT(is_screen,name)

    dark = (16,29,39)
    light = (243,246,243)
    green = (0,96,78)
    if args.neon:
        dark, light, green = (4,10,27), (244,247,255), (0,126,155)
    def ink(im, box, color):
        return sum(n for n,rgb in im.crop(box).getcolors(65536) if max(abs(a-b) for a,b in zip(rgb,color)) <= (1 if args.neon else 0))
    def settings(im):
        # Enabled toggle buttons use the pressed style, distinct from the
        # normal primary Play button. Require both enabled rows separately.
        if args.neon:
            return all(ink(im,(532,y-35,680,y+35),(0,111,136))>1800 for y in (515,610)) and ink(im,(40,662,675,805),(217,236,240))>3000
        pressed = (0,75,60)
        return (ink(im,(530,470,683,540),pressed)>2500 and
                ink(im,(530,555,683,624),pressed)>2500 and
                ink(im,(50,635,657,805),(220,232,227))>3000)

    d.press(620,1190) if args.neon else d.press(120,80)
    d.screen(lambda p:qa.q.color(p,100,1200) in ((bytes.fromhex("123b52"), bytes.fromhex("133b52")) if args.neon else (qa.BUTTON,)),"Settings Back")
    d.press(360,700 if args.neon else 670)
    qa.WAIT(lambda:preferences(d).get("values",{}).get("appearance")=="light","light persisted")
    capture("settings-light-ru",light,settings)
    for locale in ("en","zh_CN"):
        d.press(360,784 if args.neon else 758)
        qa.WAIT(lambda:preferences(d).get("values",{}).get("language")==locale,"locale "+locale)
        capture("settings-light-"+locale,light,settings)
    assert len(set(frames.values())) == 3
    before = d.pid()
    record = preferences(d)
    configured = qa.profiles(d)
    assert set(configured)-set(slots)=={"preferences/display_0.json","preferences/display_1.json"}
    assert all(configured.get(path)==value for path,value in slots.items())
    d.shell("am","force-stop",qa.PKG)
    d.start_activity()
    qa.WAIT(lambda:d.focused() and d.pid().isdigit() and d.pid()!=before,"cold process")
    capture("light-menu-after-cold",light,lambda im:ink(im,(40,580,680,665) if args.neon else (40,990,680,1100),green)>10000)
    assert preferences(d)==record and snapshot==d.latest() and configured==qa.profiles(d)
    d.press(490,1190) if args.neon else d.press(300,82)
    def album(im):
        if not args.neon:
            return ink(im,(28,135,180,620),(133,84,0))>50
        for center in (136,358,580):
            tile=im.crop((center-48,251,center+48,346))
            dark_pixels=sum(n for n,rgb in tile.getcolors(10000) if max(rgb)<125)
            if dark_pixels<1300 or im.getpixel((center+75,277))!=(255,255,255):
                return False
        return True
    capture("sticker-album",light,album)
    d.shell("input","keyevent","4")
    capture("menu-after-back",light,lambda im:ink(im,(40,580,680,665) if args.neon else (40,990,680,1100),green)>10000)
    d.assert_no_crash(before)
    d.assert_no_crash(d.pid())
    assert snapshot==d.latest() and configured==qa.profiles(d)
    original_mode = d.shell("cmd","uimode","night").split()[-1]
    assert original_mode in ("yes","no","auto","custom"),original_mode
    d.press(620,1190) if args.neon else d.press(120,80)
    capture("before-system",light,settings)
    d.press(360,700 if args.neon else 670)
    qa.WAIT(lambda:preferences(d)["values"]["appearance"]=="system","system theme persisted")
    chosen = preferences(d)
    try:
        for mode,background in (("yes",dark),("no",light)):
            d.shell("cmd","uimode","night",mode)
            qa.WAIT(lambda:d.shell("cmd","uimode","night").endswith(mode),"Android configuration "+mode)
            def themed_controls(im):
                if args.neon:
                    return all(ink(im,(532,y-35,680,y+35),(0,111,136) if mode=="no" else (30,203,216))>1800 for y in (515,610))
                pressed = (0,75,60) if mode=="no" else (102,207,180)
                return ink(im,(535,475,675,537),pressed)>2500 and ink(im,(535,557,675,620),pressed)>2500
            capture("system-"+mode,background,themed_controls)
            assert preferences(d)==chosen and snapshot==d.latest()
    finally:
        d.shell("cmd","uimode","night",original_mode)
    (out/"result.json").write_text(json.dumps(dict(installed_sha256=digest,pid_before=before,pid_after=d.pid(),
        settings=record,system_record=chosen,original_system_theme=original_mode,slots_before=slots,configured= configured,slots_after=qa.profiles(d),frames=frames),indent=2))


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--neon",action="store_true")
    parser.add_argument("--adb",required=True)
    parser.add_argument("--serial",required=True)
    parser.add_argument("--server-port",type=int,required=True)
    parser.add_argument("--apk",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    run(parser.parse_args())
