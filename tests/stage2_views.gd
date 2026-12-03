extends "res://tests/stage_1e_4b_1.gd"

var view:=SubViewport.new()
var out:=OS.get_environment("ARROW_STAGE2_SHOTS")
var theme_name:="dark"

func mount() -> void:
	if is_instance_valid(app): app.free()
	app=load("res://scenes/app.tscn").instantiate()
	app.feedback.output_enabled=false
	app.store=store
	app.rush_progress=RushSave.new(rush_files.directory)
	app.feedback.preferences=Prefs.new(preference_files.directory)
	view.add_child(app)

func shot(id:String) -> void:
	# Let a real notification finish before capturing the underlying screen.
	if app.collection.toast.is_visible_in_tree() and id!="award":
		await app.collection.timer.finished
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	var png:=view.get_texture().get_image()
	var name:="%dx%d-%s-%s.png" % [view.size.x,view.size.y,theme_name,id]
	check(png.get_size()==view.size and png.save_png(out.path_join(name))==OK,"original "+name)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	view.size_2d_override_stretch=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	store=Fixture.make_store()
	rush_files=Fixture.make_store()
	preference_files=Fixture.make_store()
	check(Fixture.seed_profile(store,2,500),"isolated funded QA profile")
	mount()
	for size in [Vector2i(360,640),Vector2i(540,960),Vector2i(432,960),Vector2i(1080,2400)]:
		view.size=size
		view.size_2d_override=Vector2i(1080,roundi(1080.0*size.y/size.x))
		for mode in ["dark","light"]:
			theme_name=mode
			app.display.write_option("appearance",mode)
			app.update_appearance()
			app.show_menu()
			await screens()
	app.free()
	for folder in [store,rush_files,preference_files]:
		check(Fixture.clean(folder),"clean synthetic test directory")
	print("STAGE2 VIEWS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func screens() -> void:
	await shot("home")
	var m=app.menu
	check(m.get_node("Wallet").text=="500 Coins","actual wallet")
	check(m.get_node("Timed").disabled and m.get_node("Opposite").disabled and m.get_node("Video").disabled,"future modes and ad inert")
	for id in ["Classic","Levels","Collection","Settings","Shop","Rush"]:
		m.get_node(id).pressed.emit()
		match id:
			"Classic","Levels": check(app.selector.is_visible_in_tree(),"levels opened")
			"Settings": check(app.settings.is_visible_in_tree(),"settings opened")
			"Collection": check(app.collection.is_visible_in_tree(),"album opened")
			"Shop": check(app.shop.is_visible_in_tree(),"shop opened")
			"Rush": check(app.rush_hub.is_visible_in_tree(),"Rush opened")
		app.request_back()
		check(m.is_visible_in_tree(),"returned from "+id)
	app.last_campaign.write_option("mode","rush")
	app.show_menu()
	m.get_node("Play").pressed.emit()
	check(app.screen==app.Screen.RUSH and app.rush.attempt.index==0,"continue Rush")
	app.leave_rush_board(false)
	app.show_menu()
	app.last_campaign.write_option("mode","classic")
	m.get_node("Play").pressed.emit()
	check(app.screen==app.Screen.GAME and app.game.level_id==app.session.next_incomplete(),"continue Classic")
	app.back()
	app.show_menu()

