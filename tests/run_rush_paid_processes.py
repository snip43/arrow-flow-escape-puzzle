"""Kill the owner of a paid Rush attempt on the actual filesystem."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import time
import uuid

def run(engine,project,fixture,out,expanded=False,shared=False):
    assert not engine.name.lower().endswith("_console.exe")
    out.mkdir(parents=True,exist_ok=False)
    results=[]
    items=("hint","portal","eraser") if shared else (("reverse","ghost","pulse") if expanded else ("freeze","slow","shield"))
    for item in items:
        boundaries=("before","renamed","activated","torn-clock","clock","exit-before","exit-renamed","exit-presented")
        if expanded or shared:
            boundaries+=("victory-before","victory-renamed","victory-presented")
        if shared and item in ("portal","eraser"):
            boundaries+=("terminal-before","terminal-renamed","terminal-presented")
        for boundary in boundaries:
            case=out/(item+"-"+boundary)
            case.mkdir()
            shutil.copyfile(fixture,case/"legacy.json")
            ident="af_test_"+uuid.uuid4().hex
            def command(phase):
                return [str(engine),"--headless","--path",str(project),"--script","res://tests/rush_paid_process.gd",
                        "--",phase,ident,item,boundary,str(case)]
            def once(phase):
                proc=subprocess.run(command(phase),capture_output=True,timeout=40)
                log=proc.stdout+proc.stderr
                with (case/(phase+".log")).open("ab") as f:f.write(log)
                assert proc.returncode==0 and b"SCRIPT ERROR" not in log,(case,phase,log)
                return json.loads(next(row for row in log.splitlines() if row.startswith(b"{")))
            seed=once("seed")
            with (case/"writer.log").open("wb") as log:
                p=subprocess.Popen(command("write"),stdout=log,stderr=log)
                try:
                    end=time.monotonic()+35
                    while time.monotonic()<end and p.poll() is None:
                        ready=case/"ready"
                        if ready.exists() and ready.read_text()==str(p.pid):break
                        time.sleep(.04)
                    else:raise RuntimeError(str(case)+" did not reach termination boundary")
                    contender=once("compete")
                    p.kill()
                    assert p.wait(10)!=0
                finally:
                    if p.poll() is None:
                        p.kill()
                        p.wait(10)
            first,again=once("read"),once("read")
            assert first["hashes"]==again["hashes"] and first["pid"]!=again["pid"]
            results.append(dict(item=item,boundary=boundary,writer=p.pid,kill=p.returncode,seed=seed,compete=contender,first=first,again=again))
            (out/"results.json").write_text(json.dumps(results,indent=2)+"\n")
    print(len(results),"forced terminations passed")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--expanded",action="store_true")
    p.add_argument("--shared",action="store_true")
    for name in ("engine","project","fixture","out"):p.add_argument(name,type=Path)
    args=p.parse_args()
    run(*(v.resolve() for v in (args.engine,args.project,args.fixture,args.out)),expanded=args.expanded,shared=args.shared)
