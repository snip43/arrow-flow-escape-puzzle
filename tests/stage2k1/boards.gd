extends RefCounted

const Classic := preload("res://levels/level_catalog.gd")
const Rush := preload("res://game/rush_attempt.gd")
const Solver := preload("res://game/level_solver.gd")
const Metrics := preload("res://game/level_metrics.gd")
const PAIRS := [["Classic",12],["Classic",32],["Classic",40],["Classic",55],["Classic",70],["Classic",85],
	["Rush",20],["Rush",55],["Rush",100]]

static func get_board(mode:String,id:int,pilot:bool) -> Dictionary:
	if not [mode,id] in PAIRS: return {}
	var classic := mode=="Classic"
	var old:Dictionary = Classic.new().get_level(id) if classic else Rush.Boards.BOARDS[id-1].duplicate(true)
	if old.has("error"): return {}
	if not pilot: return old
	var path := "res://tests/fixtures/stage2k1/%s-%d.json" % [mode.to_lower(),id]
	var row = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not row is Dictionary or row.get("variant")!="2k1" or row.get("mode")!=mode or row.get("level")!=id: return {}
	if row.get("width")!=old.size.x or row.get("height")!=old.size.y: return {}
	if not row.get("arrows") is Array or not row.get("solution") is Array: return {}
	var paths := {}
	for arrow in row.arrows:
		if not arrow is Dictionary or not arrow.get("id") is String or not arrow.get("path") is Array: return {}
		if paths.has(arrow.id) or not old.paths.has(arrow.id) or arrow.path.size()!=old.paths[arrow.id].size(): return {}
		var points := []
		for xy in arrow.path:
			if not Rush.Boards.valid_pair(xy): return {}
			points.append(Vector2i(xy[0],xy[1]))
		paths[arrow.id]=points
	if paths.size()!=old.paths.size(): return {}
	var g := Solver.solve(old.size,paths)
	if not g.solvable or g.solution!=row.solution or not Solver.replay(old.size,paths,row.solution): return {}
	if classic:
		var reverse := paths.keys()
		reverse.reverse()
		if row.get("witness")!=reverse or row.get("tier")!=old.tier: return {}
		# Feed the normal catalog decoder an in-memory record, never a replacement file.
		var data := {"seed":0,"paths":paths,"solution":row.solution,"witness":reverse,
			"metrics":Metrics.measure(old.size,paths,g)}
		var checked := Classic.decode(id,Classic.encode(id,data))
		if checked.has("error") or checked.metrics.cells!=old.metrics.cells: return {}
		return checked
	if row.get("board_id")!=old.id or not row.get("patrol") is Dictionary: return {}
	for key in ["lap","length","radius","phase","second_phase"]:
		if row.patrol.has(key)!=old.has(key) or row.patrol.get(key)!=old.get(key): return {}
	if paths.keys()!=row.solution: return {}
	old.paths=paths
	return old

# Only the fresh instance receives the supplied geometry. No change to BOARDS.
static func attempt(b:Dictionary,id:int) -> Rush:
	var a := Rush.new()
	if not a.model.load_level(b.size,b.paths): return null
	a.index=id-1
	a.generation=1
	a.total=b.paths.size()
	a.patrol=Rush.Patrol.new(b)
	a.state=a.State.ACTIVE
	return a
