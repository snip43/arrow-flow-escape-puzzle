extends "res://tests/stage2k_audit.gd"

# Keep the standard comparison intact. Check if idle time on the two outliers
# is unavoidable, using only different limits on simultaneous flights.
func _initialize() -> void:
	var examples:={}
	for id in [17,60]:
		var b:=Rush.Boards.at(id-1,2)
		var order:Array=Solver.solve(b.size,b.paths).solution
		var best:={}
		for cap in [3,2,4,5]:
			var result:=limited(id-1,order,cap)
			if result.is_empty(): continue
			if best.is_empty() or result.idle<best.idle:
				best=result
				best.cap=cap
			if best.idle==0: break
		if best.is_empty() or best.idle>=1.5:
			printerr("No low-idle alternate ",id)
			quit(1)
			return
		examples[str(id)]=best
		print("Rush ",id," cap ",best.cap," idle ",best.idle," elapsed ",best.seconds)
	var f:=FileAccess.open(OS.get_environment("K2").path_join("alternatives.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(examples))
	f.close()
	quit()

func limited(index:int, priority:Array, cap:int) -> Dictionary:
	var a := Rush.new()
	a.reset(index)
	var idle := 0
	var peak := 0
	var launches := []
	while a.state != a.State.WON and a.tick < 240 * a.HZ and a.lives == 3:
		if a.flights.size()<cap:
			for key in priority:
				if key not in a.model.ids() or a.model.intersects_flight(key,a.flights): continue
				if not a.Shared.safe_at(a,key,0): continue
				a.launch(key,a.generation,true)
				if not a.flights.has(key): return {}
				launches.append([key,a.tick])
				peak = maxi(peak,a.flights.size())
				break
		if a.flights.is_empty(): idle += STEP
		a.advance(float(STEP)/a.HZ)
	if a.state != a.State.WON or a.lives != 3 or launches.size() != priority.size() or peak<2: return {}
	return {"seconds":float(a.tick)/a.HZ,"idle":float(idle)/a.HZ,"peak":peak,"launches":launches}
