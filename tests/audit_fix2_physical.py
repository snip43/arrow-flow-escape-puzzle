"""Read the local Huawei evidence and verify the FIX2 acceptance matrix offline."""
import argparse
import hashlib
import json
import re
from pathlib import Path

from PIL import Image

from audit_fix1_physical import audit_lifecycle, load
from android_fix2_physical import ITEMS, NIGHT04
from android_fix1_physical import manifest


EXPECTED = "e1e3ae34f8397b92171d882d9d332e7a45b771b8ddfd8a0a2b204b82f210db4e"
APK = Path("build/stage2/completion/release/arrow-flow-neon-2i-fix2.apk")


def checksum(path):
    with path.open("rb") as src:
        return hashlib.file_digest(src, "sha256").hexdigest()


def audit(local):
    root = local/"diagnostics"
    assert checksum(APK) == load(root/"upgrade.json")["installed_sha256"] == EXPECTED
    paid = {}
    receipts = set()
    for item in ITEMS:
        paid[item] = []
        for n in (1, 2):
            folder = root/f"paid-{item}-{n}"
            row = load(folder/"result.json")
            assert row["item"] == item and row["trial"] == n
            assert re.fullmatch("[0-9a-f]{64}", row["receipt"]) and row["receipt"] not in receipts
            receipts.add(row["receipt"])
            assert row["one_debit"] and row["wallet_unchanged"] and row["snapshot_identical"]
            assert row["resumed_tick"] > row["stopped_tick"] and row["new_pid"] != row["old_pid"]
            for prefix, key in (("old","retired_marker"),("new","current_marker")):
                assert re.fullmatch(row[prefix+"_pid"] + "-[0-9a-f]{32}", row[key])
            assert row["rendered"]["arrow_mask_overlap"] > .94
            assert (row["rendered"]["patrol_pixels"] == 0) == (item == "pulse")
            log = (folder/"lifecycle.log").read_text(encoding="utf8")
            assert "am_crash:" not in log and "am_anr:" not in log
            for p in (row["old_pid"], row["new_pid"]):
                assert sum(len(line.split())>2 and line.split()[2]==p and "OnGodotMainLoopStarted" in line
                           for line in log.splitlines()) == 1
            for suffix in ("", "-committed"):
                with Image.open(local/"screenshots"/(folder.name+suffix+".png")) as im:
                    assert im.format=="PNG" and im.size==(1276,2848)
                    im.verify()
            paid[item].append([row["old_pid"], row["new_pid"], row["stopped_tick"], row["resumed_tick"]])
    shop = load(root/"purchase.json")
    classic = load(root/"classic-paid.json")
    extra = load(root/"continue.json")
    dual = load(root/"dual-upgrade.json")
    legacy = load(root/"legacy-busy.json")
    assert shop["coins_delta"] == -30 and shop["stock_delta"] == 1 and shop["cold_preserved"]
    assert classic["wallet_and_stock_identical"] and classic["target_preserved"] and classic["visible_hint_pixels"]>25
    assert extra["cold_save_identical"] and extra["cost"] == 75 and extra["lives"] == 1
    assert dual["old"] == NIGHT04 and dual["new"] == EXPECTED and dual["classic_restored"] and dual["rush_restored"]
    assert dual["stock_and_wallet_identical"] and dual["old_pid"] != dual["new_pid"]
    assert legacy["held_while_pid_occupied"] and legacy["automatic_reap_after_exit"]
    lifecycle = {}
    def collect(case, passed, **data):
        lifecycle[case] = dict(passed=bool(passed), **data)
    audit_lifecycle(root, collect)
    assert all(result["passed"] for result in lifecycle.values()), lifecycle
    restored = load(root/"restore.json")
    assert restored["installed_sha256"] == EXPECTED and restored["byte_identical"] and restored["phone_scratch_removed"]
    assert restored["manifest_sha256"] == load(root/"upgrade.json")["manifest_sha256"]
    roots = load(local/"roots.json")
    assert manifest((local/"original.tar").read_bytes(), roots) == load(local/"manifest.json")
    return dict(status="PASS", apk=EXPECTED, paid=paid, readings=["old_pid","new_pid","stopped_tick","resumed_tick"],
                shop=shop, classic=classic, paid_continue=extra, dual_upgrade=dual, legacy_lock=legacy,
                lifecycle=lifecycle, restored_files=restored["files"], restored_manifest=restored["manifest_sha256"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("local", type=Path)
    args = parser.parse_args()
    assert __debug__
    print(json.dumps(audit(args.local), indent=2))
