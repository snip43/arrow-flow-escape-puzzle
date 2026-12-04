"""Preserve the dedicated emulator's original profile and prove an in-place Night 04 upgrade."""
import argparse
import base64
import hashlib
import io
import json
import tarfile
from pathlib import Path, PurePosixPath

from android_stage_1f_1 import Emulator, PACKAGE
from archive_android_qa_profile import archive

FOLDERS = ('files/arrow_flow', 'files/preferences', 'files/rush')
NIGHT04 = 'afb2dd6d6aaeeb555bac077a4d81439893a2e407ecf49f630d64101615d25527'


def slots(raw):
    result = {}
    with tarfile.open(fileobj=io.BytesIO(raw)) as bundle:
        for entry in bundle:
            path = PurePosixPath(entry.name)
            assert not path.is_absolute() and '..' not in path.parts
            assert entry.name.rstrip('/') in FOLDERS or str(path.parent) in FOLDERS
            assert entry.isdir() or entry.isfile()
            if entry.isfile():
                assert entry.name not in result
                result[entry.name] = hashlib.sha256(bundle.extractfile(entry).read()).hexdigest()
    assert all(any(name.startswith(folder + '/') for name in result) for folder in FOLDERS)
    return result


def installed(d):
    package_path = d.shell('pm', 'path', PACKAGE)
    assert package_path.startswith('package:/data/app/') and package_path.endswith('/base.apk')
    return d.shell('sha256sum', package_path[8:]).split()[0]


def snapshot(d):
    return d.raw('exec-out', 'run-as', PACKAGE, 'tar', '-cf', '-', *FOLDERS)


def run(args):
    d = Emulator(str(args.adb), '127.0.0.1:5595', 5047)
    assert d.shell('getprop', 'ro.boot.qemu.avd_name') == 'ArrowFlow1F1'
    assert d.shell('getprop', 'ro.boot.qemu') == '1'
    candidate = hashlib.sha256(args.apk.read_bytes()).hexdigest()
    args.output.mkdir(parents=True, exist_ok=True)
    backup = args.output / 'before.tar'
    record = args.output / 'original.json'
    d.shell('am', 'force-stop', PACKAGE)
    if args.action == 'upgrade':
        before = snapshot(d)
        original = slots(before)
        with backup.open('xb') as file:
            file.write(before)
        mode = d.shell('settings', 'get', 'global', 'airplane_mode_on')
        assert mode in ('0', '1')
        record.write_text(json.dumps(dict(files=original, airplane=mode, previous=installed(d)), indent=2))
        baseline = Path('build/night04/arrow-flow-night04-final.apk')
        assert hashlib.sha256(baseline.read_bytes()).hexdigest() == NIGHT04
        assert 'Success' in d.run('install', '-r', str(baseline.resolve()))
        assert installed(d) == NIGHT04 and slots(snapshot(d)) == original
        assert 'Success' in d.run('install', '-r', str(args.apk.resolve()))
        assert installed(d) == candidate and slots(snapshot(d)) == original
        output = dict(previous=NIGHT04, installed=candidate, original=original, after=slots(snapshot(d)))
        (args.output / 'upgrade.json').write_text(json.dumps(output, indent=2))
        d.shell('cmd', 'connectivity', 'airplane-mode', 'enable')
        archive(d, args.output / 'after-upgrade-archive')
    else:
        state = json.loads(record.read_bytes())
        before = backup.read_bytes()
        assert installed(d) == candidate and slots(before) == state['files']
        archive(d, args.output / 'after-tests-archive')
        d.raw('shell', '-T', 'run-as', PACKAGE, 'sh', '-c', "'base64 -d | tar -xf -'",
              data=base64.b64encode(before) + b'\n')
        restored = slots(snapshot(d))
        assert restored == state['files']
        d.shell('cmd', 'connectivity', 'airplane-mode', 'enable' if state['airplane'] == '1' else 'disable')
        assert d.shell('settings', 'get', 'global', 'airplane_mode_on') == state['airplane']
        (args.output / 'restored.json').write_text(json.dumps(dict(installed=candidate, files=restored), indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('upgrade', 'restore'))
    for key in ('adb', 'apk', 'output'):
        parser.add_argument('--' + key, required=True, type=Path)
    run(parser.parse_args())
