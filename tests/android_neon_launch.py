"""Record a real cold launch on the dedicated AVD and inspect every encoded frame."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import time

from PIL import Image, ImageChops, ImageStat
from android_neon_target import NeonTarget
from android_stage_1f_1 import PACKAGE, wait_for


def run(args):
    out = args.output
    out.mkdir(parents=True, exist_ok=False)
    d = NeonTarget(args.adb, args.serial, args.server_port)
    location = d.shell("pm", "path", PACKAGE).removeprefix("package:")
    digest = hashlib.sha256(args.apk.read_bytes()).hexdigest()
    assert d.shell("sha256sum", location).split()[0] == digest
    d.shell("am", "force-stop", PACKAGE)
    d.home()
    assert not d.pid() and not d.focused()
    remote = "/data/local/tmp/arrowflow-neon-splash-" + str(time.time_ns()) + ".mp4"
    def recorder_pid():
        return d.shell("sh", "-c", "'pidof screenrecord || true'")
    assert not recorder_pid()
    recorder = subprocess.Popen(d.command + ["shell","screenrecord","--size","360x640","--bit-rate","6000000","--time-limit","60",remote],
                                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    try:
        wait_for(lambda:recorder_pid().isdigit(), "Screen recorder started")
        pid = recorder_pid()
        time.sleep(.8)
        d.start_activity()
        d.menu_ready()
        time.sleep(.5)
        assert recorder.poll() is None and recorder_pid() == pid
    finally:
        if recorder_pid() and recorder.poll() is None:
            d.shell("kill","-2",recorder_pid())
        _,err = recorder.communicate(timeout=20)
    assert recorder.returncode == 0, err
    clip = out / "cold-launch.mp4"
    clip.write_bytes(d.raw("exec-out","cat",remote))
    assert clip.read_bytes()[4:8] == b"ftyp"
    d.shell("rm",remote)
    analyze(clip, out, digest, d.pid())


def analyze(clip, out, digest, game_pid):
    probe = subprocess.run(["ffprobe","-v","error","-select_streams","v:0","-show_entries","frame=best_effort_timestamp_time","-of","json",str(clip)], capture_output=True, check=True)
    pts = [float(f["best_effort_timestamp_time"]) for f in json.loads(probe.stdout)["frames"]]
    # The PNG samples use the original PTS above. A regular output timebase
    # prevents rawvideo rounding duplicate timestamps while decoding VFR input.
    decoder = subprocess.Popen(["ffmpeg","-v","error","-threads","1","-i",str(clip),
                                "-vf","settb=1/30,setpts=N","-enc_time_base","1:30","-fps_mode","passthrough",
                                "-f","rawvideo","-pix_fmt","rgb24","-"],stdout=subprocess.PIPE)
    stride = 360*640*3
    assert len(pts)>5
    # Distinguish the actual Android studio mark from the game splash and home.
    reference = Image.open("docs/screenshots/stage_2g/360x640-dark-loading.png").convert("RGB").resize((36,64))
    rows=[]
    best_distance=float("inf")
    source = Image.open("ui/neon/assets/branding/studio_logo.png").convert("RGBA")
    background = Image.new("RGB", source.size, (4,10,27))
    background.paste(source, mask=source.getchannel("A"))
    threshold = lambda part: part.convert("L").point(lambda lum: 255 if lum >= 82 else 0).getbbox()
    source = background.crop(threshold(background)).resize((180,34), Image.Resampling.BOX)
    marks = {}
    for i,t in enumerate(pts):
        raw=decoder.stdout.read(stride)
        assert len(raw)==stride
        im = Image.frombytes("RGB",(360,640),raw)
        small = im.resize((36,64))
        pix=list(small.getdata())
        white=sum(min(c)>=235 for c in pix)/len(pix)
        dark=sum(max(c)<=55 for c in pix)/len(pix)
        center=im.crop((0,242,360,398))
        bounds=threshold(center)
        mark=None
        mark_error=None
        if dark>.82 and bounds and bounds[0]>7 and bounds[2]<353:
            left,top,right,bottom=bounds
            ratio=(right-left)/(bottom-top)
            if 4.9<ratio<5.65 and abs((left+right)/2-180)<15:
                rendered=center.crop(bounds).resize(source.size,Image.Resampling.BOX)
                mark_error=max(ImageStat.Stat(ImageChops.difference(rendered,source)).rms)
                if mark_error<38:
                    mark="android-system-splash" if right-left<230 else "godot-boot"
                    if mark not in marks or mark_error<marks[mark][0]:
                        marks[mark]=(mark_error,i)
                        im.save(out/(mark+".png"))
        distance=sum(abs(a-b) for c,r in zip(pix,reference.getdata()) for a,b in zip(c,r))/(len(pix)*3)
        rows.append(dict(index=i,t=t,white_fraction=round(white,4),mark=mark,bounds=bounds,
                         mark_rms=mark_error,loading_distance=round(distance,3)))
        if distance<best_distance:
            best_distance=distance
            im.save(out/"game-loading.png")
    assert not decoder.stdout.read(1) and decoder.wait(timeout=20)==0
    loading=min(rows,key=lambda r:r["loading_distance"])
    white_frames=[r for r in rows if r["white_fraction"]>.9]
    result=dict(apk_sha256=digest,game_pid=game_pid,frames=rows,studio_frames={k:v[1] for k,v in marks.items()},
                loading_frame=loading["index"],white_frames=white_frames,mp4_sha256=hashlib.sha256(clip.read_bytes()).hexdigest())
    (out/"frames.json").write_text(json.dumps(result,indent=2)+"\n")
    assert "android-system-splash" in marks and "godot-boot" in marks, "Incomplete or clipped studio logo"
    assert marks["android-system-splash"][1]<marks["godot-boot"][1]<loading["index"] and loading["loading_distance"]<28
    assert not white_frames, "White full-screen transition in recording"
    print(len(rows), "frames checked", flush=True)


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--adb",required=True)
    p.add_argument("--serial",required=True)
    p.add_argument("--server-port",required=True,type=int)
    p.add_argument("--apk",required=True,type=Path)
    p.add_argument("--output",required=True,type=Path)
    run(p.parse_args())
