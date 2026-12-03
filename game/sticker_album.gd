extends "res://game/settings_store.gd"

const Guard = preload("res://game/profile_write_guard.gd")
const MODES := ["classic","rush"]
const THRESHOLDS := {"first":[1],"classic":[10,50,100],"rush":[10,50,100],
	"clean":[1],"unassisted":[1],"best":[3,5,10],"fast":[1],"morning":[1],"day":[1],"night":[1],"daily_best":[1,3,7,14,30]}
const VICTORY_FIELDS := ["_goal","_clean","_fast","_hour","_assisted","_paid","_spend_revision"]
const CAP := 2147483647
const CLOCK_FIELDS := ["visit_wall","visit_mono","visit_scope"]
var clock_sample: Callable
var session_start := Time.get_ticks_msec()
var process_scope := 2 + absi(hash([OS.get_process_id(),Time.get_unix_time_from_system()])) % 2000000000
var profile_name := "arrow_flow"
var last_error := ""
signal unlocked(keys:Array)

func defaults() -> Dictionary:
	var row := {"day_index":0,"daily":0,"daily_best":0}
	for key in CLOCK_FIELDS: row[key]=0
	for key in THRESHOLDS: row[key] = 0
	for mode in MODES:
		for suffix in ["_sequence","_finished","_streak","_used","_replay_clear"] + VICTORY_FIELDS:
			row[mode+suffix] = 0
	return row

# Only the complete original album schema is eligible for migration.
func normalize_record_values(stored:Dictionary) -> Dictionary:
	var full:=defaults()
	var previous:=full.duplicate()
	for field in CLOCK_FIELDS: previous.erase(field)
	for mode in MODES: previous.erase(mode+"_replay_clear")
	var oldest:=previous.duplicate()
	for mode in MODES:
		for field in VICTORY_FIELDS: oldest.erase(mode+field)
	for schema in [previous,oldest]:
		if stored.size()==schema.size() and stored.has_all(schema.keys()):
			full.merge(stored,true)
			for mode in MODES:
				if full[mode+"_goal"]<=full[mode] and full[mode+"_spend_revision"]==0:
					full[mode+"_goal"]=0
			return full
	return stored

func clock() -> Dictionary:
	if clock_sample.is_valid(): return clock_sample.call()
	var wall:=floori(Time.get_unix_time_from_system()/60.0)
	var uptime:=FileAccess.open("/proc/uptime",FileAccess.READ) if OS.get_name() in ["Android","Linux"] else null
	if uptime:
		var seconds:=uptime.get_line().get_slice(" ",0)
		if seconds.is_valid_float():
			var boot:=FileAccess.open("/proc/sys/kernel/random/boot_id",FileAccess.READ)
			var scope:=1
			if boot:
				var identifier:=boot.get_line().strip_edges()
				if identifier.length()==36: scope=2+absi(hash(identifier))%2000000000
			return {"wall":wall,"mono":floori(seconds.to_float()/60.0),"scope":scope}
	return {"wall":wall,"mono":floori(Time.get_ticks_msec()/60000.0),"scope":process_scope}

func eligible_day(row:Dictionary,day:int,sample:Dictionary) -> bool:
	if day<=row.day_index: return false
	if row.day_index==0: return true
	if row.visit_wall==0: return false # An existing album first establishes an anchor.
	var elapsed:int=sample.wall-row.visit_wall
	if elapsed<360: return false # A time-zone hop around midnight cannot add a day.
	if row.visit_scope==sample.scope and sample.mono>=row.visit_mono:
		return absi(elapsed-(sample.mono-row.visit_mono))<=15
	# A different boot cannot prove time spent offline. Observe two minutes
	# in the new session before accepting a plausible calendar transition.
	return Time.get_ticks_msec()-session_start>=120000 and elapsed>=720

func slot(i:int) -> String:
	return folder.path_join("stickers_%s_%d.json" % [profile_name,i])

func valid(key:String,value:Variant) -> bool:
	return defaults().has(key) and (value is int or value is float) and is_finite(value) and value==floor(value) and value>=0 and value<=CAP

func read_record(path:String) -> Dictionary:
	var record := super.read_record(path)
	if not record.is_empty():
		for key in record["values"]: record["values"][key] = int(record["values"][key])
	return record

func earned(record:Dictionary) -> Array:
	var keys := []
	for kind in THRESHOLDS:
		for threshold in THRESHOLDS[kind]:
			if record.get(kind,0) >= threshold: keys.append("%s_%d" % [kind,threshold])
	return keys

# Serialize read-modify-publish and verify the alternate slot using the same
# project lock and verified record writer as the settings and profile services.
func transact(change:Callable) -> bool:
	last_error = ""
	if DirAccess.make_dir_recursive_absolute(folder) != OK: return failed()
	var token := Guard.take(folder)
	if token.is_empty(): return failed()
	restore()
	for i in 2:
		if FileAccess.file_exists(slot(i)) and read_record(slot(i)).is_empty():
			Guard.release(token)
			return failed()
	var previous := earned(values)
	var next := values.duplicate()
	change.call(next)
	var ok := next == values or write_values(next)
	Guard.release(token)
	if not ok: return failed()
	var gained := earned(values).filter(func(key):return key not in previous)
	if not gained.is_empty(): unlocked.emit(gained)
	return true

func failed() -> bool:
	last_error = "Sticker progress could not be saved."
	return false

