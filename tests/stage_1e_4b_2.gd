extends "res://tests/stage_1e_4b_1.gd"

func stage_id() -> String: return "1e_4b_2"

func extra(r) -> void:
	r.open_panel()
	check(r.panel.grid.columns==3 and r.panel.buttons.size()==9 and r.panel.buttons.ghost.is_visible_in_tree(),"full item grid")

func run() -> void:
	capture="--capture" in OS.get_cmdline_user_args()
	root.size=Vector2i(432,960) if "--tall" in OS.get_cmdline_user_args() else Vector2i(540,960)
	DirAccess.make_dir_recursive_absolute(capture_directory())
	for item in ["reverse","ghost","pulse"]: await exercise(item)
	ghost_victory()
	print("Rush expansion screens: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func exercise(item:String) -> void:
	var price:int=Store.Inventory.ITEMS[item][0]
	open_board(54,price)
	var r=app.rush
	extra(r)
	r.select_item(item)
	await photograph(item+"-quote")
	r.panel_back()
	check(store.last_snapshot.coins==price,"cancel quote")
	await photograph(item+"-quote-cancelled")
	r.select_item(item)
	r.buy_item()
	var bought:=store.last_snapshot.duplicate(true)
	check(bought.coins==0 and bought.inventory.stock[item]==1 and Store.document(bought).schema_version==7,"one unit purchased")
	r.buy_item()
	check(store.last_snapshot==bought,"duplicate confirmation")
	extra(r)
	r.select_item(item)
	if item=="ghost":
		await photograph("ghost-select")
		app.request_back()
		check(not r.choosing_ghost and bought==store.last_snapshot,"Back cancels target")
		await photograph("ghost-selection-cancelled")
		extra(r)
		r.select_item(item)
		r.freeze(true)
		check(not r.choosing_ghost and bought==store.last_snapshot,"Home cancels target")
		r.freeze(false)
		extra(r)
		r.select_item(item)
		var blocked=r.attempt.model.ids().filter(func(key):return not r.attempt.model.can_exit(key))
		if not blocked.is_empty(): r.on_tap(blocked[0])
		check(r.choosing_ghost and bought==store.last_snapshot,"blocked selection free")
		var target:String=r.attempt.model.ids().filter(func(key):return r.attempt.model.can_exit(key))[0]
		r.on_tap(target)
		check(r.attempt.ghost_flight and target not in store.rush_board().remaining,"flight precommitted")
		r._process(0)
		r._process(.2)
	else:
		check(r.paid and not r.panel.visible,"effect applied")
		r._process(0)
		r._process(.2)
	await photograph(item+"-active")
	var saved:=store.last_snapshot.duplicate(true)
	check(saved.inventory.stock[item]==0 and saved.coins==0,"exact spend")
	var restored:=store.resume_rush()
	mount()
	r=app.rush
	r.set_process(false)
	check(Paid.snapshot(r.attempt)==restored and store.last_snapshot==saved,"cold restore "+item)
	await photograph(item+"-restored")
	extra(r)
	if item=="reverse" or item=="pulse": check(r.panel.buttons.pulse.disabled,"incompatible effect disabled")
	await photograph(item+"-stock")
	r.panel_back()
	r.navigate("restart")
	check(not r.paid and store.rush_board().is_empty() and store.last_snapshot.inventory.stock[item]==0,"restart no refund")
	clean_board()

func ghost_victory() -> void:
	open_board(0,125)
	var r=app.rush
	var a:Attempt=r.attempt
	while a.model.ids().size()>1:
		var id:String=a.model.ids().filter(func(key):return a.model.can_exit(key))[0]
		var path:=a.Motion.new(a.model.path_for(id),a.model.size)
		while a.patrol.swept(path,0,a.phase_time(),(path.travel+.75)/a.EXIT_SPEED,a.EXIT_SPEED): r._process(.025)
		r.on_tap(id)
		while a.state==a.State.MOVING: r._process(1.0/a.HZ)
	extra(r)
	r.select_item("ghost")
	r.buy_item()
	extra(r)
	r.select_item("ghost")
	r.on_tap(a.model.ids()[0])
	check(a.ghost_flight and store.rush_board().state==a.State.WON,"last ghost commits victory before animation")
	for n in 2:
		mount()
		check(app.rush.saved and app.rush_progress.count==1 and store.last_snapshot.coins==0,"idempotent cold victory")
	app.rush.navigate("next")
	check(app.rush.attempt.index==1 and store.rush_board().is_empty(),"Next clears ghost")
	clean_board()
