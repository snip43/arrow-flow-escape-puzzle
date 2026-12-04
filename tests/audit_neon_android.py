"""Verify one Neon Android evidence set against the actual APK on disk."""
import argparse
import hashlib
import json
from pathlib import Path
import struct

from audit_android_activity_gate import audit as audit_activity


def read(path):
    return json.loads(path.read_bytes())


def image(path, size, expected=None):
    raw=path.read_bytes()
    assert raw.startswith(b"\x89PNG\r\n\x1a\n") and struct.unpack(">II",raw[16:24])==size,path
    actual=hashlib.sha256(raw).hexdigest()
    assert expected is None or actual==expected,path
    return actual


def audit(args):
    digest=hashlib.sha256(args.apk.read_bytes()).hexdigest()
    matrix=audit_activity(args.matrix,args.apk)
    gallery=read(args.gallery/"captures.json")
    assert gallery["apk"]==digest
    screens=("home","settings","album","sticker-detail","shop","portal","classic-levels","classic",
             "classic-defeat","classic-victory","rush-hub","rush-levels","rush-tutorial","rush-defeat","rush-victory")
    expected={f"{theme}-{key}.png" for theme in ("dark","light") for key in screens}
    assert expected.issubset(gallery["frames"]),expected-set(gallery["frames"])
    for name, proof in gallery["frames"].items():
        assert proof["pid"].isdigit() and proof["rms"]<=30
        image(args.gallery/name,(720,1280),proof["sha256"])
    transaction=read(args.gallery/"shop-transaction.json")
    assert transaction["apk"]==digest
    before,after=transaction["before"],transaction["after"]
    assert after["wallet"]["coins"]==before["wallet"]["coins"]-50
    assert after["inventory"]["stock"]["portal"]==before["inventory"]["stock"]["portal"]+1
    launch=read(args.launch/"frames.json")
    assert launch["apk_sha256"]==digest and not launch["white_frames"]
    assert launch["studio_frames"]["android-system-splash"] < launch["studio_frames"]["godot-boot"] < launch["loading_frame"]
    assert hashlib.sha256((args.launch/"cold-launch.mp4").read_bytes()).hexdigest()==launch["mp4_sha256"]
    for kind in ("android-system-splash","godot-boot","game-loading"):
        image(args.launch/(kind+".png"),(360,640))
    effects=read(args.paid/"result.json")
    assert effects["installed_sha256"]==digest
    assert set(effects["effects"])=={"freeze","slow","shield","reverse","ghost","pulse","hint","eraser","portal"}
    for item,record in effects["effects"].items():
        starts=record["cold_starts"]
        assert len(starts)==2 and starts[0]["pid"]!=starts[1]["pid"]
        assert starts[1]["tick_before"]>starts[0]["stopped_tick"]
        for n, observation in enumerate(starts,1):
            image(args.paid/f"{item}-{n}.png",(720,1280),observation["png_sha256"])
            assert sorted(record["state"]["remaining"])==observation["visible_arrows"]
    locale=read(args.locale/"results.json")
    assert locale["apk"]==digest and len(locale["runs"])==2
    for run in locale["runs"]:
        assert 0<=run["lower_ms"]<=run["upper_ms"] and run["frames"][-1]["title"]=="zh_CN"
    if (args.locale/"device-timing.json").is_file():
        timing=read(args.locale/"device-timing.json")
        assert timing["apk"]==digest and timing["device_pts_difference_ms"]>=0
    for directory in (args.presentation,args.zoom):
        assert read(directory/"result.json")["installed_sha256"]==digest
    assert read(args.navigation/"result.json")["apk_sha256"]==digest
    assert read(args.performance/"device.json")["installed_sha256"]==digest
    timings={}
    for level in (55,100):
        for kind in ("ordinary","paid"):
            label=f"{level}-{kind}"
            timing=read(args.performance/(label+".json"))
            assert timing["frames"]>0 and timing["seconds"]>=20
            timings[label]=timing["fps"]
    return dict(apk_sha256=digest,activity=matrix,game_screens=len(expected),paid_effects=len(effects["effects"]),
                frame_rates=timings,launch_frames=len(launch["frames"]),manual_review="PENDING OWNER QA")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for key in ("apk","matrix","launch","gallery","paid","locale","presentation","zoom","navigation","performance"):
        parser.add_argument("--"+key,required=True,type=Path)
    print(json.dumps(audit(parser.parse_args()),indent=2))
