extends "res://tests/stage_1e_4b_1.gd"

func stage_id() -> String: return "night04"

func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	if capture: DirAccess.make_dir_recursive_absolute(capture_directory())
	open_board(0,211)
	var before := store.last_snapshot.duplicate(true)
	var tick:int = app.rush.attempt.tick
	app.open_settings()
	var options = app.settings.display_buttons
	options.appearance.pressed.emit()
	await process_frame
	check(app.display.values.appearance == "light","light preference")
	var panel_color:Color = app.settings.color
	var ratio:float = (panel_color.srgb_to_linear().get_luminance()+0.05)/(app.get_theme_color("mint","Flow").srgb_to_linear().get_luminance()+0.05)
	check(panel_color.get_luminance()>0.8 and ratio >= 4.5,"light contrast %.2f" % ratio)
	await photograph("settings-light-ru")
	for lang in ["en","zh_CN","ru"]:
		options.language.pressed.emit()
		check(TranslationServer.get_locale()==lang,"locale "+lang)
		check(app.display.values.language==lang and not options.language.text.is_empty(),"language choice")
		var font:Font = app.get_theme_font("font","Label")
		if lang=="zh_CN":
			check(font.has_char("语".unicode_at(0)) and font.has_char("关".unicode_at(0)),"CJK font coverage")
			await photograph("settings-light-zh")
	check(app.rush.attempt.tick==tick and before==store.last_snapshot,"preferences independent of paid profile")
	app.close_settings()
	await photograph("rush-light")
	app.open_settings()
	options.appearance.pressed.emit()
	options.language.pressed.emit()
	mount()
	check(app.display.values.appearance=="system" and app.display.values.language=="en","cold restore")
	var hashes := []
	for item in app.store.Inventory.ITEMS.keys()+["achievement"]:
		var cue:AudioStreamWAV = app.feedback.CUES[item]
		var signature := cue.data.hex_encode().sha256_text()
		check(cue.get_length()>=0.15 and signature not in hashes and cue.mix_rate==22050,"original sample "+item)
		hashes.append(signature)
	clean_board()
	print("Night04 presentation: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
