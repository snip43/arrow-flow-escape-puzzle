"""Run only against the named disposable AVD. Keep the original stage proofs intact."""
from pathlib import Path
import argparse
import contextlib
import hashlib
import json
import subprocess
import sys
import time
import traceback

import android_stage_1e_3b_2 as q

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--adb', required=True)
parser.add_argument('--serial', required=True)
parser.add_argument('--server-port', type=int, default=5037)
parser.add_argument('--apk', required=True, type=Path)
parser.add_argument('--output', required=True, type=Path)
parser.add_argument('--recovery', choices=('project-phoenix', 'stock'), default='project-phoenix')
parser.add_argument('--neon', action='store_true', help='Use the Neon 720x1280 game controls.')
parser.add_argument('--night04', action='store_true', help='Use the Night04 settings layout on a fresh QA profile.')
parser.add_argument('--paid-back-confirmation', action='store_true', help='Exercise the FIX2 paid-leave dialog.')
parser.add_argument('--diagnose', nargs='+', choices=('campaign','replace','configuration','stress','recording','original-recreation','legacy'),
                    help='Run selected phases for diagnosis only. This cannot produce an acceptance result.')
parser.add_argument('--diagnostic-replace-start',type=int,choices=range(30),metavar='0..29')
parser.add_argument('--stress-60', action='store_true', help='Run a separate uninterrupted 60-case replacement series.')
parser.add_argument('--verify-engine', action='store_true', help='Require one native engine claim and initialization in the replacement PID.')
args = parser.parse_args()
if args.stress_60 and args.diagnose:
    parser.error('The 60-case acceptance series cannot be resumed or combined with diagnosis')
if args.diagnostic_replace_start is not None and (not args.diagnose or 'replace' not in args.diagnose):
    parser.error('A partial replacement series requires --diagnose replace')
q.LOG = args.output.resolve()
q.LOG.mkdir(parents=True, exist_ok=False)
q.OUT = q.LOG / 'screens'
q.APK = args.apk.resolve()

menu_settings_point = (620,1190) if args.neon else (120,79)

def stamp(d):
    return d.shell('date','+%m-%d\\ %H:%M:%S.%3N')

def activity_ids(lines, event, pid):
    return {line.split('[', 1)[1].split(',', 1)[0] for line in lines
            if event in line and 'com.godot.game.GodotApp' in line and line.split()[2] == pid}
def profile(d):
    dirs=d.shell('run-as',q.classic.PACKAGE,'ls','files').split()
    result={}
    for name in ('preferences','rush','arrow_flow'):
        if name not in dirs: continue
        for f in d.shell('run-as',q.classic.PACKAGE,'ls','files/'+name).split():
            if f.endswith('.json'):
                raw=d.raw('exec-out','run-as',q.classic.PACKAGE,'cat','files/'+name+'/'+f)
                result[name+'/'+f]=hashlib.sha256(raw).hexdigest()
    return result
def is_menu(d):
    p=d.game_pixels(1280)
    return d.mark(p) if args.neon else d.mark(p) and q.primary(p,100,1048)
@contextlib.contextmanager
def capture_replacement(d, enabled, mode):
    if not enabled:
        yield lambda: True
        return
    destination='/data/local/tmp/arrowflow-fix1.mp4'
    def recorder_pid():
        return d.shell('sh','-c',"'pidof screenrecord || true'")
    assert not recorder_pid(),'Another screen recorder is running'
    recorder=subprocess.Popen(d.command+['shell','screenrecord','--size','360x640','--time-limit','150',destination],
                              stdout=subprocess.DEVNULL,stderr=subprocess.PIPE)
    pid=''
    try:
        q.classic.wait_for(lambda:recorder_pid().isdigit(),'Screen recording started')
        pid=recorder_pid()
        yield lambda: recorder.poll() is None and recorder_pid()==pid
    finally:
        if pid and recorder_pid()==pid:
            d.shell('kill','-2',pid)
        _,error=recorder.communicate(timeout=20)
    assert recorder.returncode==0,error
    clip=d.raw('exec-out','cat',destination)
    assert clip[4:8]==b'ftyp' and b'moov' in clip
    if mode in ('classic','rush'):
        (q.LOG/(mode+'-replacement.mp4')).write_bytes(clip)

