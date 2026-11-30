extends "res://tests/stage_1e_2a.gd"

const Preferences := preload("res://game/settings_store.gd")
const Feedback := preload("res://ui/feedback.gd")
var prefs_dir := Fixture.make_store()

class Probe extends Feedback:
	var events := []
	var pulses := 0
	func play_effect(key: String) -> void: events.append(key)
	func pulse() -> void: pulses += 1

func mount() -> void:
	if is_instance_valid(app): app.free()
	app = App.instantiate()
	app.feedback.free()
	app.feedback = Probe.new()
	app.feedback.preferences = Preferences.new(prefs_dir.directory)
	app.store = store
	root.add_child(app)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		process_test(args)
		return
	preference_tests()
	setup(1,220,true)
	var fx: Probe = app.feedback
	check(fx.events.is_empty(),"quiet initial restore")
	app.play()
	var g = app.game
	check(fx.events == ["click"],"one navigation click")
	fx.events.clear()
	var arrow: String = g.hint_candidate()
	g.move(arrow)
	app.open_settings()
	check(app.settings.visible and g.process_mode == Node.PROCESS_MODE_DISABLED and not g.animation.is_running(),"pause in-flight move")
	var switches: Dictionary = app.settings.switches
	switches.music.button_pressed = true
	check(fx.preferences.values.music and fx.music.bus==&"Music","immediate music")
	switches.sfx.button_pressed = false
	check(not fx.preferences.values.sfx and fx.preferences.values.vibration,"independent SFX")
	fx.events.clear()
	app.back()
	check(not app.settings.visible and g.animation.is_running() and g.state==g.Attempt.EXITING,"Back resumes same tween")
	g.animation.custom_step(5)
	check(g.removed_ids==[arrow] and fx.events.is_empty(),"muted exit")
	block()
	check(fx.pulses==1 and fx.events.is_empty(),"haptic independent of SFX")
	fx.cue("blocked")
	check(fx.pulses==1,"rate-limited vibration")
	app.open_settings()
	switches.vibration.button_pressed = false
	switches.sfx.button_pressed = true
	app.back()
	fx.events.clear()
	fx.last_pulse = -1000
	block()
	check(fx.pulses==1 and fx.events==["blocked"],"one blocked cue without vibration")
	buy()
	var cp: Dictionary = store.last_snapshot.duplicate(true)
	app.open_settings()
	app.buy_hint(g.generation,g)
	app.back()
	check(cp==store.last_snapshot and cp.checkpoint.removed==[arrow] and cp.coins==190,"settings preserve paid attempt")
	mount()
	fx = app.feedback
	g = app.game
	check(fx.events.is_empty() and fx.pulses==0 and g.board.hinted==cp.checkpoint.hint and g.lives==1,"cold paid restore silent")
	fx.events.clear()
	store.fault="before"
	block()
	check(fx.events.is_empty() and g.lives==1,"no cue for rolled-back move")
	store.fault=""
	var candidate: String = g.board.hinted
	var ticket: int = g.generation
	g.move(candidate)
	g.animation.custom_step(5)
	g.finish_move(candidate,ticket)
	check(fx.events==["exit"],"one exit despite duplicate finish")
	fx.events.clear()
	finish()
	check(fx.events.count("victory")==1 and fx.reward_pending,"single first-clear victory")
	app.level_completed(g.level_id,g)
	fx.finish_effect()
	fx.finish_effect()
	check(fx.events.count("victory")==1 and fx.events.count("reward")==1,"one sequenced reward")
	print("FEEDBACK first_clear=",fx.events," coins=",app.session.coins)
	g.restart()
	fx.events.clear()
	var replay_balance: int = app.session.coins
	var replay_profile: Dictionary = store.last_snapshot.duplicate(true)
	block()
	check(fx.events == ["blocked"] and fx.pulses == 0,"replay blocked feedback respects disabled vibration")
	print("FEEDBACK replay_blocked=",fx.events," vibration_off_pulses=",fx.pulses)
	fx.events.clear()
	finish()
	check(fx.events.count("exit") > 0 and fx.events.count("victory") == 1 and not fx.reward_pending,"confirmed replay exits and victory")
	app.level_completed(g.level_id,g)
	fx.finish_effect()
	check(fx.events.count("victory") == 1 and not fx.events.has("reward") and app.session.coins == replay_balance and store.last_snapshot == replay_profile,"replay idempotence and no reward")
	print("FEEDBACK replay=",fx.events," coins_before=",replay_balance," coins_after=",app.session.coins)
	fx.events.clear()
	g.restart_from_button()
	check(fx.events == ["click"],"replay restart has one confirmed click")
	fx.events.clear()
	app.open_settings()
	app.settings.switches.vibration.button_pressed = true
	app.settings.switches.sfx.button_pressed = false
	app.back()
	fx.events.clear()
	fx.last_pulse = -1000
	block()
	check(fx.events.is_empty() and fx.pulses == 1,"muted replay keeps enabled haptic")
	print("FEEDBACK muted_blocked=",fx.events," vibration_on_pulses=",fx.pulses)
	finish()
	check(fx.events.is_empty() and not fx.reward_pending and app.session.coins == replay_balance,"muted replay win preserves wallet")
	app.open_settings()
	app.settings.switches.sfx.button_pressed = true
	app.back()
	fx.events.clear()
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	fx.cue("blocked")
	check(fx.events.is_empty() and not fx.foreground,"background silent")
	app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(fx.foreground and fx.get_child_count()==2,"resume one music player")
	app.open_settings()
	var previous := fx.preferences.values.duplicate()
	var original_folder := fx.preferences.folder
	fx.preferences.folder = fx.preferences.slot(fx.preferences.active)
	app.settings.switches.music.button_pressed = false
	check(fx.preferences.values==previous and app.settings.switches.music.button_pressed and not app.settings.get_node("Layout/Notice").text.is_empty(),"write failure visible and prior choices kept")
	fx.preferences.folder = original_folder
	clean()
	check(Fixture.clean(prefs_dir),"preferences fixture removed")
	print("STAGE 1E.3A: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func preference_tests() -> void:
	var folder := Fixture.make_store()
	var prefs := Preferences.new(folder.directory)
	prefs.restore()
	check(prefs.values==Preferences.DEFAULT and prefs.revision==0,"missing defaults")
	check(prefs.set_option("music",true) and prefs.set_option("sfx",false),"two independent writes")
	var latest := prefs.slot(prefs.active)
	raw(latest,"{truncated")
	prefs.restore()
	check(prefs.values.music and prefs.values.sfx,"previous valid revision on corruption")
	raw(prefs.slot(prefs.active),'{"version":1,"revision":9,"values":{"music":1,"sfx":true,"vibration":true}}')
	prefs.restore()
	check(prefs.values==Preferences.DEFAULT and prefs.revision==0,"invalid types use defaults")
	check(Fixture.clean(folder),"corruption fixture removed")

func process_test(args: PackedStringArray) -> void:
	if args.size()!=2 or not Fixture.valid(args[1]): quit(2); return
	var owner := Store.new(args[1])
	var prefs := Preferences.new(owner.directory)
	prefs.restore()
	if args[0]=="write":
		check(prefs.revision==0 and prefs.set_option("music",true) and prefs.set_option("sfx",false) and prefs.set_option("vibration",false),"new process writes all switches")
	elif args[0]=="read":
		check(prefs.values=={"music":true,"sfx":false,"vibration":false} and prefs.revision==3,"new process reads all switches")
		check(Fixture.clean(owner),"process fixture cleanup")
	else: quit(2); return
	print("SETTINGS ",args[0]," PID=",OS.get_process_id()," checks=",checks," failures=",failures)
	quit(1 if failures else 0)
