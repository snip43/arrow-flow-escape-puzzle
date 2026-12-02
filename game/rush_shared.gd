extends RefCounted

const Motion := preload("res://game/arrow_motion.gd")
const ITEMS := ["hint","portal","eraser"]
const HINT_TICKS := 600
const WINDOW_TICKS := 16

# Each segment has one patrol speed and one collision policy. Boundaries use the
# same integer ticks as RushAttempt.advance, including the last intangible tick.
static func safe_at(a, id: String, wait: int) -> bool:
	if not a.model.can_exit(id): return false
	var motion := Motion.new(a.model.path_for(id),a.model.size)
	var frozen := mini(wait,a.freeze_ticks)
	var slowed := mini(wait-frozen,a.slow_ticks)
	var direction := -1.0 if a.patrol.reversed else 1.0
	var time: float=a.phase_time()+direction*(wait-frozen-.5*slowed)/a.HZ
	var freeze: int=a.freeze_ticks-frozen
	var slow: int=a.slow_ticks-slowed
	var pulse: int=maxi(0,a.pulse_ticks-wait)
	var end: float=motion.travel+.75
	var distance:=0.0
	while distance<end:
		var ticks:=ceili((end-distance)*a.HZ/a.EXIT_SPEED)
		var rate:=direction
		if freeze>0:
			ticks=mini(ticks,freeze)
			rate=0.0
		elif slow>0:
			ticks=mini(ticks,slow)
			rate=.5
		if pulse>0: ticks=mini(ticks,pulse)
		var duration:=minf(end-distance,float(ticks)*a.EXIT_SPEED/a.HZ)/float(a.EXIT_SPEED)
		if pulse==0 and a.patrol.swept(motion,distance,time,duration,a.EXIT_SPEED,0.0,rate): return false
		freeze=maxi(0,freeze-ticks)
		slow=maxi(0,slow-ticks)
		pulse=maxi(0,pulse-ticks)
		time+=rate*duration
		distance=minf(end,distance+float(ticks)*a.EXIT_SPEED/a.HZ)
	return true

static func plan(a, item: String) -> Dictionary:
	if a.state!=a.State.ACTIVE or (item=="portal" and a.shield) or (item=="hint" and a.hint_ticks>0): return {}
	var candidates:Array=a.model.ids().filter(func(id):return a.model.can_exit(id))
	if item=="portal":
		for id in candidates:
			if safe_at(a,id,0): return {"id":id,"wait":0}
		return {}
	if item!="hint": return {}
	# Only promise a window inside the five-second highlight, within one lap.
	var horizon:=mini(HINT_TICKS-WINDOW_TICKS-1,floori(a.HZ*a.patrol.perimeter/a.patrol.speed))
	for wait in range(0,horizon+1,36):
		for id in candidates.slice(0,4):
			if not safe_at(a,id,wait): continue
			var safe:=true
			for step in range(1,WINDOW_TICKS+1):
				if not safe_at(a,id,wait+step):
					safe=false
					break
			if safe: return {"id":id,"wait":wait}
	return {}

static func mask(ids: Array, present: Array) -> String:
	var value:=""
	for id in ids: value+="1" if id in present else "0"
	return value

static func erasure(board_id: String, ids: Array, present: Array, target: String, receipt: String) -> Dictionary:
	var before:=mask(ids,present)
	return {"id":target,"before":before,"receipt":receipt,
		"hash":("%s/%s/%s/%s"%[board_id,before,target,receipt]).sha256_text()}

static func remove_free_to(model, remaining: Array) -> bool:
	var pending:Array=model.ids().filter(func(id):return id not in remaining)
	while not pending.is_empty():
		var count:=pending.size()
		for id in pending.duplicate():
			if model.remove(id): pending.erase(id)
		if pending.size()==count: return false
	return model.ids()==remaining

static func replay_erasures(a, history: Array) -> bool:
	var ids:Array=a.model.ids()
	if history.size()>ids.size(): return false
	var receipts:={}
	for row in history:
		if not row is Dictionary or not row.get("id") is String or not row.get("before") is String or not row.get("receipt") is String: return false
		if row.before.length()!=ids.size() or row.receipt.length()!=64 or not row.receipt.is_valid_hex_number(false) or receipts.has(row.receipt): return false
		var remaining:=[]
		for i in ids.size():
			if row.before[i]=="1": remaining.append(ids[i])
		if row!=erasure(a.Boards.IDS[a.index],ids,remaining,row.id,row.receipt): return false
		if not remove_free_to(a.model,remaining) or not a.model.erase(row.id): return false
		receipts[row.receipt]=true
	return true
