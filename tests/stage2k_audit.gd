extends SceneTree

# Run against an unchanged project. Output goes outside res://.
const Catalog := preload("res://levels/level_catalog.gd")
const Metrics := preload("res://game/level_metrics.gd")
const Solver := preload("res://game/level_solver.gd")
const Rush := preload("res://game/rush_attempt.gd")
const PHASES := 60
const STEP := 12

func play(index:int, priority:Array, parallel:bool) -> Dictionary:
	var a := Rush.new()
	a.reset(index)
	var idle := 0
	var peak := 0
	var launches := []
	while a.state != a.State.WON and a.tick < 240 * a.HZ and a.lives == 3:
		if parallel or a.flights.is_empty():
			for key in priority:
				if key not in a.model.ids() or a.model.intersects_flight(key,a.flights): continue
				if not a.Shared.safe_at(a,key,0): continue
				a.launch(key,a.generation,parallel)
				if not a.flights.has(key): return {}
				launches.append([key,a.tick])
				peak = maxi(peak,a.flights.size())
				break
		if a.flights.is_empty(): idle += STEP
		a.advance(float(STEP)/a.HZ)
	if a.state != a.State.WON or a.lives != 3 or launches.size() != priority.size(): return {}
	return {"seconds":float(a.tick)/a.HZ,"idle":float(idle)/a.HZ,"peak":peak,"launches":launches}

func patrol_samples(board:Dictionary) -> Array:
	var patrol := Rush.Patrol.new(board)
	var masks := []
	for key in board.paths:
		var motion := Rush.Motion.new(board.paths[key],board.size)
		var duration:float = (motion.travel + .75)/Rush.EXIT_SPEED
		var mask := ""
		for i in PHASES:
			var hit := patrol.swept(motion,0.0,board.lap*i/PHASES,duration,Rush.EXIT_SPEED)
			mask += "0" if hit else "1"
		masks.append(mask)
	return masks

func _initialize() -> void:
	var catalog := Catalog.new()
	var rows := []
	if Rush.Boards.BOARDS.size() != 100:
		quit(1)
		return
	for mode in ["Classic","Rush"]:
		for index in 100:
			var id:int = index + 1
			var b:Dictionary = catalog.get_level(id) if mode == "Classic" else Rush.Boards.BOARDS[index]
			if b.has("error") or (mode == "Rush" and b.id != "perimeter_%02d" % id):
				printerr(mode,id," catalog error ",b.get("error"))
				quit(1)
				return
			var g := Solver.solve(b.size,b.paths)
			if not g.solvable or not Solver.replay(b.size,b.paths,g.solution):
				printerr(mode,id," solver error")
				quit(1)
				return
			var row := {"mode":mode,"id":id,"w":b.size.x,"h":b.size.y,"paths":{},
				"signature":Metrics.signature(b.size,b.paths).sha256_text(),"graph":g}
			for key in b.paths:
				row.paths[key] = []
				for p in b.paths[key]: row.paths[key].append([p.x,p.y])
			if mode == "Rush":
				for k in ["lap","phase","second_phase","length","radius"]:
					if b.has(k): row[k] = b[k]
				row.masks = patrol_samples(b)
				row.serial = play(index,g.solution,false)
				row.parallel = play(index,g.solution,true)
				if row.serial.is_empty() or row.parallel.is_empty():
					printerr("No clean replay for ",id)
					quit(1)
					return
			else:
				row.tier = b.tier
			rows.append(row)
			if id % 10 == 0: print(mode," ",id," verified")
	var out := FileAccess.open(OS.get_environment("AF_METRICS"),FileAccess.WRITE)
	if out == null:
		quit(1)
		return
	out.store_string(JSON.stringify(rows))
	out.close()
	print("STAGE_2K verified ",rows.size()," boards, 200 Rush wins at 3 lives")
	quit(0)
