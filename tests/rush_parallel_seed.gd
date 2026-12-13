extends SceneTree

# This file also has to parse under the pre-parallel RushAttempt API.
const F:=preload("res://tests/save_fixture.gd")
const R:=preload("res://game/rush_paid_state.gd")

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=4 or not F.valid(args[1]):
		quit(2)
		return
	var s:=F.Store.new(args[1])
	var a:=R.Attempt.new()
	a.reset(0)
	var ok:=F.seed_profile(s,1,250)
	ok=ok and s.inventory_operation("buy","freeze",s.Inventory.ticket(s.last_snapshot.revision))
	ok=ok and s.consume_rush("freeze",s.Inventory.ticket(s.last_snapshot.revision),R.snapshot(a),s.last_snapshot,0)
	s.rush_clock.release()
	print(JSON.stringify({"pid":OS.get_process_id(),"ok":ok,"board":s.rush_board()}))
	quit(0 if ok else 1)
