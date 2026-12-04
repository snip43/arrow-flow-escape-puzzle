"""Capture real Neon screens on the isolated 720x1280 AVD with a funded QA profile."""
import argparse
from io import BytesIO
import hashlib
import json
from pathlib import Path
import time
import traceback

from PIL import Image, ImageChops, ImageStat
from android_classic_boosters import seed
from android_neon_target import NeonTarget
from android_stage_1f_1 import CATALOG, PACKAGE, wait_for
from archive_android_qa_profile import archive


def blocked_arrow(row):
    occupied={tuple(pos):a["id"] for a in row["arrows"] for pos in a["path"]}
    for arrow in row["arrows"]:
        x,y=arrow["path"][-1]
        dx,dy=x-arrow["path"][-2][0],y-arrow["path"][-2][1]
        while 0 <= x+dx < row["width"] and 0 <= y+dy < row["height"]:
            x,y=x+dx,y+dy
            if (x,y) in occupied and occupied[x,y]!=arrow["id"]:
                return arrow["id"]
    raise ValueError("No blocked arrow on fixture")


def run(args):
    d=NeonTarget(args.adb,args.serial,args.server_port)
    digest=hashlib.sha256(args.apk.read_bytes()).hexdigest()
    path=d.shell("pm","path",PACKAGE).removeprefix("package:")
    assert d.shell("sha256sum",path).split()[0]==digest
    out=args.output
    out.mkdir(parents=True,exist_ok=False)
    archive(d,out/"earlier-qa-profile")
    seed(d,dict(schema_version=3,revision=10,campaign=dict(completed_count=2),wallet=dict(coins=500)))
    from android_neon_launch import run as capture_launch
    launch_args=argparse.Namespace(**vars(args))
    launch_args.output=out/"cold-start"
    launch_error=None
    try:
        capture_launch(launch_args)
    except (AssertionError,RuntimeError) as exc:
        launch_error=exc
        (out/"cold-start-error.txt").write_text(traceback.format_exc())
    d.start_activity()
    captured={}
    root=Path("docs/screenshots")
    def back():
        d.shell("input","keyevent","4")
        # The navigation guard absorbs rapid duplicate Back events.
        time.sleep(.55)
    def capture(key,folder,ref=None):
        path=root/folder/("360x640-"+theme+"-"+(ref or key)+".png")
        small=lambda im: im.convert("RGB").resize((72,128),Image.Resampling.BOX)
        reference=small(Image.open(path))
        if key=="rush-levels":
            reference=reference.crop((0,0,72,30))
            completed=len(d.progress())
            assert completed in (0,1)
        error=float("inf")
        end=time.monotonic()+30
        while time.monotonic()<end:
            if not d.focused():
                time.sleep(.25)
                continue
            raw=d.frame()
            im=Image.open(BytesIO(raw))
            assert im.size==(720,1280)
            actual=small(im)
            if key=="rush-levels":
                # Reference fixtures have different unlock counts. Compare the
                # heading, and require actual card fills for every sampled row.
                actual=actual.crop((0,0,72,30))
                palette=((18,59,82),(34,230,245),(22,37,66)) if theme=="dark" else ((217,236,240),(0,126,155),(232,237,252))
                rgb=im.convert("RGB")
                for idx in range(16):
                    point=((25,107,201,282)[idx%4]*2,(180+59*(idx//4))*2)
                    state=0 if idx<completed else 1 if idx==completed else 2
                    if rgb.getpixel(point)!=palette[state]:
                        break
                else:
                    idx=16
                if idx!=16:
                    continue
            diff=ImageStat.Stat(ImageChops.difference(reference,actual)).rms
            error=max(diff)
            if error<=30:
                file=out/(theme+"-"+key+".png")
                file.write_bytes(raw)
                captured[file.name]=dict(sha256=hashlib.sha256(raw).hexdigest(),desktop_reference=str(path),rms=round(error,2),pid=d.pid())
                (out/"captures.json").write_text(json.dumps(dict(apk=digest,frames=captured),indent=2)+"\n")
                return
            time.sleep(.15)
        (out/("unmatched-"+theme+"-"+key+".png")).write_bytes(d.frame())
        raise RuntimeError(f"Expected {key} in {theme}, last RMS {error:.1f}")
    def cold():
        d.shell("am","force-stop",PACKAGE)
        d.start_activity()
        capture("home","stage_2b")
    def clear_rush():
        # Wait for the patrol on the opposite edge of the perimeter.
        grid=d.game_pixels(1280)
        board_rgb=(16,29,53) if theme=="dark" else (255,255,255)
        ys=[y for y in range(265,1050) if tuple(grid[(720*y+52)*4:(720*y+52)*4+3])==board_rgb]
        assert ys
        mid=(min(ys)+max(ys))//2
        red=bytes.fromhex("ff496d" if theme=="dark" else "c62248")
        ink=bytes.fromhex("8df8f6" if theme=="dark" else "087c92")
        for key in ("A","B","C"):
            x,y=d.tutorial_arrow(key,ink)
            for trial in range(3):
                def away():
                    pixels=d.game_pixels(1280)
                    if key=="B":
                        return any(red in pixels[(i*720+30)*4:(i*720+165)*4] for i in range(mid-245,mid+245,5))
                    return red in pixels[(mid+175)*720*4:(mid+272)*720*4]
                wait_for(away,"Patrol away from "+key)
                d.press(x,y)
                time.sleep(.85)
                pixels=d.game_pixels(1280)
                if pixels[(720*y+x)*4:(720*y+x)*4+3]!=ink:
                    break
            else:raise RuntimeError("Arrow did not exit "+key)
        capture("rush-victory","stage_2f")
    theme="dark"
    capture("home","stage_2b")
    for theme in ["dark","light"]:
        if theme=="light":
            d.press(620,1190); time.sleep(.3)
            d.press(360,700); time.sleep(.4)
            capture("settings","stage_2f")
            back()
        capture("home","stage_2b")
        d.press(620,1190); capture("settings","stage_2f"); back()
        d.press(490,1190); capture("album","stage_2i_completion/renderer-album")
        d.press(360,307); capture("sticker-detail","stage_2i_completion/renderer-album")
        back(); back(); capture("home","stage_2b")
        d.press(360,1190); capture("shop","stage_2i_completion/desktop","shop-ru")
        before=d.latest()
        d.press(505,345); capture("portal","stage_2d")
        back(); back(); capture("home","stage_2b")
        assert d.latest()==before
        if theme=="dark":
            d.press(360,1190); capture("shop","stage_2i_completion/desktop","shop-ru")
            d.press(505,345); capture("portal","stage_2d")
            d.shell("input","tap","360","840")
            d.shell("input","tap","360","840")
            wait_for(lambda:d.latest()["wallet"]["coins"]==before["wallet"]["coins"]-50,
                     "Exactly one portal purchase")
            after=d.latest()
            assert after["inventory"]["stock"]["portal"]==before["inventory"]["stock"]["portal"]+1
            cold()
            assert d.latest()==after
            (out/"shop-transaction.json").write_text(json.dumps(dict(apk=digest,before=before,after=after),indent=2)+"\n")
        d.press(230,1190); capture("classic-levels","stage_2f")
        d.press(105,636); capture("classic","stage_2i_completion/desktop","classic-settings")
        pos=d.arrow(2,blocked_arrow(CATALOG[1])) if theme=="dark" else saved_block
        saved_block=pos
        for _ in range(3):
            d.press(*pos);time.sleep(.5)
        capture("classic-defeat","stage_2f")
        cold()
        d.press(230,1190); time.sleep(.35); d.press(104,430)
        for key in CATALOG[0]["solution"]:
            d.move(1,key)
        capture("classic-victory","stage_2f")
        cold()
        d.press(510,760); capture("rush-hub","stage_2f")
        d.press(360,1190); capture("rush-levels","stage_2f")
        d.press(105,360); capture("rush-tutorial","stage_2i_completion/desktop","tutorial-ru")
        clear_rush()
        cold()
        d.press(510,760);time.sleep(.4);d.press(360,1190);time.sleep(.4);d.press(105,360)
        # The path of B points at the still present A; three blocked taps lose all lives.
        time.sleep(.6)
        for _ in range(3):
            d.press(175,755);time.sleep(.55)
        capture("rush-defeat","stage_2f")
        cold()
    print(len(captured),"original Android screens",flush=True)
    if launch_error:
        raise RuntimeError("Gallery captured; review cold-start-error.txt") from launch_error


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("adb","serial"):parser.add_argument("--"+name,required=True)
    parser.add_argument("--server-port",type=int,required=True)
    for name in ("apk","output"):parser.add_argument("--"+name,type=Path,required=True)
    run(parser.parse_args())
