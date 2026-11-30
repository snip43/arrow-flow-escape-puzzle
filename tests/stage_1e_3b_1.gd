extends SceneTree

const Attempt := preload("res://game/rush_attempt.gd")
const Patrol := Attempt.Patrol
const Motion := Attempt.Motion
const Boards := Attempt.Boards
const Fixture := preload("res://tests/save_fixture.gd")
const App := preload("res://scenes/app.tscn")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL ",label)

func geometry() -> void:
	for config in Boards.BOARDS:
		var p := Patrol.new(config)
		var s := 0.0
		for side in 4:
			s += p.straight.x if side%2==0 else p.straight.y
			var before := p.point(s,true)
			var after := p.point(s+p.QUARTER,true)
			check(absf(before.dot(after))<0.001 and before.cross(after)>0.999,"clockwise tangent")
			for offset in [0.0,p.QUARTER*0.5,p.QUARTER]:
				check(absf(p.point(s+offset).distance_to(p.point(s+offset+0.01))-0.01)<0.0001,"corner arc speed")
			s += p.QUARTER
		check(p.point(-0.12).is_equal_approx(p.point(p.perimeter-0.12)) and p.point(0).distance_to(p.point(p.perimeter))<0.0001,"wrap")
		check(p.shape(0)[1].distance_to(p.shape(config.lap)[1])<0.0001,"lap and body wrap")
	var p := Patrol.new(Boards.BOARDS[0])
	var m := Motion.new(Boards.BOARDS[0].paths.A,Vector2i(5,5))
	var t := (3.1-p.initial)/p.speed
	for d in [1.0,2.0,3.0]:
		check(p.clearance(m,d,t)<0,"moving head/body/tail on red body d="+str(d))
	check(p.clearance(m,0.80,t)>0 and not p.swept(m,0.80,t,0.0001,6.5),"near miss")
	check(p.clearance(m,0,t)>0 and p.clearance(m,4,t+0.005)>0 and p.swept(m,0,t,0.005,800),"tunneling between disjoint endpoints")
	for arc in [2.45,2.45+p.body_length]:
		check(p.clearance(m,1.0,(arc-p.initial)/p.speed)<0,"red head and tail")
	# Put each corner (and the seam) on a swept exit along an outer row.
	var arc := 0.0
	for side in 4:
		arc += p.straight.x if side%2==0 else p.straight.y
		var paths := [[Vector2i(4,1),Vector2i(4,0)],[Vector2i(3,4),Vector2i(4,4)],
			[Vector2i(0,3),Vector2i(0,4)],[Vector2i(1,0),Vector2i(0,0)]]
		var corner_motion := Motion.new(paths[side],Vector2i(5,5))
		# Launch through the last cell on the side shortly before the turn.
		var start_arc := arc - 0.45
		check(p.swept(corner_motion,0.8,(start_arc-p.initial)/p.speed,0.07,6.5),"corner approach "+str(side))
		var boundary := arc + p.QUARTER*0.5
		var contact := p.point(boundary)
		var normal := p.point(boundary,true).orthogonal()
		var synthetic := Motion.new([contact-normal*2,contact-normal],Vector2i(5,5))
		check(p.swept(synthetic,0.8,(boundary-p.initial)/p.speed-0.025,0.05,8),"swept rounded corner "+str(side))
		arc += p.QUARTER
	var seam := p.point(0)
	var across := Motion.new([seam+Vector2.DOWN*2,seam+Vector2.DOWN],Vector2i(5,5))
	check(p.swept(across,0.8,(p.perimeter-p.initial)/p.speed-0.025,0.05,8),"sweep across lap seam")