func visit(classic_count:int,rush_count:int,local_date:Dictionary,recovered_modes:Array=[]) -> bool:
	var day := floori(Time.get_unix_time_from_datetime_dict({"year":local_date.year,"month":local_date.month,"day":local_date.day})/86400.0)
	var sample:=clock()
	if values.get("visit_wall",0)>0 and last_error.is_empty() and not eligible_day(values,day,sample) and classic_count<=values.classic and rush_count<=values.rush:
		if recovered_modes.all(func(mode):return mode in MODES and values[mode+"_sequence"]>0): return true
	return transact(func(row):
		row.classic = maxi(row.classic,clampi(classic_count,0,100))
		row.rush = maxi(row.rush,clampi(rush_count,0,100))
		row.first = int(row.classic+row.rush>0)
		# An attempt paid on a pre-album release has no sequence yet. Enroll
		# it in the migration publication before the board restores its state.
		for mode in recovered_modes:
			if mode in MODES and row[mode+"_sequence"]==0: row[mode+"_sequence"] = 1
		var eligible:=eligible_day(row,day,sample)
		if eligible or row.visit_wall==0:
			row.visit_wall=sample.wall
			row.visit_scope=sample.scope
			row.visit_mono=sample.mono
		if eligible:
			row.daily = mini(30,row.daily+1) if day == row.day_index+1 else 1
			row.day_index = day
			row.daily_best = maxi(row.daily_best,row.daily)
	)

func begin(mode:String,recovered:bool) -> int:
	if mode not in MODES: return 0
	if recovered:
		restore()
		return int(values[mode+"_sequence"])
	var ok := transact(func(row):
		if row[mode+"_sequence"] < CAP:
			row[mode+"_sequence"] += 1
			row[mode+"_used"] = 0
			row[mode+"_goal"] = 0
			row[mode+"_replay_clear"]=0
	)
	return int(values[mode+"_sequence"]) if ok and values[mode+"_sequence"]<CAP else 0

func used(mode:String,sequence:int) -> void:
	if sequence<=0 or mode not in MODES: return
	transact(func(row):
		if row[mode+"_sequence"] == sequence: row[mode+"_used"] = 1)

# Write the observed victory before publishing campaign progress. A cold reader
# credits it only after that level is durable and any paid move is terminal.
func prepare_win(mode:String,sequence:int,level:int,clean:bool,seconds:float,hour:int,assisted:bool,paid:bool,spend_revision:=0,prior_count:=-1,clear_revision:=0) -> bool:
	if mode not in MODES or sequence<=0 or level<1 or level>100: return false
	return transact(func(row):
		if row[mode+"_sequence"]!=sequence or row[mode+"_finished"]>=sequence: return
		if level<=prior_count and spend_revision==0 and clear_revision==0:
			# A replay with no external publication is credited by finish()
			# at the observed victory, in one verified album-slot replacement.
			row[mode+"_goal"]=0
			return
		row[mode+"_replay_clear"]=clear_revision if level<=prior_count else 0
		row[mode+"_goal"] = level
		row[mode+"_clean"] = int(clean)
		row[mode+"_fast"] = int(seconds>=0 and seconds<=30)
		row[mode+"_hour"] = clampi(hour,0,23)
		row[mode+"_assisted"] = int(assisted)
		row[mode+"_paid"] = int(paid)
		row[mode+"_spend_revision"] = spend_revision
	)

func reconcile(mode:String,count:int,paid_active:bool,terminal_revision:=0,cleared_revision:=0,cold:=false) -> void:
	if mode not in MODES: return
	restore()
	var goal := int(values[mode+"_goal"])
	var expected:int=values[mode+"_replay_clear"]
	if expected>0 and (cleared_revision!=expected or paid_active):
		if cold:
			var seq:int=values[mode+"_sequence"]
			transact(func(row):
				if row[mode+"_sequence"]==seq and row[mode+"_replay_clear"]==expected:
					row[mode+"_goal"]=0
					row[mode+"_replay_clear"]=0)
		return
	if goal==0 or goal>count or (paid_active and values[mode+"_paid"]==1): return
	if int(values[mode+"_spend_revision"])>0 and int(values[mode+"_spend_revision"])!=terminal_revision: return
	var seq := int(values[mode+"_sequence"])
	transact(func(row):
		if row[mode+"_sequence"]!=seq or row[mode+"_goal"]!=goal or row[mode+"_finished"]>=seq: return
		credit(row,mode,seq,count,row[mode+"_clean"]==1,row[mode+"_fast"]==1,row[mode+"_hour"],row[mode+"_assisted"]==1)
	)

func credit(row:Dictionary,mode:String,seq:int,count:int,clean:bool,fast:bool,hour:int,assisted:bool) -> void:
	row[mode+"_goal"] = 0
	row[mode+"_finished"] = seq
	row[mode+"_streak"] = mini(10,row[mode+"_streak"]+1)
	row.first = 1
	row[mode] = maxi(row[mode],clampi(count,0,100))
	row.best = maxi(row.best,row[mode+"_streak"])
	if clean: row.clean = 1
	if not assisted and row[mode+"_used"] == 0: row.unassisted = 1
	if fast: row.fast = 1
	if hour>=0: row["morning" if hour>=5 and hour<12 else ("day" if hour>=12 and hour<20 else "night")] = 1

func finish(mode:String,sequence:int,won:bool,count:int,clean:bool,seconds:float,hour:int,assisted:bool) -> void:
	if sequence<=0 or mode not in MODES: return
	transact(func(row):
		if row[mode+"_sequence"] != sequence or row[mode+"_finished"]>=sequence: return
		if won: credit(row,mode,sequence,count,clean,seconds>=0 and seconds<=30,hour,assisted)
		else:
			row[mode+"_streak"] = 0
			row[mode+"_goal"] = 0
	)
