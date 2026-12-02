extends "res://tests/rush_booster_boundaries.gd"

func run() -> void:
	for index in [0,54,99]:
		for effect in ["none","reverse","freeze","slow","pulse"]:
			forecast(index,effect)
		erasures(index)
	transactions()
	for item in ["hint","portal","eraser"]: faults(item)
	print("Shared Rush tools: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func forecast(index:int,effect:String) -> void:
	var a:=A.new()
	a.reset(index)
	a.advance(1.25)
	if effect!="none": check(a.activate(effect),"initial effect")
	# Cross the last tick during the projected flight.
	if effect=="freeze": a.freeze_ticks=3
	if effect=="slow": a.slow_ticks=4
	if effect=="pulse": a.pulse_ticks=5
	for offset in [0,17,90,240]:
		var before:=R.idle(R.snapshot(a),a.tick+offset)
		var probe:=A.new()
		check(R.restore(probe,before),"phase fixture")
		for id in probe.model.ids():
			if not probe.model.can_exit(id): continue
			var expected:=R.after_launch(before,id)
			var safe:=probe.Shared.safe_at(a,id,offset)
			if safe: check(id not in expected.remaining and expected.lives==a.lives,"entire tail clears both patrols")
		var plan:=probe.Shared.plan(probe,"portal")
		if plan.is_empty(): continue
		var after:=R.projection(before,"portal",plan.id)
		check(not after.is_empty(),"portal rechecked by fixed step")
		for fps in [30,60,120]:
			var live:=A.new()
			R.restore(live,before)
			live.extended=true
			live.shared=true
			live.launch(plan.id,live.generation)
			while live.state==live.State.MOVING: live.advance(1.0/fps)
			check(live.lives==before.lives and plan.id not in live.model.ids(),"real safe flight at %d FPS"%fps)
			check(R.snapshot(live)==R.idle(after,live.tick) if live.state==live.State.ACTIVE else R.snapshot(live)==after,"phase after portal")
	var hint:=a.Shared.plan(a,"hint")
	check(not hint.is_empty(),"reachable hint window")
	if hint.is_empty():return
	var board:=R.projection(R.snapshot(a),"hint",hint.id)
	for step in range(a.Shared.WINDOW_TICKS+1):
		var launch:=R.idle(board,board.tick+hint.wait+step)
		var outcome:=R.after_launch(launch,hint.id)
		check(outcome.lives==board.lives and hint.id not in outcome.remaining and outcome.hint_id=="","certified hint window")
	var restored:=A.new()
	check(R.restore(restored,R.idle(board,board.tick+577)) and restored.hint_ticks==23,"cold remaining hint")
	restored.paused=true
	restored.advance(8)
	check(restored.hint_ticks==23,"paused highlight")
	restored.paused=false
	restored.advance(23.0/a.HZ)
	check(restored.hint_id=="" and restored.hint_ticks==0,"hint expiration")
	a.shield=true
	check(a.Shared.plan(a,"portal").is_empty() and R.projection(R.snapshot(a),"portal",hint.id).is_empty(),"armed shield prohibited")

func erasures(index:int) -> void:
	var a:=A.new()
	a.reset(index)
	var blocked:=a.model.ids().filter(func(id):return not a.model.can_exit(id))
	var id:String=blocked[0] if not blocked.is_empty() else a.model.ids()[0]
	var before:=R.snapshot(a)
	var after:=R.projection(before,"eraser",id,"a".repeat(64))
	check(not after.is_empty() and id not in after.remaining and after.lives==3 and after.tick==before.tick,"erasure without flight")
	check(R.decode(after)==after,"replay erase journal")
	var broken:=after.duplicate(true)
	broken.erased[0].before="0"+broken.erased[0].before.substr(1)
	check(R.decode(broken).is_empty(),"tampered pre-board")
	broken=after.duplicate(true)
	broken.erased[0].id="patrol"
	check(R.decode(broken).is_empty(),"forged erasure")
	broken=after.duplicate(true)
	broken.erased.append(broken.erased[0])
	check(R.decode(broken).is_empty(),"duplicate receipt")
	if not blocked.is_empty():
		broken=after.duplicate(true)
		broken.erased=[]
		check(R.decode(broken).is_empty(),"blocked removal without history")
	check(R.projection(before,"eraser","patrol","a".repeat(64)).is_empty(),"patrol cannot be erased")

func transactions() -> void:
	var a:=A.new()
	a.reset(0)
	var s:=F.make_store()
	check(F.seed_profile(s,1,75) and s.ensure_inventory(),"shared inventory")
	var base:=s.last_snapshot.duplicate(true)
	var token:=s.Inventory.ticket(base.revision)
	var before:=R.snapshot(a)
	var id:String=a.model.ids()[0]
	check(not s.consume_rush("eraser",token,before,base,0,"patrol") and s.last_snapshot==base,"invalid target leaves stock")
	check(s.consume_rush("eraser",token,before,base,0,id),"eraser committed")
	var bought:=s.last_snapshot.duplicate(true)
	check(bought.inventory.stock.eraser==0 and bought.coins==75 and s.document(bought).schema_version==8,"v8 wallet and shared stock")
	check(s.consume_rush("eraser",token,before,base,0,id) and bought==s.last_snapshot,"duplicate receipt")
	s.rush_clock.release()
	s.restore()
	check(s.last_snapshot==bought and not s.resume_rush().is_empty(),"independent storage decode")
	s.rush_clock.release()
	check(F.clean(s),"clean synthetic profile")

func faults(item:String) -> void:
	var a:=A.new()
	a.reset(54)
	var s:=FaultStore.new(F.unique_name())
	check(F.seed_profile(s,1,75) and s.ensure_inventory(),"fault fixture")
	var base:=s.last_snapshot.duplicate(true)
	var token:=s.Inventory.ticket(base.revision)
	var target:String=a.model.ids()[0]
	if item!="eraser":
		var plan:=a.Shared.plan(a,item)
		while plan.is_empty() and a.tick<3000:
			a.advance(.1)
			plan=a.Shared.plan(a,item)
		target=plan.id
	var before:=R.snapshot(a)
	s.fault="refused"
	check(not s.consume_rush(item,token,before,base,54,target) and s.last_snapshot==base,"refused write")
	s.fault="reported_failure"
	check(s.consume_rush(item,token,before,base,54,target),"published despite late status")
	var committed:=s.last_snapshot.duplicate(true)
	check(s.consume_rush(item,token,before,base,54,target) and committed==s.last_snapshot,"repeated callback")
	s.rush_clock.release()
	check(F.clean(s),"clean fault fixture")
