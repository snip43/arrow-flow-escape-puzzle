extends "res://tests/stage_1e_3b_3a.gd"

func board_limit() -> int:
	return 50 if "--first-fifty" in OS.get_cmdline_user_args() else 100

func trace_directory() -> String:
	return "res://docs/diagnostics/stage_1e_3b_3b/%d/" % board_limit()

func run() -> void:
	check(Boards.BOARDS.size() == Boards.CATALOG_SIZE, "exact release catalog length")
	if board_limit() == 100:
		dual_patrol_cases()
	super.run()

func dual_patrol_cases() -> void:
	var a := Attempt.new()
	a.reset(54)
	var p := a.patrol
	var other = p.companion
	check(other != null, "two real patrols on board 55")
	if other == null: return
	var first_id: String = a.model.ids()[0]
	var motion := Motion.new(a.model.path_for(first_id),a.model.size)
	var duration := (motion.travel+0.75)/a.EXIT_SPEED
	var hit_tick := -1
	for tick in range(0, ceili(p.perimeter/p.speed*a.HZ), 4):
		var t := float(tick)/a.HZ
		if other.swept_one(motion,0,t,duration,a.EXIT_SPEED,0) and not p.swept_one(motion,0,t,duration,a.EXIT_SPEED,0):
			hit_tick = tick
			break
	check(hit_tick>=0,"second patrol independently obstructs the path")
	if hit_tick<0: return
	var events := []
	a.feedback.connect(func(key): events.append(key))
	a.advance(float(hit_tick)/a.HZ)
	var before := a.model.path_for(first_id)
	a.launch(first_id,a.generation)
	a.advance(duration+0.05)
	check(a.lives==2 and a.model.path_for(first_id)==before and events==["blocked"],"second patrol rolls back exactly once")
	a.reset(54)
	p = a.patrol
	# Force coincident test patrols; the release catalog forbids this geometry.
	p.initial = p.companion.initial
	a.advance(float(hit_tick)/a.HZ)
	var ticket := a.generation
	a.launch(first_id,ticket)
	a.paused = true
	var frozen := a.tick
	a.advance(20)
	check(a.tick==frozen and a.distance==0,"pause freezes both phases and exit")
	a.paused = false
	a.advance(duration+0.05)
	check(events==["blocked","blocked"] and a.lives==2,"simultaneous contact charges once")
	a.reset(54)
	a.launch(first_id,ticket)
	check(a.tick==0 and a.lives==3 and a.moving.is_empty(),"pair resets and rejects stale launch")
	for patrol in [a.patrol, a.patrol.companion]:
		var arc := 0.0
		for side in 4:
			arc += patrol.straight.x if side%2==0 else patrol.straight.y
			var mark: Vector2 = patrol.point(arc+patrol.QUARTER/2)
			var normal: Vector2 = patrol.point(arc+patrol.QUARTER/2,true).orthogonal()
			var probe := Motion.new([mark-normal*2,mark-normal],a.model.size)
			var time: float = (arc+patrol.QUARTER/2-patrol.initial)/patrol.speed
			check(a.patrol.swept(probe,0.8,time-0.025,0.05,8),"pair corner contact")
			arc += patrol.QUARTER
		var seam: Vector2 = patrol.point(0)
		var probe := Motion.new([seam+Vector2.DOWN*2,seam+Vector2.DOWN],a.model.size)
		check(a.patrol.swept(probe,0.8,-patrol.initial/patrol.speed-0.025,0.05,8),"pair seam contact")
