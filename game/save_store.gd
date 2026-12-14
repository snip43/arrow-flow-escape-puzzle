extends RefCounted

const Session := preload("res://game/campaign_session.gd")
const Economy := preload("res://game/economy.gd")
const VERSION := 9
const GEOMETRY_FORMAT := "arrow_flow_geometry_v9"
const SHARED_FORMAT := "arrow_flow_rush_v8"
const EXPANDED_FORMAT := "arrow_flow_rush_v7"
const INVENTORY_FORMAT := "arrow_flow_inventory_v4"
const ASSIST_FORMAT := "arrow_flow_classic_v5"
const RUSH_FORMAT := "arrow_flow_rush_v6"
const RushState := preload("res://game/rush_paid_state.gd")
# Only the authorized portal or ghost launch can start before the first
# journal entry. Its paid solo outcome is already durable in the profile.
var _rush_group := {}
var rush_clock:=preload("res://game/rush_clock.gd").new()
const Inventory := preload("res://game/booster_inventory.gd")
const Guard := preload("res://game/profile_write_guard.gd")
var checkpoints := preload("res://game/paid_checkpoint.gd").new()
const MAX_REVISION := 2147483647
const MAX_BYTES := 16384
const SLOTS := ["save_a.json","save_b.json"]
const FUTURE := "Newer save format. Saving is paused."
const CORRUPT := "Save damaged. Starting a fresh campaign."
const FALLBACK := "Recovered an earlier campaign save."
const CONFLICT := "Conflicting saves. Using the lower progress."
const IO_ERROR := "Save unavailable. Saving is paused."
const REVISION_LIMIT := "Save revision limit reached. Saving is paused."
const UNSAVED := "Progress in memory only. Save will retry."

# Validate the wire spelling too: Godot 4.3's JSON reader accepts trailing
# commas and converts numbers to double before domain validation.
const NUMBER := r"-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?"
const WS := r"[ \t\r\n]*"
var numbers := RegEx.create_from_string(NUMBER)
var v1_record: RegEx
var v2_record: RegEx
var last_snapshot := {}
var spending_blocked := false
var needs_reload := false
var directory: String
var notice := ""

# A profile is one directory name, never a caller-supplied filesystem path.
func _init(profile := "arrow_flow") -> void:
	var field := WS + ":" + WS
	var campaign := '"campaign"' + field + r"\{" + WS + '"completed_count"' + field + NUMBER + WS + r"\}"
	var member := '(?:(?:"schema_version"|"revision")' + field + NUMBER + "|" + campaign + ")"
	v1_record = RegEx.create_from_string(r"\A" + WS + r"\{" + WS + member + "(?:" + WS + "," + WS + member + "){2}" + WS + r"\}" + WS + r"\z")
	var wallet := '"wallet"' + field + r"\{" + WS + '"coins"' + field + NUMBER + WS + r"\}"
	member = "(?:" + member + "|" + wallet + ")"
	v2_record = RegEx.create_from_string(r"\A" + WS + r"\{" + WS + member + "(?:" + WS + "," + WS + member + "){3}" + WS + r"\}" + WS + r"\z")
	if profile.is_valid_identifier():
		directory = "user://" + profile

static func whole(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float): return false
	return is_finite(value) and value >= low and value <= high and floor(value) == value

# A negative decimal shift is integral only if every shifted-out digit is zero.
func exact_integers(text: String) -> bool:
	for token in numbers.search_all(text):
		var parts := token.get_string().to_lower().trim_prefix("-").split("e")
		var decimal := parts[0].split(".")
		var fraction := decimal[1] if decimal.size() > 1 else ""
		var digits := (decimal[0] + fraction).lstrip("0")
		if digits.is_empty(): continue
		var exponent := 0
		if parts.size() > 1:
			var magnitude := parts[1].trim_prefix("+").trim_prefix("-").lstrip("0")
			if magnitude.length() > 5: return false
			exponent = magnitude.to_int()
			if parts[1].begins_with("-"): exponent = -exponent
		var discarded := fraction.length() - exponent
		if discarded > 0 and discarded > digits.length() - digits.rstrip("0").length():
			return false
	return true

