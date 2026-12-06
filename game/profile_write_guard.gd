extends RefCounted

static var held_files := {}

# kill(2) with signal zero checks a numeric PID without signalling its owner.
# Android's toybox can reject signal zero before making the system call.
static func android_reports_missing(pid: int, status: int, diagnostic: String) -> bool:
	if pid <= 0 or pid > 2147483647 or status != 1: return false
	return diagnostic.strip_edges() == "arrow-flow: kill: %d: No such process" % pid

# An already populated directory is published in one rename. Another writer
# cannot replace it. Only the exact owner's token can release the directory.
static func owner_gone(directory: String, token: String, pid: int) -> bool:
	if pid<=0: return false
	if OS.get_name()=="Windows":
		# Windows denies renaming a file while this Godot FileAccess handle
		# is open. The kernel closes it on exit, including forced termination.
		# A reaper that dies after renaming leaves proof for its successor.
		var live := directory.path_join("w-"+token)
		var dead := live+".dead"
		if FileAccess.file_exists(live): return DirAccess.rename_absolute(live,dead)==OK
		return FileAccess.file_exists(dead)
	if pid==OS.get_process_id(): return false
	var output := []
	if OS.get_name()=="Android":
		if pid > 2147483647: return false
		# Only a validated integer enters the command. A reused PID, EPERM,
		# an unsupported shell or an unexpected response keeps the lock.
		var probe := "export LC_ALL=C; builtin kill -0 %d" % pid
		var status := OS.execute("/system/bin/sh",PackedStringArray(["-c",probe,"arrow-flow"]),output,true)
		return android_reports_missing(pid,status,"\n".join(output))
	if OS.get_name()=="Linux":
		var args := PackedStringArray(["-0",str(pid)])
		var status := OS.execute("/bin/kill",args,output,true)
		return status==1 and "\n".join(output).contains("No such process")
	return false

static func reap(directory: String) -> void:
	var lock := directory.path_join("write.lock")
	if not DirAccess.dir_exists_absolute(lock): return
	var names := DirAccess.get_files_at(lock)
	if names.size()==1:
		var parts := names[0].split("-")
		if parts.size()!=2 or not parts[0].is_valid_int() or parts[1].length()!=32 or not parts[1].is_valid_hex_number(false): return
		if not owner_gone(directory,names[0],parts[0].to_int()): return
		if DirAccess.remove_absolute(lock.path_join(names[0]))!=OK: return
		if OS.get_name()=="Windows": DirAccess.remove_absolute(directory.path_join("w-"+names[0]+".dead"))
	# rmdir refuses a newly published, nonempty lock.
	if names.size()<=1: DirAccess.remove_absolute(lock)

static func take(directory: String) -> String:
	var token := "%d-%s" % [OS.get_process_id(),Crypto.new().generate_random_bytes(16).hex_encode()]
	# The marker carries the full identity. A second copy in the staging
	# directory name can exceed the Windows path limit on existing profiles.
	var pending := directory.path_join("c-"+token.right(12))
	var lock := directory.path_join("write.lock")
	reap(directory)
	if DirAccess.make_dir_absolute(pending)!=OK: return ""
	var marker := pending.path_join(token)
	var file := FileAccess.open(marker,FileAccess.WRITE)
	if file != null:
		file.close()
		var live := directory.path_join("w-"+token)
		var handle: FileAccess
		if OS.get_name()=="Windows": handle = FileAccess.open(live,FileAccess.WRITE)
		if OS.get_name()!="Windows" or handle!=null:
			if DirAccess.rename_absolute(pending,lock)==OK:
				var published := lock.path_join(token)
				if handle!=null: held_files[published] = handle
				return published
			if handle!=null:
				handle.close()
				DirAccess.remove_absolute(live)
		DirAccess.remove_absolute(marker)
	DirAccess.remove_absolute(pending)
	return ""

static func release(token: String) -> void:
	var removed := DirAccess.remove_absolute(token)==OK
	if removed: DirAccess.remove_absolute(token.get_base_dir())
	if held_files.has(token):
		held_files[token].close()
		held_files.erase(token)
		if removed:
			var live := token.get_base_dir().get_base_dir().path_join("w-"+token.get_file())
			DirAccess.remove_absolute(live)
