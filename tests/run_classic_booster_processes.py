"""Terminate real Godot writers, compare two fresh recoveries to the pre-action profile."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import time
import uuid

def run(engine,project,out,hint_victory):
    if engine.name.lower().endswith("_console.exe"):
        raise ValueError("The engine PID, not its console launcher, must receive termination")
    fixture=Path(__file__).resolve().parents[1]/"docs/diagnostics/stage_1e_4a_2/fixtures/legacy-hint.json"
    out.mkdir(parents=True,exist_ok=False)
    results=[]
    modes=("hint-victory",) if hint_victory else ("partial","last")
    items={"partial":("hint","portal","eraser"),"last":("portal","eraser"),"hint-victory":("hint",)}
    for mode in modes:
        for item in items[mode]:
            for boundary in ("before","renamed","presenting","presented"):
                case=out/f"{mode}-{item}-{boundary}"
                case.mkdir()
                shutil.copyfile(fixture,case/"legacy-hint.json")
                profile="af_test_"+uuid.uuid4().hex
                def command(phase):
                    return [str(engine),"--headless","--path",str(project),"--script",
                            "res://tests/classic_booster_process.gd","--",phase,profile,item,boundary,str(case),mode]
                def read(phase):
                    p=subprocess.run(command(phase),capture_output=True,timeout=40)
                    logs=p.stdout+p.stderr
                    with (case/(phase+".log")).open("ab") as f: f.write(logs)
                    assert p.returncode==0 and b"SCRIPT ERROR" not in logs,(case,phase,logs)
                    return json.loads(next(x for x in p.stdout.splitlines() if x.startswith(b"{")))
                seed=read("seed")
                with (case/"writer.log").open("wb") as log:
                    process=subprocess.Popen(command("write"),stdout=log,stderr=log)
                    try:
                        deadline=time.monotonic()+40
                        marker=case/"ready"
                        while process.poll() is None and time.monotonic()<deadline:
                            if marker.exists() and marker.read_text()==str(process.pid): break
                            time.sleep(.05)
                        else: raise RuntimeError(f"No verified writer boundary: {case}")
                        process.kill()
                        assert process.wait(10)!=0
                    finally:
                        if process.poll() is None:
                            process.kill()
                            process.wait(10)
                first,second=read("read"),read("read")
                assert first["slots"]==second["slots"] and first["pid"]!=second["pid"]
                unchanged=boundary=="before" or (mode=="hint-victory" and boundary=="presenting")
                assert (seed["slots"]==first["slots"])==unchanged
                results.append(dict(mode=mode,item=item,boundary=boundary,writer=process.pid,
                                    termination=process.returncode,seed=seed,first=first,second=second))
                (out/"results.json").write_text(json.dumps(results,indent=2)+"\n")
    print(len(results),"actual process terminations passed")

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for key in ("engine","project","out"): parser.add_argument(key,type=Path)
    parser.add_argument("--hint-victory",action="store_true")
    args=parser.parse_args()
    run(args.engine.resolve(),args.project.resolve(),args.out.resolve(),args.hint_victory)
