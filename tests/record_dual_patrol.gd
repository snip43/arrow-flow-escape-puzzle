extends "res://tests/stage_1e_3b_2.gd"

func run() -> void:
	root.size = Vector2i(432,768)
	store = Fixture.make_store()
	mount()
	for index in 54: check(app.rush_progress.complete(index),"isolated unlock")
	app.open_rush()
	app.rush_hub.play()
	var r = app.rush
	r.set_process(false)
	check(r.attempt.index==54 and r.attempt.patrol.companion!=null,"both patrols on board 55")
	for frame in 120:
		r._process(1.0/30)
		await process_frame
	check(r.attempt.tick==480 and r.attempt.lives==3,"four seconds of motion without input")
	app.free()
	for f in [store,rush_files,preference_files]: check(Fixture.clean(f),"fixture cleanup")
	print("Dual patrol recording: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
