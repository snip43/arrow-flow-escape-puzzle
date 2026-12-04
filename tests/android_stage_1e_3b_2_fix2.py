"""Real FIX2 input and in-place upgrade on the dedicated 720x1280 ArrowFlow1F1 AVD."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time
import uuid

import android_stage_1e_3b_2 as q
from android_ui_regions import stay_center


def profiles(device):
    slots = {}
    for folder in device.shell('run-as', q.classic.PACKAGE, 'ls', 'files').split():
        if folder not in ('preferences', 'rush', 'arrow_flow'):
            continue
        for filename in device.shell('run-as', q.classic.PACKAGE, 'ls', 'files/' + folder).split():
            if filename.endswith('.json'):
                path = folder + '/' + filename
                data = device.raw('exec-out', 'run-as', q.classic.PACKAGE, 'cat', 'files/' + path)
                slots[path] = hashlib.sha256(data).hexdigest()
    return slots


def installed(device):
    path = device.shell('pm', 'path', q.classic.PACKAGE).removeprefix('package:')
    return device.shell('sha256sum', path).split()[0]


def upgrade(device, apk, previous, output):
    old = installed(device)
    assert old == previous
    device.start_activity()
    def restored():
        return device.focused() and q.color(device.game_pixels(1280), *device.arrow(2, 'a00')) == bytes.fromhex('ffd175')
    q.classic.wait_for(restored, 'Paid Hint on the installed Gate A APK')
    before = profiles(device)
    original = device.latest()
    assert original['wallet']['coins'] == 25 and original['checkpoint']['kind'] == 'hint'
    assert device.progress() == ['perimeter_01']
    assert {p.split('/')[0] for p in before} == {'arrow_flow','preferences','rush'}
    (output / 'paid-before-update.png').write_bytes(device.frame())
    assert 'Success' in device.run('install', '-r', str(apk))
    new = hashlib.sha256(apk.read_bytes()).hexdigest()
    assert installed(device) == new and new != old
    device.start_activity()
    q.classic.wait_for(restored, 'Same paid Hint on FIX2')
    assert profiles(device) == before and device.latest() == original and device.progress() == ['perimeter_01']
    (output / 'paid-after-update.png').write_bytes(device.frame())
    device.shell('input','keyevent','4')
    q.classic.wait_for(lambda:bool(stay_center(device)), 'Paid confirmation')
    (output / 'paid-leave.png').write_bytes(device.frame())
    device.shell('input','keyevent','4')
    q.classic.wait_for(restored,'Back cancels paid leave')
    assert profiles(device) == before
    device.shell('input','keyevent','4')
    q.classic.wait_for(lambda:bool(stay_center(device)), 'Paid confirmation after cancellation')
    device.press(360,stay_center(device)+108)
    q.classic.wait_for(lambda:'checkpoint' not in device.latest(),'Confirmed paid leave')
    assert device.latest()['wallet']==original['wallet']
    return dict(previous=old,apk_sha256=new,profiles_before=before,profiles_after_update=before,
                coins=25,revision=original['revision'],rush_unlocked=2,checkpoint='hint',
                cancel_preserves=True,confirmed_leave_clears=True)


def canceled_edge(device):
    sdk=Path(device.command[0]).resolve().parents[1]
    api=sdk/'platforms/android-34'
    libs=[api/'android.jar',api/'uiautomator.jar',api/'optional/android.test.base.jar']
    with tempfile.TemporaryDirectory(prefix='arrowflow-edge-') as temporary:
        folder=Path(temporary)
        subprocess.run([Path(os.environ['JAVA_HOME'])/'bin/javac.exe','--release','8','-classpath',
                        os.pathsep.join(map(str,libs)),'-d',folder,q.ROOT/'tests/android/EdgeGestureTest.java'],check=True)
        jar=folder/'edge.jar'
        subprocess.run([sdk/'build-tools/34.0.0/d8.bat','--lib',libs[0],'--classpath',libs[1],'--classpath',libs[2],
                        '--output',jar,folder/'arrowflow/qa/EdgeGestureTest.class'],check=True)
        dest='/data/local/tmp/arrowflow-edge-'+uuid.uuid4().hex+'.jar'
        device.run('push',str(jar),dest)
        try:
            result=device.shell('uiautomator','runtest',dest,'/system/framework/android.test.base.jar',
                                '/system/framework/android.test.runner.jar','-c','arrowflow.qa.EdgeGestureTest')
            assert 'ARROW_FLOW_EDGE_RETRACTED' in result and 'OK (1 test)' in result,result
        finally:
            device.shell('rm',dest)


def system_edges(device):
    dump = device.shell('dumpsys', 'activity', 'service', 'com.android.systemui/.SystemUIService')
    return {line[line.index('Gesture ['):].strip() for line in dump.splitlines()
            if 'Gesture [' in line and 'left=TRUE' in line}


def new_allowed_edge(device, before):
    fresh = sorted(system_edges(device) - before)
    allowed = [line for line in fresh if 'alw=TRUE,' in line and 'disbld=FALSE,' in line]
    assert len(allowed) == 1, ('Expected one accepted SystemUI edge input', fresh)
    return allowed[0]


def navigation(device, apk, output):
    neon=hasattr(device,"control_points")
    classic_y=434 if neon else 384
    rush_first=(102,360) if neon else (360,516)
    digest=hashlib.sha256(apk.read_bytes()).hexdigest()
    assert installed(device)==digest
    assert not any(name.startswith(('arrow_flow/','rush/')) for name in profiles(device)), 'Archive the disposable QA progress before the navigation test'
    pid=device.cold()
    evidence=[]
    def shot(name,action):
        assert device.pid()==pid and device.focused(),name
        (output/(name+'.png')).write_bytes(device.frame())
        evidence.append(dict(case=name,action=action,pid=pid,result='PASS'))
        (output/'inputs.json').write_text(json.dumps(evidence,indent=2))
    def back():
        device.shell('input','keyevent','4')
    def first_open(p):
        if neon:
            return all(q.color(p,x,classic_y)==bytes.fromhex("22e6f5") for x in (65,145))
        return all(q.color(p,x,384) in (bytes.fromhex('8ce9cf'),bytes.fromhex('acf4df')) for x in (65,150))
    def fullscreen(p):
        top_colors = (bytes.fromhex('040a1b'), bytes.fromhex('040a1c')) if neon else (bytes.fromhex('101d27'),)
        return q.color(p,350,4) in top_colors and q.color(p,350,1275)!=bytes(3)
    def enter_levels():
        device.press(230 if neon else 360,1190)
        device.ready(first_open,'First unlocked Classic card')
    shot('01-menu','cold launch')
    back()
    q.classic.wait_for(lambda:bool(stay_center(device)),'Root exit confirmation')
    shot('02-exit-dialog','KEYCODE_BACK')
    device.press(360,stay_center(device))
    device.menu_ready()
    shot('03-exit-canceled','tap Stay')
    enter_levels()
    shot('04-classic-list-top','tap Levels')
    top=device.game_pixels(1280)
    device.shell('input','swipe','112',str(classic_y),'112','157','650')
    # Exclude the Back button's transient focus outline. The Levels title stays above the list.
    device.ready(lambda p:not first_open(p) and p[265*q.ROW:1100*q.ROW] != top[265*q.ROW:1100*q.ROW]
                 and p[178*q.ROW:222*q.ROW]==top[178*q.ROW:222*q.ROW],'Classic list scrolled, still in selector')
    shot('05-classic-list-scrolled',f'swipe from center of unlocked level 1, (112,{classic_y}) to (112,157)')
    # Native inertia can carry the first swipe all the way to level 100.
    # Return with real swipes, allowing each fling to settle before checking the card.
    for reverse_count in range(1, 9):
        device.shell('input','swipe','330','520','370','1165','530')
        device.ready(lambda p:p[178*q.ROW:222*q.ROW]==top[178*q.ROW:222*q.ROW], 'Stable Classic selector after reverse drag')
        if first_open(device.game_pixels(1280)):
            break
    device.ready(first_open,'Reverse diagonal swipe to top')
    shot('06-classic-list-return',f'{reverse_count} reverse swipes starting over locked cards')
    device.press(112,classic_y)
    q.classic.wait_for(lambda:device.has_arrow(1,'B'),'One tap opens Classic tutorial')
    shot('07-classic-board','tap first card directly after scrolling')
    device.settings('classic')
    shot('07b-classic-settings','open Settings on Classic board')
    double_start=device.shell('date','+%m-%d\\ %H:%M:%S.%3N')
    device.shell('input','keyevent','--doubletap','4')
    queue=device.shell('dumpsys','input')
    ups=[int(t) for t in re.findall(r'KeyEvent\(deviceId=-1, eventTime=(\d+),[^\n]*action=UP,[^\n]*keyCode=BACK\(4\)',queue)]
    assert len(ups)>=2 and 0 < (ups[-1]-ups[-2])/1e6 < 300,'Missing rapid Android key releases'
    q.classic.wait_for(lambda:device.has_arrow(1,'B'),'Rapid Back dismissed only Settings')
    commits=device.run('logcat','-d','-T',double_start,'--pid',pid,'-s','ArrowFlowBack:D')
    double_input=dict(release_times_ns=ups[-2:],interval_ms=(ups[-1]-ups[-2])/1e6,
                      callbacks=[row for row in commits.splitlines() if 'ArrowFlowBack' in row])
    (output/'double-back.json').write_text(json.dumps(double_input,indent=2))
    shot('08-classic-settings-back','Android input keyevent --doubletap KEYCODE_BACK')
    device.shell('input','tap',*map(str,device.arrow(1,'B')))
    back()
    device.ready(first_open,'Back from moving Classic board')
    mode=device.shell('settings','get','secure','navigation_mode')
    assert mode=='2','The dedicated AVD must have system gesture navigation enabled'
    before=system_edges(device)
    canceled_edge(device)
    device.ready(lambda p:first_open(p) and fullscreen(p),'Retracted Android edge gesture leaves fullscreen selector open')
    shot('09-edge-canceled','UiAutomator continuous left-edge swipe out and back')
    canceled=new_allowed_edge(device,before)
    before=system_edges(device)
    device.shell('input','swipe','1','610','315','610','330')
    device.menu_ready()
    device.ready(lambda p:device.mark(p) and fullscreen(p),'Committed edge restores fullscreen menu')
    shot('10-edge-back','committed left-edge system gesture')
    committed=new_allowed_edge(device,before)
    device.hub()
    device.levels()
    def first_rush_card(p):
        if neon: return q.color(p,72,358)==bytes.fromhex('22e6f5')
        return q.color(p,100,516) in (bytes.fromhex('8ce9cf'),bytes.fromhex('acf4df'))
    device.ready(first_rush_card,'First Rush card visible')
    device.shell('input','swipe',*map(str,rush_first),'135','175','450') if neon else device.shell('input','swipe','360','515','380','301','450')
    device.ready(lambda p:(q.color(p,470,245)==bytes.fromhex('22e6f5') if neon else q.color(p,224,207)==bytes.fromhex('f1f8f7')) and not first_rush_card(p),'Rush list scrolls from unlocked card')
    shot('11-rush-levels','swipe starting on Rush Board 1')
    for _ in range(8):
        device.shell('input','swipe','330','520','370','1165','530')
        if first_rush_card(device.game_pixels(1280)):
            break
    device.ready(first_rush_card,'Rush list returned to top')
    device.press(*rush_first)
    device.screen(device.patrol,'Rush tap after swipe')
    device.settings('rush')
    shot('11b-rush-settings','open Settings on Rush board')
    device.home()
    device.start_activity()
    device.screen(device.settings_switches,'Rush Settings after Home')
    back()
    device.screen(device.patrol,'System Back from Rush Settings')
    shot('12-rush-resumed','Home, Return, Back from Rush Settings')
    device.press(452,55) if neon else device.press(360,1198)  # Settings on the real board.
    device.screen(device.settings_switches,'Settings opened with screen button')
    device.press(360,1198)
    device.screen(device.patrol,'On-screen Back to Rush')
    device.press(76,70) if neon else device.press(100,1198)
    device.ready(lambda p:(q.color(p,470,245)==bytes.fromhex('22e6f5') if neon else q.color(p,224,207)==bytes.fromhex('f1f8f7')),'On-screen Back restores Rush list')
    device.press(*rush_first)
    device.screen(device.patrol,'Rush board before defeat')
    def life_count_pixels():
        p=device.game_pixels(182)
        if neon: return b"".join(p[(y*720+210)*4:(y*720+455)*4] for y in range(128,165))
        return b''.join(p[y*q.ROW+480*4:y*q.ROW+698*4] for y in range(110,182))
    counters={life_count_pixels()}
    for _ in range(3):
        device.tap(177,747)
        q.classic.wait_for(lambda:life_count_pixels() not in counters,'Rush blocked move changes the life counter')
        counters.add(life_count_pixels())
    assert len(counters)==4
    def terminal(p):
        if neon:
            return q.color(p,120,1000)==bytes.fromhex("22e6f5") and not device.patrol(p)
        return device.patrol(p)
    device.ready(lambda p:terminal(p) and fullscreen(p),'Defeat stops the patrol and preserves fullscreen')
    shot('13-rush-defeat','three confirmed logical blocks')
    back()
    device.ready(lambda p:(q.color(p,470,245)==bytes.fromhex('22e6f5') if neon else q.color(p,224,207)==bytes.fromhex('f1f8f7')),'Back from Rush defeat opens levels')
    back()
    device.ready(lambda p:q.primary(p,100,1048) and not device.mark(p),'Back from list to hub')
    back()
    device.menu_ready()
    device.classic_board()
    for key in q.classic.CATALOG[0]['solution']:
        device.move(1,key)
    q.classic.wait_for(lambda:device.latest()['campaign']['completed_count']==1,'Classic tutorial victory persisted')
    shot('14-classic-victory','complete tutorial using its legal moves')
    back()
    def levels_heading(p):
        # The title stays in place after victory while the wallet on its right changes.
        return b''.join(p[y*q.ROW+24*4:y*q.ROW+245*4] for y in range(172,223))
    device.ready(lambda p:levels_heading(p)==levels_heading(top) and fullscreen(p) and not device.mark(p),
                 'Back from Classic victory opens the fullscreen level list')
    shot('15-classic-victory-back','system Back from terminal board')
    assert device.latest()['wallet']['coins']==55
    back()
    device.menu_ready()
    back()
    q.classic.wait_for(lambda:bool(stay_center(device)),'Explicit root exit')
    exit_start=device.shell('date','+%m-%d\\ %H:%M:%S.%3N')
    device.press(360,stay_center(device)+108)
    def on_launcher():
        activities=device.shell('dumpsys','activity','activities').splitlines()
        return any('topResumedActivity=' in line and 'launcher' in line.lower() for line in activities) and not device.focused()
    q.classic.wait_for(on_launcher,'Normal exit to launcher')
    time.sleep(2)
    after=device.pid()
    events=device.run('logcat','-b','events','-d','-T',exit_start,'-s','am_proc_start:I')
    assert after in ('',pid) and on_launcher() and q.classic.PACKAGE not in events,'Unexpected process restart on ordinary exit'
    device.assert_no_crash(pid)
    evidence.append(dict(case='exit-confirmed',pid=pid,after=after,launcher=True,process_starts=0,result='PASS'))
    return dict(apk_sha256=digest,navigation_mode=mode,double_back=double_input,
                system_ui_edges={'canceled': canceled, 'committed': committed},steps=evidence)


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('case', choices=['upgrade','navigation'])
    parser.add_argument('--adb',required=True)
    parser.add_argument('--serial',required=True)
    parser.add_argument('--server-port',required=True,type=int)
    parser.add_argument('--apk',required=True,type=Path)
    parser.add_argument('--night04',action='store_true')
    parser.add_argument('--neon',action='store_true')
    parser.add_argument('--previous')
    parser.add_argument('--output',required=True,type=Path)
    args=parser.parse_args()
    from android_neon_target import NeonTarget
    device=(NeonTarget if args.neon else q.Campaign)(args.adb,args.serial,args.server_port)
    args.output.mkdir(parents=True,exist_ok=False)
    try:
        if args.case=='upgrade':
            result=upgrade(device,args.apk,args.previous,args.output)
        else:
            if args.night04: device.configure_night04_matrix()
            result=navigation(device,args.apk,args.output)
        (args.output/'result.json').write_text(json.dumps(result,indent=2))
        print('PASS',args.case,flush=True)
    except Exception:
        (args.output/'failure.png').write_bytes(device.frame())
        raise
