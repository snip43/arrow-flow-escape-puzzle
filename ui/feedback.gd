extends Node

const CUES := {
	"click":preload("res://audio/click.res"), "exit":preload("res://audio/exit.res"),
	"blocked":preload("res://audio/blocked.res"), "victory":preload("res://audio/victory.res"),
	"reward":preload("res://audio/reward.res")
}
var preferences := preload("res://game/settings_store.gd").new()
var music := AudioStreamPlayer.new()
var effects := AudioStreamPlayer.new()
# A headless simulation has no presentation. The mixer test explicitly enables
# output on its dedicated service to exercise the real buses.
var output_enabled := DisplayServer.get_name() != "headless"
var foreground := true
var reward_pending := false
var last_pulse := -1000

func _init() -> void:
	add_child(music)
	add_child(effects)

func _ready() -> void:
	music.bus = &"Music"
	music.volume_db = -12
	music.stream = preload("res://audio/music.res")
	effects.bus = &"SFX"
	effects.volume_db = -6
	effects.finished.connect(finish_effect)
	preferences.restore()
	apply()

func _exit_tree() -> void:
	music.stop()
	effects.stop()
	music.stream = null
	effects.stream = null

func apply() -> void:
	if output_enabled and foreground and preferences.values.music:
		if music.stream_paused: music.stream_paused = false
		elif not music.playing: music.play()
	elif not preferences.values.music:
		music.stop()
		music.stream_paused = false
	elif music.playing: music.stream_paused = true
	if not foreground or not preferences.values.sfx:
		effects.stop()
		reward_pending = false

func set_foreground(value: bool) -> void:
	foreground = value
	apply()

func cue(key: String, with_reward := false) -> void:
	if not foreground: return
	if key == "blocked" and preferences.values.vibration:
		var now := Time.get_ticks_msec()
		if now-last_pulse >= 150:
			last_pulse = now
			pulse()
	if not preferences.values.sfx: return
	reward_pending = key == "victory" and with_reward
	play_effect(key)

func finish_effect() -> void:
	if reward_pending:
		reward_pending = false
		cue("reward")

func play_effect(key: String) -> void:
	if not output_enabled: return
	effects.stream = CUES[key]
	effects.play()

func pulse() -> void:
	if OS.get_name() == "Android": Input.vibrate_handheld(28)