func read_slot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"state":"io" if DirAccess.dir_exists_absolute(path) else "missing"}
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null: return {"state":"io"}
	var length := file.get_length()
	if length <= 0 or length > MAX_BYTES: return {"state":"invalid"}
	var bytes := file.get_buffer(length)
	if bytes.size() != length: return {"state":"io"}
	var content := bytes.get_string_from_utf8()
	if content.to_utf8_buffer() != bytes: return {"state":"invalid"}
	var parser := JSON.new()
	if parser.parse(content)!=OK or not parser.data is Dictionary: return {"state":"invalid"}
	var row: Dictionary = parser.data
	var version = row.get("schema_version")
	if row.has("geometry") or row.has("layout") or row.has("binding") or row.get("format")==GEOMETRY_FORMAT:
		if not whole(version,9,9) or not row.get("geometry") is Dictionary: return {"state":"future"}
	if not (version is int or version is float) or not is_finite(version) or floor(version)!=version:
		return {"state":"invalid"}
	# Dispatch future migrations here, before decoding a version-specific payload.
	if version > VERSION: return {"state":"future"}
	if version==4 and row.get("format")!=INVENTORY_FORMAT: return {"state":"future"}
	if version==5 and row.get("format")!=ASSIST_FORMAT: return {"state":"future"}
	if version==6 and row.get("format")!=RUSH_FORMAT: return {"state":"future"}
	if version==7 and row.get("format")!=EXPANDED_FORMAT: return {"state":"future"}
	if version==8 and row.get("format")!=SHARED_FORMAT: return {"state":"future"}
	if version==9:
		# Never fall back to writing over a damaged geometry envelope.
		if row.get("format")!=GEOMETRY_FORMAT or not whole(row.get("layout"),3,8): return {"state":"future"}
		var decoded:=decode_profile(row,content)
		return decoded if decoded.state=="valid" else {"state":"future"}
	if version>=3 and version<=8:
		var raw=row.get("inventory")
		if raw is Dictionary and raw.get("rush_use") is Dictionary:
			var saved=raw.rush_use.get("board")
			if saved is Dictionary and RushState.geometry(saved)!=1: return {"state":"future"}
		if row.has("checkpoint") and row.checkpoint is Dictionary and (row.checkpoint.has("geometry") or checkpoints.geometry(row.checkpoint)!=1):
			return {"state":"future"}
		return decode_profile(row,content)
	var grammar := v1_record if version == 1 else v2_record
	if grammar.search(content)==null or not exact_integers(content): return {"state":"invalid"}
	if (version != 1 and version != 2) or not whole(row.get("revision"),1,MAX_REVISION) or not row.get("campaign") is Dictionary:
		return {"state":"invalid"}
	var count = row.campaign.get("completed_count")
	if not whole(count,0,Session.LAST): return {"state":"invalid"}
	var balance = Economy.START
	if version == 2:
		if not row.get("wallet") is Dictionary: return {"state":"invalid"}
		balance = row.wallet.get("coins")
		if not whole(balance,0,Economy.LIMIT): return {"state":"invalid"}
	return {"state":"valid","count":int(count),"coins":int(balance),"revision":int(row.revision)}

# Rebuild the typed document in input key order. All legal string values
# are whitespace-free ASCII identifiers. A compact wire comparison rejects
# duplicate keys, extra punctuation and integers rounded by the JSON parser.
var whitespace := RegEx.create_from_string("[ \\t\\n\\r]+")

func ordered_fields(source: Dictionary, typed: Dictionary) -> Dictionary:
	var result := {}
	if source.size()!=typed.size(): return result
	for key in source:
		if not typed.has(key): return {}
		if typed[key] is Dictionary:
			if not source[key] is Dictionary: return {}
			result[key] = ordered_fields(source[key],typed[key])
		else:
			result[key] = typed[key]
	return result

