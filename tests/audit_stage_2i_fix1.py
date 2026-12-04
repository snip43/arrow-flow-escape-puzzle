"""Verify the uninterrupted FIX1 series against per-case Android logs and the signed APK."""
import argparse
import hashlib
import json
from pathlib import Path

from audit_android_activity_gate import audit


def check_series(directory, count, digest):
    result = json.loads((directory / 'outcome.json').read_bytes())
    expected = {'apk': digest, 'failed': False}
    if count == 60:
        expected['continuous_stress'] = 60
    assert result == expected
    rows = [json.loads(line) for line in (directory / 'matrix.jsonl').read_text().splitlines()]
    assert all(row['result'] in ('PASS', 'OBSERVED') for row in rows)
    replacements = [row for row in rows if row['case'] == 'replace' and isinstance(row['n'], int)]
    assert [row['n'] for row in replacements] == list(range(count))
    previous = None
    for row in replacements:
        old, new = row['old'], row['new']
        assert old != new and previous in (None, old), row
        previous = new
        evidence = directory / ('replace-' + str(row['n']))
        engine = (evidence / 'engine.txt').read_text().splitlines()
        events = (evidence / 'events.txt').read_text().splitlines()
        starts = [line for line in events if 'am_proc_start' in line and ',com.romiqolab.arrowflow,' in line]
        assert len(starts) == 1 and starts[0].split('[', 1)[1].split(',')[1] == new
        lines = [line for line in engine if len(line.split()) > 3 and line.split()[2] == new]
        for marker in ('Claiming native engine', 'OnCreate: GodotFragment', 'Godot Engine v4.', 'OnGodotMainLoopStarted'):
            assert sum(marker in line for line in lines) == 1, (row['n'], new, marker)
        assert row['replacement_activities'] and row['old_activity'] not in row['replacement_activities']
    for mode in ('classic', 'rush'):
        assert {row['recording'] for row in replacements if row['mode'] == mode} == {False, True}
    return {'count': count, 'first_pid': replacements[0]['old'], 'last_pid': previous,
            'recorded_cases': sum(row['recording'] for row in replacements)}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('apk', type=Path)
    parser.add_argument('matrix', type=Path)
    parser.add_argument('stress', type=Path)
    args = parser.parse_args()
    base = audit(args.matrix, args.apk)
    digest = hashlib.sha256(args.apk.read_bytes()).hexdigest()
    print(json.dumps({'matrix': base, 'continuous': [
        check_series(args.matrix, 30, digest), check_series(args.stress, 60, digest)
    ]}, indent=2))
