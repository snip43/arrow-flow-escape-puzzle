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
    parser.add_argument('--accepted-count', type=int, choices=(3,20), default=3)
    parser.add_argument('--prepared-legacy', action='store_true',
                        help='Resume with the dedicated AVD already at the old 3/3 menu.')
    args = parser.parse_args()
    device = q.Campaign(args.adb, args.serial, args.server_port)
    out = args.output
    out.mkdir(parents=True, exist_ok=False)
    previous = installed(device)
    old = args.accepted_count
    total, accepted_hash = {
        3: (20, '95ec04ceb834cc9d5e41b0d914b31419bb38c00bedb5540645846db5b72ce419'),
        20: (100, '7e32cd07db08319609cb8206cb762547b654e0fdbe7f517d33ca5f5eaf86b66a'),
    }[old]
    assert previous == accepted_hash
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
        assert device.progress()==[f'perimeter_{i:02}' for i in range(1,old+1)]
        device.menu_ready()
    else:
        archive(device, out/'qa-backups')
        prefix(old)
        device.launch()
        device.menu_ready()
    device.hub()
    shot(f'android-old-{old}-of-{old}')
    before = profiles(device)
    assert 'Success' in device.run('install','-r',str(args.apk))
    assert installed(device)==hashlib.sha256(args.apk.read_bytes()).hexdigest()
    device.launch()
    device.menu_ready()
    device.hub()
    shot(f'android-hub-{old}-of-{total}')
    assert profiles(device)==before
    device.press(360,1048)
    device.screen(device.patrol,'Migrated profile opens next patrol')
    shot(f'android-board-{old+1:02}')
    assert profiles(device)==before
    archive(device,out/'qa-backups')
    prefix(total-1)
    device.launch()
    device.menu_ready()
    device.hub()
    device.press(360,1048)
    device.screen(device.patrol,'Last patrol in expanded catalog')
    shot(f'android-board-{total}')
    assert len(device.progress())==total-1
    (out/'upgrade.json').write_text(json.dumps(dict(previous=previous,apk=installed(device),legacy_slot_hashes=before,
        equal_after_update=True,old_prefix=old,late_prefix=total-1,device='ArrowFlow1F1 API 34'),indent=2)+'\n')

if __name__=='__main__':
    main()
