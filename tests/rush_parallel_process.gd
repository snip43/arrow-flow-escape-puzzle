extends SceneTree

const F:=preload("res://tests/save_fixture.gd")
const S:=preload("res://tests/inventory_process.gd").PausingStore
const R:=preload("res://game/rush_paid_state.gd")

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=4 or not F.valid(args[1]):
		quit(2)
		return
	var phase:=args[0]
	var boundary:=args[2]
	var s=S.new(args[1])
	var folder:=args[3]
	s.signal_path=folder.path_join("ready")
	s.restore()
	var ok:=false
	var a=R.Attempt.new()
	var expected_path:=folder.path_join("expected.bin")
	match phase:
		"write":
			ok=R.restore(a,s.resume_rush()) and a.freeze_ticks==600
			ok=ok and s.record_rush_turn(a,"A",s.last_snapshot)
			if ok:
				a.launch("A",a.generation)
				a.advance(.05)
				var expected:Dictionary=s.last_snapshot.duplicate(true)
				expected.revision+=1
				if boundary=="torn":
					expected.inventory.rush_use.board=R.after_launch(s.last_snapshot.inventory.rush_use.board,"A")
				else:
					var independent=R.Attempt.new()
					independent.reset(0)
					independent.activate("freeze")
					independent.launch("A",independent.generation)
					for i in 6: independent.advance(1.0/120)
					independent.launch("C",independent.generation,true)
					while independent.state==independent.State.MOVING: independent.advance(1.0/120)
					expected.inventory.rush_use.board=R.snapshot(independent)
				var out:=FileAccess.open(expected_path,FileAccess.WRITE)
				out.store_var(expected)
				out.close()
				s.boundary=boundary
				if boundary=="torn":
					var clock=s.rush_clock
					clock.stream.seek_end()
					clock.stream.store_buffer(clock.frame_bytes(clock.pending,1).slice(0,113))
					clock.stream.flush()
					s.cross("torn")
				if s.record_rush_turn(a,"C",s.last_snapshot):
					a.launch("C",a.generation,true)
					a.advance(.05)
					if a.flights.size()==2: s.cross("presented")
					s.finish_rush_group()
			ok=false
		"contend":
			ok=s.resume_rush().is_empty() and s.rush_clock.lock.is_empty()
		"read","final":
			var expected:Dictionary=FileAccess.open(expected_path,FileAccess.READ).get_var()
			var board:Dictionary=s.resume_rush()
			ok=R.restore(a,board) and board==expected.inventory.rush_use.board and s.last_snapshot==expected
			ok=ok and s.last_snapshot.coins==200 and s.last_snapshot.inventory.stock.freeze==0 and not s.spending_blocked
			if not ok: print("expected ",expected," observed ",s.last_snapshot)
			s.rush_clock.release()
			if phase=="final" and ok: ok=F.clean(s)
	print(JSON.stringify({"pid":OS.get_process_id(),"phase":phase,"ok":ok,"revision":s.last_snapshot.revision,"board":s.rush_board()}))
	quit(0 if ok else 1)
