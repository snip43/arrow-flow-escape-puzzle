extends "res://tests/stage_1e_4a_2.gd"

func stage_id() -> String: return "night04"

func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	if capture: DirAccess.make_dir_recursive_absolute(capture_directory())
	root.size = Vector2i(540,960)
	start_board()
	var g = app.game
	var strip = g.strip
	await settle()
	g.get_node("Layout/HeaderSettings").pressed.emit()
	check(app.settings.visible,"Classic header opens settings")
	app.close_settings()
	check(strip.is_visible_in_tree() and not strip.get_global_rect().intersects(g.board.get_global_rect()),"Classic controls clear the board")
	await shot("classic-strip")
	strip.slots[2].pressed.emit()
	check(g.choosing_eraser and not app.boosters.visible,"Classic eraser enters targeting directly")
	var before := store.last_snapshot.duplicate(true)
	var at:Vector2 = g.board.size*0.5
	touch(g.board,at-Vector2(20,0),0,true)
	touch(g.board,at+Vector2(20,0),1,true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = at+Vector2(180,0)
	g.board.handle_pointer(drag)
	touch(g.board,at,0,false)
	touch(g.board,at,1,false)
	check(g.choosing_eraser and before == store.last_snapshot and g.board.zoom_factor>1.0,"pinch preserves item and target")
	app.request_back()
	check(not g.choosing_eraser and before == store.last_snapshot,"first Back cancels target")
	await shot("classic-zoom")
	app.request_back()
	check(g.board.zoom_factor == 1.0 and app.screen==app.Screen.GAME,"second Back fits field")
	strip.slots[0].pressed.emit()
	check(g.board.hinted!="" and store.last_snapshot.inventory.stock.hint==0 and app.session.coins==200,"stocked item consumed once")
	check(not app.boosters.visible,"return to gameplay")
	strip.slots[2].pressed.emit()
	check(g.choosing_eraser,"target can be selected again")
	app.open_settings()
	check(not g.choosing_eraser and app.settings.visible,"settings cancels target")
	app.close_settings()
	end_board()
	print("Night04 Classic controls: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