func decode_profile(row: Dictionary, content: String) -> Dictionary:
	var layout:=int(row.get("layout",row.schema_version))
	if not whole(row.get("revision"),1,MAX_REVISION) or not row.get("campaign") is Dictionary or not row.get("wallet") is Dictionary:
		return {"state":"invalid"}
	var count = row.campaign.get("completed_count")
	var coins = row.wallet.get("coins")
	if not whole(count,0,Session.LAST) or not whole(coins,0,Economy.LIMIT): return {"state":"invalid"}
	var state := {"state":"valid","count":int(count),"coins":int(coins),"revision":int(row.revision)}
	if layout>=4:
		var raw=row.get("inventory")
		if not raw is Dictionary: return {"state":"invalid"}
		var assisted: bool=layout==5 or (layout>=6 and raw.has("last_classic_use"))
		var rush: bool=layout==6 or (layout>=7 and raw.has("rush_use"))
		var inventory := Inventory.decode(raw,assisted,rush,layout>=7,layout==8)
		if inventory.is_empty(): return {"state":"invalid"}
		state.inventory = inventory
	if row.has("checkpoint"):
		if not row.checkpoint is Dictionary: return {"state":"invalid"}
		var cp := checkpoints.decode(row.checkpoint,int(count))
		if cp.is_empty(): return {"state":"invalid"}
		if cp.has("assist") and (layout<5 or cp.assist.receipt!=state.inventory.get("last_classic_use","")): return {"state":"invalid"}
		state.checkpoint = cp
	var ordered := ordered_fields(row,document(state))
	if JSON.stringify(ordered,"",false)!=whitespace.sub(content,"",true): return {"state":"invalid"}
	return state

static func document(snapshot: Dictionary) -> Dictionary:
	var row := {"schema_version":3,"revision":snapshot.revision,"campaign":{"completed_count":int(snapshot.count)},"wallet":{"coins":int(snapshot.coins)}}
	if snapshot.has("inventory"):
		var assisted: bool = snapshot.inventory.has("last_classic_use")
		row.schema_version = 5 if assisted else 4
		row.format = ASSIST_FORMAT if assisted else INVENTORY_FORMAT
		if snapshot.inventory.has("rush_use"):
			row.schema_version=6
			row.format=RUSH_FORMAT
		if snapshot.inventory.has("rush_rules"):
			row.schema_version=8 if snapshot.inventory.rush_rules==3 else 7
			row.format=SHARED_FORMAT if row.schema_version==8 else EXPANDED_FORMAT
		row.inventory = snapshot.inventory
	if snapshot.has("checkpoint"): row.checkpoint = snapshot.checkpoint
	var cp:Dictionary=snapshot.get("checkpoint",{})
	var board:Dictionary=snapshot.get("inventory",{}).get("rush_use",{}).get("board",{})
	if cp.has("geometry") or board.has("geometry"):
		row.geometry={"classic":0 if cp.is_empty() else int(cp.get("geometry",1)),
			"rush":0 if board.is_empty() else int(board.get("geometry",1))}
		row.layout=row.schema_version
		row.schema_version=9
		row.format=GEOMETRY_FORMAT
		row.binding=JSON.stringify(row).sha256_text()
	return row

func inspect() -> Dictionary:
	var active := -1
	var count := 0
	var revision := 0
	var coins := Economy.START
	var checkpoint := {}
	var inventory := {}
	var blocked := ""
	var invalid := []
	var missing := []
	var conflict := false
	for i in SLOTS.size():
		var slot := read_slot(directory.path_join(SLOTS[i]))
		match slot.state:
			"missing": missing.append(i)
			"future": blocked = FUTURE
			"io":
				if blocked.is_empty(): blocked = IO_ERROR
			"invalid": invalid.append(i)
			"valid":
				if slot.revision == revision and (slot.count != count or slot.coins != coins or slot.get("checkpoint",{}) != checkpoint or slot.get("inventory",{}) != inventory):
					conflict = true
				var lower: bool = slot.count < count or (slot.count == count and slot.coins < coins)
				if slot.revision > revision or (slot.revision == revision and lower):
					active = i
					revision = slot.revision
					count = slot.count
					coins = slot.coins
					checkpoint = slot.get("checkpoint",{})
					inventory = slot.get("inventory",{})
	var result := {"coins":coins,"active":active,"revision":revision,"count":count,"blocked":blocked,
		"invalid":invalid,"conflict":conflict}
	# Once inventory has been introduced, a fallback can predate a debit or
	# the starter grant. Keep all evidence and refuse to overwrite that gap.
	var expected_missing := false
	var tracked := false
	for i in SLOTS.size():
		var path := directory.path_join(SLOTS[i])
		if not FileAccess.file_exists(path+".expected"): continue
		tracked = true
		if i in missing:
			# A crash before the first rename leaves its complete staged
			# snapshot. After publication rename has consumed that same path.
			var staged := read_slot(path+".tmp")
			if staged.state!="valid" or not staged.has("inventory") or staged.revision!=revision+1:
				expected_missing = true
	if blocked.is_empty() and (expected_missing or ((not invalid.is_empty() or conflict) and (tracked or not inventory.is_empty()))):
		result.blocked = "Inventory save damaged. Writes are paused."
	if not checkpoint.is_empty(): result.checkpoint = checkpoint
	if not inventory.is_empty(): result.inventory = inventory
	return result

