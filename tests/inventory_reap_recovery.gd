extends SceneTree

const Fixture := preload("res://tests/save_fixture.gd")
var checks := 0
var failures := 0

func check(result: bool, label: String) -> void:
	checks+=1
	if not result:
		failures+=1
		push_error(label)

func _initialize() -> void:
	if OS.get_name()!="Windows":
		print("Windows handle recovery requires Windows.")
		quit(2)
		return
	var s := Fixture.make_store()
	check(Fixture.seed_profile(s,17,150),"original wallet")
	var lock := s.directory.path_join("write.lock")
	var id := "%d-%s" % [OS.get_process_id(),Crypto.new().generate_random_bytes(16).hex_encode()]
	var marker := lock.path_join(id)
	check(DirAccess.make_dir_absolute(lock)==OK,"synthetic orphan directory")
	var f := FileAccess.open(marker,FileAccess.WRITE)
	check(f!=null,"write owner marker")
	f.close()
	s.restore()
	var base: Dictionary=s.last_snapshot.duplicate(true)
	check(not s.ensure_inventory() and s.last_snapshot==base and FileAccess.file_exists(marker),"ambiguous owner preserved")
	# A reaper managed to rename the closed handle but then died before
	# removing the marker. The old PID deliberately equals this process.
	var proof := s.directory.path_join("w-"+id+".dead")
	f=FileAccess.open(proof,FileAccess.WRITE)
	check(f!=null,"orphan-death proof")
	f.close()
	s.restore()
	check(not DirAccess.dir_exists_absolute(lock) and not FileAccess.file_exists(proof),"interrupted reaping resumes")
	check(s.ensure_inventory() and s.last_snapshot.revision==2 and s.last_snapshot.coins==150,"one migration after reaping")
	check(Fixture.clean(s),"clear isolated profile")
	print("Windows abandoned-owner recovery: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
