extends SceneTree

const F := preload("res://tests/save_fixture.gd")
const R := preload("res://game/rush_paid_state.gd")
const A := R.Attempt
var checks:=0
var failures:=0
func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for index in [0,54,99]:
		for fps in [30,60,120]:
			phases(index,fps)
	check_collisions()
	for item in ["freeze","slow","shield"]: paid(item)
	print("Rush pilot: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func phases(index:int,fps:int) -> void:
	var a:=A.new()
	a.reset(index)
	var head_positions: Array
	for kind in ["freeze","slow"]:
		a.advance(1.0/a.HZ)
		var start:=a.phase_time()
		var original:=R.phases(a)
		check(a.activate(kind) and not a.activate(kind),"non stacking")
		check(not a.activate("slow" if kind=="freeze" else "freeze"),"mutual exclusion")
		check(a.activate("shield") and not a.activate("shield"),"independent shield")
		head_positions=R.phases(a)
		a.paused=true
		a.advance(7)
		check(R.phases(a)==head_positions and not a.activate("slow"),"paused phase")
		a.paused=false
		var seconds:int=a.Effects.FREEZE_SECONDS if kind=="freeze" else a.Effects.SLOW_SECONDS
		for frame in seconds*fps-1: a.advance(1.0/fps)
		check(a.freeze_ticks+a.slow_ticks==int(a.HZ/fps),"ticks before boundary")
		a.advance(1.0/fps)
		var end:=a.phase_time()
		check(a.freeze_ticks+a.slow_ticks==0 and is_equal_approx(end-start,0.0 if kind=="freeze" else seconds*.5),"exact boundary")
		check(kind!="freeze" or original==R.phases(a),"all patrols stay at actual positions")
		a.advance(1.0/a.HZ)
		check(is_equal_approx(a.phase_time()-end,1.0/a.HZ),"continuous return to baseline")
		var snapshot:=R.snapshot(a)
		check(R.decode(snapshot)==snapshot,"both exact phase clocks recover")
		print("PHASE ",index," ",fps," ",kind," ",snapshot.tick," ",JSON.stringify(snapshot.phases))
		a.reset(index)

func check_collisions() -> void:
	var a:=A.new()
	a.reset(54)
	var free: String=a.model.ids()[0]
	var motion:=A.Motion.new(a.model.path_for(free),a.model.size)
	var duration:float=(motion.travel+.75)/a.EXIT_SPEED
	var contact:=-1
	for tick in range(0,ceili(a.patrol.perimeter/a.patrol.speed*a.HZ),4):
		if a.patrol.swept(motion,0,float(tick)/a.HZ,duration,a.EXIT_SPEED,0,0):
			contact=tick
			break
	check(contact>=0,"frozen obstacle exists on board 55")
	if contact<0:return
	for shield in [false,true]:
		a.reset(54)
		a.advance(float(contact)/a.HZ)
		a.activate("freeze")
		if shield:a.activate("shield")
		var at:=R.snapshot(a)
		var after:=R.after_launch(at,free)
		a.launch(free,a.generation)
		check(not a.activate("slow"),"moving refuses activation")
		while a.state==a.State.MOVING:a.advance(1.0/a.HZ)
		check(R.snapshot(a)==after,"precommitted exit agrees with actual simulation")
		check(a.lives==(3 if shield else 2) and not a.shield and not a.shield_flight,"one physical contact")
		check(a.model.path_for(free).is_empty()==shield,"entire tail protected, barrier remains solid")
		print("CONTACT ",JSON.stringify({"board":at.board,"shield":shield,"start":at.tick,"end":after.tick,"phases":after.phases,"lives":after.lives,"removed":shield}))
	a.reset(54)
	a.activate("shield")
	var blocked: String=a.model.ids().filter(func(id):return not a.model.can_exit(id))[0]
	a.launch(blocked,a.generation)
	check(a.shield and a.lives==2,"logical obstruction does not trigger shield")

func paid(item:String) -> void:
	var s:=F.make_store()
	check(F.seed_profile(s,1,275),"seed")
	s.restore()
	check(s.inventory_operation("buy",item,s.Inventory.ticket(s.last_snapshot.revision)),"buy one")
	var base:=s.last_snapshot.duplicate(true)
	var ticket:=s.Inventory.ticket(base.revision)
	var a:=A.new()
	a.reset(54)
	var prior:=R.snapshot(a)
	check(not s.consume_rush(item,ticket,prior,base,0),"locked board refused")
	check(s.consume_rush(item,ticket,prior,base,54),"atomic consume "+item)
	var spent:=s.last_snapshot.duplicate(true)
	check(spent.inventory.stock[item]==0 and spent.coins==base.coins,"one stock, no extra coin debit")
	check(s.consume_rush(item,ticket,prior,base,54) and s.last_snapshot==spent,"idempotent activation")
	check(R.restore(a,s.rush_board()),"cold activation")
	var elapsed:=[]
	for frame in 50:
		a.advance(1.0/60)
		var start:=Time.get_ticks_usec()
		var ok:=s.rush_clock.advance(a.tick)
		elapsed.append(Time.get_ticks_usec()-start)
		if not ok:
			check(false,"durable timer frame")
			break
	elapsed.sort()
	print("FRAME_COMMIT_US board=55 item=",item," n=",elapsed.size()," median=",elapsed[elapsed.size()/2]," max=",elapsed.back())
	var before:=R.snapshot(a)
	var id: String=a.model.ids()[0]
	check(s.rush_turn(before,id,s.last_snapshot),"precommit physical result")
	var authoritative:=s.rush_board()
	a.launch(id,a.generation)
	while a.state==a.State.MOVING:a.advance(1.0/a.HZ)
	check(R.snapshot(a)==authoritative,"predicted paid exit")
	var cold:=F.Store.new(s.directory.get_file())
	cold.restore()
	check(cold.resume_rush().is_empty() and not cold.clear_rush(cold.last_snapshot),"second live process cannot advance or discard")
	s.rush_clock.release()
	check(cold.resume_rush()==authoritative,"resume exact tick")
	check(cold.rush_board()==authoritative and cold.last_snapshot.coins==base.coins,"independent reader")
	check(cold.clear_rush(cold.last_snapshot) and cold.rush_board().is_empty() and cold.last_snapshot.inventory.stock[item]==0,"discard never refunds")
	check(F.clean(cold),"cleanup")
