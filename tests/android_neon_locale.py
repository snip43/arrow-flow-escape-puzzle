"""Bound input-to-visible Chinese latency with original PNGs on the Neon QA AVD."""
import argparse
import hashlib
from io import BytesIO
import json
from pathlib import Path
import subprocess
import time

from PIL import Image, ImageChops, ImageStat
from android_neon_target import NeonTarget
from android_rush_boosters import installed, PKG
from archive_android_qa_profile import archive
from android_stage_1f_1 import wait_for


def title(image):
    return image.convert("L").resize((360, 640), Image.Resampling.BOX).crop((80, 100, 280, 138))


def analyze_switch(clip,out,digest,reference):
    probe=subprocess.check_output(["ffprobe","-v","error","-select_streams","v:0","-show_entries",
                                  "frame=best_effort_timestamp_time","-of","json",str(clip)])
    pts=[float(f["best_effort_timestamp_time"]) for f in json.loads(probe)["frames"]]
    decoder=subprocess.Popen(["ffmpeg","-loglevel","error","-threads","1","-i",str(clip),"-vf",
                             "settb=1/30,setpts=N","-enc_time_base","1:30","-fps_mode","passthrough","-f","rawvideo",
                             "-pix_fmt","rgb24","-"], stdout=subprocess.PIPE)
    trace=[]
    for timestamp in pts:
        raw=decoder.stdout.read(360*640*3)
        im=Image.frombytes("RGB",(360,640),raw)
        roi=im.crop((297,382,318,403))
        count=sum(n for n,c in roi.getcolors(500) if min(c)>125 and max(c)-min(c)<55)
        current=title(im)
        distances=sorted((ImageStat.Stat(ImageChops.difference(current,ref)).mean[0],locale)
                         for locale,ref in reference.items())
        samples=[im.getpixel(xy) for xy in ((260,388),(280,394),(305,388))]
        # The Neon pressed style is teal, distinct from the hover face.
        pressed=all(12<=red<=29 and 108<=green<=128 and 124<=blue<=144
                    for red,green,blue in samples)
        trace.append(dict(t=timestamp,touch_pixels=count,pressed=pressed,locale=distances[0][1]))
    assert not decoder.stdout.read(1) and decoder.wait(timeout=20)==0
    dots=[i for i,r in enumerate(trace) if r["touch_pixels"]>18]
    method="Android touch indicator" if dots else "visible Godot button press on three blank parts of the button"
    dot=dots[0] if dots else next(i for i,r in enumerate(trace) if r["pressed"])
    assert dot>0 and not trace[0]["pressed"]
    changed=next(i for i,r in enumerate(trace) if r["locale"]=="zh_CN")
    assert trace[0]["locale"]=="en" and dot<=changed and all(r["locale"]=="zh_CN" for r in trace[changed:])
    report=dict(apk=digest,origin=method,device_pts_difference_ms=round(1000*(pts[changed]-pts[dot]),2),
                first_touch_frame=dot,first_chinese_frame=changed,frames=trace)
    (out/"device-timing.json").write_text(json.dumps(report,indent=2)+"\n")


