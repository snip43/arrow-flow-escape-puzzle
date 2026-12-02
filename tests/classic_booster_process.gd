extends "res://tests/stage_1e_3b_2.gd"

const PausingStore := preload("res://tests/inventory_process.gd").PausingStore

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=6 or not Fixture.valid(args[1]):
		quit(2)
		return
	var phase := args[0]
	var item := args[2]
	var boundary := args[3]
	var case_dir := args[4]
	var victory_after_hint := args[5]=="hint-victory"
	var terminal := args[5] in ["last","hint-victory"]
	var journal := PausingStore.new(args[1])
	journal.signal_path=case_dir.path_join("ready")
	store=journal
	if phase=="seed":
		check(DirAccess.make_dir_recursive_absolute(journal.directory)==OK,"private QA directory")
		check(DirAccess.copy_absolute(case_dir.path_join("legacy-hint.json"),journal.directory.path_join("save_a.json"))==OK,"old Android fixture")
	mount()
	var g=app.game
	if phase=="seed" and terminal:
		var order: Array=app.catalog.get_level(2).solution
		for i in range(1,order.size()-1):
			g.move(order[i])
			g.animation.custom_step(5)
		check(g.model.ids().size()==1,"one legal remaining target")
		if victory_after_hint:
			app.open_boosters()
			app.select_booster("hint")
			check(g.board.hinted!="" and journal.last_snapshot.inventory.stock.hint==0,"paid hint before ordinary victory")
	if phase=="write" and victory_after_hint:
		var target: String=g.board.hinted
		write_text(case_dir.path_join("intent.json"),JSON.stringify({"target":target,"base":journal.last_snapshot.revision}))
		journal.boundary=boundary
		g.move(target)
		check(g.state==g.Attempt.EXITING and g.board.exiting==target,"ordinary last exit underway")
		if failures==0: journal.cross("presenting")
		g.animation.custom_step(5)
		check(g.complete.visible and journal.last_snapshot.count==2,"ordinary last exit committed")
		if failures==0: journal.cross("presented")
	elif phase=="write":
		app.open_boosters()
		check(app.boosters.visible,"actual panel")
		var target: String=g.free_target()
		if item=="eraser" and not terminal:
			target=g.model.ids().filter(func(id):return not g.model.can_exit(id))[0]
		var ticket: Dictionary=app.booster_token.duplicate(true)
		var intent={"target":target,"base":ticket.base,"nonce":ticket.nonce}
		write_text(case_dir.path_join("intent.json"),JSON.stringify(intent))
		journal.boundary=boundary
		app.boosters.buttons[item].pressed.emit()
		if item=="eraser": g.move(target)
		check(journal.last_snapshot.inventory.stock[item]==0,"committed exactly one")
		check(g.board.hinted==target if item=="hint" else g.assisted_animation,"actual presentation")
		if failures==0: journal.cross("presenting")
		if item!="hint": g.animation.custom_step(5)
		check(g.state==(g.Attempt.WON if terminal else g.Attempt.ACTIVE),"presentation completed")
		if failures==0: journal.cross("presented")
	if phase=="read" and victory_after_hint:
		var intent: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(case_dir.path_join("intent.json")))
		var paid_win:=boundary in ["renamed","presented"]
		var state:=journal.last_snapshot
		check(state.revision==int(intent.base)+(1 if paid_win else 0),"award revision")
		check(state.coins==(60 if paid_win else 55) and state.count==(2 if paid_win else 1),"first clear paid once")
		check(state.inventory.stock.hint==0,"hint already spent")
		if paid_win:
			check(not state.has("checkpoint") and app.screen==app.Screen.MENU,"ordinary paid win acknowledged")
		else:
			check(g.model.ids()==[intent.target] and g.board.hinted==intent.target,"same final target restored")
	elif phase=="read":
		var intent: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(case_dir.path_join("intent.json")))
		var snapshot=journal.last_snapshot
		var target: String=intent.target
		var spent := boundary!="before"
		check(snapshot.inventory.stock[item]==(0 if spent else 1),"stock")
		check(snapshot.revision==int(intent.base)+(1 if spent else 0),"one revision")
		check(snapshot.coins==(60 if terminal and spent else 55),"wallet")
		check(snapshot.count==(2 if terminal and spent else 1),"progress")
		check(g.lives==3 and g.blocked_moves==0 and g.used_hint,"attempt")
		if spent:
			check(snapshot.checkpoint.assist.target==target and snapshot.checkpoint.assist.item==item,"durable target")
			check(g.model.path_for(target).is_empty()==(item!="hint"),"board restored from catalogue")
			check(g.board.hinted==(target if item=="hint" else ""),"hint after recovery")
			check(g.complete.visible==terminal,"terminal restored")
			var token={"nonce":intent.nonce,"base":int(intent.base)}
			check(journal.consume_classic(item,target,token,{"level":2},{}),"idempotent acknowledgement")
			check(snapshot==journal.last_snapshot,"no second reward or use")
		else:
			check(not snapshot.checkpoint.has("assist") and not g.model.path_for(target).is_empty(),"original paid result")
	var hashes := {}
	for name in Store.SLOTS:
		var path := journal.directory.path_join(name)
		if FileAccess.file_exists(path):
			hashes[name]=FileAccess.get_sha256(path)
			if phase in ["seed","read"]:
				var copy := case_dir.path_join("%s-%d-%s"%[phase,OS.get_process_id(),name])
				check(DirAccess.copy_absolute(path,copy)==OK and FileAccess.get_sha256(copy)==hashes[name],"original journal bytes")
	print(JSON.stringify({"phase":phase,"pid":OS.get_process_id(),"checks":checks,"failures":failures,"slots":hashes}))
	quit(1 if failures else 0)