def rec(d,n,mode,record,paid=None):
    before=profile(d)
    old=d.pid()
    assert old.isdigit()
    old_events=d.run('logcat','-b','events','-d','-s','wm_on_create_called:I').splitlines()
    created=[line for line in old_events if activity_ids([line],'wm_on_create_called',old)]
    assert created,'Original Activity instance missing'
    old_token=created[-1].split('[',1)[1].split(',',1)[0]
    start=stamp(d)
    def callbacks(tag):
        return d.run('logcat','-b','events','-d','-T',start,'-s',tag+':I').splitlines()
    replacement_pid = ''
    def replacement_created():
        nonlocal replacement_pid
        candidate=d.pid()
        if not candidate.isdigit() or (args.recovery=='project-phoenix' and candidate==old):
            return False
        if not (activity_ids(callbacks('wm_on_create_called'),'wm_on_create_called',candidate)-{old_token}):
            return False
        replacement_pid=candidate
        return True
    with capture_replacement(d,record,mode) as recording_active:
        if mode in ('classic-moving','rush-moving'):
            x,y=d.arrow(1,'B') if mode.startswith('classic') else (360,560)
            d.shell('input','tap',str(x),str(y))
        d.home()
        # The launcher can have focus before the original Activity finishes onStop.
        q.classic.wait_for(lambda:old_token in activity_ids(callbacks('wm_on_stop_called'),'wm_on_stop_called',old),
                           'Original Activity completed Home transition')
        assert recording_active(),'Recording stopped before launch'
        d.shell('am','start','-a','android.intent.action.MAIN','-c','android.intent.category.LAUNCHER','-f','0x10008000','-n',q.classic.ACTIVITY)
        q.classic.wait_for(lambda:old_token in activity_ids(callbacks('wm_on_destroy_called'),'wm_on_destroy_called',old),
                           'Original Activity onDestroy')
        q.classic.wait_for(replacement_created,'Replacement Activity onCreate in the live process')
        assert recording_active(),'Recording stopped before replacement creation'
    def recovered():
        pid=d.pid()
        if not pid.isdigit() or (args.recovery=='project-phoenix' and pid==old): return False
        if paid:
            return d.matches_checkpoint(paid)
        return is_menu(d)
    q.classic.wait_for(recovered,'Live interactive replacement')
    new=d.pid()
    assert new==replacement_pid,'Unexpected second restart after Activity creation'
    events=d.run('logcat','-b','events','-d','-T',start)
    lines=[l for l in events.splitlines() if 'GodotApp' in l and ('wm_on_destroy_called' in l or 'wm_on_create_called' in l)]
    assert old_token in activity_ids(lines,'wm_on_destroy_called',old),'original Activity destruction'
    new_tokens=activity_ids(lines,'wm_on_create_called',new)-{old_token}
    assert new_tokens,'distinct replacement Activity creation'
    engine=d.run('logcat','-d','-T',start,'ArrowFlowHost:I','Godot:V','godot:V','Process:I','libc:F','*:S')
    if args.verify_engine or args.stress_60:
        native_lines = [line for line in engine.splitlines() if len(line.split()) > 3 and line.split()[2] == new]
        for marker in ('Claiming native engine', 'OnCreate: GodotFragment', 'Godot Engine v4.', 'OnGodotMainLoopStarted'):
            assert sum(marker in line for line in native_lines) == 1, (n, new, marker)
    recovery_path='stock'
    if args.recovery=='project-phoenix':
        starts=[l for l in events.splitlines() if 'am_proc_start' in l and ','+q.classic.PACKAGE+',' in l]
        assert len(starts)==1 and starts[0].split('[',1)[1].split(',')[1]==new,'unexpected main process restart count'
        requests=[l for l in engine.splitlines() if 'Replacing retired Godot process' in l]
        if requests:
            assert len(requests)==1 and requests[0].split()[2]==old,'duplicate or unexpected host restart'
            recovery_path='project-phoenix'
        else:
            # The original host can finish its normal shutdown before Android
            # constructs the replacement. No second engine or Phoenix is needed.
            assert any('OnGodotTerminating' in l and l.split()[2]==old for l in engine.splitlines()),'missing normal termination'
            assert any('Sending signal. PID: '+old+' SIG: 9' in l and l.split()[2]==old for l in engine.splitlines()),'missing self-exit'
            ended=[l for l in events.splitlines() if 'am_proc_died' in l and ','+old+','+q.classic.PACKAGE+',' in l]
            assert len(ended)==1 and events.index(ended[0])<events.index(starts[0]),'replacement was not started after old exit'
            assert not any('am_proc_start' in l and q.classic.PACKAGE+':phoenix,' in l for l in events.splitlines()),'unexplained Phoenix'
            recovery_path='framework-after-self-exit'
        lines.extend(l for l in events.splitlines() if ('am_proc_start' in l or 'am_proc_died' in l) and q.classic.PACKAGE in l)
    if paid:
        d.settings('classic')
    else:
        d.menu_ready()
        d.press(*menu_settings_point)
        d.screen(d.settings_switches,'Touch response')
    d.shell('input','keyevent','4')
    q.classic.wait_for(recovered,'System Back response')
    assert d.pid()==new and profile(d)==before
    d.assert_no_crash(old);d.assert_no_crash(new)
    exits=d.shell('dumpsys','activity','exit-info',q.classic.PACKAGE)
    blocks=[b.strip() for b in exits.split('ApplicationExitInfo #') if f'pid={old} ' in b]
    if args.recovery=='project-phoenix':
        assert blocks and 'status=9' in blocks[0] and '(SIGNALED)' in blocks[0],blocks
    assert not any(('am_crash' in l or 'am_anr' in l) and q.classic.PACKAGE in l for l in events.splitlines())
    case=q.LOG/('replace-'+str(n))
    case.mkdir(exist_ok=True)
    (case/'events.txt').write_text('\n'.join(lines),encoding='utf-8')
    (case/'engine.txt').write_text(engine,encoding='utf-8')
    (case/'exit.txt').write_text(blocks[0] if blocks else 'No exit recorded for original PID',encoding='utf-8')
    if paid or n in (0,1,2,29,59):
        (case/'interactive.png').write_bytes(d.frame())
    q.row(case='replace',n=n,mode=mode,recording=record,old=old,new=new,old_activity=old_token,
          replacement_activities=sorted(new_tokens),recovery=recovery_path,profiles=before,result='PASS')
