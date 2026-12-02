extends "res://tests/stage_1e_3b_2.gd"

func stage_id() -> String: return "1e_4a_2"

func start_board(count := 1, coins := 200) -> void:
	store=Fixture.make_store()
	check(Fixture.seed_profile(store,count,coins),"seed isolated board")
	mount()
	check(app.open_level(2),"open Classic")

func end_board() -> void:
	app.free()
	check(Fixture.clean(store),"clean test campaign")

func choose(id: String) -> void:
	app.game.get_node("%Boosters").pressed.emit()
	check(app.boosters.visible,"actual stock panel")
	app.boosters.buttons[id].pressed.emit()

func run() -> void:
	capture="--capture" in OS.get_cmdline_user_args()
	root.size=Vector2i(432,960) if "--tall" in OS.get_cmdline_user_args() else Vector2i(540,960)
	DirAccess.make_dir_recursive_absolute(capture_directory())
	start_board()
	var g=app.game
	app.open_boosters()
	check(app.boosters.visible and store.last_snapshot.inventory.stock.hint==1,"starter available")
	await shot("panel")
	var id: String=g.free_target()
	var ready_at_press := {"focused":not app.unfocused,"suspended":app.suspended,"eligible":app.panel_allowed(),
		"cancel_activation":app.cancel_activation,"stock":store.last_snapshot.inventory.stock.hint,"target":id}
	app.boosters.buttons.hint.pressed.emit()
	if capture or g.board.hinted != id:
		print("CLASSIC_HINT ",JSON.stringify({"at_press":ready_at_press,"shown":g.board.hinted,
			"seconds":g.hint_seconds,"stock_after":store.last_snapshot.inventory.stock.hint,
			"revision_after":store.last_snapshot.revision,"process":OS.get_process_id()}))
	check(g.board.hinted==id and g.hint_seconds>4.9 and g.hint_seconds<=5.0,"timed target")
	var paid:=store.last_snapshot.duplicate(true)
	check(paid.coins==200 and paid.inventory.stock.hint==0 and paid.checkpoint.assist.target==id,"one item and one recorded target")
	await shot("hint")
	app.open_boosters()
	check(app.boosters.buttons.hint.disabled,"active Hint button disabled")
	app.select_booster("hint")
	check(store.last_snapshot==paid and app.boosters.visible,"repeat active hint")
	app.booster_back()
	g._process(1.0)
	var seconds: float=g.hint_seconds
	app.open_settings()
	g._process(10.0)
	check(g.hint_seconds==seconds,"Settings freezes hint")
	app.close_settings()
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	g._process(10.0)
	check(g.hint_seconds==seconds,"Home freezes hint")
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	app.cancel_activation=false
	mount()
	g=app.game
	check(g.board.hinted==id and g.hint_seconds<=5.0 and store.last_snapshot==paid,"cold restore same hint without charge")
	g._process(5.1)
	check(g.board.hinted=="" and g.hint_seconds==0,"expiry")
	choose("hint")
	check(app.boosters.purchase=="hint" and store.last_snapshot==paid,"opening purchase is free")
	await shot("confirm-purchase")
	app.booster_back()
	app.booster_back()
	check(store.last_snapshot==paid,"cancel without purchase")
	choose("hint")
	app.boosters.confirm.pressed.emit()
	var bought:=store.last_snapshot.duplicate(true)
	app.confirm_booster_purchase()
	check(not app.boosters.visible and bought.coins==170 and bought.inventory.stock.hint==1 and store.last_snapshot==bought,"one separate purchase, no automatic use")
	choose("eraser")
	var blocked: String=g.model.ids().filter(func(k): return not g.model.can_exit(k))[0]
	check(g.choosing_eraser,"selection mode")
	g.move("missing")
	check(store.last_snapshot==bought and g.choosing_eraser,"invalid target")
	app.request_back()
	check(not g.choosing_eraser and store.last_snapshot==bought,"Back cancels")
	choose("eraser")
	app.open_settings()
	check(not g.choosing_eraser and store.last_snapshot==bought,"Settings cancels selection")
	app.close_settings()
	choose("eraser")
	await shot("select-eraser")
	g.move(blocked)
	var after:=store.last_snapshot.duplicate(true)
	check(after.checkpoint.assist.erased==[blocked] and after.inventory.stock.eraser==0 and after.checkpoint.lives==3,"blocked arrow consumed without loss of life")
	check(g.board.erasing==blocked and g.board.exiting=="" and g.state==g.Attempt.EXITING,"fade without exit animation")
	g.animation.custom_step(.1)
	await shot("erasing")
	mount()
	g=app.game
	check(g.model.path_for(blocked).is_empty() and g.removed_ids==[blocked] and store.last_snapshot==after,"crash after debit restores erased geometry")
	var free: String=g.free_target()
	choose("portal")
	check(g.board.exiting==free and g.board.motion!=null and g.assisted_animation,"portal follows ordinary tail path")
	check(store.last_snapshot.checkpoint.removed==[blocked,free] and store.last_snapshot.inventory.stock.portal==0,"post-animation result already committed")
	g.animation.custom_step(0.03)
	await shot("portal")
	if g.assisted_animation: g.animation.custom_step(5.0)
	check(g.model.path_for(free).is_empty() and g.state==g.Attempt.ACTIVE,"portal completion")
	g.restart()
	check(store.last_snapshot.inventory.stock.portal==0 and store.last_snapshot.inventory.stock.eraser==0 and not store.last_snapshot.has("checkpoint"),"Restart keeps spent items")
	end_board()
	input_rejections()
	write_failures()
	continued_board()
	for item in ["hint","portal","eraser"]:
		for replay in [false,true]: await terminal_case(item,replay)
	print("Classic inventory boosters: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func terminal_case(item: String,replay: bool) -> void:
	start_board(2 if replay else 1)
	var g=app.game
	var order: Array=app.catalog.get_level(2).solution
	for i in order.size()-1:
		g.move(order[i])
		g.animation.custom_step(5.0)
	choose(item)
	if item=="eraser": g.move(order.back())
	if item=="hint": g.move(order.back())
	check(g.state==g.Attempt.EXITING,"terminal presentation")
	if item!="hint":
		check(store.last_snapshot.checkpoint.state=="won" and store.last_snapshot.count==2,"terminal commit precedes animation")
		mount()
		g=app.game
	else: g.animation.custom_step(5.0)
	check(g.state==g.Attempt.WON and g.model.ids().is_empty(),"last "+item)
	check(store.last_snapshot.inventory.stock[item]==0 and store.last_snapshot.coins==(200 if replay else 205),"no duplicate or perfect award "+item)
	var once:=store.last_snapshot.duplicate(true)
	app.level_completed(2,g)
	check(once==store.last_snapshot,"repeat victory callback")
	if item=="eraser" and not replay: await shot("last-eraser")
	end_board()

func shot(label: String) -> void:
	if capture: await snap("%dx%d-%s"%[root.size.x,root.size.y,label],root.size)

func touch(board, at: Vector2, finger: int, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position=at
	event.index=finger
	event.pressed=down
	board.handle_pointer(event)

func input_rejections() -> void:
	start_board()
	choose("eraser")
	var g=app.game
	var before:=store.last_snapshot.duplicate(true)
	var target: String=g.free_target()
	var pos: Vector2=g.board.center(Vector2(g.model.path_for(target)[0]))
	touch(g.board,pos,0,true)
	var drag:=InputEventScreenDrag.new()
	drag.position=pos+Vector2(180,0)
	g.board.handle_pointer(drag)
	touch(g.board,pos,0,false)
	touch(g.board,pos,0,true)
	touch(g.board,pos,1,true)
	touch(g.board,pos,1,false)
	touch(g.board,pos,0,false)
	check(g.choosing_eraser and before==store.last_snapshot,"drag and two-finger selection have no cost")
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app.erase_target(target)
	check(before==store.last_snapshot,"no late target from background")
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	app.cancel_activation=false
	g.restart()
	app.erase_target(target)
	check(before==store.last_snapshot,"late target after restart")
	g.move(target)
	app.open_boosters()
	check(not app.boosters.visible and before==store.last_snapshot,"panel refused while an arrow is in flight")
	g.animation.custom_step(5)
	end_board()

func write_failures() -> void:
	for item in ["hint","portal","eraser"]:
		for fault in ["refused","reported_failure","unreadable"]:
			var s:=preload("res://tests/stage_1e_4a_1.gd").FaultStore.new(Fixture.unique_name())
			store=s
			check(Fixture.seed_profile(s,1,170),"seed IO failure")
			mount()
			app.open_level(2)
			app.open_boosters()
			var before:=s.last_snapshot.duplicate(true)
			var g=app.game
			var target: String=g.free_target()
			s.fault=fault
			app.select_booster(item)
			if item=="eraser": g.move(target)
			if fault=="reported_failure":
				check(s.last_snapshot.inventory.stock[item]==0 and s.last_snapshot.coins==170,"read-back confirms committed result")
				check(g.assisted_animation or g.board.hinted==target,"confirmed result visible")
			else:
				check(s.last_snapshot==before and not g.assisted_animation and g.board.hinted=="","unconfirmed item never applied visually")
				if fault=="unreadable":
					check(s.needs_reload and g.recovery_locked,"ambiguous IO freezes further spending")
					for slot in Store.SLOTS:
						var path:=s.directory.path_join(slot)
						if FileAccess.file_exists(path+".isolated"):
							check(DirAccess.rename_absolute(path+".isolated",path)==OK,"restore test record")
			s.fault=""
			mount()
			check(s.last_snapshot.inventory.stock[item]==(1 if fault=="refused" else 0),"recover authoritative journal")
			end_board()

func continued_board() -> void:
	start_board()
	var g=app.game
	choose("eraser")
	var bad: Array=g.model.ids().filter(func(k):return not g.model.can_exit(k))
	g.move(bad.back())
	g.animation.custom_step(5)
	var blocked: String=g.model.ids().filter(func(k):return not g.model.can_exit(k))[0]
	for i in 3: g.move(blocked)
	check(g.state==g.Attempt.FAILED and store.last_snapshot.checkpoint.state=="failed","assisted attempt fails durably")
	app.buy_continue(g.generation,g)
	check(store.last_snapshot.coins==125 and g.lives==1 and g.state==g.Attempt.ACTIVE,"normal Continue after eraser")
	mount()
	check(app.game.lives==1 and app.game.model.path_for(bad.back()).is_empty(),"restore Continue and erased target")
	end_board()
