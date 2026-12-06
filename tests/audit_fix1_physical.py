"""Audit original LMR-LX9 evidence offline. A partial matrix exits with status 1."""
import hashlib
import json
import statistics
import sys
from pathlib import Path
from PIL import Image

EVIDENCE=Path("build/stage2/completion/physical-fix1/evidence")
ROOT=EVIDENCE/"diagnostics"
SHOTS=EVIDENCE/"screenshots"
EXPECTED="53a07b3e10bef52563650e7b3cde6567e04e54e12cdf85e15dd8d53c6174a2b2"


def load(path):
    return json.loads(path.read_bytes())


def audit_lifecycle(root, record):
    for name,amount in (("cold",20),("home-continuous",30)):
        rows=[load(f) for f in sorted((root/name).glob("[0-9][0-9].json"))]
        pids=[r["pid"] for r in rows]
        lines=(root/(name+"-system")/"lifecycle.log").read_text(encoding="utf8").splitlines()
        valid=[r["n"] for r in rows]==list(range(1,amount+1)) and all(r["settings_and_back"] for r in rows)
        if name=="cold":
            for p in pids:
                for marker in ("Godot Engine v4.","Claiming native engine","OnGodotMainLoopStarted"):
                    valid &= sum(s.split()[2]==p and marker in s for s in lines)==1
            valid &= all("LaunchState: COLD" in r["launch"] for r in rows) and len(set(pids))==amount
        else:
            valid &= len(set(pids))==1 and sum("wm_on_stop_called" in s and pids[0]==s.split()[2] for s in lines)==amount
            valid &= sum("wm_on_resume_called" in s and pids[0]==s.split()[2] for s in lines)==amount
        valid &= not any("am_crash:" in s or "am_anr:" in s for s in lines)
        bounds=[r["menu_upper_s"] for r in rows]
        record(name,valid,cases=len(rows),menu_upper_s_min=min(bounds),menu_upper_s_median=statistics.median(bounds),menu_upper_s_max=max(bounds))
    duplicate=load(root/"duplicate-live/result.json")
    record("duplicate",duplicate["pass"] and len(duplicate["tokens"])==2 and all(v==1 for v in duplicate["markers"].values()))
    sequences=[load(p) for p in (root/"orders").glob("*/result.json")]
    for order in ("activity-first","relay-first"):
        record(order,any(row["order"]==order and row["passed"] for row in sequences))
    for count in (30,60):
        trials=[]
        for folder in sorted(root.glob(f"series-{count}*")):
            files=sorted(folder.glob("*/result.json"))
            rows=[load(p) for p in files]
            good=all(row["passed"] and row["all_profile_slots_equal"] for row in rows)
            good &= [p.parent.name for p in files]==[f"{i:02}" for i in range(1,len(files)+1)]
            good &= all(a["pid"]==b["old_pid"] and set(a["new_tokens"]).intersection(b["old_tokens"])
                        for a,b in zip(rows,rows[1:]))
            for f,row in zip(files,rows):
                raw=(f.parent/"lifecycle.log").read_text(encoding="utf8").splitlines()
                good &= sum("am_proc_start" in s and ",com.romiqolab.arrowflow," in s for s in raw)==1
                good &= all(sum(s.split()[2]==row["pid"] and marker in s for s in raw)==1 for marker in row["native"])
                good &= all(any(s.split()[2]==row["old_pid"] and "wm_on_destroy_called" in s and "["+t+"," in s
                                for s in raw) for t in row["old_tokens"])
                good &= not any("am_anr:" in s or "am_crash:" in s for s in raw)
                if row["screen_record"]:
                    recording=load(f.parent/"recording.json")
                    good &= recording["size"]>2000 and len(recording["sha256"])==64
            trials.append(dict(folder=folder.name,completed=len(rows),uninterrupted=good and len(rows)==count))
        record("series-"+str(count),any(t["uninterrupted"] for t in trials),trials=trials)


def main():
    upgrade=load(ROOT/"upgrade.json")
    assert upgrade["installed_sha256"]==EXPECTED
    journal={}
    def record(key,passed,**values):
        journal[key]=dict(passed=bool(passed),**values)
    audit_lifecycle(ROOT, record)
    items={}
    for item in ("hint","portal","eraser","freeze","slow","shield","reverse","ghost","pulse"):
        p=ROOT/f"paid-{item}.json"
        if p.exists():
            r=load(p)
            items[item]={"activation":r["one_debit"] and r["unchanged_wallet"],"cold_restore":r["ordinary_cold_restore"]}
        else: items[item]={"activation":None,"cold_restore":None}
    record("rush-items",all(r["activation"] and r["cold_restore"] for r in items.values()),items=items)
    def result(file):
        path=ROOT/file
        return load(path) if path.exists() else {}
    shop=result("purchase.json")
    classic=result("classic-paid.json")
    zoom=result("zoom.json")
    record("shop",shop.get("coins_delta")==-30 and shop.get("stock_delta")==1 and shop.get("cold_preserved"))
    record("classic-paid",classic.get("wallet_and_stock_identical") and classic.get("target_preserved")
           and classic.get("old_pid")!=classic.get("new_pid") and classic.get("visible_hint_pixels",0)>25)
    record("pinch-and-toolbar",zoom.get("two_pointer_contacts") and zoom.get("board_changed_pixels",0)>1100
           and zoom.get("toolbar_changed_pixels",1000)<120)
    for level in (55,75,100):
        perf=result(f"perf-{level}/metrics.json")
        motion=result(f"motion-{level}.json")
        record(f"rush-{level}",perf.get("level")==level and perf.get("presented",0)>60
               and perf.get("seconds",0)>4 and motion.get("matching_path_vertices",0)>0
               and (SHOTS/f"rush-{level}.png").exists(),fps=perf.get("fps"),p95_ms=perf.get("p95_ms"))
    required=("splash","home","light-home","light-settings","settings-ru","settings-en","settings-zh_CN",
              "shop","shop-purchased","album","sticker-detail","classic-levels","classic-board",
              "rush-hub","rush-levels","rush-board")
    record("main-screens",all((SHOTS/(name+".png")).exists() for name in required))
    language=result("touch-latency.json")
    zh=[s for s in language.get("samples",[]) if s["screen"]=="settings-zh-1"]
    record("languages",len(zh)==3 and all(result(f"language-{k}.json").get("locale")==k for k in ("ru","en","zh_CN")))
    record("vibrator-service",any("status: finished" in f.read_text(encoding="utf8") for f in ROOT.glob("vibration-*.log")))
    r=load(ROOT/"restore.json") if (ROOT/"restore.json").exists() else {}
    record("restoration",r.get("byte_identical") and r.get("manifest_sha256")==upgrade["manifest_sha256"] and r.get("extra_profile_directories")==[])
    pngs={}
    for p in sorted(SHOTS.glob("*.png")):
        with Image.open(p) as im:
            assert im.format=="PNG" and im.size==(1276,2848)
            im.verify()
        pngs[p.name]=hashlib.sha256(p.read_bytes()).hexdigest()
    (ROOT/"png-sha256.json").write_text(json.dumps(pngs,indent=2)+"\n")
    (ROOT/"audit.json").write_text(json.dumps(journal,indent=2)+"\n")
    return all(x["passed"] for x in journal.values())


if __name__=="__main__":
    if not (ROOT/"upgrade.json").is_file():
        sys.exit(f"Full audit requires the owner's local evidence directory: {EVIDENCE}")
    sys.exit(0 if main() else 1)
