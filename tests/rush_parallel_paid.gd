extends "res://tests/stage2j2a_gameplay.gd"

const Broken:=preload("res://tests/stage_1e_4a_1.gd").FaultStore

func protections() -> void:
	for mode in ["shield","ghost","ordinary"]:
		for short_first in [false,true]:
			var a:=Attempt.new()
			a.reset(0)
			var paths:=LANES.duplicate(true)
			if short_first: paths.A=[Vector2i(0,1),Vector2i(0,0)]
			check(a.model.load_level(Vector2i(5,5),paths),"lanes")
			# Hold one real patrol across both exit lanes.
			a.patrol.initial=3.4
			a.patrol.body_length=3.5
			a.activate("freeze")
			var events:=[]
			var record:=func(key):events.append([key,a.tick])
			a.feedback.connect(record)
			if mode=="shield": a.activate("shield")
			if mode=="ghost": check(a.launch_ghost("A"),"ghost armed")
			else: a.launch("A",a.generation)
			a.launch("B",a.generation,true)
			while a.flights.has("A"): a.advance(1.0/a.HZ)
			if short_first:
				check(a.flights.has("B") and not a.ghost_flight and not a.shield_flight,"first ends before peer")
			a.advance(2)
			check(a.lives==(1 if mode=="ordinary" else 2) and "B" in a.model.ids() and ("A" in a.model.ids())==(mode=="ordinary"),"independent hits "+mode)
			if mode=="shield": check(events[0][0]=="shield" and not a.shield,"first contact spends shield")
			if not short_first and mode!="ghost": check(events[0][1]==events[1][1],"same-tick contacts")
			print(mode," short=",short_first," ",events)
			a.feedback.disconnect(record)
			a.close()

func fault_cases() -> void:
	for fault in ["refused","reported_failure","unreadable"]:
		var s:=Broken.new(Fixture.unique_name())
		check(Fixture.seed_profile(s,1,250),"wallet")
		s.restore()
		var a:=Attempt.new()
		a.reset(0)
		check(s.inventory_operation("buy","freeze",Store.Inventory.ticket(s.last_snapshot.revision)),"buy freeze")
		check(s.consume_rush("freeze",Store.Inventory.ticket(s.last_snapshot.revision),Paid.snapshot(a),s.last_snapshot,0),"paid")
		a.activate("freeze")
		var stale:=s.last_snapshot.duplicate(true)
		check(s.rush_turn(Paid.snapshot(a),"A",s.last_snapshot),"first")
		a.launch("A",a.generation)
		a.advance(.1)
		var first:=s.last_snapshot.duplicate(true)
		check(not s.rush_parallel_turn(a,"C",stale),"old revision refused")
		a.lives-=1
		check(not s.rush_parallel_turn(a,"C",first),"altered state refused")
		a.lives+=1
		check(not s.rush_parallel_turn(a,"A",first) and not s.rush_parallel_turn(a,"B",first),"duplicate and dependent refused")
		s.fault=fault
		var ok:=s.rush_parallel_turn(a,"C",first)
		if fault=="refused":
			check(not ok and s.last_snapshot==first and Store.stamp(s.inspect())==first,"failed publication retains first")
			s.fault=""
			check(s.rush_parallel_turn(a,"C",first),"retry uses staged clock")
		elif fault=="unreadable":
			check(not ok and s.needs_reload and not s.rush_parallel_turn(a,"C",first),"ambiguous publication blocks input")
		else: check(ok and s.last_snapshot.revision==first.revision+1,"verified rename")
		s.rush_clock.release()
		check(Fixture.clean(s),"fault cleanup")

func booster(item:String) -> void:
	open_board(0,250)
	var r=app.rush
	var a:Attempt=r.attempt
	a.advance(3)
	if Store.Inventory.ITEMS[item][1]==0: buy(r,item)
	r.open_panel()
	r.select_item(item,true)
	if item=="eraser": r.on_tap("B")
	if item=="ghost": r.on_tap("A")
	r._process(0)
	check(r.paid and store.last_snapshot.inventory.stock[item]==0,"spent once "+item)
	var before:=store.last_snapshot.duplicate(true)
	if a.flights.is_empty(): tap_at(r.board,"A")
	var initial:=style(r.strip)
	var first:String=a.moving
	var peer:="C" if first=="A" else "A"
	a.advance(.05)
	var base:=store.last_snapshot.duplicate(true)
	tap_at(r.board,first)
	if first=="A" and item!="eraser": tap_at(r.board,"B")
	check(store.last_snapshot==base and a.flights.size()==1,"no queued/repeated debit")
	tap_at(r.board,peer)
	check(a.flights.size()==2 and a.flights.has(peer) and style(r.strip)==initial,"instant peer and stable HUD "+item)
	var end:=store.rush_board()
	var revision:int=store.last_snapshot.revision
	check(revision==base.revision+1,"one group publication")
	while a.state==a.State.MOVING: a.advance(1.0/a.HZ)
	check(Paid.snapshot(a)==end,"live matches disk "+item)
	if item=="eraser":
		check(r.saved and r.progress.count==1,"group victory")
		var rev:int=r.progress.revision
		r.publish_win(a.generation)
		check(r.progress.revision==rev,"no second reward")
	mount()
	r=app.rush
	r.set_process(false)
	check(Paid.snapshot(r.attempt)==end and store.last_snapshot.revision==revision,"restore "+item)
	var bag:Dictionary=store.last_snapshot.inventory
	check(before.coins==store.last_snapshot.coins and before.inventory.stock==bag.stock and before.inventory.rush_use.receipt==bag.rush_use.receipt,"same debit and receipt")
	print(item," ",end)
	clean_board()

func crowded() -> void:
	var s:=Fixture.make_store()
	check(Fixture.seed_profile(s,1,250),"double patrol fixture")
	s.restore()
	var a:=Attempt.new()
	a.reset(54)
	check(a.patrol.companion!=null,"two patrols")
	check(s.inventory_operation("buy","shield",Store.Inventory.ticket(s.last_snapshot.revision)),"one shield")
	check(s.consume_rush("shield",Store.Inventory.ticket(s.last_snapshot.revision),Paid.snapshot(a),s.last_snapshot,54),"arm")
	a.activate("shield")
	var ids:=a.model.ids().filter(func(key):return a.model.can_exit(key))
	for i in 3:
		var id:String=ids[i]
		if i==0: check(s.rush_turn(Paid.snapshot(a),id,s.last_snapshot),"lead")
		else: check(s.rush_parallel_turn(a,id,s.last_snapshot),"extend "+id)
		a.launch(id,a.generation,true)
		a.advance(.025)
	check(a.flights.size()==3,"three paid flights")
	print("Rush 55: ",a.flights.keys())
	var end:=s.rush_board()
	while a.state==a.State.MOVING: a.advance(1.0/a.HZ)
	check(Paid.snapshot(a)==end and end.phases.size()==2 and not end.shield,"two phases and single shield")
	s.rush_clock.release()
	s.restore()
	check(s.resume_rush()==end and s.last_snapshot.coins==150 and s.last_snapshot.inventory.stock.shield==0,"reload triple")
	s.rush_clock.release()
	check(Fixture.clean(s),"cleanup triple")

func run() -> void:
	root.size=Vector2i(405,720)
	protections()
	crowded()
	if "--contacts-only" in OS.get_cmdline_user_args():
		print("Contacts: %d checks, %d failures"%[checks,failures])
		quit(1 if failures else 0)
		return
	fault_cases()
	for item in Store.Inventory.ITEMS: await booster(item)
	await rush_case()
	print("Paid parallel Rush: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