if args.neon:
    from android_neon_target import NeonTarget
else:
    NeonTarget = q.Campaign

class Target(NeonTarget):
    def leave_paid_attempt(self):
        if not args.paid_back_confirmation:
            return super().leave_paid_attempt()
        self.shell('input','keyevent','4')
        from android_ui_regions import stay_center
        original=self.latest()
        q.classic.wait_for(lambda:bool(stay_center(self)), 'Paid leave dialog')
        self.frame_to('20_paid_leave_dialog')
        self.press(360,stay_center(self))
        q.classic.wait_for(lambda:not stay_center(self), 'Stay on paid board')
        assert self.latest()==original
        self.shell('input','keyevent','4')
        q.classic.wait_for(lambda:bool(stay_center(self)), 'Paid leave confirmation reopened')
        self.press(360,stay_center(self)+108)

    def raw(self, *args, data=None):
        # A local adb client occasionally fails its host-server handshake on Windows.
        # Retry only observations. Never reissue input, a launch or a profile write.
        readonly = args[0] == 'logcat' or args[:2] in (
            ('shell', 'dumpsys'), ('shell', 'pidof'), ('exec-out', 'screencap'))
        for attempt in range(3):
            try:
                return super().raw(*args, data=data)
            except RuntimeError as exc:
                if not readonly or 'cannot connect to daemon' not in str(exc) or attempt == 2:
                    raise
                q.row(case='adb-host-read-retry', command=list(args), error=str(exc), result='OBSERVED')
                time.sleep(attempt + 1)

    def recovery(self,name):
        initial=self.latest()
        super().recovery(name)
        rec(self,'paid-'+initial['checkpoint']['kind'],'paid',False,initial['checkpoint'])
        assert self.latest()==initial,'Duplicate charge or checkpoint drift'
d=Target(args.adb, args.serial, args.server_port)
assert d.shell('getprop','ro.boot.qemu.avd_name')=='ArrowFlow1F1'
path=d.shell('pm','path',q.classic.PACKAGE).removeprefix('package:')
assert d.shell('sha256sum',path).split()[0]==hashlib.sha256(q.APK.read_bytes()).hexdigest()
if args.night04: d.configure_night04_matrix()