# Certify an entire launch interval. Shifting launch changes only the patrol's
# position during identical snake travel. Its fins have bounded angular speed.
func window(a: Attempt, id: String, earliest: int) -> int:
	var motion := Motion.new(a.model.path_for(id),a.model.size)
	var duration := (motion.travel+0.75)/a.EXIT_SPEED
	var p := a.patrol
	var padding := (0.5/16.0)*p.speed*(1+(p.FIN+p.WING)/p.CORNER)
	for center_tick in range(earliest+30, earliest+31+ceili(p.perimeter/p.speed*a.HZ),15):
		var safe := true
		for sub in 8:
			var time := float(center_tick)/a.HZ - 0.25 + (sub+0.5)*0.5/8
			if p.swept(motion,0,time,duration,a.EXIT_SPEED,padding):
				safe = false
				break
		if safe: return center_tick
	return -1

func solve(index: int, fps: int, trace: bool) -> Array:
	var a := Attempt.new()
	a.reset(index)
	var result := []
	var earliest := 0
	var order: Array = Boards.BOARDS[index].paths.keys()
	for id in order:
		check(a.model.can_exit(id),"logical order "+id)
		if not a.model.can_exit(id): break
		var launch_tick := window(a,id,earliest)
		check(launch_tick>=0,"half-second window "+id)
		if launch_tick<0: break
		# Schedule the input at an identical simulation instant in each run.
		while a.tick + a.HZ/fps <= launch_tick: a.advance(1.0/fps)
		a.advance(float(launch_tick-a.tick)/a.HZ)
		a.launch(id,a.generation)
		earliest = launch_tick + ceili((a.motion.travel+0.75)/a.EXIT_SPEED*a.HZ) + 12
		while a.state==a.State.MOVING: a.advance(1.0/fps)
		check(not id in a.model.ids() and a.lives==3,"tail cleared "+id)
		result.append(launch_tick)
		if trace: print("WINDOW board=",index+1," arrow=",id," ticks=",launch_tick-30,"..",launch_tick+30," launch=",launch_tick)
	check(a.state==a.State.WON,"solution victory")
	var stop := a.tick
	a.advance(19)
	check(a.tick==stop,"victory freezes")
	return result

func hits() -> void:
	var a := Attempt.new()
	a.reset(0)
	var events := []
	a.feedback.connect(func(key): events.append(key))
	var before := a.model.path_for("A")
	for i in 3:
		# Aim the patrol's body over the up-facing arrow when its head arrives.
		var target := fposmod((3.0-a.patrol.initial)/a.patrol.speed-1.0/a.EXIT_SPEED,12.0)
		var now := float(a.tick)/a.HZ
		a.advance(fposmod(target-now,12.0))
		a.launch("A",a.generation)
		a.launch("A",a.generation)
		a.advance(0.8)
		check(a.lives==2-i and a.model.path_for("A")==before and a.model.ids().size()==3 and events.size()==i+1,"one collision rolls back")
	check(a.state==a.State.LOST and events==["blocked","blocked","blocked"],"defeat and feedback")
	var tick := a.tick
	a.advance(10)
	check(a.tick==tick and a.flash.is_empty(),"defeat freezes motion and ends cosmetic flash")
	var old := a.generation
	a.reset(0)
	a.launch("A",old)
	check(a.tick==0 and a.lives==3 and a.moving=="","reset phase and stale ticket")
	a.launch("B",a.generation)
	check(a.lives==2 and a.state==a.State.ACTIVE,"logical block")
	a.model.remove("C")
	# Leave A as a single legal arrow using an isolated board fixture.
	a.model.load_level(Vector2i(5,5),{"A":before})
	a.advance(fposmod((3.0-a.patrol.initial)/a.patrol.speed-1.0/a.EXIT_SPEED,12.0))
	a.launch("A",a.generation)
	a.advance(1)
	check(a.model.ids()==["A"] and a.state==a.State.ACTIVE and a.lives==1,"final collision cannot win")
	a.reset(0)
	a.launch("A",a.generation)
	a.advance(0.05)
	var d := a.distance
	tick = a.tick
	a.paused = true
	a.advance(100)
	check(a.distance==d and a.tick==tick,"in-flight pause")
	a.paused = false
	a.advance(1.0/a.HZ)
	check(a.tick==tick+1,"unpaused one step")
	a.close()
	a.launch("A",old)
	a.advance(50)
	check(a.state==a.State.CLOSED and a.tick==tick+1,"Back invalidates flight")
	var snapshots := []
	for fps in [1,30,60,120]:
		a.reset(0)
		a.launch("A",a.generation)
		for frame in fps: a.advance(1.0/fps)
		snapshots.append([a.model.ids(),a.lives,a.tick,a.state])
	check(snapshots.count(snapshots[0])==4,"large delta and FPS equivalence")

