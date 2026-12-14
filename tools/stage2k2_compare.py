"""Compare the accepted 2K measurements with a fresh stage2k2_catalog.gd run."""
import csv
import hashlib
import json
from pathlib import Path

from stage2k1_compare import extras
from stage2k_metrics import summarize

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "docs/diagnostics/stage2/2k-2"


def load(stage):
    boards = json.loads((ROOT / "build" / stage / "measured.json").read_text(encoding="utf8"))
    rows = summarize(boards)
    for b, row in zip(boards, rows):
        row.update(extras(b["paths"], b["graph"]["solution"], row))
    return boards, rows


def compare():
    old, baseline = load("stage2k")
    new, current = load("stage2k-2")
    signatures = {b["signature"]: i for i, b in enumerate(old)}
    seen = set()
    result = []
    for i, (x, y, a, b) in enumerate(zip(old, new, baseline, current)):
        sig = hashlib.sha256(y["signature"].encode()).hexdigest()
        if sig in seen or signatures.get(sig, i) != i:
            raise ValueError(("D4 collision", i))
        seen.add(sig)
        if (sig == x["signature"]) != (x["paths"] == y["paths"]):
            raise ValueError(("unexpected symmetry", i))
        for field in ["width", "height", "arrows", "fill_pct", "phase", "phase2", "body", "radius"]:
            if a.get(field) != b.get(field):
                raise ValueError((i, field))
        changes = sum(x["paths"][k] != p for k, p in y["paths"].items())
        entry = dict(mode=a["mode"], level=a["level"], changed_paths=changes,
                     width=a["width"], height=a["height"], arrows=a["arrows"], fill_pct=a["fill_pct"])
        for field in ("tier initial initial_pct depth edges widest_wave choices_avg forced_pct forced_run "
                      "near_initial near_pct near_first_pct near_run joins directions shapes topology lap_s "
                      "serial_s parallel_s idle_serial_s idle_parallel_s peak safe_pct min_best_s").split():
            for version, data in enumerate([a, b], 1):
                entry[f"{field}_v{version}"] = data.get(field, "")
        entry["refined_s_v2"] = round(min(y["windows"].values()), 5) if i >= 100 else ""
        result.append(entry)
    DEST.mkdir(exist_ok=True, parents=True)
    with (DEST/"comparison.csv").open("w", encoding="utf8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(result[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(result)


if __name__ == "__main__":
    compare()