static func stamp(state: Dictionary) -> Dictionary:
	var result := {"revision":state.revision,"count":state.count,"coins":state.coins}
	if state.has("checkpoint"): result.checkpoint = state.checkpoint.duplicate(true)
	if state.has("inventory"): result.inventory = state.inventory.duplicate(true)
	return result

func restore() -> int:
	if directory.is_empty():
		notice = IO_ERROR
		spending_blocked = true
		return 0
	Guard.reap(directory)
	var state := inspect()
	last_snapshot = stamp(state)
	needs_reload = false
	spending_blocked = not state.blocked.is_empty() or state.revision >= MAX_REVISION or state.conflict or not state.invalid.is_empty()
	notice = state.blocked
	if notice.is_empty():
		if state.revision >= MAX_REVISION: notice = REVISION_LIMIT
		elif state.conflict: notice = CONFLICT
		elif not state.invalid.is_empty(): notice = CORRUPT if state.active < 0 else FALLBACK
	return state.count

# Preserve exact bytes before reusing a damaged or conflicting slot. The digest
# identifies the archive and makes a retry idempotent; it is not authentication.
func archive(slot: int) -> bool:
	var src := directory.path_join(SLOTS[slot])
	var digest := FileAccess.get_sha256(src)
	if digest.is_empty(): return false
	var dst := src + "." + digest + ".bak"
	if not FileAccess.file_exists(dst) and DirAccess.copy_absolute(src,dst)!=OK: return false
	return FileAccess.get_sha256(dst)==digest

func save(count: Variant, coins: Variant, expected_base: Dictionary, checkpoint := {}) -> bool:
	return save_profile(count,coins,expected_base,checkpoint,expected_base.get("inventory",{}),false)

func ensure_inventory() -> bool:
	if last_snapshot.is_empty(): restore()
	if last_snapshot.has("inventory"): return verifies_snapshot()
	return save_profile(last_snapshot.count,last_snapshot.coins,last_snapshot,last_snapshot.get("checkpoint",{}),Inventory.initial(),true)

func verifies_snapshot() -> bool:
	if spending_blocked or needs_reload: return false
	var current := inspect()
	if current.blocked!="" or current.conflict or not current.invalid.is_empty() or stamp(current)!=last_snapshot:
		return freeze("Save changed. Reopen before spending.")
	return true

# Tickets bind the caller's intent to one profile revision. After a later
# operation even an arbitrarily old replay cannot mint another item.
func inventory_operation(action: String, item: String, token: Dictionary, sequence := 0) -> bool:
	if needs_reload or spending_blocked or not Inventory.ITEMS.has(item): return false
	var id := Inventory.receipt(token,action,item,sequence)
	if id.is_empty(): return false
	var base := last_snapshot
	if base.is_empty(): return false
	var bag: Dictionary = base.get("inventory",Inventory.initial()).duplicate(true)
	if bag.receipt==id: return verifies_snapshot()
	if token.base!=base.revision or bag.stock[item]>=Inventory.CAP: return false
	var coins: int = base.coins
	match action:
		"buy":
			var price: int = Inventory.ITEMS[item][0]
			if price<0 or coins<price or sequence!=0: return false
			coins -= price
		"confirmed_reward":
			if sequence!=bag.reward_sequence+1 or sequence>MAX_REVISION or coins>Economy.LIMIT-100: return false
			bag.reward_sequence = sequence
			coins += 100
		_:
			return false
	bag.stock[item] += 1
	if item in RushState.Attempt.Effects.EXPANSION: bag.rush_rules=maxi(2,bag.get("rush_rules",0))
	bag.receipt = id
	return save_profile(base.count,coins,base,base.get("checkpoint",{}),bag,true)

