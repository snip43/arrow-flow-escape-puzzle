"""Persist only game lifecycle, native engine and failure lines from a live USB log reader."""
import contextlib
import os
import subprocess
import threading
import time
from android_fix1_physical import PKG


@contextlib.contextmanager
def capture(dest):
    dest.mkdir(parents=True,exist_ok=True)
    opts=["-b","main","-b","events","-v","threadtime","-T","1","ArrowFlowHost:I","Godot:V","godot:V",
          "am_crash:I","am_anr:I","am_proc_start:I","am_proc_died:I","wm_on_create_called:I",
          "wm_on_destroy_called:I","wm_on_stop_called:I","wm_on_resume_called:I","*:S"]
    proc=subprocess.Popen([os.environ["ARROW_ADB"],"-s",os.environ["ARROW_USB_SERIAL"],"logcat",*opts],
                          stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
    def collect():
        with (dest/"lifecycle.log").open("x",encoding="utf8") as log:
            for raw in proc.stdout:
                line=raw.decode(errors="replace").rstrip()
                if (PKG in line or "com.godot.game.GodotApp" in line or "ArrowFlowHost:" in line
                    or any(tag in line for tag in ("Godot Engine v4.","OnCreate: GodotFragment","OnGodotMainLoopStarted"))):
                    log.write(line+"\n")
                    log.flush()
    thread=threading.Thread(target=collect)
    thread.start()
    try:
        time.sleep(.4)
        assert proc.poll() is None
        yield
    finally:
        proc.terminate()
        thread.join(5)
        proc.wait(timeout=5)
