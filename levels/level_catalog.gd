extends RefCounted

const M := preload("res://game/level_metrics.gd")
const Solver := preload("res://game/level_solver.gd")
const Tutorial := preload("res://levels/level_1.gd")
const FILE := "res://levels/data/catalog.json"
const VERSION := 1
const V2_FILE := "res://levels/data/classic_v2.json"
const V2_ID := "e94f1ab1e7919fc8516f8a86cc4ee60356af4657daf7630088f535a929ffd127"
var _rows: Array = []
var revision:int

func _init(version:=1) -> void:
	revision=version

static func label(id:int,version:int) -> String:
	if version==1: return M.TIERS[M.tier(id)]
	if id<=5: return "Tutorial"
	if id<=20: return "Easy"
	if id<=40: return "Normal"
	if id<=60: return "Hard"
	if id<=80: return "Very hard"
	return "Expert"

static func tutorial() -> Dictionary:
	var paths := Tutorial.arrows()
	var graph := Solver.solve(Tutorial.SIZE,paths)
	return {"paths":paths,"solution":Tutorial.SOLUTION.duplicate(),"witness":[],"seed":0,
		"metrics":M.measure(Tutorial.SIZE,paths,graph)}

static func encode(id: int, data: Dictionary) -> Dictionary:
	var t := M.tier(id)
	var size: Vector2i = M.SIZES[t]
	var arrows := []
	for key in data.paths:
		var coords := []
		for cell in data.paths[key]:
			coords.append([cell.x,cell.y])
		arrows.append({"id":key,"path":coords})
	return {"schema_version":1,"generator_version":VERSION,"level_id":id,"width":size.x,"height":size.y,
		"tier":M.TIERS[t],"seed":data.seed,"arrows":arrows,"metrics":data.metrics,
		"solution":data.solution,"witness":data.witness}

static func integer(v: Variant) -> bool:
	return v is int or (v is float and is_finite(v) and floor(v) == v)

static func decode(id: int, row: Variant, version:=1) -> Dictionary:
	if id < 1 or id > 100 or not row is Dictionary:
		return {"error":"invalid ID or record"}
	var t := M.tier(id)
	var size: Vector2i = M.SIZES[t]
	if version not in [1,2] or row.get("level_id")!=id or row.get("width")!=size.x or row.get("height")!=size.y or row.get("tier")!=label(id,version):
		return {"error":"invalid metadata for level %d" % id}
	if version==1 and (row.get("schema_version")!=1 or row.get("generator_version")!=VERSION or not integer(row.get("seed")) or not row.get("metrics") is Dictionary):
		return {"error":"invalid v1 record"}
	if not row.get("arrows") is Array or not row.get("solution") is Array or not row.get("witness") is Array:
		return {"error":"missing arrows or solutions"}
	var paths := {}
	for arrow in row.arrows:
		if not arrow is Dictionary or not arrow.get("id") is String or arrow.id.is_empty() or paths.has(arrow.id) or not arrow.get("path") is Array:
			return {"error":"invalid arrow ID or path"}
		var path := []
		for xy in arrow.path:
			if not xy is Array or xy.size()!=2 or not integer(xy[0]) or not integer(xy[1]) or xy[0]<0 or xy[0]>=size.x or xy[1]<0 or xy[1]>=size.y:
				return {"error":"invalid coordinate in "+arrow.id}
			path.append(Vector2i(xy[0],xy[1]))
		paths[arrow.id] = path
	var graph := Solver.solve(size,paths)
	if not graph.solvable: return {"error":graph.error}
	if not Solver.replay(size,paths,row.solution) or (id > 1 and not Solver.replay(size,paths,row.witness)):
		return {"error":"invalid recorded solution"}
	var metrics := M.measure(size,paths,graph)
	if version==2:
		if JSON.stringify(row.get("structure"))!=JSON.stringify([graph.initial,graph.waves,graph.edges,graph.forced]) or row.solution!=graph.solution:
			return {"error":"invalid v2 structure"}
	elif JSON.stringify(metrics)!=JSON.stringify(row.metrics):
		return {"error":"invalid historic metrics"}
	if id>1 and not M.accepts(t,metrics):
		return {"error":"invalid metrics"}
	return {"paths":paths,"size":size,"tier":row.tier,"seed":int(row.get("seed",0)),"metrics":metrics,
		"solution":row.solution.duplicate(),"witness":row.witness.duplicate()}

func entries() -> Array:
	if not read_catalog():
		return []
	var result := []
	for i in _rows.size():
		var row = _rows[i]
		if not row is Dictionary or row.get("level_id") != i+1 or row.get("tier") != label(i+1,revision):
			return []
		result.append({"id":i+1, "tier":row.tier})
	return result

func read_catalog() -> bool:
	if _rows.is_empty():
		if revision==2:
			if FileAccess.get_sha256(V2_FILE)!=V2_ID: return false
			var doc=JSON.parse_string(FileAccess.get_file_as_string(V2_FILE))
			if not doc is Dictionary or doc.get("revision")!=2 or not doc.get("levels") is Array or doc.levels.size()!=100: return false
			_rows=doc.levels
			return true
		if revision!=1: return false
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(FILE)) != OK or not parser.data is Array or parser.data.size()!=100:
			return false
		_rows = parser.data
	return true

func get_level(id: int) -> Dictionary:
	if id < 1 or id > 100: return {"error":"level ID outside 1..100"}
	if not read_catalog(): return {"error":"invalid level catalog"}
	return decode(id,_rows[id-1],revision)
