"""Independent physical acceptance cases; preserve every observation, including incomplete cases."""
import time
import json
from android_fix1_physical import ACT, EXPECTED, OUT, PKG, adb, focus, frame, installed, shell, tap, write
from android_fix1_physical_host import stamp, proof, wait_screen, host_logs, keyboard_clear, pid, launch, close_to


def back():
    assert focus()
    shell("input","keyevent","4")


def save(label, ref=None):
    raw = wait_screen(ref) if ref else frame()
    proof(label,raw)
    return raw


def go(x,y,label,ref=None):
    tap(x,y)
    time.sleep(.5)
    return save(label,ref)


def restart():
    shell("am","force-stop",PKG)
    launch()
    return wait_screen("dark-home")


def visit():
    save("home","dark-home")
    go(317,742,"settings","dark-settings")
    def locale():
        listing=shell("run-as",PKG,"ls","files/preferences").splitlines()
        rows=[json.loads(adb("exec-out","run-as",PKG,"cat","files/preferences/"+n)) for n in listing if n.startswith("display_")]
        return max(rows,key=lambda row:row["revision"])["values"]["language"]
    for _ in range(3):
        origin=locale()
        begin=time.monotonic()
        tap(180,457)
        while time.monotonic()-begin<12:
            raw=frame()
            lang=locale()
            key={"en":"settings-en","zh_CN":"settings-zh-1","ru":"dark-settings"}[lang]
            if lang!=origin and close_to(raw,key,(80,140,280,177))<2:
                break
        else:
            raise RuntimeError("Language acceptance requires rendered title and committed language")
        elapsed=(time.monotonic()-begin)*1000
        proof("settings-"+lang,raw)
        write(OUT/("language-"+lang+".json"),dict(previous=origin,locale=lang,upper_ms=round(elapsed,2),
              method="From before guarded USB input until matching rendered title and persisted locale. Includes ADB overhead."))
    go(180,412,"light-settings","light-settings")
    back()
    save("light-home","light-home")
    go(317,742,"light-settings","light-settings")
    tap(180,412)
    time.sleep(.4)
    go(180,412,"dark-settings","dark-settings")
    back()
    wait_screen("dark-home")
    gallery()


def gallery():
    go(171,742,"shop","dark-shop")
    go(90,228,"shop-quote")
    back()
    wait_screen("dark-shop")
    back()
    wait_screen("dark-home")
    go(246,742,"album","dark-album")
    go(89,180,"sticker-detail")
    back()
    wait_screen("dark-album")
    back()
    wait_screen("dark-home")
    go(87,493,"classic-levels","dark-classic-levels")
    go(53,210,"classic-board")
    back()
    # Resume from the actual menu after archiving the visible board.
    restart()
    go(245,494,"rush-hub","dark-rush-hub")
    go(180,755,"rush-levels","dark-rush-levels")
    go(49,208,"rush-board","dark-rush-tutorial")


def cycles(mode, count):
    folder=OUT/("home-continuous" if mode=="home" else mode)
    folder.mkdir(parents=True,exist_ok=False)
    since=stamp()
    previous=None
    try:
        for i in range(1,count+1):
            if mode=="cold":
                shell("am","force-stop",PKG)
            else:
                wait_screen("dark-home")
                old=pid()
                since_home=stamp()
                shell("input","keyevent","3")
                from android_fix1_physical_host import logs
                for _ in range(30):
                    if not focus() and any(s.split()[2]==old and "com.godot.game.GodotApp," in s for s in logs(since_home,"events","wm_on_stop_called:I","*:S") if len(s.split())>4):
                        break
                    time.sleep(.1)
                else: raise RuntimeError("Home did not produce an observed game onStop")
            begin=time.monotonic()
            summary=launch()
            wait_screen("dark-home")
            t=time.monotonic()-begin
            current=pid()
            tap(317,742)
            wait_screen("dark-settings")
            back()
            raw=wait_screen("dark-home")
            assert pid()==current and (current!=previous if mode=="cold" else current==old)
            write(folder/f"{i:02}.json",dict(n=i,pid=current,launch=summary,menu_upper_s=t,settings_and_back=True))
            previous=current
            if i==count: proof(mode+"-final",raw)
    finally:
        host_logs(since,folder)


def ordering():
    since=stamp()
    old=pid()
    shell("input","keyevent","3")
    time.sleep(1)
    assert not focus()
    shell("am","start","-W","-a","android.intent.action.MAIN","-c","android.intent.category.LAUNCHER","-f","0x10008000","-n",ACT)
    try:
        wait_screen("dark-home",24)
        new=pid()
        tap(317,742)
        wait_screen("dark-settings")
        back()
        proof("after-replacement",wait_screen("dark-home"))
        assert new!=old and pid()==new
    finally:
        events,host=host_logs(since,OUT/"replacement")
        write(OUT/"replacement/observation.json",dict(old_pid=old,final_pid=pid() if focus() else None,
              starts=sum("am_proc_start" in s and ","+PKG+"," in s for s in events),
              waiting=sum("Waiting for handoff" in s for s in host),
              relay=sum("Returning to game after retired process exit" in s for s in host)))


def run(mode):
    assert installed()==EXPECTED and keyboard_clear()
    if mode=="gallery": gallery()
    elif mode=="visit": visit()
    elif mode=="ordering": ordering()
    elif mode in ("cold","home"):
        from android_fix1_physical_live import capture
        with capture(OUT/(mode+("-continuous-system" if mode=="home" else "-system"))):
            cycles(mode,20 if mode=="cold" else 30)
    else: raise ValueError(mode)