# Publish the post-action board before showing its effect. On a last arrow
# the same revision claims the campaign reward and stores the victory.
func consume_classic(item: String, target: String, token: Dictionary, before: Dictionary, expected: Dictionary) -> bool:
	if item not in ["hint","portal","eraser"] or spending_blocked or needs_reload: return false
	if not whole(before.get("level"),2,100): return false
	var version:=checkpoints.geometry(before)
	if version==0: return false
	var action:="classic/%d/%s"%[before.level,target]
	if version==2: action+="/v2/"+str(before.catalog)
	var id := Inventory.receipt(token,action,item,0)
	if id.is_empty() or last_snapshot.is_empty(): return false
	var bag: Dictionary = last_snapshot.get("inventory",Inventory.initial()).duplicate(true)
	if bag.receipt==id: return verifies_snapshot()
	if last_snapshot!=expected or token.base!=expected.revision or bag.stock[item]<1: return false
	if before.has("assist")!=expected.get("checkpoint",{}).has("assist"): return false
	if expected.has("checkpoint"):
		for field in ["catalog","geometry","level","state","removed","lives","errors","origin","used_hint"]:
			if before.get(field)!=expected.checkpoint.get(field): return false
		if before.get("assist",{}).get("erased",[])!=expected.checkpoint.get("assist",{}).get("erased",[]): return false
	var cp := checkpoints.apply_classic(before,item,target,token.nonce,id)
	if cp.is_empty(): return false
	var recipient := preload("res://game/player_profile.gd").new()
	if not recipient.restore_profile(expected) or not recipient.can_play(cp.level): return false
	if cp.state=="won":
		var reward := recipient.first_clear(cp.level,false)
		cp.assist.reward = reward.get("base",-1)
	bag.stock[item] -= 1
	bag.receipt = id
	bag.last_classic_use = id
	return save_profile(recipient.completed_count(),recipient.coins,expected,cp,bag,true)

func rush_board() -> Dictionary:
	if not rush_clock.pending.is_empty(): return RushState.outcome(rush_clock.pending)
	return _paid_base()

func _paid_base() -> Dictionary:
	return last_snapshot.get("inventory",{}).get("rush_use",{}).get("board",{}).duplicate(true)

func resume_rush() -> Dictionary:
	_rush_group={}
	var board:=_paid_base()
	if board.is_empty() or needs_reload or spending_blocked or not rush_clock.acquire(directory): return {}
	var record: Dictionary=last_snapshot.inventory.rush_use
	if not rush_clock.attach(directory,record.receipt,board):
		freeze("Rush time could not be verified. Spending is paused.")
		return {}
	if not rush_clock.pending.is_empty():
		if not finish_rush_group(): return {}
		board=_paid_base()
	return RushState.idle(board,rush_clock.tick) if board.state==RushState.Attempt.State.ACTIVE else board

