extends "res://tests/stage2j3_polish.gd"

func pair(board,flights:Dictionary,strip) -> void:
	var first:Vector2=board.center(board.model.path_for(board.model.ids().front())[0])
	var last:Vector2=board.center(board.model.path_for(board.model.ids().back())[0])
	touch(board,0,first,true)
	touch(board,1,last,true)
	var drag:=InputEventScreenDrag.new()
	drag.index=1
	drag.position=last+(last-first)*.25
	board.handle_pointer(drag)
	touch(board,1,drag.position,false)
	touch(board,0,first,false)
	check(board.zoom_factor>1 and flights.is_empty(),"pinch without launch")
	board.reset_view()
	var saved:=style(strip)
	for key in board.model.ids():
		if not board.model.can_exit(key) or board.model.intersects_flight(key,flights): continue
		tap_at(board,key)
		tap_at(board,key)
		if flights.size()==2: break
	check(flights.size()==2 and style(strip)==saved,"two launches, stable strip")

func targets(board,mode:String) -> void:
	var ok:=true
	for key in board.model.ids():
		for cell in board.model.path_for(key):
			var p:Vector2=board.center(cell)
			if not Rect2(Vector2.ZERO,board.size).has_point(p) or board.hit(p)!=key: ok=false
	check(ok,"all segments correctly targeted")
	print(mode," ",view.size," target diameter px ",board.spacing()*.76*view.size.x/1080.0)

func resume_both() -> void:
	var token:=Store.Inventory.ticket(store.last_snapshot.revision)
	var cp:={"level":55,"kind":"booster","operation":token.nonce,"origin":"levels","hint":"",
		"used_hint":false,"state":"active","removed":[],"lives":2,"errors":1,
		"catalog":preload("res://game/paid_checkpoint.gd").CATALOG_ID}
	check(store.consume_classic("eraser","a03",token,cp,store.last_snapshot),"v1 Classic")
	var a:=Paid.Attempt.new()
	a.reset(54,1)
	check(store.inventory_operation("buy","freeze",Store.Inventory.ticket(store.last_snapshot.revision)),"prepare freeze")
	check(store.consume_rush("freeze",Store.Inventory.ticket(store.last_snapshot.revision),Paid.snapshot(a),store.last_snapshot,99),"v1 Rush")
	store.rush_clock.release()
	mount()
	var r=app.rush
	r.set_process(false)
	await layout_pass()
	check(r.paid and r.attempt.geometry==1,"v1 resumed")
	app.request_restart()
	check(app.confirmation.visible,"confirm Rush")
	app.cancel_back()
	check(r.attempt.geometry==1 and r.paid,"cancel keeps old attempt")
	app.request_restart()
	app.confirm_back()
	check(r.attempt.geometry==2 and not r.paid and store.last_snapshot.has("checkpoint"),"new Rush only")
	mount()
	await layout_pass()
	var g=app.game
	check(g.geometry==1 and g.lives==2 and g.get_node("Layout/Tier").text=="Normal" and "a03" not in g.board.model.ids(),"old Classic")
	app.open_settings()
	app.close_settings()
	app.request_restart()
	check(app.confirmation.visible,"confirm Classic")
	app.cancel_back()
	check(g.geometry==1 and g.lives==2,"retain old")
	app.request_restart()
	app.confirm_back()
	check(g.geometry==2 and g.lives==3 and g.get_node("Layout/Tier").text=="Hard" and "a03" in g.board.model.ids(),"new Classic")
	check(store.last_snapshot.coins==450 and store.last_snapshot.inventory.stock.eraser==0 and store.last_snapshot.inventory.stock.freeze==0,"no double debit")

