extends "res://tests/stage_1e_4b_1.gd"

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(2)
		return
	store=Fixture.make_store()
	DirAccess.make_dir_recursive_absolute(store.directory)
	check(DirAccess.copy_absolute(args[0],store.directory.path_join("save_a.json"))==OK,"copy actual v5 paid Classic fixture")
	store.restore()
	var old:Dictionary=store.last_snapshot.checkpoint.duplicate(true)
	check(old.assist.item=="eraser" and old.state=="active","partial Classic attempt")
	check(store.inventory_operation("confirmed_reward","freeze",store.Inventory.ticket(store.last_snapshot.revision),1),"isolated inventory")
	var a:=Attempt.new()
	a.reset(0)
	var before:=store.last_snapshot.duplicate(true)
	check(store.consume_rush("freeze",store.Inventory.ticket(before.revision),Paid.snapshot(a),before,0),"freeze stored beside Classic")
	store.rush_clock.release()
	mount()
	check(app.screen==app.Screen.RUSH and app.rush.paid and app.rush.attempt.freeze_ticks==600,"cold Rush priority")
	app.rush.navigate("back")
	check(app.screen==app.Screen.GAME and app.game!=null and store.rush_board().is_empty(),"Back returns to Classic")
	check(app.base_snapshot.checkpoint==old and store.last_snapshot.checkpoint==old and store.last_snapshot.coins==before.coins and store.last_snapshot.inventory.stock.freeze==0,"Classic checkpoint, wallet and debit retained")
	check(old.removed.size()==2 and app.game.model.ids().size()==6 and old.removed[0] not in app.game.model.ids() and old.removed[1] not in app.game.model.ids(),"six remaining arrows after Classic restoration")
	clean_board()
	print("Coexisting paid attempts: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
