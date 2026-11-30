"""Check one complete Android acceptance directory against its tested APK."""
import argparse
import hashlib
import json
import struct
from collections import Counter
from pathlib import Path


def audit(directory, apk):
    result = json.loads((directory / 'outcome.json').read_text())
    with apk.open('rb') as file:
        digest = hashlib.file_digest(file, 'sha256').hexdigest()
    rows = [json.loads(line) for line in (directory / 'matrix.jsonl').read_text().splitlines()]
    assert result == {'apk': digest, 'failed': False}, result
    assert all(row['result'] in ('PASS', 'OBSERVED') for row in rows)
    phases = {row['case'] for row in rows if row['case'].startswith('phase-')}
    expected = {'campaign', 'replace', 'configuration', 'stress', 'recording', 'original-recreation', 'legacy'}
    assert phases == {'phase-' + name for name in expected}
    replacements = [row for row in rows if row['case'] == 'replace']
    regular = [row for row in replacements if isinstance(row['n'], int)]
    paid = [row for row in replacements if isinstance(row['n'], str)]
    assert [row['n'] for row in regular] == list(range(30))
    assert Counter(row['n'] for row in paid) == {'paid-hint': 1, 'paid-continue': 1}
    assert sum(row['recording'] for row in regular) == 15
    modes = Counter(row['mode'] for row in regular)
    assert set(modes) == {'menu', 'classic', 'rush', 'menu-settings', 'classic-settings', 'rush-settings', 'classic-moving', 'rush-moving'}
    for row in replacements:
        assert row['replacement_activities'] and row['old_activity'] not in row['replacement_activities']
        evidence = directory / ('replace-' + str(row['n']))
        events = (evidence / 'events.txt').read_text()
        assert 'wm_on_create_called' in events and 'wm_on_destroy_called' in events
        if row in paid:
            assert (evidence / 'interactive.png').read_bytes().startswith(b'\x89PNG')
            assert any(path.startswith('arrow_flow/') for path in row['profiles'])
    counts = Counter(row['case'] for row in rows)
    assert counts['cold'] == 20 and counts['home'] == 30
    for mode in ('classic', 'rush'):
        clip = (directory / (mode + '-replacement.mp4')).read_bytes()
        assert clip[4:8] == b'ftyp' and b'moov' in clip
    screens = {}
    for name in ('10_android_main', '11_android_hub', '12_android_levels_locked', '13_android_tutorial',
                 '14_android_patrol_hit', '15_android_victory', '16_android_cold_unlock',
                 '17_android_replay', '18_android_classic'):
        png = (directory / 'screens' / (name + '.png')).read_bytes()
        assert png[:8] == b'\x89PNG\r\n\x1a\n' and struct.unpack('>II', png[16:24]) == (720, 1280)
        screens[name] = hashlib.sha256(png).hexdigest()
    return dict(apk_sha256=digest, phases=sorted(expected), recreation=len(regular), recording=15,
                modes=dict(modes), paid=[row['n'] for row in paid], cold=counts['cold'], home=counts['home'],
                screenshots_sha256=screens)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('apk', type=Path)
    args = parser.parse_args()
    print(json.dumps(audit(args.directory, args.apk), indent=2))