def run(args):
    d = NeonTarget(args.adb, args.serial, args.server_port)
    digest = hashlib.sha256(args.apk.read_bytes()).hexdigest()
    assert installed(d) == digest
    out = args.output
    out.mkdir(parents=True, exist_ok=False)
    archive(d, out / "prior-profile")
    d.start_activity()
    d.menu_ready()
    d.press(620, 1190)
    d.screen(d.settings_switches, "Settings ready")
    reference = {}
    for locale in ("ru", "en", "zh_CN"):
        path = Path("docs/screenshots/stage_2h") / f"360x640-dark-settings-{locale}.png"
        with Image.open(path) as image:
            reference[locale] = title(image)

    def visible(raw):
        with Image.open(BytesIO(raw)) as image:
            current = title(image)
        distances = sorted((ImageStat.Stat(ImageChops.difference(current, ref)).mean[0], locale)
                           for locale, ref in reference.items())
        return distances[0][1] if distances[0][0] + 2 < distances[1][0] else None

    def stored():
        names = d.shell("run-as", PKG, "ls", "files/preferences").split()
        records = [json.loads(d.raw("exec-out", "run-as", PKG, "cat", "files/preferences/" + name))
                   for name in names if name.startswith("display_") and name.endswith(".json")]
        return max(records, key=lambda r: r["revision"])["values"]["language"]

    def record_switch():
        # An Android-generated touch dot and the translated label share a device
        # presentation clock. The USB readback experiment below is independent.
        setting=d.shell("settings","get","system","show_touches")
        remote="/data/local/tmp/arrowflow-language-"+str(time.time_ns())+".mp4"
        recorder=None
        pid=""
        def recording():
            return d.shell("sh","-c","'pidof screenrecord || true'")
        assert not recording()
        try:
            d.shell("settings","put","system","show_touches","1")
            recorder=subprocess.Popen(d.command+["shell","screenrecord","--size","360x640",
                                    "--bit-rate","6000000","--time-limit","30",remote])
            wait_for(lambda:recording().isdigit(),"Language recorder started")
            pid=recording()
            time.sleep(.8)
            d.press(615,784)
            wait_for(lambda:visible(d.frame())=="zh_CN","Chinese visible while recording")
            time.sleep(.5)
        finally:
            if recorder is not None:
                if pid and recording()==pid and recorder.poll() is None:
                    d.shell("kill","-2",pid)
                recorder.wait(timeout=35)
            if setting=="null":
                d.shell("settings","delete","system","show_touches")
            else:
                d.shell("settings","put","system","show_touches",setting)
        clip=out/"device-switch.mp4"
        clip.write_bytes(d.raw("exec-out","cat",remote))
        assert clip.read_bytes()[4:8]==b"ftyp"
        d.shell("rm",remote)
        analyze_switch(clip,out,digest,reference)

    runs = []
    for number in (1, 2):
        assert visible(d.frame()) == "ru"
        d.press(360, 784)
        wait_for(lambda: visible(d.frame()) == "en", "English settings title")
        assert stored() == "en"
        start = time.perf_counter()
        d.press(360, 784)
        frames = []
        first = None
        while time.perf_counter() - start < 30:
            begin = (time.perf_counter() - start) * 1000
            raw = d.frame()
            end = (time.perf_counter() - start) * 1000
            label = visible(raw)
            frames.append(dict(begin_ms=round(begin, 2), end_ms=round(end, 2), title=label))
            if label == "zh_CN":
                if first is None:
                    first = len(frames) - 1
                    (out / f"chinese-{number}.png").write_bytes(raw)
                elif frames[-2]["title"] == "zh_CN":
                    break
        else:
            raise RuntimeError("Chinese title did not stabilize after input")
        assert stored() == "zh_CN" and d.focused()
        lower = max((f["begin_ms"] for f in frames[:first] if f["title"] == "en"), default=0)
        runs.append(dict(run=number, pid=d.pid(), lower_ms=lower, upper_ms=frames[first]["end_ms"], frames=frames))
        d.press(360, 784)
        wait_for(lambda: visible(d.frame()) == "ru", "Restored Russian title")
        assert stored() == "ru"
        (out / "results.json").write_text(json.dumps(dict(apk=digest, runs=runs), indent=2) + "\n")
    d.press(360,784)
    wait_for(lambda:visible(d.frame())=="en","English before recorded input")
    try:
        record_switch()
        assert stored()=="zh_CN"
    finally:
        if stored()=="zh_CN":
            d.press(360,784)
            wait_for(lambda:visible(d.frame())=="ru","Russian after recorded input")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb", required=True)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--server-port", required=True, type=int)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--apk", required=True, type=Path)
    run(parser.parse_args())
