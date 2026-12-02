extends RefCounted

const CAP := 99
# Negative prices reserve an ID without offering it for purchase.
const ITEMS := {
	"hint": [30,1], "portal": [50,1], "eraser": [75,1],
	"freeze": [50,0], "slow": [75,0], "shield": [100,0],
	"reverse": [-1,0], "ghost": [-1,0], "pulse": [-1,0],
}

static func initial() -> Dictionary:
	var stock := {}
	for id in ITEMS: stock[id] = ITEMS[id][1]
	return {"starter_claimed":true,"stock":stock,"receipt":"","reward_sequence":0}

static func integer(v: Variant, hi: int) -> bool:
	return typeof(v) in [TYPE_INT,TYPE_FLOAT] and v>=0 and v<=hi and floor(v)==v

static func decode(raw: Variant, assisted := false, rush := false) -> Dictionary:
	if not raw is Dictionary or raw.size()!=4+int(assisted)+int(rush) or raw.get("starter_claimed") != true or typeof(raw.get("starter_claimed"))!=TYPE_BOOL: return {}
	if not raw.get("stock") is Dictionary or raw.stock.size()!=ITEMS.size(): return {}
	if not raw.get("receipt") is String or not integer(raw.get("reward_sequence"),2147483647): return {}
	if raw.receipt!="" and (raw.receipt.length()!=64 or not raw.receipt.is_valid_hex_number(false) or raw.receipt!=raw.receipt.to_lower() or raw.receipt[0] in ["+","-"]): return {}
	var result := initial()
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
		if not record is Dictionary or record.size()!=3 or record.get("item") not in ["freeze","slow","shield"]: return {}
		var id=record.get("receipt")
		if not id is String or id.length()!=64 or not id.is_valid_hex_number(false) or id!=id.to_lower() or id[0] in ["+","-"]: return {}
		if not record.get("board") is Dictionary: return {}
		var board: Dictionary=record.board
		if not board.is_empty():
			board=preload("res://game/rush_paid_state.gd").decode(board)
			if board.is_empty(): return {}
		result.rush_use={"receipt":id,"item":record.item,"board":board}
	return result

static func ticket(revision: int) -> Dictionary:
	return {"base":revision,"nonce":Crypto.new().generate_random_bytes(16).hex_encode()}

static func receipt(token: Dictionary, verb: String, item: String, sequence: int) -> String:
	var nonce = token.get("nonce")
	if token.size()!=2 or not token.get("base") is int or token.base<0 or not nonce is String or nonce.length()!=32 or not nonce.is_valid_hex_number(false) or nonce[0] in ["+","-"]: return ""
	return ("%d/%s/%s/%s/%d" % [token.base,nonce,verb,item,sequence]).sha256_text()
