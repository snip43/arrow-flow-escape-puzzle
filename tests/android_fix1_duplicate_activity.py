"""Ask Android to allocate a second game Activity in a freshly started process."""
import argparse
import hashlib
import json
from pathlib import Path

from android_neon_target import NeonTarget
from android_stage_1f_1 import ACTIVITY, PACKAGE, wait_for


def run(args):
    d = NeonTarget(str(args.adb), '127.0.0.1:5595', 5047)
    assert d.shell('getprop', 'ro.boot.qemu.avd_name') == 'ArrowFlow1F1'
    pkg = d.shell('pm', 'path', PACKAGE).removeprefix('package:')
    digest = hashlib.sha256(args.apk.read_bytes()).hexdigest()
    assert d.shell('sha256sum', pkg).split()[0] == digest
    args.output.mkdir(parents=True, exist_ok=False)
    since = d.shell('date', '+%m-%d\\ %H:%M:%S.%3N')
    pid = d.cold()
    # MULTIPLE_TASK with NEW_TASK is the Android contract for a second
    # singleInstancePerTask root. Neither task is cleared by this request.
    d.shell('am', 'start', '-W', '-n', ACTIVITY, '-a', 'android.intent.action.MAIN',
            '-c', 'android.intent.category.LAUNCHER', '-f', '0x18000000')

    def host():
        return d.run('logcat', '-d', '-T', since, 'ArrowFlowHost:I', 'Godot:V', 'godot:V', '*:S')

    wait_for(lambda: 'Closing duplicate Activity while engine owner is live' in host(), 'Duplicate onCreate')
    d.menu_ready()
    d.press(620, 1190)
    d.screen(d.settings_switches, 'Settings accepted touch in original engine')
    d.shell('input', 'keyevent', '4')
    d.menu_ready()
    assert d.pid() == pid
    events = d.run('logcat', '-b', 'events', '-d', '-T', since)
    relevant = [line for line in events.splitlines() if PACKAGE in line or
                ('GodotApp' in line and len(line.split()) > 3 and line.split()[2] == pid)]
    (args.output / 'events.txt').write_text('\n'.join(relevant))
    engine = host()
    (args.output / 'engine.txt').write_text(engine)
    tokens = {line.split('[', 1)[1].split(',')[0] for line in relevant
              if 'wm_on_create_called' in line and line.split()[2] == pid and 'GodotApp,' in line}
    assert len(tokens) == 2
    assert len([line for line in relevant if 'am_proc_start' in line and ',' + PACKAGE + ',' in line]) == 1
    assert not any(('am_crash' in line or 'am_anr' in line) for line in relevant)
    assert 'Replacing retired Godot process' not in engine
    lines = [line for line in engine.splitlines() if len(line.split()) > 3 and line.split()[2] == pid]
    for marker in ('Claiming native engine', 'Godot Engine v4.', 'OnGodotMainLoopStarted'):
        assert sum(marker in line for line in lines) == 1
    (args.output / 'interactive.png').write_bytes(d.frame())
    (args.output / 'result.json').write_text(json.dumps(dict(apk=digest, pid=pid, activity_tokens=sorted(tokens)), indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ('apk', 'adb', 'output'):
        parser.add_argument('--' + arg, required=True, type=Path)
    run(parser.parse_args())