func consume_rush(item: String, token: Dictionary, before: Dictionary, expected: Dictionary, unlocked_count: int, target := "") -> bool:
	var shared:bool=item in RushState.Attempt.Shared.ITEMS
	if needs_reload or spending_blocked or (not shared and item not in RushState.Attempt.Effects.IDS and item not in RushState.Attempt.Effects.EXPANSION): return false
	if not RushState.integer(before.get("tick"),0,RushState.TICK_LIMIT):return false
	var index:=RushState.Boards.IDS.find(before.get("board"))
	if index<0 or index>unlocked_count: return false
	var action:="rush/"+str(before.board)
	if item=="ghost" or shared: action+="/"+target
	var version:=RushState.geometry(before)
	if version==0: return false
	if version==2: action+="/v2/"+RushState.Boards.V2_ID
	var receipt:=Inventory.receipt(token,action,item,0)
	if receipt.is_empty(): return false
	var bag: Dictionary=last_snapshot.get("inventory",Inventory.initial()).duplicate(true)
	if bag.receipt==receipt: return verifies_snapshot()
	if last_snapshot!=expected or token.base!=expected.revision or bag.stock[item]<=0: return false
	var active:=rush_board()
	if active.is_empty() and before.has("erased"): return false
	if not active.is_empty() and (before.tick<rush_clock.tick or RushState.idle(active,before.tick)!=before): return false
	var after:=RushState.projection(before,item,target,receipt)
	if after.is_empty() or not rush_clock.acquire(directory): return false
	if not active.is_empty() and rush_clock.identity!=rush_clock.key(bag.rush_use.receipt,active): return false
	if not rush_clock.prepare(directory,receipt,after):
		if active.is_empty(): rush_clock.release()
		return false
	bag.stock[item]-=1
	bag.receipt=receipt
	bag.rush_use={"receipt":receipt,"item":item,"board":after}
	if shared: bag.rush_rules=3
	elif item in RushState.Attempt.Effects.EXPANSION: bag.rush_rules=maxi(2,bag.get("rush_rules",0))
	if item=="ghost" or shared: bag.rush_use.target=target
	if not save_profile(expected.count,expected.coins,expected,expected.get("checkpoint",{}),bag,true):
		if active.is_empty(): rush_clock.release()
		return false
	if not attach_committed_clock(receipt,after): return false
	_rush_group={}
	if item in ["ghost","portal"]: _begin_group(before,target,item)
	return true

func _begin_group(before:Dictionary, target:String, kind:String) -> void:
	_rush_group={"base":before.duplicate(true),"kind":kind,"moves":[{"id":target,"tick":before.tick}],
		"identity":rush_clock.identity,"revision":last_snapshot.revision}

func rush_turn(before: Dictionary, target: String, expected: Dictionary) -> bool:
	if needs_reload or spending_blocked or last_snapshot!=expected: return false
	if not RushState.integer(before.get("tick"),0,RushState.TICK_LIMIT):return false
	var active:=rush_board()
	if active.is_empty() or rush_clock.lock.is_empty() or rush_clock.tick>before.tick or RushState.idle(active,before.tick)!=before: return false
	if target.is_empty(): return rush_clock.advance(before.tick)
	var after:=RushState.after_launch(before,target)
	if after.is_empty(): return false
	if active==after: return verifies_snapshot()
	var receipt:String=expected.inventory.rush_use.receipt
	if after.tick>RushState.TICK_LIMIT or not rush_clock.prepare(directory,receipt,after): return false
	if not save_rush_board(after,expected): return false
	_rush_group={}
	return attach_committed_clock(receipt,after)

# One profile revision per overlapping group. Every accepted release is
# durable before presentation. The exclusive FIX2 writer spans the group.
func record_rush_turn(live:RushState.Attempt, target:String, expected:Dictionary) -> bool:
	if needs_reload or spending_blocked or last_snapshot!=expected or live.paused: return false
	if target not in live.model.ids() or live.model.intersects_flight(target,live.flights): return false
	var active:=_paid_base()
	if active.is_empty() or live.tick>RushState.TICK_LIMIT-4096: return false
	if rush_clock.identity!=rush_clock.key(expected.inventory.rush_use.receipt,active): return false
	var group:Dictionary
	if live.state==live.State.ACTIVE and rush_clock.pending.is_empty():
		var before:=RushState.snapshot(live)
		if live.tick<rush_clock.tick or RushState.idle(active,live.tick)!=before: return false
		group={"base":before,"kind":"ordinary","moves":[],"identity":rush_clock.identity,"revision":expected.revision}
	elif live.state==live.State.MOVING:
		group=(_rush_group if rush_clock.pending.is_empty() else rush_clock.pending).duplicate(true)
		if group.is_empty() or group.revision!=expected.revision or group.identity!=rush_clock.identity: return false
		if not RushState.matches(group,live): return false
	else: return false
	group.moves.append({"id":target,"tick":live.tick})
	group.anchor=JSON.stringify(expected).sha256_text()
	if not rush_clock.begin_write(directory): return false
	if not verifies_snapshot() or not rush_clock.append(group):
		rush_clock.end_write()
		return freeze("Rush move unconfirmed. Reopen to restore it.")
	return true

