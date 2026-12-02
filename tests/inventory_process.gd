extends SceneTree

const Fixture := preload("res://tests/save_fixture.gd")
const Store := Fixture.Store

class PausingStore extends Store:
	var boundary: String
	var signal_path: String
	func cross(point: String) -> void:
		if boundary!=point: return
		var file := FileAccess.open(signal_path,FileAccess.WRITE)
		file.store_string(str(OS.get_process_id()))
		file.close()
		while true: OS.delay_msec(25)
	func publish(tmp: String,path: String) -> bool:
		cross("before")
		var ok := super.publish(tmp,path)
		if ok: cross("renamed")
		return ok

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=5 or not Fixture.valid(args[1]):
		quit(2)
		return
	var s := PausingStore.new(args[1])
	s.signal_path = args[4].path_join("ready")
	s.restore()
	var action := args[2]
	var token := {"base":1,"nonce":"b4".repeat(16)}
	var ok := false
	match args[0]:
		"seed":
			ok = Fixture.seed_profile(s,17,150)
		"write":
			s.boundary = args[3]
			match action:
				"buy": ok = s.inventory_operation("buy","portal",token)
				"reward": ok = s.inventory_operation("confirmed_reward","portal",token,1)
				"starter": ok = s.ensure_inventory()
			if ok: s.cross("confirmed")
		"contend":
			# Captures a fresh base while the first writer holds the lock, even
			# when the first writer has already renamed its destination.
			ok = not s.inventory_operation("buy","shield",Store.Inventory.ticket(s.last_snapshot.revision))
		"read":
			var state := s.inspect()
			ok = state.count==17 and state.revision==1 and state.coins==150 and not state.has("inventory")
			if args[3]!="before":
				var coins := 100 if action=="buy" else (250 if action=="reward" else 150)
				ok = state.count==17 and state.revision==2 and state.coins==coins and state.get("inventory",{}).get("stock",{}).get("portal")== (1 if action=="starter" else 2)
				if ok:
					var saved := Store.stamp(state)
					var replay := s.ensure_inventory() if action=="starter" else s.inventory_operation("buy" if action=="buy" else "confirmed_reward","portal",token,1 if action=="reward" else 0)
					ok = replay and Store.stamp(s.inspect())==saved
		"upgrade": ok = s.ensure_inventory()
		"cleanup": ok = Fixture.clean(s)
	var hashes := {}
	for name in Store.SLOTS:
		var path := s.directory.path_join(name)
		if FileAccess.file_exists(path):
			hashes[name]=FileAccess.get_sha256(path)
			if args[0] in ["seed","read"]:
				var copy := args[4].path_join("%s-%d-%s" % [args[0],OS.get_process_id(),name])
				ok = DirAccess.copy_absolute(path,copy)==OK and FileAccess.get_sha256(copy)==hashes[name] and ok
	print(JSON.stringify({"pid":OS.get_process_id(),"phase":args[0],"ok":ok,"slots":hashes,"revision":s.inspect().revision}))
	quit(0 if ok else 1)
