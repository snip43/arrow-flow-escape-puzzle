extends SceneTree

const Pilot := preload("res://tests/stage2k1/boards.gd")
const STEP := 12

# Same priority, scheduler, tick rate, no boosts and no waiting queue as 2K.
func play(b:Dictionary, id:int, priority:Array, parallel:bool) -> Dictionary:
	var a := Pilot.attempt(b,id)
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
	return {"lives":a.lives,"seconds":float(a.tick)/a.HZ,"idle":float(idle)/a.HZ,"peak":peak,"launches":launches}

func signatures() -> Dictionary:
	# Canonicalize only. Do not play or validate unrelated campaign levels.
	var seen := {}
	var classic = JSON.parse_string(FileAccess.get_file_as_string(Pilot.Classic.FILE))
	for row in classic:
		var paths := {}
		for arrow in row.arrows:
			paths[arrow.id]=arrow.path.map(func(p): return Vector2i(p[0],p[1]))
		seen[Pilot.Metrics.signature(Vector2i(row.width,row.height),paths)]=true
	for b in Pilot.Rush.Boards.BOARDS:
		seen[Pilot.Metrics.signature(b.size,b.paths)]=true
	return seen

func _initialize() -> void:
	var seen := signatures()
	var dest:=OS.get_environment("PILOT_OUT").path_join("boards.json")
	var results := []
	if seen.size()!=200 or Pilot.Rush.HZ!=120 or Pilot.Rush.EXIT_SPEED!=6.5:
		quit(1)
		return
	for pair in Pilot.PAIRS:
		var mode:String=pair[0]
		var id:int=pair[1]
		var b:=Pilot.get_board(mode,id,true)
		if b.is_empty():
			printerr("Invalid fixture ",pair)
			quit(1)
			return
		var signature:=Pilot.Metrics.signature(b.size,b.paths)
		if seen.has(signature):
			printerr("Duplicate ",pair)
			quit(1)
			return
		seen[signature]=true
		var g:=Pilot.Solver.solve(b.size,b.paths)
		var row:={"id":id,"mode":mode,"signature":signature,"w":b.size.x,"h":b.size.y,"paths":{},"graph":g}
		for key in b.paths:
			row.paths[key]=b.paths[key].map(func(p): return [p.x,p.y])
		if mode=="Rush":
			for key in ["lap","length","radius","phase","second_phase"]:
				if b.has(key): row[key]=b[key]
			row.serial=play(b,id,g.solution,false)
			row.parallel=play(b,id,g.solution,true)
			if row.serial.is_empty() or row.parallel.is_empty():
				printerr("No clean replay ",pair)
				quit(1)
				return
			print(pair," idle ",row.parallel.idle," peak ",row.parallel.peak)
		else:
			print(pair," decoded, solution and reverse witness replayed")
		results.append(row)
	var file:=FileAccess.open(dest,FileAccess.WRITE)
	file.store_string(JSON.stringify(results))
	file.close()
	print("SIGNATURES ",seen.size()," validated ",results.size())
	quit()
