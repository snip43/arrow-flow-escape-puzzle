"""Deliver two real Android touch contacts on the primary input of ArrowFlow1F1."""
import argparse
import hashlib
from io import BytesIO
import json
from pathlib import Path
import time

from PIL import Image, ImageChops
import android_rush_boosters as qa


def run(args):
    from android_neon_target import NeonTarget
    device_type = NeonTarget if args.neon else qa.q.Campaign
    d = device_type(args.adb,args.serial,args.server_port)
    assert d.shell("getprop","ro.boot.qemu.avd_name").strip()=="ArrowFlow1F1"
    digest=hashlib.sha256(args.apk.read_bytes()).hexdigest()
    assert qa.installed(d)==digest
    out=args.output
    out.mkdir(parents=True,exist_ok=False)
    qa.archive(d,out/"prior-profile")
    qa.seed(d,dict(schema_version=3,revision=10,campaign=dict(completed_count=1),wallet=dict(coins=271)))
    d.start_activity()
    d.menu_ready()
    d.press(360,620 if args.neon else 1048)
    arrow=qa.q.classic.CATALOG[1]["solution"][0]
    qa.WAIT(lambda:d.focused() and d.has_arrow(2,arrow),"Classic level 2 field")
    before=d.latest()
    slots=qa.profiles(d)
    pid=d.pid()
    d.switch_rows=(420,504,590)
    d.press(70 if args.neon else 350,46)
    d.ready(d.settings_switches,"Classic header settings")
    (out/"header-settings.png").write_bytes(d.frame())
    d.shell("input","keyevent","4")
    qa.WAIT(lambda:d.has_arrow(2,arrow),"Back from header settings")
    def frame(name):
        png=d.frame()
        (out/(name+".png")).write_bytes(png)
        return Image.open(BytesIO(png)).convert("RGB").crop((36,245,684,1000))
    def difference(a,b):
        counts=ImageChops.difference(a,b).convert("L").histogram()
        return sum(counts[40:])
    initial=frame("classic-fit")
    with d.two_contact_driver() as jar:
        result=d.shell("uiautomator","runtest",jar,"/system/framework/android.test.base.jar",
            "/system/framework/android.test.runner.jar","-c","arrowflow.qa.TwoPointerTest",
            "-e","x","360","-e","y","630","-e","gesture","pinch")
        assert "ARROW_FLOW_PINCH_INJECTED" in result and "OK (1 test)" in result,result
    time.sleep(.4)
    zoomed=frame("classic-pinch")
    delta=difference(initial,zoomed)
    assert delta>6000,"Pinch did not visibly transform the field"
    d.shell("input","swipe","350","620","460","690","400")
    time.sleep(.3)
    moved=frame("classic-pan")
    pan=difference(zoomed,moved)
    assert pan>3500,"Single-finger pan did not move the enlarged field"
    d.home()
    d.start_activity()
    qa.WAIT(lambda:d.pid()==pid and d.focused(),"Return to the same zoomed board")
    def resumed_field():
        png=d.frame()
        field=Image.open(BytesIO(png)).convert("RGB").crop((36,245,684,1000))
        if difference(field,moved)>=100: return False
        (out/"classic-pan-after-home.png").write_bytes(png)
        return True
    qa.WAIT(resumed_field,"Zoom, pan and arrow positions held across Home/Return")
    assert d.latest()==before and slots==qa.profiles(d)
    d.shell("input","keyevent","4")
    qa.WAIT(lambda:d.has_arrow(2,arrow),"Back restored original arrow coordinates")
    restored=frame("classic-reset")
    reset=difference(initial,restored)
    assert reset<100 and d.latest()==before and slots==qa.profiles(d) and d.pid()==pid
    d.assert_no_crash(pid)
    (out/"result.json").write_text(json.dumps(dict(installed_sha256=digest,driver="UI Automator TwoPointerTest",pid=pid,
        changed_pixels=dict(pinch=delta,pan=pan,reset=reset),slots=slots),indent=2))


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--adb",required=True)
    p.add_argument("--serial",required=True)
    p.add_argument("--server-port",type=int,required=True)
    p.add_argument("--apk",type=Path,required=True)
    p.add_argument("--output",type=Path,required=True)
    p.add_argument("--neon",action="store_true")
    run(p.parse_args())