func finish_rush_group() -> bool:
	if rush_clock.pending.is_empty(): return true
	if not needs_reload and not spending_blocked and rush_clock.begin_write(directory) and _publish_group(): return true
	rush_clock.end_write()
	return freeze("Rush journal unconfirmed. Reopen to restore it.")

func _publish_group() -> bool:
	var group:Dictionary=rush_clock.read_group(rush_clock.frames-1)
	if group.get("identity")!=rush_clock.identity or group.get("revision")!=last_snapshot.revision: return false
	if group.get("anchor")!=JSON.stringify(last_snapshot).sha256_text(): return false
	if not group.get("base") is Dictionary or not group.get("moves") is Array: return false
	var use:Dictionary=last_snapshot.inventory.rush_use
	var base:=RushState.decode(group.base)
	if base.is_empty(): return false
	group.base=base
	var ordinary:bool=group.get("kind")=="ordinary"
	if group.moves.size()!=rush_clock.frames+int(not ordinary): return false
	if ordinary:
		if base.tick<rush_clock.tick or RushState.idle(use.board,base.tick)!=base: return false
	elif group.get("kind") in ["ghost","portal"]:
		if group.kind!=use.item or group.moves.size()<2 or rush_clock.tick!=use.board.tick: return false
		if not group.moves[0] is Dictionary or group.moves[0].get("id")!=use.target: return false
		if RushState.projection(base,use.item,use.target,use.receipt)!=use.board: return false
	else: return false
	var after:=RushState.outcome(group)
	if after.is_empty() or after.tick>RushState.TICK_LIMIT or not rush_clock.prepare(directory,use.receipt,after): return false
	var bag:Dictionary=last_snapshot.inventory.duplicate(true)
	bag.rush_use.board=after
	if not write_profile(last_snapshot.count,last_snapshot.coins,last_snapshot,last_snapshot.get("checkpoint",{}),bag,true): return false
	_rush_group={}
	return attach_committed_clock(use.receipt,after)

func attach_committed_clock(receipt:String,board:Dictionary) -> bool:
	if not rush_clock.attach(directory,receipt,board):
		return freeze("Rush move committed. Reopen to restore it.")
	prune_rush_clocks()
	return true

func prune_rush_clocks() -> void:
	if rush_clock.lock.is_empty(): return
	var keep:=[]
	for slot in SLOTS:
		var record:=read_slot(directory.path_join(slot))
		if record.state not in ["valid","missing"]:return
		var use: Dictionary=record.get("inventory",{}).get("rush_use",{})
		if not use.get("board",{}).is_empty():
			keep.append(rush_clock.path(directory,rush_clock.key(use.receipt,use.board)).get_file())
	for name in DirAccess.get_files_at(directory):
		var hash_name:=name.trim_prefix("rush_").trim_suffix(".clock")
		if name!="rush_"+hash_name+".clock" or hash_name.length()!=24 or not hash_name.is_valid_hex_number(false):continue
		if not name in keep: DirAccess.remove_absolute(directory.path_join(name))

func clear_rush(expected: Dictionary) -> bool:
	if needs_reload or last_snapshot!=expected: return false
	if rush_board().is_empty(): return true
	if rush_clock.lock.is_empty() or not save_rush_board({},expected):return false
	_rush_group={}
	rush_clock.close_file()
	prune_rush_clocks()
	rush_clock.release()
	return true

func save_rush_board(after: Dictionary, expected: Dictionary) -> bool:
	var bag: Dictionary=expected.inventory.duplicate(true)
	bag.rush_use.board=after
	return save_profile(expected.count,expected.coins,expected,expected.get("checkpoint",{}),bag,true)

