extends "res://tests/rush_pilot_gate.gd"

const FaultStore:=preload("res://tests/stage_1e_4a_1.gd").FaultStore

func run() -> void:
	for index in [0,54]:
		var a:=A.new()
		a.reset(index)
		var p=a.patrol
		while p!=null:
			var arc:=0.0
			var arcs:=[0.0]
			for side in 4:
				arc+=p.straight.x if side%2==0 else p.straight.y
				arcs.append(arc+p.QUARTER/2)
				arc+=p.QUARTER
			for location in arcs:
				var mark:Vector2=p.point(location)
				var normal:Vector2=p.point(location,true).orthogonal()
				var probe:=A.Motion.new([mark-normal*2,mark-normal],a.model.size)
				var t:float=(location-p.initial)/p.speed
				for rate in [0.0,0.5]:
					check(a.patrol.swept(probe,.8,t-.025*rate,.05,8,0,rate),"physical contact at seam/corner at actual rate")
			p=p.companion
	double_contact()
	for fault in ["refused","reported_failure","unreadable"]:storage(fault)
	print("Rush booster boundaries: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func hit_tick(a:A,id:String) -> int:
	var m:=A.Motion.new(a.model.path_for(id),a.model.size)
	var duration:float=(m.travel+.75)/a.EXIT_SPEED
	for offset in range(0,ceili(a.patrol.perimeter/a.patrol.speed*a.HZ),2):
		if a.patrol.swept(m,0,a.phase_time()+float(offset)/a.HZ,duration,a.EXIT_SPEED):return offset
	return -1

func double_contact() -> void:
	var a:=A.new()
	a.reset(54)
	a.patrol.initial=a.patrol.companion.initial
	var events:=[]
	a.feedback.connect(func(key):events.append(key))
	for turn in 2:
		var id:String=a.model.ids().filter(func(candidate):return a.model.can_exit(candidate))[0]
		var offset:=hit_tick(a,id)
		check(offset>=0,"contact on each successive launch")
		if offset<0:return
		a.advance(float(offset)/a.HZ)
		if turn==0:check(a.activate("shield"),"armed before first launch")
		var before:=a.model.ids()
		a.launch(id,a.generation)
		while a.state==a.State.MOVING:a.advance(1.0/a.HZ)
		if turn==0:
			check(events==["shield","exit"] and a.lives==3 and not a.shield_flight and id not in a.model.ids(),"two patrols, one shield, entire tail")
		else:
			check(events==["shield","exit","blocked"] and a.lives==2 and a.model.ids()==before,"next launch has no immunity")

func storage(fault:String) -> void:
	var s:=FaultStore.new(F.unique_name())
	check(F.seed_profile(s,1,100),"QA profile")
	s.restore()
	check(s.ensure_inventory(),"starter grant")
	var a:=A.new()
	a.reset(0)
	var before:=R.snapshot(a)
	var start:=s.last_snapshot.duplicate(true)
	check(not s.consume_rush("shield",s.Inventory.ticket(start.revision),before,start,0) and s.last_snapshot==start,"empty stock")
	check(s.inventory_operation("buy","shield",s.Inventory.ticket(start.revision)),"last 100 Coins")
	var base:=s.last_snapshot.duplicate(true)
	check(not s.inventory_operation("buy","freeze",s.Inventory.ticket(base.revision)) and s.last_snapshot==base,"insufficient funds")
	var ticket:=s.Inventory.ticket(base.revision)
	s.fault=fault
	var ok:=s.consume_rush("shield",ticket,before,base,0)
	if fault=="reported_failure":
		check(ok and s.last_snapshot.inventory.stock.shield==0 and s.rush_board().shield,"authoritative rename despite false negative")
		var active:=s.resume_rush()
		var saved:=s.last_snapshot.duplicate(true)
		s.fault="refused"
		check(not s.rush_turn(active,"A",saved) and saved==s.last_snapshot and s.resume_rush()==active,"turn write refusal preserves outcome")
	elif fault=="refused":
		check(not ok and s.last_snapshot==base and s.rush_board().is_empty(),"refused commit keeps stock")
	else:
		check(not ok and s.needs_reload and not s.consume_rush("shield",ticket,before,base,0),"unconfirmed write freezes spending")
	s.rush_clock.release()
	check(F.clean(s),"isolated fixture cleanup")