func profile_bytes(store) -> Dictionary:
	var bytes := {}
	for file in DirAccess.get_files_at(store.directory):
		bytes[file]=FileAccess.get_file_as_bytes(store.directory.path_join(file))
	return bytes

func touch(board, finger: int, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.pressed = down
	e.position = board.center(Vector2(2,1))
	board.handle_pointer(e)

func interface_tests() -> void:
	var store := Fixture.make_store()
	check(Fixture.seed_profile(store,1,96),"seed Classic")
	var original := profile_bytes(store)
	var app = App.instantiate()
	app.store = store
	app.rush_progress.directory = store.directory.path_join("rush_fixture")
	root.add_child(app)
	app.menu.get_node("Rush").pressed.emit()
	app.rush_hub.play()
	var r = app.rush
	var a: Attempt = r.attempt
	var board = r.board
	touch(board,0,true)
	touch(board,1,true)
	touch(board,1,false)
	touch(board,0,false)
	check(a.state==a.State.ACTIVE and a.lives==3,"two contacts suppress")
	touch(board,0,true)
	touch(board,0,false)
	check(a.state==a.State.MOVING,"positive tap")
	r._process(0.05)
	var old_tick := a.tick
	r.get_node("Layout/Footer/Settings").pressed.emit()
	r._process(2)
	check(app.settings.visible and a.tick==old_tick,"Settings freezes")
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app.back()
	r._process(1)
	check(a.tick==old_tick,"background while Settings closes")
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	r._process(10)
	check(a.tick==old_tick,"unfocused resume")
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	r._process(10)
	check(a.tick==old_tick,"discard first resume delta")
	app.cancel_activation=false
	r._process(1.0/120)
	check(a.tick==old_tick+1,"resume correct flight")
	var d := a.distance
	var phase := a.patrol.shape(float(a.tick)/120)
	board.offset_right -= 190
	board.offset_bottom -= 60
	check(a.distance==d and phase==a.patrol.shape(float(a.tick)/120) and board.hit(board.center(Vector2(2,1)))=="A","resize local positions and tap")
	r.get_node("Layout/Footer/Restart").pressed.emit()
	check(a.state==a.State.ACTIVE and a.tick==0 and a.lives==3,"restart mid-flight")
	for i in 3: r.on_tap("B")
	check(a.state==a.State.LOST and profile_bytes(store)==original,"defeat preserves Classic slots")
	r.navigate("restart")
	r.on_tap("A")
	app.back()
	check(app.screen==app.Screen.RUSH_HUB and app.rush==null and a.state==a.State.CLOSED and profile_bytes(store)==original,"Back during exit preserves profile")
	app.rush_hub.play()
	check(app.rush.attempt.tick==0 and app.rush.attempt.lives==3,"session-only")
	app.back()
	app.back()
	app.play()
	check(app.game.level_id==2 and app.session.coins==96,"Classic still default")
	app.buy_hint(app.game.generation,app.game)
	var paid := profile_bytes(store)
	check(app.base_snapshot.has("checkpoint") and app.session.coins==66,"Classic bought real Hint")
	app.free()
	app=App.instantiate()
	app.store=store
	root.add_child(app)
	app.open_rush()
	check(app.screen==app.Screen.GAME and app.rush==null and app.game.used_hint and profile_bytes(store)==paid,"cold paid checkpoint belongs only to Classic")
	app.free()
	check(Fixture.clean(store),"removed isolated profile")

func run() -> void:
	geometry()
	hits()
	for board in 3:
		var trace := solve(board,120,true)
		for fps in [30,60]: check(trace==solve(board,fps,false),"timings equivalent "+str(fps))
	interface_tests()
	print("STAGE 1E.3B.1: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
