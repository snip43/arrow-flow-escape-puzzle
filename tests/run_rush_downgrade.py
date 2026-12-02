"""Replay an actual v6 kill fixture through the released v5 game and then v6."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import uuid
import zipfile

BASE = "3666a9d48643556e6f27706468f9eb9e45cf307b"

def run(engine, proof, output, expanded=False, current=None, shared=False):
    output.mkdir(parents=True, exist_ok=False)
    project = output / "previous"
    archive = output / "previous.zip"
    previous = "c28e84d3381151b11e41ea16f7317c5778d33b85" if expanded else BASE
    if shared: previous="b6f90be139083bf5241e0564692e501321d281e9"
    subprocess.run(["git","archive","-o",str(archive),previous,"game","audio","ui","scenes","levels","tests","project.godot","default_bus_layout.tres"],check=True)
    with zipfile.ZipFile(archive) as bundle:
        bundle.extractall(project)
    shutil.copyfile("tests/rush_downgrade_reader.gd",project/"tests/rush_downgrade_reader.gd")
    data = output / "data"
    ident = "af_test_" + uuid.uuid4().hex
    item = "eraser" if shared else ("reverse" if expanded else "freeze")
    row = next(r for r in json.loads((proof/"results.json").read_bytes()) if r["item"]==item and r["boundary"]=="clock")
    case = proof/(item+"-clock")
    # Godot's app data path must come from the same project settings on both builds.
    project_name = next(l.split('"')[1] for l in Path("project.godot").read_text().splitlines() if l.startswith("config/name="))
    profile = data/"Godot"/"app_userdata"/project_name.replace(":","-")/ident
    profile.mkdir(parents=True)
    hashes = row["first"]["hashes"]
    for name, digest in hashes.items():
        source = case / ("read-%d-%s" % (row["first"]["pid"],name))
        assert hashlib.sha256(source.read_bytes()).hexdigest()==digest
        shutil.copyfile(source, profile/name)
    def snapshot():
        return {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in profile.iterdir() if p.is_file()}
    def engine_run(name, folder, args):
        result = subprocess.run([str(engine),"--headless","--path",str(folder),*args],env=dict(os.environ,APPDATA=str(data)),capture_output=True,timeout=90)
        log = result.stdout+result.stderr
        (output/(name+".log")).write_bytes(log)
        assert result.returncode==0 and b"SCRIPT ERROR" not in log,(name,log)
    engine_run("import",project,["--editor","--import"])
    phases=("old7","read8") if shared else (("old6","read7") if expanded else ("old","read"))
    for phase, folder in zip(phases,(project,current or Path.cwd())):
        engine_run(phase,folder,["--script","res://tests/rush_downgrade_reader.gd","--",ident,phase])
        assert snapshot()==hashes
    (output/"verified.json").write_text(json.dumps(hashes,indent=2)+"\n")

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--expanded",action="store_true")
    parser.add_argument("--shared",action="store_true")
    parser.add_argument("--current",type=Path)
    for key in ("engine","proof","output"):
        parser.add_argument(key,type=Path)
    args=parser.parse_args()
    run(args.engine.resolve(),args.proof.resolve(),args.output.resolve(),args.expanded,args.current,args.shared)
