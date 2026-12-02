extends "res://tests/rush_booster_boundaries.gd"

func run() -> void:
	for index in [0,54,99]:
		for fps in [30,60,120]:
			check_direction(index,fps)
			check_pulse(index,fps)
			check_ghost(index,fps)
	contacts()
	for item in ["reverse","ghost","pulse"]: transaction_failures(item)
	print("Rush expansion physics: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func check_direction(index:int,fps:int) -> void:
	var a:=A.new()
	a.reset(index)
	a.advance(1.25)
	var before:=R.snapshot(a)
	var time:=a.phase_time()
	var p:=a.patrol
	var old_shapes:=[]
	while p!=null:
		old_shapes.append(p.shape(time))
		p=p.companion
	check(a.activate("reverse"),"reverse")
	var committed:=R.snapshot(a)
	check(committed==R.projection(before,"reverse"),"same transaction projection")
	p=a.patrol
	for old:PackedVector2Array in old_shapes:
		var shape:=p.shape(time)
		for i in range(old.size()-4):
			check(shape[i].distance_to(old[old.size()-5-i])<0.00002,"identical occupied body")
		p=p.companion
	for item in ["pulse","freeze","slow"]: check(not a.activate(item),"reverse excludes "+item)
	for i in fps: a.advance(1.0/fps)
	check(is_equal_approx(a.phase_time(),time-1),"signed fixed step")
	check(R.idle(committed,a.tick)==R.snapshot(a),"reverse journal restore")
	check(a.activate("reverse") and not a.patrol.reversed,"second reversal")
	check(a.activate("slow"),"slow after return to original direction")

func check_pulse(index:int,fps:int) -> void:
	var a:=A.new()
	a.reset(index)
	check(a.activate("shield") and a.activate("pulse"),"shield coexists with pulse")
	var saved:=R.snapshot(a)
	for id in ["reverse","freeze","slow","pulse"]: check(not a.activate(id),"pulse excludes "+id)
	a.paused=true
	a.advance(12)
	check(saved==R.snapshot(a),"pause retains timer")
	a.paused=false
	for i in 9*fps: a.advance(1.0/fps)
	check(a.pulse_ticks==120 and R.idle(saved,a.tick)==R.snapshot(a),"last active second; no phase jump")
	a.advance(119.0/a.HZ)
	check(a.pulse_ticks==1,"last intangible tick")
	a.advance(1.0/a.HZ)
	check(a.pulse_ticks==0 and a.shield and is_equal_approx(a.phase_time(),10.0),"normal on tick 1200")

func check_ghost(index:int,fps:int) -> void:
	var a:=A.new()
	a.reset(index)
	var id:String=a.model.ids().filter(func(key):return a.model.can_exit(key))[0]
	var before:=R.snapshot(a)
	check(not a.launch_ghost("nonexistent") and R.snapshot(a)==before,"invalid target free")
	var after:=R.projection(before,"ghost",id)
	check(a.launch_ghost(id) and a.ghost_flight,"explicit target")
	while a.state==a.State.MOVING: a.advance(1.0/fps)
	check(not a.ghost_flight and id not in a.model.ids() and a.lives==3,"protected full exit")
	if a.state==a.State.ACTIVE:
		check(R.snapshot(a)==R.idle(after,a.tick),"projection matches actual flight")
		check(a.activate("shield") and not a.launch_ghost(id) and a.shield,"armed shield excludes ghost")

func contacts() -> void:
	var a:=A.new()
	a.reset(54)
	var id:String=a.model.ids().filter(func(key):return a.model.can_exit(key))[0]
	var offset:=hit_tick(a,id)
	check(offset>=0,"known double contact")
	a.advance(float(offset)/a.HZ)
	var before:=R.snapshot(a)
	check(R.after_launch(before,id).lives==2 and R.projection(before,"ghost",id).lives==3,"catalogue contact bypassed once")
	pulse_boundary(before,id)
	a.patrol.companion.initial=a.patrol.initial
	a.activate("pulse")
	a.activate("shield")
	a.launch(id,a.generation)
	while a.state==a.State.MOVING: a.advance(1.0/a.HZ)
	check(a.lives==3 and a.shield,"pulse preserves armed shield on contact")
	var p:=a.patrol
	p.set_reversed(true)
	var arcs:=[0.0]
	var arc:=0.0
	for side in 4:
		arc+=p.straight.x if side%2==0 else p.straight.y
		arcs.append(arc+p.QUARTER/2)
		arc+=p.QUARTER
	for location:float in arcs:
		var mark:=p.point(location)
		var normal:=p.point(location,true).orthogonal()
		var probe:=A.Motion.new([mark-normal*2,mark-normal],a.model.size)
		var t:float=(location+p.body_length-p.initial)/p.speed
		check(p.swept(probe,.8,t+.025,.05,8,0,-1),"reverse swept contact at seam/corner")

func pulse_boundary(before:Dictionary,id:String) -> void:
	var probe:=A.new()
	check(R.restore(probe,before),"restore witnessed approach")
	probe.launch(id,probe.generation)
	while probe.state==probe.State.MOVING: probe.advance(1.0/probe.HZ)
	var contact:int=probe.tick-before.tick
	check(contact>0 and probe.lives==2,"first normal contact")
	for extra in [0,1]:
		check(R.restore(probe,before),"same approach")
		probe.activate("pulse")
		probe.pulse_ticks=contact-1+extra
		probe.launch(id,probe.generation)
		probe.advance(float(contact)/probe.HZ)
		check(probe.pulse_ticks==0 and probe.lives==2+extra,"contact on first active tick vs last intangible tick")

func transaction_failures(item:String) -> void:
	var store:=FaultStore.new(F.unique_name())
	var price:int=store.Inventory.ITEMS[item][0]
	check(F.seed_profile(store,1,price),"synthetic balance")
	store.restore()
	check(store.ensure_inventory(),"inventory ready")
	var a:=A.new()
	a.reset(54)
	var before:=R.snapshot(a)
	var pick:String=a.model.ids().filter(func(id):return a.model.can_exit(id))[0] if item=="ghost" else ""
	var base:=store.last_snapshot.duplicate(true)
	var token:=store.Inventory.ticket(base.revision)
	check(not store.consume_rush(item,token,before,base,54,pick),"zero stock")
	check(store.inventory_operation("buy",item,token),"buy at exact price")
	base=store.last_snapshot.duplicate(true)
	token=store.Inventory.ticket(base.revision)
	store.fault="refused"
	check(not store.consume_rush(item,token,before,base,54,pick) and store.last_snapshot==base,"failed write no consumption")
	store.fault="reported_failure"
	check(store.consume_rush(item,token,before,base,54,pick),"authoritative after rename")
	var committed:=store.last_snapshot.duplicate(true)
	check(store.consume_rush(item,token,before,base,54,pick) and store.last_snapshot==committed,"duplicate stable")
	var expected:=R.projection(before,item,pick)
	check(store.resume_rush()==expected,"read after commit")
	store.rush_clock.release()
	check(F.clean(store),"clean isolated transaction")
