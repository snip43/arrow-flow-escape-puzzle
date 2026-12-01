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

static var BOARDS: Array = load_catalog()
static var IDS: Array = BOARDS.map(func(board): return board.id)

static func load_catalog() -> Array:
	var boards := ORIGINAL.duplicate(true)
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://levels/data/rush.json"))
	for row in rows:
		row.size = Vector2i(row.size[0], row.size[1])
		for key in row.paths:
			row.paths[key] = row.paths[key].map(func(cell): return Vector2i(cell[0], cell[1]))
		boards.append(row)
	return boards
