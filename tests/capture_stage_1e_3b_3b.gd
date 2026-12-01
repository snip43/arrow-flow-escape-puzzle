extends "res://tests/stage_1e_3b_2.gd"

func stage_id() -> String: return "1e_3b_3b"

func shot(label: String) -> void:
	await snap("%dx%d-%s" % [root.size.x,root.size.y,label],root.size)

func run() -> void:
	capture = true
	root.size = Vector2i(432,960) if "--tall" in OS.get_cmdline_user_args() else Vector2i(540,960)
	check(DirAccess.make_dir_recursive_absolute(capture_directory())==OK,"screenshot directory")
	store = Fixture.make_store()
	check(Fixture.seed_profile(store,1,96),"existing classic profile")
	mount()
	check(app.feedback.preferences.set_option("music",true),"existing settings")
	var classic := bytes_in(store.directory)
	var prefs := bytes_in(preference_files.directory)
	for count in [0,1,3,19,20]:
		if count > 0:
			DirAccess.make_dir_recursive_absolute(rush_files.directory)
			for revision in range(maxi(1,count-1),count+1):
				var ids := []
				for n in revision: ids.append("perimeter_%02d" % (n+1))
				write_text(app.rush_progress.slot((revision-1)%2),JSON.stringify({"version":1,"revision":revision,"completed":ids}))
		var before := bytes_in(rush_files.directory)
		mount()
		check(app.rush_progress.count==count and app.rush_progress.revision==count and app.rush_progress.unlocked(count),"legacy prefix "+str(count))
		check(bytes_in(rush_files.directory)==before,"legacy bytes "+str(count))
	app.open_rush()
	await shot("hub-20-of-100")
	app.open_rush_levels()
	await shot("early-list")
	app.back()
	app.rush_hub.play()
	check(app.rush.attempt.index==20,"Continue from 20")
	app.rush.set_process(false)
	await shot("board-21")
	settle_board(app.rush)
	await shot("victory-next")
	app.rush.navigate("next")
	check(app.rush.attempt.index==21,"Next to board 22")
	app.back()
	for number in [35,50,51,75,100]:
		for index in range(app.rush_progress.count,number-1):
			check(app.rush_progress.complete(index),"prepare isolated prefix")
		app.open_rush_levels()
		if number == 100:
			await settle()
			app.rush_hub.get_node("Scroll").scroll_vertical = 99999
			await shot("late-list")
		app.rush_hub.select(number-1)
		app.rush.set_process(false)
		check(app.rush.attempt.index==number-1,"selected board")
		await shot("board-%d" % number)
		layout_check(app.rush)
		if number < 100: app.back()
	settle_board(app.rush)
	await shot("final")
	var completed := bytes_in(rush_files.directory)
	app.rush.navigate("next")
	check(app.screen==app.Screen.RUSH_LEVELS,"final returns to levels")
	app.rush_hub.select(99)
	app.rush.set_process(false)
	settle_board(app.rush)
	check(app.rush_progress.count==100 and bytes_in(rush_files.directory)==completed,"replay final without rewrite")
	app.back()
	app.back()
	app.back()
	app.play()
	await shot("classic")
	check(classic==bytes_in(store.directory) and prefs==bytes_in(preference_files.directory),"Classic and preference bytes")
	app.free()
	for f in [store,rush_files,preference_files]: check(Fixture.clean(f),"fixture cleanup")
	print("Rush 100 migration/UI: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
