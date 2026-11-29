extends RefCounted

const Model := preload("res://game/board_model.gd")
const Motion := preload("res://game/arrow_motion.gd")
const Patrol := preload("res://game/perimeter_patrol.gd")
const Boards := preload("res://game/rush_boards.gd")
const HZ := 120
const EXIT_SPEED := 6.5
enum State { ACTIVE, MOVING, WON, LOST, CLOSED }
signal feedback(key: String)
var model := Model.new()
var patrol: Patrol
var motion: Motion
var state := State.CLOSED
var lives := 3
var tick := 0
var remainder := 0.0
var start_tick := 0
var distance := 0.0
var moving := ""
var flash := ""
var flash_until := 0
var defeat_flash_left := 0.0
var generation := 0
var index := 0
var total := 0
var paused := false

func reset(board_index: int) -> void:
	generation += 1
	index = board_index
	var board: Dictionary = Boards.BOARDS[index]
	var loaded := model.load_level(board.size,board.paths)
	assert(loaded)
	patrol = Patrol.new(board)
	total = model.ids().size()
	lives = 3
	tick = 0
	remainder = 0
	moving = ""
	motion = null
	distance = 0
	flash = ""
	flash_until = 0
	defeat_flash_left = 0.0
	state = State.ACTIVE

func close() -> void:
	generation += 1
	state = State.CLOSED
	motion = null
	moving = ""

func launch(id: String, ticket: int) -> void:
	if paused or ticket != generation or state != State.ACTIVE or not id in model.ids(): return
	if not model.can_exit(id):
		penalty(id)
		return
	moving = id
	motion = Motion.new(model.path_for(id),model.size)
	start_tick = tick
	distance = 0
	state = State.MOVING

func penalty(id: String) -> void:
	motion = null
	moving = ""
	distance = 0
	lives -= 1
	flash = id
	flash_until = tick + 36
	state = State.LOST if lives == 0 else State.ACTIVE
	if state == State.LOST: defeat_flash_left = 0.3
	feedback.emit("blocked")

func advance(delta: float) -> void:
	if paused or delta <= 0: return
	if state == State.LOST and not flash.is_empty():
		defeat_flash_left -= delta
		if defeat_flash_left <= 0: flash = ""
	if state not in [State.ACTIVE,State.MOVING]: return
	remainder += delta * HZ
	var steps := floori(remainder + 0.0000001)
	remainder -= steps
	for step in steps:
		tick += 1
		if tick >= flash_until: flash = ""
		if state != State.MOVING: continue
		# Keep the original snake on its rail until its last stroke clears the track.
		var limit := motion.travel + 0.75
		var next := minf(limit, float(tick-start_tick)*EXIT_SPEED/HZ)
		var duration := (next-distance)/EXIT_SPEED
		if patrol.swept(motion,distance,float(tick-1)/HZ,duration,EXIT_SPEED):
			penalty(moving)
		else:
			distance = next
			if distance >= limit:
				model.remove(moving)
				moving = ""
				motion = null
				state = State.WON if model.ids().is_empty() else State.ACTIVE
				feedback.emit("victory" if state == State.WON else "exit")
		if state in [State.WON,State.LOST]: break
