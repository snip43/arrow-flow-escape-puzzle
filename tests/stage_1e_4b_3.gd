extends "res://tests/stage_1e_4b_1.gd"

func stage_id() -> String: return "1e_4b_3"

func shared_panel(r) -> void:
	r.open_panel()
	check(r.panel.grid.columns==3 and r.panel.buttons.size()==9 and r.panel.buttons.eraser.is_visible_in_tree(),"full item grid")

func run() -> void:
	capture="--capture" in OS.get_cmdline_user_args()
	root.size=Vector2i(432,960) if "--tall" in OS.get_cmdline_user_args() else Vector2i(540,960)
	DirAccess.make_dir_recursive_absolute(capture_directory())
	for item in ["hint","portal","eraser"]:
		await exercise_shared(item)
	for item in ["portal","eraser"]: final_tool(item)
	await unavailable_hint()
	print("Shared Rush screens: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func exercise_shared(item:String) -> void:
	open_board(54,150)
	var r=app.rush
	var a:Attempt=r.attempt
	if item=="portal":
		while a.Shared.plan(a,item).is_empty() and a.tick<3000: r._process(.1)
	shared_panel(r)
	var before:=store.last_snapshot.duplicate(true)
	await photograph(item+"-stock")
	if item=="eraser":
		for mode in ["back","settings","gesture"]:
			r.select_item(item)
			check(r.selection=="eraser","armed eraser")
			if mode=="back":app.request_back()
			elif mode=="settings":r.freeze(true);r.freeze(false)
			else:r.board.gesture_cancelled.emit()
			check(r.selection=="" and before==store.last_snapshot,"free cancellation "+mode)
			shared_panel(r)
	r.select_item(item)
	if item=="eraser":
		var blocked:=a.model.ids().filter(func(id):return not a.model.can_exit(id))
		check(not blocked.is_empty(),"blocked fixture")
		r.on_tap("patrol")
		check(before==store.last_snapshot,"invalid target is free")
		await photograph("eraser-select")
		r.on_tap(blocked[0])
		check(blocked[0] not in a.model.ids() and a.motion==null,"blocked arrow erased in place")
	elif item=="hint":
		check(a.hint_ticks==600 and a.hint_id!="" and a.moving=="","highlight without autolaunch")
	else:
		check(a.state==a.State.MOVING and not a.ghost_flight,"ordinary precommitted flight")
		r._process(0)
		r._process(.1)
	await photograph(item+"-active")
	var committed:=store.last_snapshot.duplicate(true)
	check(committed.inventory.stock[item]==0 and committed.coins==150,"shared initial unit only")
	var board:=store.resume_rush()
	mount()
	r=app.rush
	r.set_process(false)
	check(Paid.snapshot(r.attempt)==board and store.last_snapshot==committed,"cold restore "+item)
	await photograph(item+"-restored")
	if item=="hint":
		r._process(0)
		r._process(5.1)
	if item=="portal":
		while r.attempt.Shared.plan(r.attempt,item).is_empty() and r.attempt.tick<6000: r._process(.1)
	shared_panel(r)
	r.select_item(item)
	check(r.panel.purchase==item,"shared quote")
	await photograph(item+"-quote")
	r.panel_back()
	check(committed==store.last_snapshot,"quote cancellation")
	r.select_item(item)
	r.buy_item()
	var paid:=store.last_snapshot.duplicate(true)
	check(paid.coins==150-Store.Inventory.ITEMS[item][0] and paid.inventory.stock[item]==1,"shared purchase")
	r.buy_item()
	check(store.last_snapshot==paid,"double confirmation")
	r.navigate("restart")
	clean_board()

func final_tool(item:String) -> void:
	open_board(0,150)
	var r=app.rush
	var a:Attempt=r.attempt
	while a.model.ids().size()>1:
		var id:String=a.model.ids().filter(func(key):return a.model.can_exit(key))[0]
		a.model.remove(id)
	if item=="portal":
		while a.Shared.plan(a,item).is_empty() and a.tick<3000: r._process(.1)
	shared_panel(r)
	r.select_item(item)
	if item=="eraser": r.on_tap(a.model.ids()[0])
	check(store.rush_board().state==a.State.WON,"last item commits terminal before display")
	for n in 2:
		mount()
		check(app.rush.saved and app.rush_progress.count==1 and store.last_snapshot.coins==150,"idempotent last shared use")
	app.rush.navigate("next")
	check(app.rush.attempt.index==1 and store.rush_board().is_empty(),"Next after shared tool")
	clean_board()

func unavailable_hint() -> void:
	open_board(0,150)
	var r=app.rush
	var a:Attempt=r.attempt
	# Isolate the top exit. An armed shield and a frozen patrol over that exit
	# give the two tools different reasons to refuse the same tap.
	a.model.erase("B")
	a.model.erase("C")
	for n in 48:
		a.tick=n*30
		a.freeze_ticks=600
		if a.Shared.plan(a,"hint").is_empty():break
	a.shield=true
	check(a.Shared.plan(a,"hint").is_empty(),"no-window witness")
	shared_panel(r)
	var old:=store.last_snapshot.duplicate(true)
	check(r.panel.buttons.hint.disabled and r.panel.buttons.portal.disabled,"both refusals")
	check(r.Text.label("hint_no_window") in r.panel.message.text and r.Text.label("portal_shield") in r.panel.message.text,"each reason remains visible")
	r.select_item("hint")
	check(store.last_snapshot==old,"no window, no charge")
	await photograph("unavailable")
	clean_board()
