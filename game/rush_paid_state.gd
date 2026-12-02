extends RefCounted

const Attempt := preload("res://game/rush_attempt.gd")
const Boards := Attempt.Boards
const TICK_LIMIT := 2147483647

static func integer(v: Variant, lo: int, hi: int) -> bool:
	return typeof(v) in [TYPE_INT,TYPE_FLOAT] and v>=lo and v<=hi and floor(v)==v

static func phases(a: Attempt) -> Array:
	var result := []
	var patrol=a.patrol
	while patrol!=null:
		# Store each head position as integer millionths of one lap, including
		# its catalogue offset. The half-tick clock retains the exact phase.
		var arc: float=patrol.head_arc(a.phase_time())
		result.append(roundi(fposmod(arc,patrol.perimeter)/patrol.perimeter*1000000))
		patrol=patrol.companion
	return result

static func snapshot(a: Attempt) -> Dictionary:
	if a.state not in [a.State.ACTIVE,a.State.WON,a.State.LOST]: return {}
	var board := {"mode":"rush","board":Boards.IDS[a.index],"remaining":a.model.ids(),"lives":a.lives,
		"tick":a.tick,"phase_delay":a.phase_delay_halves,"phases":phases(a),
		"freeze":a.freeze_ticks,"slow":a.slow_ticks,"shield":a.shield,"state":int(a.state)}
	if a.extended:
		board.reverse=a.patrol.reversed
		board.pulse=a.pulse_ticks
	return board

static func restore(a: Attempt, value: Dictionary) -> bool:
	var extended:=value.has("reverse")
	if value.size()!=(13 if extended else 11) or value.get("mode")!="rush": return false
	if extended and (typeof(value.reverse)!=TYPE_BOOL or not integer(value.get("pulse"),0,a.Effects.PULSE_SECONDS*a.HZ)): return false
	var index:=Boards.IDS.find(value.get("board"))
	if index<0 or not integer(value.get("tick"),0,TICK_LIMIT): return false
	var tick:=int(value.tick)
	if not integer(value.get("phase_delay"),0,tick*(4 if extended else 2)) or not integer(value.get("lives"),0,3): return false
	if not integer(value.get("freeze"),0,a.Effects.FREEZE_SECONDS*a.HZ) or not integer(value.get("slow"),0,a.Effects.SLOW_SECONDS*a.HZ): return false
	if value.freeze>0 and value.slow>0 or typeof(value.get("shield"))!=TYPE_BOOL: return false
	if extended and int(value.freeze>0)+int(value.slow>0)+int(value.pulse>0)+int(value.reverse)>1: return false
	if not value.get("remaining") is Array or not value.get("phases") is Array: return false
	if not integer(value.get("state"),a.State.ACTIVE,a.State.LOST): return false
	var expected:=a.State.WON if value.remaining.is_empty() else (a.State.LOST if value.lives==0 else a.State.ACTIVE)
	if int(value.state)!=expected or (expected==a.State.WON and value.lives==0): return false
	a.reset(index)
	var pending: Array=a.model.ids().filter(func(id):return id not in value.remaining)
	while not pending.is_empty():
		var size_before:=pending.size()
		for id in pending.duplicate():
			if a.model.remove(id): pending.erase(id)
		if pending.size()==size_before: return false
	if a.model.ids()!=value.remaining: return false
	a.tick=tick
	a.phase_delay_halves=int(value.phase_delay)
	if extended:
		a.extended=true
		a.patrol.set_reversed(value.reverse)
		a.pulse_ticks=int(value.pulse)
	var measured:=phases(a)
	if value.phases.size()!=measured.size(): return false
	for i in measured.size():
		if not integer(value.phases[i],measured[i],measured[i]): return false
	a.state=expected
	a.lives=int(value.lives)
	a.freeze_ticks=int(value.freeze)
	a.slow_ticks=int(value.slow)
	a.shield=value.shield
	return true

static func decode(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var a:=Attempt.new()
	if not restore(a,value): return {}
	return snapshot(a)

static func projection(before: Dictionary, item: String, target := "") -> Dictionary:
	var a:=Attempt.new()
	if not restore(a,before): return {}
	if item=="ghost":
		if not a.launch_ghost(target): return {}
		while a.state==a.State.MOVING: a.advance(1.0/a.HZ)
	elif not target.is_empty() or not a.activate(item): return {}
	return snapshot(a)

static func after_launch(before: Dictionary, target: String) -> Dictionary:
	var a:=Attempt.new()
	if not restore(a,before) or a.state!=a.State.ACTIVE or not target in a.model.ids(): return {}
	a.launch(target,a.generation)
	# Replay this single launch until the real collision/exit code settles.
	while a.state==a.State.MOVING: a.advance(1.0/a.HZ)
	return snapshot(a)

static func idle(before: Dictionary, tick: int) -> Dictionary:
	if before.state!=Attempt.State.ACTIVE or tick<before.tick or tick>TICK_LIMIT: return {}
	var steps: int=tick-before.tick
	var after:=before.duplicate(true)
	var frozen:=mini(steps,after.freeze)
	var slow:=mini(steps-frozen,after.slow)
	after.tick=tick
	after.freeze-=frozen
	after.slow-=slow
	after.phase_delay+=2*frozen+slow
	var a:=Attempt.new()
	a.reset(Boards.IDS.find(after.board))
	a.tick=tick
	if after.has("reverse"):
		a.patrol.set_reversed(after.reverse)
		if after.reverse: after.phase_delay+=4*steps
		after.pulse=maxi(0,after.pulse-steps)
	a.phase_delay_halves=after.phase_delay
	after.phases=phases(a)
	return after
