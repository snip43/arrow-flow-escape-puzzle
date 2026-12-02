extends SceneTree

const Classic = preload("res://ui/board.gd")
const Rush = preload("res://ui/rush_board.gd")
const Attempt = preload("res://game/rush_attempt.gd")
var catalog := preload("res://levels/level_catalog.gd").new()
var checks := 0
var failures := 0
var launches := []

func check(ok:bool, detail:String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(detail)

func touch(board, finger:int, at:Vector2, pressed:bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = at
	e.pressed = pressed
	board.handle_pointer(e)

func drag(board, finger:int, at:Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = finger
	e.position = at
	board.handle_pointer(e)

func exercise(board, id:int) -> void:
	root.add_child(board)
	board.size = Vector2(700,900)
	board.tapped.connect(func(key): launches.append(key))
	launches.clear()
	var ids: Array = board.model.ids().duplicate()
	var middle := Vector2(350,450)
	touch(board,0,middle-Vector2(30,0),true)
	touch(board,1,middle+Vector2(30,0),true)
	drag(board,1,middle+Vector2(160,0))
	check(board.zoom_factor == 3.0, "maximum zoom %d" % id)
	touch(board,0,middle,false)
	touch(board,1,middle,false)
	var offset: Vector2 = board.pan
	touch(board,0,middle,true)
	drag(board,0,middle+Vector2(80,20))
	touch(board,0,middle+Vector2(80,20),false)
	check(board.pan != offset and launches.is_empty(),"gesture consumed")
	var tested := false
	for key in ids:
		var at: Vector2 = board.center(board.model.path_for(key)[0])
		if not Rect2(Vector2.ZERO,board.size).has_point(at): continue
		check(board.hit(at) == key,"zoom hit " + str(key))
		touch(board,0,at,true)
		touch(board,0,at,false)
		check(launches == [key],"single release")
		touch(board,0,at,true)
		board.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		touch(board,0,at,false)
		check(launches == [key],"stale release after focus loss")
		touch(board,0,at,true)
		var cancelled := InputEventScreenTouch.new()
		cancelled.index = 0
		cancelled.position = at
		cancelled.canceled = true
		board.handle_pointer(cancelled)
		check(launches == [key],"Android ACTION_CANCEL consumes the contact")
		for press in 2:
			var down := InputEventScreenTouch.new()
			down.position = at
			down.pressed = true
			down.double_tap = press == 1
			board.handle_pointer(down)
			touch(board,0,at,false)
			# The first accepted move locks the board during its presentation.
			board.locked = true
			if board is Rush: board.attempt.state = Attempt.State.MOVING
		check(launches == [key,key],"rapid double tap starts one move while the board is locked")
		if board is Rush: board.attempt.state = Attempt.State.ACTIVE
		board.locked = false
		tested = true
		break
	check(tested and board.model.ids() == ids,"geometry retained")
	check(board.reset_view() and board.zoom_factor == 1 and board.pan == Vector2.ZERO,"reset to fit")
	board.free()

func _initialize() -> void: run.call_deferred()

func run() -> void:
	for id in [1,20,50,75,100]:
		var classic := Classic.new()
		classic.model = Classic.Model.new()
		var data := catalog.get_level(id)
		classic.model.load_level(data.size,data.paths)
		exercise(classic,id)
		var rush := Rush.new()
		var attempt := Attempt.new()
		attempt.reset(id-1)
		rush.attempt = attempt
		rush.model = attempt.model
		exercise(rush,id)
		check(attempt.state == Attempt.State.ACTIVE and attempt.tick == 0 and attempt.lives == 3,"visual transform preserved Rush simulation")
	print("Night04 zoom: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
