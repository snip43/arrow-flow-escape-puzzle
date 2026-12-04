"""Verify one Neon Android evidence set against the actual APK on disk."""
import argparse
import hashlib
import json
from pathlib import Path
import struct

from audit_android_activity_gate import audit as audit_activity


def effect_caption(path):
    from PIL import Image
    from android_rush_restore_frame import captions, caption_error, ink
    with Image.open(path) as frame:
        label=ink(frame.crop((35,218,685,262)))
    assert label is not None, path
    matches=[]
    for index,reference in enumerate(captions(),1):
        # The genuine 720px historical reference uses 40pt. Neon uses 38pt.
        if abs(reference.width*.95-label.width)>4 or abs(reference.height*.95-label.height)>3:
            continue
        model=reference.resize(label.size,Image.Resampling.LANCZOS).point(lambda v:255 if v>=95 else 0)
        right=(max(0,model.width-50),0,model.width,model.height)
        full=caption_error(label,model)
        number=caption_error(label.crop(right),model.crop(right))
        if full<.27 and number<.31:
            matches.append(index)
    assert len(matches)==1,(path,matches)
    return matches[0]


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
    gallery=read(args.gallery/"captures.json")
    assert gallery["apk"]==digest
    screens=("home","settings","album","sticker-detail","shop","portal","classic-levels","classic",
             "classic-defeat","classic-victory","rush-hub","rush-levels","rush-tutorial","rush-defeat","rush-victory")
    expected={f"{theme}-{key}.png" for theme in ("dark","light") for key in screens}
    assert expected.issubset(gallery["frames"]),expected-set(gallery["frames"])
    for name, proof in gallery["frames"].items():
        assert proof["pid"].isdigit() and proof["rms"]<=30
        image((args.gallery_pngs or args.gallery)/name,(720,1280),proof["sha256"])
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
        image((args.launch_pngs or args.launch)/(kind+".png"),(360,640))
    effects=read(args.paid/"result.json")
    assert effects["installed_sha256"]==digest
    assert set(effects["effects"])=={"freeze","slow","shield","reverse","ghost","pulse","hint","eraser","portal"}
    for item,record in effects["effects"].items():
        starts=record["cold_starts"]
        assert len(starts)==2 and starts[0]["pid"]!=starts[1]["pid"]
        assert starts[1]["tick_before"]>starts[0]["stopped_tick"]
        captions_read=[]
        for n, observation in enumerate(starts,1):
            path=(args.paid_pngs or args.paid)/f"{item}-{n}.png"
            image(path,(720,1280),observation["png_sha256"])
            assert sorted(record["state"]["remaining"])==observation["visible_arrows"]
            assert observation["tick_before"]<=observation["tick_after"]<=observation["stopped_tick"]
            if item=="pulse":
                assert observation["patrol_pixels"]==0 and observation["remaining_ticks"]>0
                seconds=effect_caption(path)
                end_tick=record["state"]["tick"]+record["state"]["pulse"]
                assert (end_tick-observation["tick_after"]+119)//120<=seconds<=(end_tick-observation["tick_before"]+119)//120
                captions_read.append(seconds)
            else:
                assert observation["patrol_pixels"]>=50
                if item=="reverse": assert effect_caption(path)==11
            assert observation["hud_pixels"]>20 and observation["arrow_pixels"]>=250
        if item=="pulse": assert captions_read[0]>captions_read[1]
    locale=read(args.locale/"results.json")
    assert locale["apk"]==digest and len(locale["runs"])==2
    for run in locale["runs"]:
        assert 0<=run["lower_ms"]<=run["upper_ms"] and run["frames"][-1]["title"]=="zh_CN"
    locale_timing=read(args.locale/"device-timing.json")
    assert locale_timing["apk"]==digest and locale_timing["device_pts_difference_ms"]>=0
    clip=args.locale/"device-switch.mp4"
    assert clip.read_bytes()[4:8]==b"ftyp"
    for directory in (args.presentation,args.zoom):
        assert read(directory/"result.json")["installed_sha256"]==digest
    navigation=read(args.navigation/"result.json")
    assert navigation["apk_sha256"]==digest and len(navigation["steps"])==18
    actions=read(args.items/"actions.json")
    assert actions["apk_sha256"]==digest and set(actions["items"])==set(effects["effects"])
    for entry in actions["items"].values():
        assert entry["price"]+entry["wallet"]==250 and entry["stock"]==0 and entry["pid"]!=entry["old_pid"]
    shield=actions["items"]["shield"]["after_contact"]
    assert not shield["shield"] and shield["lives"]==3
    upgraded=read(args.paid_upgrade/"result.json")
    assert upgraded["installed"]==digest and upgraded["previous"]=="afb2dd6d6aaeeb555bac077a4d81439893a2e407ecf49f630d64101615d25527"
    assert len(set(upgraded["pids"]))==2 and upgraded["winning_board"]["remaining"]==[]
    assert upgraded["earned_album"]["values"]["rush_finished"]==1
    assert read(args.performance/"device.json")["installed_sha256"]==digest
    timings={}
    for level in (55,100):
        for kind in ("ordinary","paid"):
            label=f"{level}-{kind}"
            timing=read(args.performance/(label+".json"))
            assert timing["frames"]>0 and timing["seconds"]>=20
            timings[label]=timing["fps"]
    result=dict(apk_sha256=digest,game_screens=len(expected),paid_effects=len(effects["effects"]),
                frame_rates=timings,launch_frames=len(launch["frames"]),locale_ms=locale_timing["device_pts_difference_ms"],
                navigation=len(navigation["steps"]),manual_review="PENDING OWNER QA")
    if args.features_only:
        result.update(scope="Feature evidence only",full_matrix_assessed=False)
    else:
        result["activity"]=audit_activity(args.matrix,args.apk)
    return result


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for key in ("apk","matrix","launch","gallery","paid","locale","presentation","zoom","navigation","performance","items","paid-upgrade"):
        parser.add_argument("--"+key,required=True,type=Path)
    for key in ("launch","gallery","paid"):
        parser.add_argument("--"+key+"-pngs",type=Path,help="Location of the published original screenshots")
    parser.add_argument("--features-only",action="store_true",
                        help="Verify feature evidence separately; does not produce an Activity or Gate verdict")
    print(json.dumps(audit(parser.parse_args()),indent=2))
