extends RefCounted

# Append IDs when adding boards. Display names and art are independent of save IDs.
const IDS := ["perimeter_01","perimeter_02","perimeter_03"]
var directory: String
var count := 0
var revision := 0
var active := -1
var newer_version := false

func _init(path := "user://rush") -> void:
	directory = path

func slot(i: int) -> String:
	return directory.path_join("progress_%d.json" % i)

func read_record(path: String) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() > 8192: return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary: return {}
	var row: Dictionary = parser.data
	if typeof(row.get("version")) not in [TYPE_FLOAT,TYPE_INT]: return {}
	if row.version != 1:
		if row.version > 1:
			newer_version = true
		return {}
	var prefix = row.get("completed")
	if not prefix is Array or prefix.is_empty() or prefix.size() > IDS.size(): return {}
	if typeof(row.get("revision")) not in [TYPE_FLOAT,TYPE_INT]: return {}
	if row.revision != prefix.size() or row.size() != 3: return {}
	for i in prefix.size():
		if not prefix[i] is String or prefix[i] != IDS[i]: return {}
	return {"version":1,"revision":prefix.size(),"completed":prefix}

func restore() -> void:
	count = 0
	active = -1
	revision = 0
	newer_version = false
	for i in 2:
		var row := read_record(slot(i))
		if not row.is_empty() and row.revision > revision:
			revision = row.revision
			count = row.completed.size()
			active = i

func unlocked(index: int) -> bool:
	return index >= 0 and index < IDS.size() and index <= count

func complete(index: int) -> bool:
	restore()
	if not unlocked(index): return false
	if index < count: return true
	if newer_version or DirAccess.make_dir_recursive_absolute(directory) != OK: return false
	var target := 1 if active == 0 else 0
	var next := {"version":1,"revision":revision+1,"completed":IDS.slice(0,index+1)}
	var path := slot(target)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(next))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok or read_record(tmp) != next or not publish(tmp,path): return false
	active = target
	count = index+1
	revision = next.revision
	return true

func publish(tmp: String, path: String) -> bool:
	return DirAccess.rename_absolute(tmp,path) == OK
