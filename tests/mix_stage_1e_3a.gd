extends SceneTree

const Feedback := preload("res://ui/feedback.gd")
const Fixture := preload("res://tests/save_fixture.gd")
var failures := 0
var checks := 0

func _initialize() -> void: run.call_deferred()

func capture(bus: String) -> AudioEffectCapture:
	var meter := AudioEffectCapture.new()
	meter.buffer_length = 1.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(bus),meter)
	return meter

func peak(meter: AudioEffectCapture) -> float:
	var maximum := 0.0
	for frame in meter.get_buffer(meter.get_frames_available()):
		maximum = maxf(maximum,absf(frame.x))
	return maximum

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var owner := Fixture.make_store()
	var fx := Feedback.new()
	fx.output_enabled = true
	fx.preferences.folder = owner.directory
	root.add_child(fx)
	var sfx := capture("SFX")
	var music := capture("Music")
	print("Mixer rate ",AudioServer.get_mix_rate())
	for key in fx.CUES:
		sfx.clear_buffer()
		fx.cue(key)
		await create_timer(0.24).timeout
		var level := peak(sfx)
		print(key," peak=",level)
		check(level>0.001,key+" audible samples")
		check(peak(music)==0.0,"music initially silent")
	fx.preferences.values.music = true
	fx.apply()
	await create_timer(0.5).timeout
	check(peak(music)>0.001,"loop reaches Music bus")
	check(fx.music.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD,"music loop configured")
	fx.set_foreground(false)
	await create_timer(0.2).timeout
	music.clear_buffer()
	sfx.clear_buffer()
	fx.cue("blocked")
	await create_timer(0.2).timeout
	check(peak(music)==0.0 and peak(sfx)==0.0,"both buses quiet in background")
	fx.set_foreground(true)
	await create_timer(0.3).timeout
	check(peak(music)>0.001,"music resumes after foreground")
	fx.preferences.values.sfx = false
	fx.apply()
	fx.cue("click")
	await create_timer(0.2).timeout
	check(peak(sfx)==0.0 and peak(music)>0.001,"independent mute at mixer")
	fx.free()
	for bus in ["Music","SFX"]: AudioServer.remove_bus_effect(AudioServer.get_bus_index(bus),0)
	await create_timer(0.2).timeout
	print("MIX 1E.3A: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
