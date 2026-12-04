"""Run on the disposable portrait AVD used by the accepted Android suite."""
import argparse
import json
import tempfile
import time
from pathlib import Path

import android_stage_1f_1 as base

SHOTS = base.ROOT / "docs/screenshots/stage_1e_3a"
ROWS = (516, 656, 796)


class Device(base.Emulator):
    def shell(self, *args):
        if args == ("am", "start", "-W", "-n", base.ACTIVITY):
            # Match a tap on the launcher icon, including its task flags.
            args = ("am", "start", "-W", "-a", "android.intent.action.MAIN", "-c",
                    "android.intent.category.LAUNCHER", "-f", "0x10200000", "-n", base.ACTIVITY)
        out = super().shell(*args)
        if args == ("input", "keyevent", "3"):
            def on_home():
                activities = self.run("shell", "dumpsys", "activity", "activities")
                return any("topResumedActivity=" in line and "launcher" in line.lower()
                           for line in activities.splitlines())
            base.wait_for(on_home, "Android launcher did not come to the foreground")
        return out


def settings_run(e):
    rows = getattr(e,"switch_rows",ROWS)
    def capture(name):
        SHOTS.mkdir(parents=True, exist_ok=True)
        (SHOTS / (name + ".png")).write_bytes(e.frame())

    def switches():
        pixels = e.game_pixels()
        return [pixels[(y * 720 + 551) * 4 + 1] > 125 for y in rows]

    def saved():
        slots = e.shell("run-as", base.PACKAGE, "ls", "files/preferences").split()
        records = [json.loads(e.run("exec-out", "run-as", base.PACKAGE, "cat", "files/preferences/" + name))
                   for name in slots if name in ("settings_0.json","settings_1.json")]
        return max(records, key=lambda record: record["revision"])

    e.shell("settings", "put", "secure", "immersive_mode_confirmations", "confirmed")
    e.shell("input", "keyevent", "KEYCODE_WAKEUP")
    e.shell("wm", "dismiss-keyguard")
    first_pid = e.launch()
    def menu_ready():
        if hasattr(e, "control_points"):
            return e.mark(e.game_pixels(1280))
        pixels = e.game_pixels(1080)
        return pixels[(1048 * 720 + 100) * 4 + 1] > 150

    base.wait_for(menu_ready, "Main menu did not finish loading")
    capture("01_menu")
    e.tap_control("menu_settings", 120, 79)
    base.wait_for(lambda: switches() == [False, True, True], "Default switches not visible")
    capture("02_settings")
    for y in rows:
        e.tap(605, y)
    base.wait_for(lambda: switches() == [True, False, False], "Toggles did not update")
    record = saved()
    base.require(record["values"] == dict(music=True, sfx=False, vibration=False), "Preferences on disk")
    e.shell("input", "keyevent", "3")
    base.require(e.launch() == first_pid, "Resume used a different process")
    base.wait_for(lambda: switches() == [True, False, False], "Resume settings")
    e.shell("am", "force-stop", base.PACKAGE)
    base.require(e.launch() != first_pid, "Expected a fresh game process")
    base.wait_for(menu_ready, "Menu after restart")
    e.tap_control("menu_settings", 120, 79)
    base.wait_for(lambda: switches() == [True, False, False], "Cold launch did not restore switches")
    base.require(saved() == record, "Cold launch wrote preferences")
    capture("03_reopened_after_restart")
    for y in rows:
        e.tap(605, y)
    e.shell("input", "keyevent", "4")
    time.sleep(1)
    e.tap_control("continue_menu", 360, 1048)
    e.move(1, "B")
    def attempt_pixels():
        pixels=e.game_pixels()
        if hasattr(e,"control_points"):
            # Closing Settings focuses the header gear. Compare every other
            # header pixel and the complete playfield counter and arrow area.
            return (b"".join(pixels[(y*720+126)*4:(y+1)*720*4] for y in range(125))+
                    pixels[125*720*4:])
        return pixels
    before = attempt_pixels()
    capture("04_gameplay_access")
    e.tap_control("board_settings", 215, 1197)
    base.wait_for(lambda: switches() == [False, True, True], "Settings from game")
    e.tap_control("settings_back", 360, 1197)
    base.wait_for(lambda: attempt_pixels() == before, "Returning lost partial board")
    e.shell("input", "keyevent", "4")
    time.sleep(1)
    print("PASS Android menu, toggles, background, cold restart and partial attempt", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--serial", required=True)
    parser.add_argument("--server-port", type=int, default=5037)
    parser.add_argument("--legacy", action="store_true")
    args = parser.parse_args()
    emulator = Device(args.adb, args.serial, args.server_port)
    base.require(not emulator.shell("pm", "list", "packages", "-u", base.PACKAGE), "Fresh AVD required")
    base.require("Success" in emulator.run("install", str(base.ROOT / "build/android/arrow-flow-debug.apk")), "Install")
    settings_run(emulator)
    if args.legacy:
        emulator.shell("am", "force-stop", base.PACKAGE)
        with tempfile.TemporaryDirectory(prefix="arrowflow-legacy-shots-") as folder:
            base.SHOTS = Path(folder)
            emulator.test_game()
