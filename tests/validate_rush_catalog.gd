extends SceneTree

const Boards := preload("res://game/rush_boards.gd")

func _initialize() -> void:
	var rows: Variant = JSON.parse_string(FileAccess.get_file_as_string(Boards.CATALOG_PATH))
	if Boards.BOARDS.size() != Boards.CATALOG_SIZE or not rows is Array:
		quit(1)
		return
	var invalid := [null, [], rows.slice(1)]
	for patch in [{"id":"perimeter_01"},{"size":[4.5, 6]}, {"lap":0},
			{"phase":-1}, {"length":99999}, {"paths":{"A":[[0,0],[1.5,0]]}},
			{"paths":{"A":[[0,0],[1,1]]}}, {"paths":{"A":[[0,0],[1,0]],"B":[[1,0],[2,0]]}},
			{"paths":{"A":[[0,0],[1,0]],"B":[[2,0],[3,0]]}}]:
		var copy: Array = rows.duplicate()
		copy[0] = rows[0].duplicate()
		copy[0].merge(patch,true)
		invalid.append(copy)
	for value in invalid:
		if not Boards.decode_catalog(value).is_empty():
			printerr("Invalid catalog accepted")
			quit(1)
			return
	print("Validated ", Boards.BOARDS.size(), " boards and rejected ",invalid.size()," malformed catalogs.")
	quit(0)
