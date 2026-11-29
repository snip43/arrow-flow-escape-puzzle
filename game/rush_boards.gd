extends RefCounted

# Coordinates are tail first, in board-local cells. The listed order is a legal solution.
const BOARDS := [
	{"size":Vector2i(5,5), "lap":12.0, "phase":0.05, "length":1.25, "radius":0.095,
	"paths":{
		"A":[Vector2i(2,2),Vector2i(2,1),Vector2i(2,0)],
		"B":[Vector2i(0,3),Vector2i(0,2),Vector2i(1,2)],
		"C":[Vector2i(4,4),Vector2i(3,4),Vector2i(3,3)]}},
	{"size":Vector2i(6,6), "lap":8.0, "phase":0.31, "length":1.50, "radius":0.095,
	"paths":{
		"A":[Vector2i(4,1),Vector2i(4,2),Vector2i(5,2)],
		"B":[Vector2i(3,0),Vector2i(3,1),Vector2i(3,2),Vector2i(3,3)],
		"C":[Vector2i(1,4),Vector2i(1,3),Vector2i(2,3)],
		"D":[Vector2i(5,5),Vector2i(4,5),Vector2i(4,4)]}},
	{"size":Vector2i(7,7), "lap":5.0, "phase":0.62, "length":1.65, "radius":0.095,
	"paths":{
		"A":[Vector2i(2,1),Vector2i(2,0),Vector2i(1,0)],
		"B":[Vector2i(5,3),Vector2i(5,2),Vector2i(5,1),Vector2i(6,1)],
		"C":[Vector2i(0,3),Vector2i(1,3),Vector2i(1,2),Vector2i(1,1)],
		"D":[Vector2i(3,6),Vector2i(4,6),Vector2i(4,5),Vector2i(4,4)],
		"E":[Vector2i(6,4),Vector2i(6,5),Vector2i(5,5)]}}
]
