extends SceneTree

const F:=preload("res://tests/save_fixture.gd")
const Store:=preload("res://tests/inventory_process.gd").PausingStore
const R:=preload("res://game/rush_paid_state.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=5 or not F.valid(args[1]):
		quit(2)
		return
	var phase:=args[0]
	var item:=args[2]
	var boundary:=args[3]
	var folder:=args[4]
	var s:=Store.new(args[1])
	s.signal_path=folder.path_join("ready")
	var ok:=true
	if phase=="seed":
		ok=DirAccess.make_dir_recursive_absolute(s.directory)==OK and DirAccess.copy_absolute(folder.path_join("legacy.json"),s.directory.path_join("save_a.json"))==OK
	s.restore()
	var a:=R.Attempt.new()
	a.reset(54)
	var victory:=boundary.begins_with("victory-")
	var terminal:=boundary.begins_with("terminal-")
	if victory or terminal:
		while a.model.ids().size()>(2 if victory and item in ["ghost","portal","eraser"] else 1):
			var next:String=a.model.ids().filter(func(id):return a.model.can_exit(id))[0]
			a.model.remove(next)
	a.advance(1.3)
	var pick: String=a.model.ids().filter(func(id):return a.model.can_exit(id))[0] if item=="ghost" else ""
	if item=="eraser":
		var blocked:=a.model.ids().filter(func(id):return not a.model.can_exit(id))
		pick=a.model.ids()[0] if blocked.is_empty() else blocked[0]
	if item in ["hint","portal"]:
		var plan:=a.Shared.plan(a,item)
		while plan.is_empty() and a.tick<4000:
			a.advance(.1)
			plan=a.Shared.plan(a,item)
		if plan.is_empty():
			quit(1)
			return
		pick=plan.id
	var before:=R.snapshot(a)
	var token:={"nonce":"15".repeat(16),"base":0}
	if phase=="seed":
		ok=ok and s.inventory_operation("confirmed_reward",item,s.Inventory.ticket(s.last_snapshot.revision),1)
		write_json(folder.path_join("base.json"),s.last_snapshot)
	else:
		var base: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("base.json")))
		token.base=int(base.revision)
		match phase:
			"write":
				s.boundary=boundary.get_slice("-",1) if terminal else (boundary if boundary in ["before","renamed"] else "")
				ok=s.consume_rush(item,token,before,s.last_snapshot,54,pick)
				if ok:
					if terminal and boundary=="terminal-presented":
						s.boundary="presented"
						s.cross("presented")
					s.boundary=boundary
					s.cross("activated")
					ok=s.rush_clock.advance(s.rush_board().tick+23)
				if ok and boundary=="torn-clock":
					var clock=s.rush_clock
					clock.stream.seek((1-clock.slot)*clock.WIDTH)
					clock.stream.store_buffer(clock.row(clock.identity,s.rush_board().tick+41).slice(0,13))
					clock.stream.flush()
					s.cross("torn-clock")
				if ok:
					ok=s.rush_clock.advance(s.rush_board().tick+41)
					s.cross("clock")
				if ok and (boundary.begins_with("exit-") or victory):
					var active:=R.idle(s.rush_board(),s.rush_board().tick+41)
					var target: String=active.remaining.front()
					var expected:=R.after_launch(active,target)
					if victory:
						var deadline:int=active.tick+4000
						while expected.state!=a.State.WON and active.tick<deadline:
							active=R.idle(s.rush_board(),active.tick+12)
							expected=R.after_launch(active,target)
						ok=expected.state==a.State.WON and s.rush_clock.advance(active.tick)
						write_json(folder.path_join("pre_win.json"),active)
						if not ok:
							quit(1)
							return
					write_json(folder.path_join("outcome.json"),expected)
					s.boundary=boundary.get_slice("-",1)
					ok=s.rush_turn(active,target,s.last_snapshot)
					if ok: s.cross("presented")
			"compete":
				ok=not s.rush_clock.acquire(s.directory)
			"read":
				ok=JSON.parse_string(JSON.stringify(s.last_snapshot.checkpoint))==base.checkpoint
				ok=ok and s.last_snapshot.count==int(base.count) and s.last_snapshot.coins==int(base.coins)
				var stock: int=int(base.inventory.stock[item])
				if boundary in ["before","terminal-before"]:
					ok=ok and s.rush_board().is_empty() and s.last_snapshot.inventory.stock[item]==stock
				else:
					ok=ok and s.last_snapshot.inventory.stock[item]==stock-1 and s.consume_rush(item,token,before,{},54,pick)
					var board:=s.resume_rush()
					var expected:=R.projection(before,item,pick,s.last_snapshot.inventory.rush_use.receipt)
					if boundary in ["exit-renamed","exit-presented","victory-renamed","victory-presented"]:
						expected=R.decode(JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("outcome.json"))))
					elif boundary=="victory-before":
						expected=R.decode(JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("pre_win.json"))))
					elif boundary in ["clock","exit-before"]:
						expected=R.idle(expected,expected.tick+41)
					elif boundary=="torn-clock":
						expected=R.idle(expected,expected.tick+23)
					ok=ok and board==expected
					if not ok: print("RECOVER actual=",JSON.stringify(board)," expected=",JSON.stringify(expected)," notice=",s.notice)
					s.rush_clock.release()
	var hashes:={}
	for n in DirAccess.get_files_at(s.directory):
		if n in s.SLOTS or n.ends_with(".clock"):
			var p:=s.directory.path_join(n)
			hashes[n]=FileAccess.get_sha256(p)
			if phase in ["seed","read"]:
				ok=DirAccess.copy_absolute(p,folder.path_join("%s-%d-%s"%[phase,OS.get_process_id(),n]))==OK and ok
	print(JSON.stringify({"phase":phase,"pid":OS.get_process_id(),"ok":ok,"hashes":hashes}))
	quit(0 if ok else 1)

func write_json(path:String,data:Dictionary) -> void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
