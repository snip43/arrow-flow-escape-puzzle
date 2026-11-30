"""Preserve the last synthetic test profile before a fresh campaign on ArrowFlow1F1."""
import argparse
import hashlib
import json
from pathlib import Path
import time

from android_stage_1f_1 import Emulator, PACKAGE


def archive(device, directory):
    directory.mkdir(parents=True, exist_ok=True)
    prefix = f'acceptance_backup_{time.time_ns()}'
    device.shell('am', 'force-stop', PACKAGE)
    folders = device.shell('run-as', PACKAGE, 'ls', 'files').split()
    manifest = {}

    def digests(folder):
        result = {}
        for filename in device.shell('run-as', PACKAGE, 'ls', folder).split():
            if filename.endswith('.json'):
                data = device.raw('exec-out', 'run-as', PACKAGE, 'cat', folder + '/' + filename)
                result[filename] = hashlib.sha256(data).hexdigest()
        return result

    for name in ('arrow_flow', 'preferences', 'rush'):
        if name not in folders:
            continue
        source = 'files/' + name
        backup = 'files/' + prefix + '_' + name
        files = digests(source)
        device.shell('run-as', PACKAGE, 'mv', source, backup)
        if digests(backup) != files:
            raise RuntimeError('QA profile verification failed for ' + backup)
        manifest[backup] = files
    (directory / (prefix + '.json')).write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--adb', required=True)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--server-port', required=True, type=int)
    parser.add_argument('--manifest-dir', required=True, type=Path)
    args = parser.parse_args()
    archive(Emulator(args.adb, args.serial, args.server_port), args.manifest_dir)
