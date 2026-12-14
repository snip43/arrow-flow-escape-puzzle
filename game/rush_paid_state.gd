extends RefCounted

const Attempt := preload("res://game/rush_attempt.gd")
const Boards := Attempt.Boards
const TICK_LIMIT := 2147483647

static func integer(v: Variant, lo: int, hi: int) -> bool:
	return typeof(v) in [TYPE_INT,TYPE_FLOAT] and v>=lo and v<=hi and floor(v)==v

# The absence of both fields is the historic on-disk representation.
static func geometry(value:Dictionary) -> int:
	if not value.has("geometry") and not value.has("catalog"): return 1
	return 2 if integer(value.get("geometry"),2,2) and value.get("catalog")==Boards.V2_ID else 0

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
	return _fields(a)

static func _fields(a: Attempt) -> Dictionary:
	var board := {"mode":"rush","board":Boards.IDS[a.index],"remaining":a.model.ids(),"lives":a.lives,
		"tick":a.tick,"phase_delay":a.phase_delay_halves,"phases":phases(a),
		"freeze":a.freeze_ticks,"slow":a.slow_ticks,"shield":a.shield,"state":int(a.state)}
	if a.geometry==2:
		board.geometry=2
		board.catalog=Boards.V2_ID
	if a.extended:
		board.reverse=a.patrol.reversed
		board.pulse=a.pulse_ticks
	if a.shared:
		board.erased=a.erased.duplicate(true)
		board.hint_id=a.hint_id
		board.hint_ticks=a.hint_ticks
		board.hint_window=a.hint_window
	return board

static func restore(a: Attempt, value: Dictionary) -> bool:
	var extended:=value.has("reverse")
	var shared:=value.has("erased")
	var version:=geometry(value)
	if version==0 or value.size()!=(17 if shared else (13 if extended else 11))+2*int(version==2) or value.get("mode")!="rush": return false
	if shared and (not extended or not value.erased is Array or not value.get("hint_id") is String or not integer(value.get("hint_ticks"),0,a.Shared.HINT_TICKS) or not integer(value.get("hint_window"),0,TICK_LIMIT)): return false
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
	if Boards.at(index,version).is_empty(): return false
	a.reset(index,version)
	if shared and not a.Shared.replay_erasures(a,value.erased): return false
	if not a.Shared.remove_free_to(a.model,value.remaining): return false
	if shared:
		a.shared=true
		a.erased=value.erased.duplicate(true)
		if value.hint_ticks>0:
			var start:=tick+int(value.hint_ticks)-a.Shared.HINT_TICKS
			if start<0 or expected!=a.State.ACTIVE or not a.model.can_exit(value.hint_id) or not integer(value.hint_window,start,start+a.Shared.HINT_TICKS-a.Shared.WINDOW_TICKS-1): return false
			a.hint_id=value.hint_id
			a.hint_ticks=int(value.hint_ticks)
			a.hint_window=int(value.hint_window)
		elif value.hint_id!="" or value.hint_window!=0: return false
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

static func projection(before: Dictionary, item: String, target := "", receipt := "") -> Dictionary:
	var a:=Attempt.new()
	if not restore(a,before): return {}
	if item in a.Shared.ITEMS:
		if not a.can_activate(item): return {}
		a.extended=true
		a.shared=true
		if item=="eraser":
			if receipt.length()!=64 or not receipt.is_valid_hex_number(false) or target not in a.model.ids(): return {}
			var entry:=a.Shared.erasure(a.board_context(),Boards.at(a.index,a.geometry).paths.keys(),a.model.ids(),target,receipt)
			a.erased.append(entry)
			a.model.erase(target)
			if a.hint_id==target: a.clear_hint()
			if a.model.ids().is_empty(): a.state=a.State.WON
		else:
			var plan:=a.Shared.plan(a,item)
			if plan.is_empty() or plan.id!=target: return {}
			if item=="hint":
				a.hint_ticks=a.Shared.HINT_TICKS
				a.hint_id=target
				a.hint_window=a.tick+int(plan.wait)
			else:
				a.launch_portal(target)
				while a.state==a.State.MOVING: a.advance(1.0/a.HZ)
				if a.lives!=before.lives or target in a.model.ids(): return {}
	elif item=="ghost":
		if not a.launch_ghost(target): return {}
		while a.state==a.State.MOVING: a.advance(1.0/a.HZ)
	elif not target.is_empty() or not a.activate(item): return {}
	return snapshot(a)

