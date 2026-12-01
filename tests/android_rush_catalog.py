"""Exercise legacy Rush slots and both ends of the catalog on the dedicated AVD."""
import argparse
import hashlib
import json
from pathlib import Path

import android_stage_1e_3b_2 as q
from android_stage_1e_3b_2_fix2 import installed, profiles
from archive_android_qa_profile import archive


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--adb', required=True)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--server-port', type=int, required=True)
    parser.add_argument('--apk', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--prepared-legacy', action='store_true',
                        help='Resume with the dedicated AVD already at the old 3/3 menu.')
    args = parser.parse_args()
    device = q.Campaign(args.adb, args.serial, args.server_port)
    out = args.output
    out.mkdir(parents=True, exist_ok=False)
    previous = installed(device)
    assert previous == '95ec04ceb834cc9d5e41b0d914b31419bb38c00bedb5540645846db5b72ce419'
    def prefix(count):
        device.shell('run-as',q.classic.PACKAGE,'mkdir','-p','files/rush')
        for revision in (count-1,count):
            record = dict(version=1, revision=revision, completed=[f'perimeter_{n:02}' for n in range(1,revision+1)])
            path = f'files/rush/progress_{(revision-1)%2}.json'
            device.raw('shell','run-as',q.classic.PACKAGE,'tee',path,data=json.dumps(record).encode())
    def shot(name):
        assert device.focused()
        (out/(name+'.png')).write_bytes(device.frame())
    if args.prepared_legacy:
        assert device.progress()==[f'perimeter_{i:02}' for i in range(1,4)]
        device.menu_ready()
    else:
        archive(device, out/'qa-backups')
        prefix(3)
        device.launch()
        device.menu_ready()
    device.hub()
    shot('android-old-3-of-3')
    before = profiles(device)
    assert 'Success' in device.run('install','-r',str(args.apk))
    assert installed(device)==hashlib.sha256(args.apk.read_bytes()).hexdigest()
    device.launch()
    device.menu_ready()
    device.hub()
    shot('android-hub-3-of-20')
    assert profiles(device)==before
    device.press(360,1048)
    device.screen(device.patrol,'Migrated profile opens fourth patrol')
    shot('android-board-04')
    assert profiles(device)==before
    archive(device,out/'qa-backups')
    prefix(19)
    device.launch()
    device.menu_ready()
    device.hub()
    device.press(360,1048)
    device.screen(device.patrol,'Last patrol on board twenty')
    shot('android-board-20')
    assert len(device.progress())==19
    (out/'upgrade.json').write_text(json.dumps(dict(previous=previous,apk=installed(device),legacy_slot_hashes=before,
        equal_after_update=True,late_prefix=19,device='ArrowFlow1F1 API 34'),indent=2)+'\n')

if __name__=='__main__':
    main()
