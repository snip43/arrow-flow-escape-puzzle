extends RefCounted

const DEFAULT := {"music":false,"sfx":true,"vibration":true}
var folder: String
var values := DEFAULT.duplicate()
var revision := 0
var active := -1

func _init(path := "user://preferences") -> void:
	folder = path

func slot(i: int) -> String:
	return folder.path_join("settings_%d.json" % i)

func read_record(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 2048: return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK: return {}
	var row = parser.data
	if not row is Dictionary or row.size()!=3 or row.get("version") != 1 or not row.get("values") is Dictionary: return {}
	if row["values"].size() != DEFAULT.size(): return {}
	var rev = row.get("revision")
	if not (rev is float or rev is int) or not is_finite(rev) or rev != floor(rev) or rev < 1 or rev > 2147483647: return {}
	for key in DEFAULT:
		if not row["values"].get(key) is bool: return {}
	return {"version":1,"revision":int(rev),"values":row["values"]}

func restore() -> void:
	revision = 0
	active = -1
	values = DEFAULT.duplicate()
	for i in 2:
		var row := read_record(slot(i))
		if not row.is_empty() and row.revision > revision:
			revision = int(row.revision)
			active = i
			values = row["values"].duplicate()

func set_option(key: String, enabled: bool) -> bool:
	if not DEFAULT.has(key): return false
	if values[key] == enabled: return true
	if revision == 2147483647 or DirAccess.make_dir_recursive_absolute(folder) != OK: return false
	var next := values.duplicate()
	next[key] = enabled
	var target := 1 if active == 0 else 0
	var path := slot(target)
	var tmp := path+".tmp"
	var record := {"version":1,"revision":revision+1,"values":next}
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(record))
	file.flush()
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or read_record(tmp) != record or DirAccess.rename_absolute(tmp,path) != OK: return false
	values = next
	active = target
	revision += 1
	return true
