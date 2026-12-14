"""Run from repo root with a path to apksigner.bat after exporting 2K.2."""
import sys, hashlib, json, re, subprocess
from pathlib import Path
from zipfile import ZipFile
sys.path.insert(0,"tests")
from audit_stage2_package import certificate
from audit_night04_package import tokenizer_payload

root=Path("build/stage2k-2")
old=Path("build/stage2j-3/arrow-flow-neon-2j-3.apk")
new=root/"arrow-flow-neon-2k-2.apk"
def sha(path):
    with path.open("rb") as f: return hashlib.file_digest(f,"sha256").hexdigest()
assert sha(old)=="e2c0ae64706bdc914094d0daaef7095a527e261067de0e5742c732e8e5dbeb9a"
signer=Path(sys.argv[1])
cert=certificate(new,signer)
assert cert==certificate(old,signer)=="5e7e6b4bc0f4afa01b0260f2e0323f7a6aa2073e366e162b834dc7fa427e3c45"
def badging(apk):
    report=subprocess.check_output([str(signer.with_name("aapt.exe")),"dump","badging",str(apk)],encoding="utf8")
    return [line for line in report.splitlines() if line.startswith(("package:","sdkVersion:","targetSdkVersion:","native-code:"))]
a0=badging(old)
b0=badging(new)
assert "versionCode='2' versionName='0.1.1'" in a0[0] and "name='com.romiqolab.arrowflow'" in a0[0]
assert a0[0].replace("versionCode='2' versionName='0.1.1'","versionCode='3' versionName='0.1.2'")==b0[0] and a0[1:]==b0[1:]
def permissions(apk):
    return subprocess.check_output([str(signer.with_name("aapt.exe")),"dump","permissions",str(apk)],encoding="utf8")
assert permissions(old)==permissions(new) and "android.permission.VIBRATE" in permissions(new)
with ZipFile(old) as a, ZipFile(new) as b:
    assert b.testzip() is None
    guard=lambda k:k.startswith(("assets/game/","assets/levels/","assets/audio/","lib/")) or k=="AndroidManifest.xml" or k.endswith(".dex")
    protected={k for k in a.namelist() if guard(k)}
    new_assets={"assets/levels/data/"+name+"_v2.json" for name in ["classic","rush"]}
    assert protected|new_assets=={k for k in b.namelist() if guard(k)}
    changed={"AndroidManifest.xml"}|{"assets/"+k+".gdc" for k in ("game/booster_inventory game/paid_checkpoint game/rush_attempt game/rush_boards game/rush_clock game/rush_paid_state game/rush_shared game/save_store levels/level_catalog").split()}
    for path in Path("levels/data").glob("*.json"):
        assert b.read("assets/"+path.as_posix())==path.read_bytes(),path
    for script in changed-{"AndroidManifest.xml"}:
        assert a.read(script)!=b.read(script)
    for name in ["app","game","rush_preview","interface_language","neon/home"]:
        k="assets/ui/"+name+".gdc"
        assert a.read(k)!=b.read(k)
    assert not any(any(t in k.lower() for t in ["fixture","stage2k","pilot","viewer","debug.keystore","test_profile"]) for k in b.namelist())
    assert not any("preview" in k and "rush_preview" not in k for k in b.namelist())
    assert len(set(b.namelist()))==len(b.namelist())
    assert b.read("assets/ui/neon/medal.gdc")
    assert set(k.split("/")[1] for k in b.namelist() if k.startswith("lib/"))=={"arm64-v8a","x86_64"}
    assert changed<=protected
    for k in protected-changed:
        x,y=a.read(k),b.read(k)
        if x!=y and k.endswith(".gdc"):
            x,y=tokenizer_payload(x),tokenizer_payload(y)
            x,y=x[:12]+x[16:],y[:12]+y[16:]
        assert x==y,k
    remaps=0
    for k in b.namelist():
        if k.endswith((".remap",".import")):
            for dst in re.findall(r'^path(?:\.\w+)?="res://([^"]+)"',b.read(k).decode(),re.M):
                assert "assets/"+dst in b.namelist(),dst
                remaps+=1
    assert not any(k.startswith(("assets/tests/","assets/docs/","assets/tools/")) for k in b.namelist())
    for path in ['res://ui/neon/medal.gd','res://ui/neon/glyphs/classic_scene.svg','res://ui/neon/glyphs/play.svg','res://ui/neon/glyphs/stickers.svg','res://ui/neon/catalog.gd', 'res://ui/neon/glyphs/cleared.svg', 'res://ui/neon/glyphs/locked.svg', 'res://ui/neon/glyphs/moon.svg', 'res://ui/neon/glyphs/music.svg', 'res://ui/neon/glyphs/patrol_scene.svg', 'res://ui/neon/glyphs/sfx.svg', 'res://ui/neon/glyphs/sun.svg', 'res://ui/neon/glyphs/vibration.svg', 'res://ui/neon/navigation.gd', 'res://ui/neon/surfaces/action.svg', 'res://ui/neon/surfaces/ember.svg', 'res://ui/neon/surfaces/glass.svg', 'res://ui/neon/surfaces/lagoon.svg', 'res://ui/neon/surfaces/pearl.svg', 'res://ui/neon/surfaces/ruby.svg', 'res://ui/neon/switch.gd']:
        name="assets/"+path[6:]
        assert name+".remap" in b.namelist() or name+".import" in b.namelist() or name in b.namelist(),name
    medals=[k for k in b.namelist() if k.startswith("assets/ui/neon/assets/stickers/") and k.endswith(".png.import")]
    assert len(medals)==21
    for k in medals:
        dst="assets/"+re.search('path="res://([^"]+)"',b.read(k).decode()).group(1)
        assert a.read(dst)==b.read(dst)
data=dict(sha256=sha(new),bytes=new.stat().st_size,signature=cert,schemes=["v1","v2","v3"],package=b0,protected=len(protected-changed),remaps=remaps,medals=len(medals))
(root/"audit.json").write_text(json.dumps(data,indent=2))
print(data)
