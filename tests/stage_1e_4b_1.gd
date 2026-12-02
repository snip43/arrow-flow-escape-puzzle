extends "res://tests/stage_1e_3b_2.gd"

const Paid:=preload("res://game/rush_paid_state.gd")

func stage_id() -> String: return "1e_4b_1"

func open_board(index:int,coins:int) -> void:
	store=Fixture.make_store()
	rush_files=Fixture.make_store()
	preference_files=Fixture.make_store()
	check(Fixture.seed_profile(store,1,coins),"QA wallet")
	mount()
	for i in index: check(app.rush_progress.complete(i),"unlock prior board")
	app.open_rush()
	app.open_rush_levels()
	app.enter_rush_board(index)
	app.rush.set_process(false)

func clean_board() -> void:
	app.free()
	check(Fixture.clean(store) and Fixture.clean(rush_files) and Fixture.clean(preference_files),"QA cleanup")

func buy(r,item:String) -> void:
	r.open_panel()
	var balance: int=store.last_snapshot.coins
	r.panel.buttons[item].pressed.emit()
	check(r.panel.purchase==item and store.last_snapshot.coins==balance,"quote without charge")
	r.panel.confirm.pressed.emit()
	var once:=store.last_snapshot.duplicate(true)
	r.buy_item()
	check(not r.panel.visible and once.inventory.stock[item]==1 and once.coins==balance-Store.Inventory.ITEMS[item][0] and once==store.last_snapshot,"separate purchase")

func use(r,item:String) -> void:
	r.open_panel()
	r.panel.buttons[item].pressed.emit()
	check(not r.panel.visible and r.paid and store.last_snapshot.inventory.stock[item]==0,"committed activation "+item)
	r._process(0)

func photograph(label:String) -> void:
	if capture:await snap("%dx%d-%s"%[root.size.x,root.size.y,label],root.size)

func run() -> void:
	capture="--capture" in OS.get_cmdline_user_args()
	root.size=Vector2i(432,960) if "--tall" in OS.get_cmdline_user_args() else Vector2i(540,960)
	DirAccess.make_dir_recursive_absolute(capture_directory())
	open_board(54,275)
	var r=app.rush
	var a: Attempt=r.attempt
	r.open_panel()
	await photograph("stock")
	r.select_item("freeze")
	await photograph("purchase")
	r.panel_back()
	r.panel_back()
	check(store.last_snapshot.coins==275 and store.rush_board().is_empty(),"cancel quote")
	for item in ["freeze","shield","slow"]:buy(r,item)
	r._process(0)
	r._process(1.3)
	use(r,"freeze")
	var phase:=a.phase_time()
	r._process(.1)
	check(a.phase_time()==phase and a.freeze_ticks==588,"freeze exact tick")
	await photograph("freeze")
	r.open_panel()
	var immutable:=store.last_snapshot.duplicate(true)
	for item in ["freeze","slow"]:
		r.select_item(item)
		check(r.panel.buttons[item].disabled and immutable==store.last_snapshot,"exclusive timer "+item)
	r.panel_back()
	r._process(0)
	var tick:=a.tick
	app.open_settings()
	r._process(3)
	check(tick==a.tick,"Settings paused")
	app.close_settings()
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	r._process(7)
	check(tick==a.tick,"Home paused")
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	app.cancel_activation=false
	var frozen:=Paid.snapshot(a)
	mount()
	r=app.rush
	r.set_process(false)
	a=r.attempt
	check(r.paid and Paid.snapshot(a)==frozen,"cold tick, timer and both phases")
	use(r,"shield")
	var target: String=a.model.ids()[0]
	r.on_tap(target)
	var committed:=store.rush_board()
	check(a.state==a.State.MOVING and target not in committed.remaining and not committed.shield,"shield outcome precedes presentation")
	r.open_panel()
	check(not r.panel.visible,"no activation in flight")
	while a.state==a.State.MOVING and not a.shield_flight:r._process(1.0/a.HZ)
	check(a.shield_flight and not a.shield and a.lives==3,"physical contact absorbed")
	await photograph("shield")
	while a.state==a.State.MOVING:r._process(1.0/a.HZ)
	check(Paid.snapshot(a)==committed and not a.shield_flight,"tail exits, immunity ends")
	r._process(5)
	use(r,"slow")
	phase=a.phase_time()
	r._process(2)
	check(a.slow_ticks==1560 and is_equal_approx(a.phase_time()-phase,1.0),"half speed")
	await photograph("slow")
	var blocked: String=a.model.ids().filter(func(id):return not a.model.can_exit(id))[0]
	for i in 3:r.on_tap(blocked)
	check(a.state==a.State.LOST and store.rush_board().lives==0,"paid defeat")
	r.open_panel()
	check(not r.panel.visible,"defeat refuses stock")
	r.navigate("restart")
	check(r.attempt.lives==3 and r.attempt.tick==0 and not r.paid and store.rush_board().is_empty() and store.last_snapshot.coins==50,"Restart clears effects, no refund")
	clean_board()
	terminal()
	print("Rush booster screens: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func terminal() -> void:
	open_board(0,100)
	var r=app.rush
	var a: Attempt=r.attempt
	for i in 2:
		var target: String=a.model.ids()[0]
		var motion:=a.Motion.new(a.model.path_for(target),a.model.size)
		while a.patrol.swept(motion,0,a.phase_time(),(motion.travel+.75)/a.EXIT_SPEED,a.EXIT_SPEED):r._process(.025)
		r.on_tap(target)
		while a.state==a.State.MOVING:r._process(1.0/a.HZ)
	buy(r,"shield")
	use(r,"shield")
	r.on_tap(a.model.ids()[0])
	check(store.rush_board().state==a.State.WON and a.state==a.State.MOVING,"final outcome precommitted")
	mount()
	r=app.rush
	check(r.saved and r.attempt.state==a.State.WON and app.rush_progress.count==1,"cold win published")
	r.navigate("next")
	check(r.attempt.index==1 and not r.paid and store.rush_board().is_empty() and store.last_snapshot.coins==0,"Next, no Rush reward")
	clean_board()