def cycles():
    modes=['menu','classic','rush','menu-settings','classic-settings','rush-settings','classic-moving','rush-moving']
    first=args.diagnostic_replace_start or 0
    for n in range(first,60 if args.stress_60 else 30):
        mode=modes[n%len(modes)]
        if n==first:d.cold()
        if mode.startswith('classic'):d.classic_board()
        if mode.startswith('rush'):d.board_one()
        if mode=='menu-settings':
            d.press(*menu_settings_point)
            d.screen(d.settings_switches,'Origin Settings')
        elif mode.endswith('settings'):d.settings(mode.split('-')[0])
        rec(d,n,mode,(n//len(modes)+n)%2==1)
def config():
    d.cold()
    orig=d.shell('cmd','uimode','night').strip().split()[-1]
    assert orig in ('yes','no','auto','custom'),orig
    before=profile(d)
    try:
        cmd='no' if orig=='yes' else 'yes'
        d.shell('cmd','uimode','night',cmd)
        assert d.shell('cmd','uimode','night').endswith(cmd)
        q.classic.wait_for(lambda: ('night' in d.shell('am','get-config').splitlines()[0].split('-')) == (cmd == 'yes'), 'Applied Android configuration')
        d.menu_ready()
        if args.neon:
            # Android can still show the previous window snapshot while the
            # configuration transaction is replacing the surface.
            d.ready(d.mark,'Stable menu surface after configuration')
            (q.LOG/'configuration-before-input.png').write_bytes(d.frame())
        d.press(*menu_settings_point);d.screen(d.settings_switches,'Settings after night mode')
        d.shell('input','keyevent','4');q.classic.wait_for(lambda:is_menu(d),'Back after real configuration change')
    finally:
        d.shell('cmd','uimode','night',orig)
    d.menu_ready()
    assert profile(d)==before
    pid=d.pid()
    background_start=stamp(d)
    d.home()
    def background_events(tag):
        return d.run('logcat','-d','-b','events','-T',background_start,'-s',tag+':I').splitlines()
    q.classic.wait_for(lambda:bool(activity_ids(background_events('wm_on_stop_called'),'wm_on_stop_called',pid)),
                       'Android finished stopping the background Activity')
    d.shell('run-as',q.classic.PACKAGE,'kill','-9',pid)
    q.classic.wait_for(lambda:not d.pid() and any(','+pid+','+q.classic.PACKAGE+',' in l
                        for l in background_events('am_proc_died')),'ActivityManager observed background process death')
    d.start_activity();q.classic.wait_for(lambda:is_menu(d),'Cold restoration after background death')
    assert d.pid()!=pid and profile(d)==before
    q.row(case='configuration-and-process-death',old=pid,new=d.pid(),original_night=orig,result='PASS')
cases = {
    'campaign': lambda: q.play(d),
    'replace': cycles,
    'configuration': config,
    'stress': lambda: q.run_stress(d),
    'recording': lambda: q.recording_test(d),
    'original-recreation': lambda: q.recreation(d),
    'legacy': lambda: q.classic_regression(d),
}
started = stamp(d)
failed = False
with contextlib.ExitStack() as stack:
    readers = []
    for journal, filters in [('crash', []), ('events', ['-s','am_crash','am_anr'])]:
        stream = stack.enter_context((q.LOG / (journal+'-continuous.txt')).open('wb'))
        reader = subprocess.Popen(d.command+['logcat','-b',journal,'-T',started]+filters,
                                  stdout=stream, stderr=subprocess.STDOUT)
        readers.append(reader)
    try:
        phases = args.diagnose or cases
        if args.neon and not args.diagnose:
            # The legacy suite intentionally unlocks Classic 100. Its selector
            # then opens on the last levels instead of the tutorial used by the
            # lifecycle cases. Leave the dense profile as the final fixture.
            phases = ('configuration','replace','stress','recording','original-recreation','campaign','legacy')
        if args.stress_60:
            phases = ('replace',)
        for name in phases:
            run=cases[name]
            try:
                print('BEGIN', name, flush=True)
                run()
                q.row(case='phase-'+name, result='PASS')
            except Exception as exc:
                failed = True
                q.row(case='phase-'+name,result='FAIL',error=str(exc))
                traceback.print_exc()
                q.diagnostic(d,'failed-'+name)
                break
        if any(reader.poll() is not None for reader in readers):
            failed = True
            q.row(case='logcat',result='FAIL',error='ADB journal stream ended prematurely')
    finally:
        for reader in readers:
            if reader.poll() is None:
                reader.terminate()
            reader.wait(timeout=10)
if any(q.classic.PACKAGE in (q.LOG/(journal+'-continuous.txt')).read_text(errors='replace')
       or q.classic.PACKAGE in d.run('logcat','-d','-b',journal,'-T',started,*filters)
       for journal,filters in [('crash',[]),('events',['-s','am_crash','am_anr'])]):
    q.diagnostic(d, 'system-failure')
    failed = True
outcome=dict(apk=hashlib.sha256(q.APK.read_bytes()).hexdigest(), failed=failed)
if args.stress_60:
    outcome['continuous_stress'] = 60
if args.diagnose:
    outcome['diagnostic_phases']=args.diagnose
    if args.diagnostic_replace_start is not None: outcome['diagnostic_replace_start']=args.diagnostic_replace_start
(q.LOG/'outcome.json').write_text(json.dumps(outcome))
sys.exit(1 if failed else 0)
