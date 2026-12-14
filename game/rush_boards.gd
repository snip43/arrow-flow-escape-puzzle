extends RefCounted

# Coordinates are tail first, in board-local cells. The listed order is a legal solution.
const ORIGINAL := [
	{"id":"perimeter_01", "size":Vector2i(5,5), "lap":12.0, "phase":0.05, "length":2.0, "radius":0.095,
	"paths":{
		"A":[Vector2i(2,2),Vector2i(2,1),Vector2i(2,0)],
		"B":[Vector2i(0,3),Vector2i(0,2),Vector2i(1,2)],
		"C":[Vector2i(4,4),Vector2i(3,4),Vector2i(3,3)]}},
	{"id":"perimeter_02", "size":Vector2i(6,6), "lap":8.0, "phase":0.31, "length":2.5, "radius":0.095,
	"paths":{
		"A":[Vector2i(4,1),Vector2i(4,2),Vector2i(5,2)],
		"B":[Vector2i(3,0),Vector2i(3,1),Vector2i(3,2),Vector2i(3,3)],
		"C":[Vector2i(1,4),Vector2i(1,3),Vector2i(2,3)],
		"D":[Vector2i(5,5),Vector2i(4,5),Vector2i(4,4)]}},
	{"id":"perimeter_03", "size":Vector2i(7,7), "lap":5.0, "phase":0.62, "length":3.0, "radius":0.095,
	"paths":{
		"A":[Vector2i(2,1),Vector2i(2,0),Vector2i(1,0)],
		"B":[Vector2i(5,3),Vector2i(5,2),Vector2i(5,1),Vector2i(6,1)],
		"C":[Vector2i(0,3),Vector2i(1,3),Vector2i(1,2),Vector2i(1,1)],
		"D":[Vector2i(3,6),Vector2i(4,6),Vector2i(4,5),Vector2i(4,4)],
		"E":[Vector2i(6,4),Vector2i(6,5),Vector2i(5,5)]}}
]

const Model := preload("res://game/board_model.gd")
const CATALOG_PATH := "res://levels/data/rush.json"
const CATALOG_SIZE := 100
static var BOARDS: Array = load_catalog()
static var IDS: Array = BOARDS.map(func(board): return board.id)

const V2_FILE := "res://levels/data/rush_v2.json"
const V2_ID := "5d323af0cf6d9d12ecda7b12123be7742c589a9a9d8f60345cf1a4fd8663cda4"
static var current: Array = load_current()

static func at(index:int, revision:int) -> Dictionary:
	var rows := BOARDS if revision==1 else current
	if revision not in [1,2] or index<0 or index>=rows.size(): return {}
	return rows[index]

static func load_current() -> Array:
	if FileAccess.get_sha256(V2_FILE)!=V2_ID: return []
	var payload=JSON.parse_string(FileAccess.get_file_as_string(V2_FILE))
	if not payload is Dictionary or payload.get("revision")!=2 or JSON.stringify(payload.get("intro_laps"))!="[12,8,7.6]": return []
	var rows:=decode_catalog(payload.get("levels"))
	if rows.size()!=CATALOG_SIZE: return []
	for i in ORIGINAL.size(): rows[i].lap=payload.intro_laps[i]
	return rows

static func load_catalog() -> Array:
	var parser := JSON.new()
	var error := parser.parse(FileAccess.get_file_as_string(CATALOG_PATH))
	if error != OK:
		push_error("Rush catalog %s, line %d: %s" % [CATALOG_PATH, parser.get_error_line(), parser.get_error_message()])
		return []
	var boards := decode_catalog(parser.data)
	if boards.is_empty():
		push_error("Rush catalog failed schema, ID, geometry or solution validation: " + CATALOG_PATH)
	return boards

static func valid_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(value))

static func valid_pair(pair: Variant) -> bool:
	if not pair is Array or pair.size() != 2: return false
	for value in pair:
		if not valid_number(value) or value != floor(value) or value < 0 or value > 128: return false
	return true

static func decode_catalog(rows: Variant) -> Array:
	if not rows is Array or rows.size() + ORIGINAL.size() != CATALOG_SIZE: return []
	var boards := ORIGINAL.duplicate(true)
	for raw in rows:
		if not raw is Dictionary or raw.get("id") != "perimeter_%02d" % (boards.size()+1): return []
		if not valid_pair(raw.get("size")) or not raw.get("paths") is Dictionary: return []
		for key in ["length","lap","radius","phase"]:
			if not valid_number(raw.get(key)): return []
		if raw.lap <= 0 or raw.length <= 0 or raw.length >= 2*(raw.size[0]+raw.size[1]) or raw.radius <= 0 or raw.phase < 0 or raw.phase >= 1: return []
		var row: Dictionary = raw.duplicate(true)
		if row.has("second_phase"):
			if not valid_number(row.second_phase) or row.second_phase < 0 or row.second_phase >= 1: return []
			var perimeter: float = 2*(raw.size[0]+raw.size[1]+2-4*0.55) + TAU*0.55
			var separation := absf(row.phase-row.second_phase)
			if minf(separation,1.0-separation)*perimeter <= row.length + 1.0: return []
		row.size = Vector2i(row.size[0], row.size[1])
		for key in row.paths:
			if not row.paths[key] is Array: return []
			for cell in row.paths[key]:
				if not valid_pair(cell): return []
			row.paths[key] = row.paths[key].map(func(cell): return Vector2i(cell[0], cell[1]))
		var model := Model.new()
		if not model.load_level(row.size, row.paths): return []
		for key in row.paths:
			if not model.remove(key): return []
		boards.append(row)
	return boards
