extends RefCounted

const Model := preload("res://game/board_model.gd")
const Motion := preload("res://game/arrow_motion.gd")
const Patrol := preload("res://game/perimeter_patrol.gd")
const Boards := preload("res://game/rush_boards.gd")
const Effects := preload("res://game/rush_effects.gd")
const Shared := preload("res://game/rush_shared.gd")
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
var freeze_ticks := 0
var slow_ticks := 0
var phase_delay_halves := 0
var shield := false
var shield_flight := false
var extended := false
var pulse_ticks := 0
var ghost_flight := false
var shared := false
var erased := []
var hint_id := ""
var hint_ticks := 0
var hint_window := 0

func clear_hint() -> void:
	hint_id=""
	hint_ticks=0
	hint_window=0

func phase_time() -> float:
	return float(2*tick-phase_delay_halves)/(2*HZ)

func can_activate(item: String) -> bool:
	if paused or state!=State.ACTIVE: return false
	return effects_compatible(item)

func effects_compatible(item: String) -> bool:
	match item:
		"freeze","slow","pulse": return freeze_ticks==0 and slow_ticks==0 and pulse_ticks==0 and not patrol.reversed
		"reverse": return freeze_ticks==0 and slow_ticks==0 and pulse_ticks==0
		"ghost": return not shield
		"shield": return not shield
		"hint": return hint_ticks==0
		"portal": return not shield
		"eraser": return true
	return false

func activate(item: String) -> bool:
	if not can_activate(item): return false
	if item in ["freeze","slow","pulse","reverse"]: clear_hint()
	match item:
		"freeze": freeze_ticks=Effects.FREEZE_SECONDS*HZ
		"slow": slow_ticks=Effects.SLOW_SECONDS*HZ
		"shield": shield=true
		"reverse": patrol.set_reversed(not patrol.reversed)
		"pulse": pulse_ticks=Effects.PULSE_SECONDS*HZ
		"ghost": return false  # A ghost needs an explicit launch target.
	if item in Effects.EXPANSION: extended=true
	return true

func launch_ghost(id: String) -> bool:
	if not can_activate("ghost") or not model.can_exit(id): return false
	launch(id,generation)
	extended=true
	ghost_flight=true
	return true

func reset(board_index: int) -> void:
	generation += 1
	index = board_index
	var board: Dictionary = Boards.BOARDS[index]
	var loaded := model.load_level(board.size,board.paths)
	assert(loaded)
	patrol = Patrol.new(board)
	total = model.ids().size()
	freeze_ticks=0
	slow_ticks=0
	phase_delay_halves=0
	shield=false
	shield_flight=false
	extended=false
	pulse_ticks=0
	ghost_flight=false
	shared=false
	erased=[]
	clear_hint()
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
	shield_flight = false
	ghost_flight = false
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
	if state==State.LOST: clear_hint()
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
	var epoch := generation
	for step in steps:
		if paused or generation!=epoch: break
		var previous_phase := phase_time()
		var rate := 1.0
		var intangible := pulse_ticks>0
		if intangible: pulse_ticks-=1
		if freeze_ticks>0:
			rate=0.0
			phase_delay_halves+=2
			freeze_ticks-=1
		elif slow_ticks>0:
			rate=Effects.HALF_RATE
			phase_delay_halves+=1
			slow_ticks-=1
		elif patrol.reversed:
			rate=-1.0
			phase_delay_halves+=4
		tick += 1
		if hint_ticks>0:
			hint_ticks-=1
			if hint_ticks==0: clear_hint()
		if tick >= flash_until: flash = ""
		if state != State.MOVING: continue
		# Keep the original snake on its rail until its last stroke clears the track.
		var limit := motion.travel + 0.75
		var next := minf(limit, float(tick-start_tick)*EXIT_SPEED/HZ)
		var duration := (next-distance)/EXIT_SPEED
		var hit := not (intangible or ghost_flight or shield_flight) and patrol.swept(motion,distance,previous_phase,duration,EXIT_SPEED,0.0,rate)
		if hit and not shield:
			penalty(moving)
		else:
			distance = next
			if hit:
				shield=false
				shield_flight=true
				feedback.emit("shield")
				if paused or generation!=epoch: break
			if distance >= limit:
				if moving==hint_id: clear_hint()
				model.remove(moving)
				moving = ""
				motion = null
				shield_flight=false
				ghost_flight=false
				state = State.WON if model.ids().is_empty() else State.ACTIVE
				feedback.emit("victory" if state == State.WON else "exit")
		if state in [State.WON,State.LOST]: break
