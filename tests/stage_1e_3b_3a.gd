extends "res://tests/stage_1e_3b_1.gd"

func board_limit() -> int: return 20

func trace_directory() -> String: return "res://docs/diagnostics/stage_1e_3b_3a/"

func run() -> void:
	var catalog: Array = Boards.BOARDS
	check(catalog.size()>=board_limit() and Boards.IDS.size()==catalog.size(),"accepted catalog prefix and ID count")
	var traces := []
	for i in board_limit():
		var board: Dictionary = catalog[i]
		check(board.id=="perimeter_%02d" % (i+1),"stable catalog ID")
		var attempt := Attempt.new()
		attempt.reset(i)
		check(attempt.model.ids().size()==board.paths.size(),"validated orthogonal board")
		var launches := solve(i,120,true)
		var passes := {}
		for fps in [30,60]:
			passes[str(fps)] = solve(i,fps,false)
			check(passes[str(fps)]==launches,"same solution across FPS")
		passes["120"]=launches
		var moves := []
		var cells := 0
		var unsafe := 0
		var keys: Array = board.paths.keys()
		for j in launches.size():
			var key: String = keys[j]
			var motion := Motion.new(board.paths[key],board.size)
			var hits := 0
			for phase in 32:
				if attempt.patrol.swept(motion,0,board.lap*phase/32.0,(motion.travel+0.75)/attempt.EXIT_SPEED,attempt.EXIT_SPEED):
					hits+=1
			unsafe+=hits
			cells+=board.paths[key].size()
			moves.append({"id":key,"path_cells":board.paths[key].size(),"unsafe_samples":hits,"launch_tick":launches[j],"certified_ticks":[launches[j]-30,launches[j]+30]})
		check(moves.size()==board.paths.size(),"complete trace")
		traces.append({"id":board.id,"width":board.size.x,"height":board.size.y,"arrows":keys.size(),"occupied_cells":cells,"density":float(cells)/(board.size.x*board.size.y),"lap_seconds":board.lap,"patrol_cells":board.length,"tick_hz":attempt.HZ,"unsafe_fraction":float(unsafe)/(32*keys.size()),"phase_samples_per_move":32,"moves":moves,"launch_ticks_by_fps":passes})
	var dir := trace_directory()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var file := FileAccess.open(dir+"solutions.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(traces,"  ")+"\n")
	file.close()
	print("CATALOG: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
