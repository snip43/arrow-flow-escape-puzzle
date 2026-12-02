extends SceneTree
const Fixture := preload("res://tests/save_fixture.gd")
func _initialize() -> void:
	var failed := 0
	for i in 500:
		var s := Fixture.make_store()
		var before := s.inspect()
		var ok := Fixture.seed_profile(s,1,96)
		if not ok:
			failed+=1
			print("REFUSAL ",i," ",s.directory," ",s.notice," ",JSON.stringify(before)," ",JSON.stringify(s.inspect())," files=",DirAccess.get_files_at(s.directory)," dirs=",DirAccess.get_directories_at(s.directory))
			if failed>=5: break
		else:
			if not Fixture.clean(s):
				print("CLEANUP REFUSAL ",i," ",s.directory)
				failed+=1
	print("SEED PROBE completed with ",failed," failures")
	quit(1 if failed else 0)
