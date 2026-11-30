extends "res://tests/capture_stage_1e_1.gd"

const Attempt := preload("res://game/rush_attempt.gd")

var capture_progress := Fixture.make_store()

func mount() -> void:
	if is_instance_valid(app): app.free()
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.store = store
	app.rush_progress.directory = capture_progress.directory
	root.add_child(app)

func stage_id() -> String:
	return "1e_3b_1"

func shot(label: String) -> void:
	await snap(label,Vector2i(540,960))

# Deliver a tap to the real board. Only the host's frame scheduling is replaced,
# so that captures can be reproduced at the collision and at two distinct edges.
func tap_arrow(id: String) -> void:
	var board = app.rush.board
	var pos = board.center(Vector2(board.model.path_for(id)[0]))
	for down in [true,false]:
		var event := InputEventScreenTouch.new()
		event.device = 0
		event.position = pos
		event.pressed = down
		board.handle_pointer(event)

func run() -> void:
	store = Fixture.make_store()
	capture = true
	root.size = Vector2i(540,960)
	check(DirAccess.make_dir_recursive_absolute(capture_directory())==OK,"create evidence directory")
	mount()
	await shot("01_menu")
	app.menu.get_node("Rush").pressed.emit()
	app.rush_hub.play()
	var r = app.rush
	var a: Attempt = r.attempt
	r.set_process(false)
	await shot("02_top_edge")
	r._process(3)
	await shot("03_right_edge")
	var id := "A"
	var target := fposmod((3.0-a.patrol.initial)/a.patrol.speed-1.0/a.EXIT_SPEED,12)
	r._process(fposmod(target-float(a.tick)/a.HZ,12))
	tap_arrow(id)
	while a.state==a.State.MOVING: r._process(1.0/a.HZ)
	check(a.lives==2 and a.flash==id and a.model.ids().size()==3,"collision frame")
	await shot("04_collision")
	for i in 2: tap_arrow("B")
	check(a.state==a.State.LOST,"defeat frame")
	r._process(0.4)
	await shot("05_defeat")
	r.navigate("restart")
	for index in 3:
		for arrow in a.Boards.BOARDS[index].paths:
			var motion := Attempt.Motion.new(a.model.path_for(arrow),a.model.size)
			var duration := (motion.travel+0.75)/a.EXIT_SPEED
			var deadline := a.tick+1500
			while a.patrol.swept(motion,0,float(a.tick)/a.HZ,duration,a.EXIT_SPEED) and a.tick<deadline: r._process(0.05)
			tap_arrow(arrow)
			while a.state==a.State.MOVING: r._process(1.0/a.HZ)
		check(a.state==a.State.WON and a.lives==3,"real UI won board "+str(index+1))
		if index==1: await shot("06_second_board_clear")
		if index<2: r.navigate("next")
	await shot("07_victory")
	app.back()
	app.back()
	app.play()
	check(app.game.level_id==1 and app.session.coins==50,"Classic frame")
	await shot("08_classic")
	app.free()
	check(Fixture.clean(store) and Fixture.clean(capture_progress),"clean fixtures")
	print("CAPTURE Rush: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
