extends RefCounted

const Catalog := preload("res://levels/level_catalog.gd")
const Model := preload("res://game/board_model.gd")
const Economy := preload("res://game/economy.gd")
const CATALOG_ID := "5401de5a357fba34ca8e0c2c03c78a1431dcc46ecf0929ab827416f4255d14ff"
static var catalog_digest := ""

static func catalog_id() -> String:
	if catalog_digest.is_empty(): catalog_digest = FileAccess.get_sha256(Catalog.FILE)
	return catalog_digest

var catalog := Catalog.new()
var levels := {}

func apply_classic(before: Dictionary, item: String, target: String, nonce: String, receipt: String) -> Dictionary:
	if before.get("state")!="active" or not before.get("removed") is Array: return {}
	var data: Dictionary = catalog.get_level(before.level)
	var board := Model.new()
	if data.has("error") or not board.load_level(data.size,data.paths): return {}
	var erased: Array = before.get("assist",{}).get("erased",[]).duplicate()
	for id in before.removed:
		if not id is String: return {}
		if not (board.erase(id) if id in erased else board.remove(id)): return {}
	if board.path_for(target).is_empty(): return {}
	if item!="eraser":
		var ids := board.ids()
		ids.sort()
		for id in ids:
			if board.can_exit(id):
				if id!=target: return {}
				break
		if not board.can_exit(target): return {}
	var cp := before.duplicate(true)
	cp.operation=nonce
	cp.kind="booster"
	cp.used_hint=true
	var timed: bool=before.get("assist",{}).get("timed",false)
	if item=="hint":
		if cp.hint!="": return {}
		cp.hint=target
		timed=true
	else:
		cp.removed.append(target)
		if item=="eraser": erased.append(target)
		if cp.hint==target or not timed: cp.hint=""
		if board.ids().size()==1: cp.state="won"
	cp.assist={"mode":"classic","item":item,"target":target,"receipt":receipt,"erased":erased,
		"timed":timed and cp.hint!="","reward":-1}
	return cp

static func integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and low<=value and value<=high and floor(value)==value

# Decode only stable states. Rebuild occupancy from the trusted catalogue.
func decode(value: Dictionary, count: int) -> Dictionary:
	var assisted := value.has("assist")
	if value.size()!=(12 if assisted else 11) or value.get("catalog")!=CATALOG_ID or catalog_id()!=CATALOG_ID: return {}
	if not integer(value.get("level"),2,mini(100,count+1)): return {}
	if not integer(value.get("errors"),0,2147483647) or not integer(value.get("lives"),0,Economy.ATTEMPT_LIVES): return {}
	var level := int(value.level)
	var errors := int(value.errors)
	var lives := int(value.lives)
	if errors<Economy.ATTEMPT_LIVES and lives!=Economy.ATTEMPT_LIVES-errors: return {}
	if errors>=Economy.ATTEMPT_LIVES and lives>Economy.CONTINUE_LIVES: return {}
	var won: bool = assisted and value.get("state")=="won"
	if won:
		if lives<=0 or count<level: return {}
	elif value.get("state")!=("failed" if lives==0 else "active"): return {}
	if value.get("origin") not in ["menu","levels"]: return {}
	if value.get("kind") not in (["booster","continue"] if assisted else ["hint","continue"]): return {}
	var op = value.get("operation")
	if not op is String or op.length()!=32 or not op.is_valid_hex_number(false) or op.begins_with("-") or op.begins_with("+") or op!=op.to_lower(): return {}
	if not value.get("used_hint") is bool or not value.get("hint") is String: return {}
	if value.kind=="hint" and not value.used_hint: return {}
	if value.kind=="continue" and (errors<Economy.ATTEMPT_LIVES or value.hint!=""): return {}
	if not value.get("removed") is Array or value.removed.size()>100: return {}
	if not levels.has(level): levels[level] = catalog.get_level(level)
	var data: Dictionary = levels[level]
	if data.has("error") or (value.removed.size()==data.paths.size())!=won: return {}
	var board := Model.new()
	if not board.load_level(data.size,data.paths): return {}
	var erased := []
	if assisted:
		var a = value.assist
		if not a is Dictionary or a.size()!=7 or a.get("mode")!="classic" or a.get("item") not in ["hint","portal","eraser"]: return {}
		if not a.get("target") is String or not data.paths.has(a.target) or not value.used_hint: return {}
		if not a.get("receipt") is String or a.receipt.length()!=64 or not a.receipt.is_valid_hex_number(false) or a.receipt[0] in ["-","+"] or a.receipt!=a.receipt.to_lower(): return {}
		if not a.get("timed") is bool or not integer(a.get("reward"),-1,Economy.LIMIT) or (not won and a.reward!=-1): return {}
		if won and a.reward>=0 and (count!=level or a.reward>Economy.BASE[data.tier]): return {}
		if not a.get("erased") is Array or a.erased.size()>value.removed.size(): return {}
		for id in a.erased:
			if not id is String or id in erased or id not in value.removed: return {}
			erased.append(id)
		if a.item=="eraser" and a.target not in erased: return {}
		if a.item=="portal" and (a.target not in value.removed or a.target in erased): return {}
		if won and (value.hint!="" or a.item=="hint" or value.removed.back()!=a.target): return {}
	for id in value.removed:
		if not id is String: return {}
		if not (board.erase(id) if id in erased else board.remove(id)): return {}
	if lives==0 and board.ids().all(func(id): return board.can_exit(id)): return {}
	if value.hint!="":
		if lives==0 or not board.can_exit(value.hint): return {}
		if not assisted:
			var remaining := board.ids()
			remaining.sort()
			for id in remaining:
				if board.can_exit(id):
					if value.hint!=id: return {}
					break
	if value.kind=="hint" and value.hint=="" and lives>0 and value.removed.is_empty(): return {}
	var normalized := value.duplicate(true)
	normalized.level = level
	normalized.errors = errors
	if assisted: normalized.assist.reward = int(normalized.assist.reward)
	normalized.lives = lives
	return normalized
