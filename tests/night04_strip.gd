extends "res://tests/stage_1e_4b_1.gd"

func stage_id() -> String: return "night04"

func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	if capture: DirAccess.make_dir_recursive_absolute(capture_directory())
	open_board(19,500)
	var r = app.rush
	r.get_node("Layout/HeaderSettings").pressed.emit()
	check(app.settings.visible,"Rush header opens settings")
	app.close_settings()
	for resolution in [Vector2i(360,640),Vector2i(432,960),Vector2i(540,960),Vector2i(720,1280),Vector2i(1080,2400)]:
		root.size = resolution
		await process_frame
		await process_frame
		check(not r.board.get_global_rect().intersects(r.strip.get_global_rect()),"board stays clear")
		for page in 3:
			check(r.strip.page == page,"cycle pages")
			for i in 3:
				var key:String = r.strip.PAGES[page][i]
				var slot:Button = r.strip.slots[i]
				check(slot.is_visible_in_tree() and r.Text.label(key) == slot.get_node("Title").text and slot.get_node("Art").texture != null,"visible "+key)
				var width := slot.get_theme_font("font").get_string_size(slot.get_node("Title").text,HORIZONTAL_ALIGNMENT_LEFT,-1,slot.get_theme_font_size("font_size")).x
				check(width < slot.size.x,"fits "+key)
			if page == 0 and capture: await photograph("rush-strip")
			r.strip.get_node("Page").pressed.emit()
	for i in 2: r.strip.get_node("Page").pressed.emit()
	r.strip.slots[2].pressed.emit()
	check(r.panel.purchase == "pulse" and store.last_snapshot.coins == 500,"zero stock requests separate confirmation")
	r.panel_back()
	r.panel_back()
	r.strip.get_node("Page").pressed.emit()
	r.strip.slots[2].pressed.emit()
	check(r.selection == "eraser" and not r.panel.visible,"direct targeting")
	r.get_node("Layout/Boosters").pressed.emit()
	check(r.selection.is_empty() and store.last_snapshot.inventory.stock.eraser == 1,"cancel is free")
	clean_board()
	print("Night04 strip: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