func rejected() -> void:
	var token:=Store.Inventory.ticket(store.last_snapshot.revision)
	var cp:={"level":55,"kind":"booster","operation":token.nonce,"origin":"levels","hint":"",
		"used_hint":false,"state":"active","removed":[],"lives":2,"errors":1,"geometry":2,
		"catalog":preload("res://levels/level_catalog.gd").V2_ID}
	check(store.consume_classic("eraser","a03",token,cp,store.last_snapshot),"new format")
	var path:String=store.directory.path_join(Store.SLOTS[store.inspect().active])
	var valid=JSON.parse_string(FileAccess.get_file_as_string(path))
	for field in ["geometry","schema_version","layout","binding","classic"]:
		var row:Dictionary=valid.duplicate(true)
		if field=="classic": row.checkpoint.geometry=3
		else: row[field]="broken"
		var f:=FileAccess.open(path,FileAccess.WRITE)
		f.store_string(JSON.stringify(row))
		f.close()
		var sha:=FileAccess.get_sha256(path)
		mount()
		app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		check(store.spending_blocked and store.notice==Store.FUTURE and app.menu.get_node("Play").disabled and app.menu.get_node("Shop").disabled,"blocked "+field)
		check(not store.save(100,600,store.last_snapshot) and FileAccess.get_sha256(path)==sha,"preserved "+field)
	app.free()
	for host in [store,rush_files,preference_files]: check(Fixture.clean(host),"cleanup rejected")
	print("K2 REJECT ",checks," failures ",failures)
	quit(1 if failures else 0)

func run() -> void:
	view.size_2d_override_stretch=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	size_view(Vector2i(405,720))
	store=Fixture.make_store()
	check(Fixture.seed_profile(store,99,500) and store.ensure_inventory(),"fixture")
	if "rejected" in OS.get_cmdline_user_args():
		rejected()
		return
	mount()
	for i in 99:
		if not app.rush_progress.complete(i): check(false,"unlock")
	for info in [["ru","light","Очень сложно"],["en","dark","Very hard"],["zh_CN","light","非常困难"]]:
		look(info[0],info[1])
		await layout_pass()
		var modes:Dictionary=app.menu.mode_buttons
		check(modes.size()==6,"six cards")
		for key in modes:
			var btn:Button=modes[key]
			check(btn.size==modes.Classic.size and btn.disabled==(key not in ["Classic","Rush"]),"mode "+key)
			if btn.disabled: check(btn.pressed.get_connections().is_empty(),"inert")
		app.open_selector()
		await layout_pass()
		var groups=app.scroll.get_node("Groups")
		check(app.cards.size()==100 and groups.get_child(8).text=="Very hard" and groups.get_child(10).text=="Expert","catalog")
		app.open_level(70)
		await layout_pass()
		var g=app.game
		check(g.geometry==2 and g.get_node("Layout/Tier").text=="Very hard" and tr("Very hard")==info[2],"translated "+info[0])
		check_hud(g.get_node("Layout"),g.strip,false)
		targets(g.board,"Classic70")
		if info[0]=="ru":
			await shot("classic70")
			pair(g.board,g.board.flights,g.strip)
			stop_classic(g)
		app.request_back()
		app.show_menu()
		app.open_rush()
		app.enter_rush_board(99)
		var r=app.rush
		r.set_process(false)
		await layout_pass()
		check(r.attempt.geometry==2 and r.attempt.lives==3,"Rush100")
		check_hud(r.get_node("Layout"),r.strip,true)
		targets(r.board,"Rush100")
		if info[0]=="en":
			await shot("rush100")
			pair(r.board,r.attempt.flights,r.strip)
		app.leave_rush_board(false)
		app.show_menu()
		size_view(Vector2i(414,920))
	look("ru","dark")
	app.last_campaign.write_option("mode","classic")
	app.menu.get_node("Play").pressed.emit()
	await layout_pass()
	check(app.game.level_id==100 and app.game.geometry==2,"continue")
	targets(app.game.board,"Classic100")
	await shot("classic100")
	app.request_back()
	await resume_both()
	app.free()
	for host in [store,rush_files,preference_files]: check(Fixture.clean(host),"clean isolated data")
	print("K2 UI ",checks," failures ",failures)
	quit(1 if failures else 0)