func save_profile(count: Variant, coins: Variant, expected_base: Dictionary, checkpoint: Dictionary, inventory: Dictionary, inventory_change: bool) -> bool:
	if needs_reload: return false
	notice = UNSAVED
	if directory.is_empty() or not whole(count,0,Session.LAST) or not whole(coins,0,Economy.LIMIT): return false
	if DirAccess.make_dir_recursive_absolute(directory)!=OK: return false
	if rush_clock.pending.is_empty(): rush_clock.end_write()
	var token := Guard.take(directory)
	if token.is_empty(): return false
	# A new writer after a crash must recover the paid group before it can
	# spend or replace the revision to which the log belongs.
	if rush_clock.has_journal(directory,expected_base.get("inventory",{}).get("rush_use",{})):
		Guard.release(token)
		return false
	var result := write_profile(count,coins,expected_base,checkpoint,inventory,inventory_change)
	Guard.release(token)
	return result

func write_profile(count: Variant, coins: Variant, expected_base: Dictionary, checkpoint: Dictionary, inventory: Dictionary, inventory_change: bool) -> bool:
	var state := inspect()
	spending_blocked = not state.blocked.is_empty() or state.revision >= MAX_REVISION or state.conflict or not state.invalid.is_empty()
	if not state.blocked.is_empty():
		notice = state.blocked
		return false
	if stamp(state) != expected_base:
		return freeze("Save changed. Reopen the game before spending.")
	if state.revision >= MAX_REVISION:
		notice = REVISION_LIMIT
		return false
	if count < state.count: return false
	# Replacing live geometry requires a separate confirmed clear first.
	if not checkpoint.is_empty() and expected_base.has("checkpoint"):
		if checkpoints.geometry(checkpoint)!=checkpoints.geometry(expected_base.checkpoint): return false
	var old_board:Dictionary=expected_base.get("inventory",{}).get("rush_use",{}).get("board",{})
	var new_board:Dictionary=inventory.get("rush_use",{}).get("board",{})
	if not old_board.is_empty() and not new_board.is_empty() and RushState.geometry(old_board)!=RushState.geometry(new_board): return false
	# Recheck at publication: a sibling may have become unreadable or
	# conflicting since this process restored its base.
	if (coins < state.coins or inventory_change) and (state.conflict or not state.invalid.is_empty()):
		notice = CONFLICT if state.conflict else FALLBACK
		return false
	var target := 1 if state.active == 0 else 0
	for slot in state.invalid:
		if not archive(slot): return false
	if state.conflict and not archive(target): return false
	var revision: int = state.revision + 1
	var path := directory.path_join(SLOTS[target])
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if file == null: return false
	var expected := {"state":"valid","count":int(count),"coins":int(coins),"revision":revision}
	if not inventory.is_empty(): expected.inventory = inventory.duplicate(true)
	if not checkpoint.is_empty(): expected.checkpoint = checkpoint.duplicate(true)
	file.store_string(JSON.stringify(document(expected)))
	file.flush()
	var wrote := file.get_error()==OK
	file.close()
	if not wrote or read_slot(tmp)!=expected: return false
	# Mark expected slot presence before the first v4 commit. A marker
	# carries no grant, price or other business state.
	if not inventory.is_empty():
		for i in SLOTS.size():
			var slot_path := directory.path_join(SLOTS[i])
			if i!=target and not FileAccess.file_exists(slot_path): continue
			if FileAccess.file_exists(slot_path+".expected"): continue
			var marker := FileAccess.open(slot_path+".expected",FileAccess.WRITE)
			if marker==null: return false
			marker.close()
	var renamed := publish(tmp,path)
	# A transport/filesystem failure report alone cannot prove the debit failed.
	var after := inspect()
	if after.blocked != "" or after.conflict or stamp(after) != stamp(expected):
		if not renamed and after == state: return false
		return freeze("Save unconfirmed. Reopen before spending.")
	last_snapshot = stamp(after)
	spending_blocked = revision >= MAX_REVISION
	notice = REVISION_LIMIT if spending_blocked else ""
	return true

func freeze(message: String) -> bool:
	needs_reload = true
	spending_blocked = true
	notice = message
	return false

func publish(tmp: String, path: String) -> bool:
	return DirAccess.rename_absolute(tmp,path)==OK