static func after_launch(before: Dictionary, target: String) -> Dictionary:
	var a:=Attempt.new()
	if not restore(a,before) or a.state!=a.State.ACTIVE or not target in a.model.ids(): return {}
	a.launch(target,a.generation)
	return settle(a)

static func settle(a: Attempt) -> Dictionary:
	while a.state==a.State.MOVING: a.advance(1.0/a.HZ)
	return snapshot(a)

# A journal is an ordered list of already accepted inputs, never a caller-
# supplied result. Replay to the last input, or to the next live release.
static func replay(group:Dictionary, until:=-1) -> Attempt:
	if not group.get("base") is Dictionary or not group.get("moves") is Array or group.moves.is_empty(): return null
	var a:=Attempt.new()
	if not restore(a,group.base) or a.state!=Attempt.State.ACTIVE: return null
	if group.moves.size()>a.total+a.lives: return null
	for i in group.moves.size():
		var move=group.moves[i]
		if not move is Dictionary or not move.get("id") is String or not integer(move.get("tick"),a.tick,TICK_LIMIT): return null
		if i==0 and move.tick!=a.tick: return null
		if i>0:
			if not advance_group(a,int(move.tick)): return null
		if move.id not in a.model.ids() or a.model.intersects_flight(move.id,a.flights): return null
		if i==0 and group.kind=="ghost":
			if not a.launch_ghost(move.id): return null
		elif i==0 and group.kind=="portal":
			if not a.model.can_exit(move.id): return null
			a.launch_portal(move.id)
		else:
			a.launch(move.id,a.generation,true)
	if until>=0 and not advance_group(a,until): return null
	return a

static func advance_group(a:Attempt, to:int) -> bool:
	if to<a.tick: return false
	while a.state==Attempt.State.MOVING and a.tick<to: a.advance(1.0/a.HZ)
	return a.state==Attempt.State.MOVING

static func matches(group:Dictionary, live:Attempt) -> bool:
	var a:=replay(group,live.tick)
	if a==null or a.flights.keys()!=live.flights.keys() or _fields(a)!=_fields(live): return false
	for id in a.flights:
		var f:Dictionary=a.flights[id]
		var other:Dictionary=live.flights[id]
		if f.start_tick!=other.start_tick or f.ghost!=other.ghost or f.shielded!=other.shielded or f.portal!=other.portal: return false
	return true

static func outcome(group:Dictionary) -> Dictionary:
	var a:=replay(group)
	return {} if a==null else settle(a)

static func idle(before: Dictionary, tick: int) -> Dictionary:
	if before.state!=Attempt.State.ACTIVE or tick<before.tick or tick>TICK_LIMIT: return {}
	var steps: int=tick-before.tick
	var after:=before.duplicate(true)
	var frozen:=mini(steps,after.freeze)
	var slow:=mini(steps-frozen,after.slow)
	after.tick=tick
	if after.has("hint_ticks"):
		after.hint_ticks=maxi(0,after.hint_ticks-steps)
		if after.hint_ticks==0:
			after.hint_id=""
			after.hint_window=0
	after.freeze-=frozen
	after.slow-=slow
	after.phase_delay+=2*frozen+slow
	var a:=Attempt.new()
	var version:=geometry(after)
	var index:=Boards.IDS.find(after.board)
	if Boards.at(index,version).is_empty(): return {}
	a.reset(index,version)
	a.tick=tick
	if after.has("reverse"):
		a.patrol.set_reversed(after.reverse)
		if after.reverse: after.phase_delay+=4*steps
		after.pulse=maxi(0,after.pulse-steps)
	a.phase_delay_halves=after.phase_delay
	after.phases=phases(a)
	return after
