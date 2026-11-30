"""Exercise Rush through Android input and compare the installed app's own save slots."""
import argparse
import tempfile
from pathlib import Path

import android_stage_1f_1 as classic
import android_stage_1e_3a as settings

OUT = classic.ROOT / "docs/screenshots/stage_1e_3b_1"
RED = bytes.fromhex("ff625fff")
STRIDE = 720 * 4


def run(device, video=False):
    def hud():
        return device.game_pixels(182)[110 * STRIDE:]

    def patrol():
        field = device.game_pixels(1000)
        # The restored player arrow also flashes red. Sample only the track,
        # retaining the corner arcs and fins on the calibrated portrait AVD.
        for y in range(335, 977):
            bands = ((45, 675),) if y < 438 or y > 877 else ((45, 142), (578, 675))
            for left, right in bands:
                offset = field.find(RED, y * STRIDE + left * 4, y * STRIDE + right * 4)
                if offset != -1:
                    return offset
        return -1

    def classic_bytes():
        names = device.shell("run-as", classic.PACKAGE, "ls", "files").split()
        if "arrow_flow" not in names:
            return {}
        return {name: device.raw("exec-out", "run-as", classic.PACKAGE, "cat", classic.PROFILE + name)
                for name in device.shell("run-as", classic.PACKAGE, "ls", classic.PROFILE).split()}

    def menu_ready():
        pixels = device.game_pixels(1060)
        return pixels[(1048 * 720 + 100) * 4 + 1] > 150

    def capture(name):
        OUT.mkdir(parents=True, exist_ok=True)
        (OUT / name).write_bytes(device.frame())

    device.shell("settings", "put", "secure", "immersive_mode_confirmations", "confirmed")
    device.shell("input", "keyevent", "KEYCODE_WAKEUP")
    device.shell("wm", "dismiss-keyguard")
    pid = device.launch()
    classic.wait_for(menu_ready, "Classic Play did not load")
    before = classic_bytes()
    device.tap(125, 185)
    device.tap(360, 1048)  # Play in the Rush hub
    classic.wait_for(lambda: patrol() >= 0, "Rush patrol did not appear")
    full = hud()
    edge = patrol()
    classic.wait_for(lambda: patrol() not in (-1, edge), "Patrol did not move")
    capture("09_android_active.png")
    if video:
        remote = "/data/local/tmp/arrow-flow-rush-patrol.mp4"
        device.shell("screenrecord", "--size", "360x640", "--time-limit", "3", "--bit-rate", "500000", remote)
        try:
            clip = device.raw("exec-out", "cat", remote)
            classic.require(clip[4:8] == b"ftyp" and b"moov" in clip and len(clip) > 5000, "Android video")
            (OUT / "android_patrol.mp4").write_bytes(clip)
        finally:
            device.shell("rm", remote)
    device.tap(360, 1198)
    classic.wait_for(lambda: patrol() < 0, "Settings did not open")
    overlay = device.game_pixels()
    capture("10_android_settings.png")
    device.shell("input", "keyevent", "3")
    classic.require(device.launch() == pid, "Settings Home/resume changed PID")
    classic.wait_for(lambda: device.game_pixels() == overlay, "Settings not preserved after Home")
    device.shell("input", "keyevent", "4")
    classic.wait_for(lambda: patrol() >= 0 and hud() == full, "Back did not restore Rush")
    device.shell("input", "keyevent", "3")
    classic.require(device.launch() == pid, "Rush Home/resume changed PID")
    classic.wait_for(lambda: patrol() >= 0 and hud() == full, "Rush lost its board after Home")
    device.tap(177, 747)  # B is blocked by A.
    classic.wait_for(lambda: hud() != full, "Blocked tap cost no life")
    one_lost = hud()
    device.tap(177, 747)
    classic.wait_for(lambda: hud() != one_lost, "Second blocked tap cost no life")
    two_lost = hud()
    device.tap(177, 747)
    classic.wait_for(lambda: hud() != two_lost, "Third blocked tap did not cause defeat")
    stopped = patrol()
    classic.require(stopped >= 0 and stopped == patrol(), "Defeat patrol must freeze")
    device.tap(603, 1198)
    classic.wait_for(lambda: hud() == full and patrol() >= 0, "Free restart did not reset lives/progress")
    # A is logically clear. Compare both HUD counters with the one-life reference.
    # Android input delivery can lag on a software renderer, so try several
    # launch phases. Only the observed unmodified counters count as a collision.
    for delay in (0.45, 0.8, 0.1, 1.2, 0.65, 1.6, 0.3, 2.0, 0.0):
        device.shell("input", "tap", "603", "1198")
        device.shell("sleep", str(delay))
        device.tap(360, 560)
        classic.wait_for(lambda: hud() != full, "Clear arrow did not settle")
        if hud() == one_lost:
            capture("11_android_collision.png")
            print("PASS Android moving-arrow collision; launch delay", delay, flush=True)
            break
    else:
        raise RuntimeError("No moving-arrow collision observed")
    device.shell("input", "keyevent", "4")
    classic.wait_for(menu_ready, "Back did not open Rush hub")
    device.shell("input", "keyevent", "4")
    classic.wait_for(menu_ready, "Back did not open Classic menu")
    device.tap(125, 185)
    device.tap(360, 1048)  # Play in the Rush hub
    classic.wait_for(lambda: patrol() >= 0, "Could not re-enter Rush")
    device.shell("am", "force-stop", classic.PACKAGE)
    new_pid = device.launch()
    classic.require(pid != new_pid, "Expected cold start")
    classic.wait_for(menu_ready, "Cold start did not open Classic menu")
    classic.require(classic_bytes() == before, "Rush changed Classic save files")
    print("PASS Android Rush motion, Settings, Home twice, defeat, Restart, Back, cold start, Classic slots",
          pid, new_pid, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--server-port", type=int, default=5037)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--video", action="store_true")
    parser.add_argument("--legacy", action="store_true")
    args = parser.parse_args()
    device = settings.Device(args.adb, args.serial, args.server_port)
    classic.require(not device.shell("pm", "list", "packages", "-u", classic.PACKAGE), "Fresh QA AVD required")
    apk = classic.ROOT / "build/android/arrow-flow-debug.apk"
    classic.require("Success" in device.run("install", str(apk)), "APK install failed")
    run(device, args.video)
    if args.legacy:
        with tempfile.TemporaryDirectory(prefix="arrow-flow-legacy-") as temp:
            settings.SHOTS = classic.SHOTS = Path(temp)
            settings.settings_run(device)
            device.shell("am", "force-stop", classic.PACKAGE)
            device.test_game()
