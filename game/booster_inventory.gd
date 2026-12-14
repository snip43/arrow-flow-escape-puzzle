extends RefCounted

const CAP := 99
# Negative prices reserve an ID without offering it for purchase.
const ITEMS := {
	"hint": [30,1], "portal": [50,1], "eraser": [75,1],
	"freeze": [50,0], "slow": [75,0], "shield": [100,0],
	"reverse": [50,0], "ghost": [125,0], "pulse": [200,0],
}

static func initial() -> Dictionary:
	var stock := {}
	for id in ITEMS: stock[id] = ITEMS[id][1]
	return {"starter_claimed":true,"stock":stock,"receipt":"","reward_sequence":0}

static func integer(v: Variant, hi: int) -> bool:
	return typeof(v) in [TYPE_INT,TYPE_FLOAT] and v>=0 and v<=hi and floor(v)==v

static func decode(raw: Variant, assisted := false, rush := false, expanded := false, shared := false) -> Dictionary:
	if not raw is Dictionary or raw.size()!=4+int(assisted)+int(rush)+int(expanded) or raw.get("starter_claimed") != true or typeof(raw.get("starter_claimed"))!=TYPE_BOOL: return {}
	var rules:=3 if shared else 2
	if expanded and (not integer(raw.get("rush_rules"),rules) or raw.rush_rules!=rules): return {}
	if not raw.get("stock") is Dictionary or raw.stock.size()!=ITEMS.size(): return {}
	if not raw.get("receipt") is String or not integer(raw.get("reward_sequence"),2147483647): return {}
	if raw.receipt!="" and (raw.receipt.length()!=64 or not raw.receipt.is_valid_hex_number(false) or raw.receipt!=raw.receipt.to_lower() or raw.receipt[0] in ["+","-"]): return {}
	var result := initial()
	if expanded: result.rush_rules=rules
	for id in ITEMS:
		if not integer(raw.stock.get(id),CAP): return {}
		result.stock[id] = int(raw.stock[id])
	result.receipt = raw.receipt
	result.reward_sequence = int(raw.reward_sequence)
	if assisted:
		var use_id = raw.get("last_classic_use")
		if not use_id is String or use_id.length()!=64 or not use_id.is_valid_hex_number(false) or use_id!=use_id.to_lower() or use_id[0] in ["+","-"]: return {}
		result.last_classic_use = use_id
	if rush:
		var record=raw.get("rush_use")
		var effects:=preload("res://game/rush_effects.gd")
		var tools:=preload("res://game/rush_shared.gd")
		if not record is Dictionary: return {}
		var common:bool=shared and record.get("item") in tools.ITEMS
		if not common and record.get("item") not in effects.IDS and (not expanded or record.get("item") not in effects.EXPANSION): return {}
		var targeted: bool=record.item=="ghost" or common
		if record.size() != (4 if targeted else 3) or (targeted and (not record.get("target") is String or record.target.is_empty())): return {}
		var id=record.get("receipt")
		if not id is String or id.length()!=64 or not id.is_valid_hex_number(false) or id!=id.to_lower() or id[0] in ["+","-"]: return {}
		if not record.get("board") is Dictionary: return {}
		var board: Dictionary=record.board
		if not board.is_empty():
			board=preload("res://game/rush_paid_state.gd").decode(board)
			if board.is_empty() or (board.has("reverse") and not expanded) or (board.has("erased") and not shared) or (common and not board.has("erased")): return {}
			if targeted:
				var boards:=preload("res://game/rush_boards.gd")
				var source:Dictionary=boards.at(boards.IDS.find(board.board),int(board.get("geometry",1)))
				if not source.paths.has(record.target): return {}
				if record.item!="hint" and record.target in board.remaining: return {}
				if record.item=="eraser" and (board.erased.is_empty() or board.erased[-1].receipt!=id or board.erased[-1].id!=record.target): return {}
				if record.item=="hint" and board.hint_ticks>0 and board.hint_id!=record.target: return {}
		result.rush_use={"receipt":id,"item":record.item,"board":board}
		if targeted: result.rush_use.target=record.target
	return result

static func ticket(revision: int) -> Dictionary:
	return {"base":revision,"nonce":Crypto.new().generate_random_bytes(16).hex_encode()}

static func receipt(token: Dictionary, verb: String, item: String, sequence: int) -> String:
	var nonce = token.get("nonce")
	if token.size()!=2 or not token.get("base") is int or token.base<0 or not nonce is String or nonce.length()!=32 or not nonce.is_valid_hex_number(false) or nonce[0] in ["+","-"]: return ""
	return ("%d/%s/%s/%s/%d" % [token.base,nonce,verb,item,sequence]).sha256_text()
