extends ColorRect

signal dismissed
signal purchased

const Inventory := preload("res://game/booster_inventory.gd")
const Text := preload("res://ui/rush_text.gd")
const COMMON := ["hint", "portal", "eraser"]
const RUSH := ["freeze", "slow", "shield", "reverse", "ghost", "pulse"]

var store
var permitted: Callable
var layout := VBoxContainer.new()
var wallet := Label.new()
var notice := Label.new()
var scroll := ScrollContainer.new()
var list := VBoxContainer.new()
var detail := VBoxContainer.new()
var question := Label.new()
var confirm := Button.new()
var back_button := Button.new()
var cards := {}
var counts := {}
var item := ""
var ticket := {}
var locked := false
var confirmation_action: Callable
var mouse_origin := Vector2.ZERO
var mouse_dragged := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("#101d27")
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 18)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := label_for(Text.label("shop"), 64)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(wallet)
	wallet.add_theme_font_size_override("font_size", 44)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.add_theme_font_size_override("font_size", 34)
	layout.add_child(notice)
	layout.add_child(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 18
	scroll.follow_focus = true
	scroll.add_child(list)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	add_section("shop_common", COMMON)
	add_section("shop_rush", RUSH)
	var video := label_for(Text.label("video_coins_pending"), 36)
	video.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(video)
	layout.add_child(detail)
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.alignment = BoxContainer.ALIGNMENT_CENTER
	detail.add_theme_constant_override("separation", 30)
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question.add_theme_font_size_override("font_size", 50)
	detail.add_child(question)
	confirm.custom_minimum_size.y = 144
	confirm.theme_type_variation = &"Primary"
	detail.add_child(confirm)
	back_button.custom_minimum_size.y = 120
	back_button.pressed.connect(back)
	layout.add_child(back_button)
	resized.connect(resize_shop)
	resize_shop()

func resize_shop() -> void:
	preload("res://ui/safe_layout.gd").apply(self, layout, 1200)

func label_for(caption: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	return label

func add_section(key: String, ids: Array) -> void:
	list.add_child(label_for(Text.label(key), 40))
	for id in ids:
		var button := Button.new()
		button.name = id
		button.custom_minimum_size.y = 200
		button.pressed.connect(quote.bind(id))
		list.add_child(button)
		cards[id] = button
		var copy := VBoxContainer.new()
		button.add_child(copy)
		copy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		copy.offset_left = 26
		copy.offset_right = -26
		copy.alignment = BoxContainer.ALIGNMENT_CENTER
		copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		copy.add_child(row)
		var name_label := label_for(Text.label(id), 48)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		row.add_child(label_for("%d Coins" % Inventory.ITEMS[id][0], 42))
		var help := label_for(Text.label(id + "_help"), 32)
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		copy.add_child(help)
		counts[id] = label_for("", 32)
		copy.add_child(counts[id])

func open() -> void:
	item = ""
	ticket.clear()
	locked = not store.ensure_inventory()
	mouse_dragged = false
	show()
	refresh(Text.label("shop_failed") if locked else "")
	scroll.scroll_vertical = 0
	back_button.grab_focus()

func refresh(message := "") -> void:
	var snapshot: Dictionary = store.last_snapshot
	var bag: Dictionary = snapshot.get("inventory", {}).get("stock", {})
	var coins: int = snapshot.get("coins", 0)
	wallet.text = "%d Coins" % coins
	notice.text = message
	notice.visible = not message.is_empty()
	for id in cards:
		var count: int = bag.get(id, 0)
		var reason := ""
		if count >= Inventory.CAP: reason = Text.label("shop_limit")
		elif coins < Inventory.ITEMS[id][0]: reason = Text.label("shop_short")
		counts[id].text = Text.label("shop_count") % count
		if reason != "": counts[id].text += "   ·   " + reason
		if count == 0: counts[id].text += "   ·   " + Text.label("video_item_pending")
		cards[id].disabled = locked or not bag.has(id) or reason != ""
	scroll.visible = item.is_empty()
	detail.visible = not item.is_empty()
	back_button.text = Text.label("shop_back") if item.is_empty() else Text.label("shop_cancel")
	if detail.visible:
		question.text = Text.label("shop_question") % [Text.label(item), Inventory.ITEMS[item][0], bag[item]]
		confirm.text = Text.label("shop_confirm") % Inventory.ITEMS[item][0]
		confirm.disabled = locked or cards[item].disabled

func can_interact() -> bool:
	return is_visible_in_tree() and not mouse_dragged and permitted.is_valid() and permitted.call()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		mouse_origin = event.position
		mouse_dragged = false
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if mouse_origin.distance_to(event.position) > 24: mouse_dragged = true
	elif event is InputEventKey or event is InputEventScreenTouch:
		mouse_dragged = false

func quote(id: String) -> void:
	if not can_interact() or not item.is_empty() or not cards.has(id) or cards[id].disabled: return
	item = id
	ticket = Inventory.ticket(store.last_snapshot.revision)
	if confirmation_action.is_valid() and confirm.pressed.is_connected(confirmation_action):
		confirm.pressed.disconnect(confirmation_action)
	confirmation_action = confirm_purchase.bind(ticket.duplicate())
	confirm.pressed.connect(confirmation_action)
	refresh()
	back_button.grab_focus()

func confirm_purchase(expected: Dictionary) -> void:
	if not can_interact() or item.is_empty() or ticket.is_empty() or confirm.disabled or ticket != expected: return
	var id := item
	var intent := ticket
	item = ""
	ticket = {}
	var ok: bool = store.inventory_operation("buy", id, intent)
	if ok:
		purchased.emit()
	else:
		locked = store.needs_reload or store.spending_blocked
	refresh(Text.label("shop_bought") % Text.label(id) if ok else Text.label("shop_failed"))
	back_button.grab_focus()

func cancel_quote() -> void:
	item = ""
	ticket = {}
	refresh()
	back_button.grab_focus()

func back() -> void:
	if not can_interact(): return
	if not item.is_empty():
		cancel_quote()
	else:
		ticket.clear()
		hide()
		dismissed.emit()
