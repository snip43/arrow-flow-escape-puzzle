extends "res://tests/stage_1e_3b_2.gd"

func run() -> void:
	var geometries := {}
	var parameters := []
	for board in Attempt.Boards.BOARDS:
		var paths := []
		for cells in board.paths.values(): paths.append(var_to_str(cells))
		paths.sort()
		var signature := var_to_str([board.size,paths])
		check(not geometries.has(signature),"unique geometry "+board.id)
		geometries[signature]=true
		var phases := [board.phase]
		if board.has("second_phase"): phases.append(board.second_phase)
		parameters.append({"id":board.id, "lap_seconds":board.lap, "length_cells":board.length,
			"radius_cells":board.radius, "initial_phases":phases, "direction":"clockwise"})
	var output := "res://docs/diagnostics/stage_1e_3b_3b"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var file := FileAccess.open(output.path_join("patrols.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(parameters,"  ")+"\n")
	file.close()
	store = Fixture.make_store()
	mount()
	for i in 54: check(app.rush_progress.complete(i),"unlock dual patrol fixture")
	app.open_rush()
	app.rush_hub.play()
	var r = app.rush
	r.set_process(false)
	var a: Attempt = r.attempt
	var id: String = a.model.ids()[0]
	var coord: Vector2 = r.board.center(a.model.path_for(id)[0])
	for event in [[0,true],[1,true],[1,false],[0,false]]:
		var touch := InputEventScreenTouch.new()
		touch.position = coord
		touch.index = event[0]
		touch.pressed = event[1]
		r.board.handle_pointer(touch)
	check(a.lives==3 and a.moving.is_empty() and a.tick==0,"two fingers do not launch on dual patrol")
	r._process(0.375)
	var time := float(a.tick)/a.HZ
	var shapes := [a.patrol.shape(time),a.patrol.companion.shape(time)]
	r.navigate("settings")
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app.back()
	r._process(15)
	var frozen := float(a.tick)/a.HZ
	check(frozen==time and [a.patrol.shape(frozen),a.patrol.companion.shape(frozen)]==shapes,"settings and background freeze both patrols")
	app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	r._process(9)
	check(float(a.tick)/a.HZ==time,"discard resume frame")
	r._process(1.0/a.HZ)
	check(a.tick==roundi(time*a.HZ)+1,"resume at next tick")
	app.free()
	for f in [store,rush_files,preference_files]: check(Fixture.clean(f),"clean isolated stores")
	print("Catalog uniqueness and dual patrol input: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
