extends ColorRect

signal dismissed
signal purchased

const Inventory := preload("res://game/booster_inventory.gd")
const Text := preload("res://ui/rush_text.gd")
const COMMON := ["hint", "portal", "eraser"]
const RUSH := ["freeze", "slow", "shield", "reverse", "ghost", "pulse"]

const Art:=preload("res://ui/neon/neon.gd")
var store
var permitted: Callable
var filters:=HBoxContainer.new()
var sections:={}
var active_filter:="All"
var catalog_nav_allowed:=true
var layout := VBoxContainer.new()
var wallet := preload("res://ui/coin_balance.gd").new()
var notice := Label.new()
var scroll := ScrollContainer.new()
var list := VBoxContainer.new()
var detail := VBoxContainer.new()
var question := Label.new()
var confirm := Button.new()
var back_button := Button.new()
var cards := {}
var counts := {}
var buy_actions:={}
var quote_caption:Label
var detail_art:=TextureRect.new()
var titles:={}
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
	Art.back_icon(back_button)
	back_button.custom_minimum_size=Vector2(Art.BACK_SIZE,Art.BACK_SIZE)
	var leading:=Control.new()
	leading.custom_minimum_size=Vector2(265,Art.BACK_SIZE)
	header.add_child(leading)
	leading.add_child(back_button)
	back_button.size=back_button.custom_minimum_size
	var title := label_for(Text.label("shop"), 64)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(title)
	header.add_child(wallet)
	wallet.add_theme_font_size_override("font_size", 44)
	wallet.custom_minimum_size.x=265
	wallet.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.add_theme_font_size_override("font_size", 34)
	layout.add_child(notice)
	layout.add_child(filters)
	filters.add_theme_constant_override("separation",18)
	for mode in ["All","Classic","Rush"]:
		var tab:=Button.new()
		tab.text=mode
		tab.custom_minimum_size.y=106
		tab.size_flags_horizontal=SIZE_EXPAND_FILL
		filters.add_child(tab)
		tab.pressed.connect(set_filter.bind(mode))
	layout.add_child(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 18
	scroll.follow_focus = true
	scroll.add_child(list)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 21)
	add_section("shop_common", COMMON)
	add_section("shop_rush", RUSH)
	var center:=CenterContainer.new()
	center.name="QuotePanel"
	layout.add_child(center)
	center.size_flags_vertical=SIZE_EXPAND_FILL
	var frame:=PanelContainer.new()
	center.add_child(frame)
	frame.custom_minimum_size.x=820
	frame.add_child(detail)
	var dismiss_quote:=Button.new()
	dismiss_quote.text="×"
	dismiss_quote.tooltip_text="Back"
	dismiss_quote.size_flags_horizontal=SIZE_SHRINK_END
	dismiss_quote.custom_minimum_size=Vector2(94,88)
	detail.add_child(dismiss_quote)
	dismiss_quote.pressed.connect(back)

	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.alignment = BoxContainer.ALIGNMENT_CENTER
	detail.add_theme_constant_override("separation", 30)
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question.add_theme_font_size_override("font_size", 50)
	detail_art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	detail_art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail_art.custom_minimum_size.y=275
	detail.add_child(detail_art)
	question.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	detail.add_child(question)
	confirm.custom_minimum_size.y = 144
	confirm.theme_type_variation = &"Primary"
	detail.add_child(confirm)
	quote_caption=Art.centered_caption(confirm,Art.glyph("coin"))
	back_button.custom_minimum_size.y = Art.BACK_SIZE
	back_button.pressed.connect(back)

	resized.connect(resize_shop)
	resize_shop()

func resize_shop() -> void:
	preload("res://ui/safe_layout.gd").apply(self, layout, 1200)
	for group in sections.values(): group[1].columns=3 if layout.size.x>=870 else 2

func label_for(caption: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	return label

func add_section(key: String, ids: Array) -> void:
	var common:=key=="shop_common"
	var subtitle:=Control.new()
	list.add_child(subtitle)
	subtitle.custom_minimum_size.y=86 if common else 114
	var top:=6 if common else 34
	var icon:=Art.image(subtitle,"Icon",Art.glyph("classic" if common else "rush"))
	card_band(icon,.01,.082,top,top+72)
	var caption:=label_for(Text.label(key),46)
	subtitle.add_child(caption)
	caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	card_band(caption,.10,.77,top,top+72)
	var line:=Panel.new()
	subtitle.add_child(line)
	card_band(line,.73,.99,top+34,top+39)
	var tint:=func():
		var color:=get_theme_color("accent" if common else "coral","Flow")
		caption.add_theme_color_override("font_color",color)
		caption.add_theme_color_override("font_outline_color",color)
		caption.add_theme_constant_override("outline_size",1)
		line.add_theme_stylebox_override("panel",Art.box(color,color,2))
		icon.self_modulate=Color("35706c" if common else "d85238") if get_theme_color("bg","Flow").get_luminance()>.5 else Color.WHITE
	theme_changed.connect(tint)
	tint.call()
	var grid:=GridContainer.new()
	sections[key]=[subtitle,grid]
	grid.columns=2
	grid.add_theme_constant_override("h_separation",18)
	grid.add_theme_constant_override("v_separation",18)
	list.add_child(grid)
	for id in ids:
		var button:=Button.new()
		button.name=id
		button.custom_minimum_size.y=365
		button.size_flags_horizontal=SIZE_EXPAND_FILL
		button.mouse_filter=MOUSE_FILTER_PASS
		button.pressed.connect(quote.bind(id))
		grid.add_child(button)
		cards[id]=button
		var image:=Art.image(button,"Art",Art.booster(id))
		card_band(image,.20,.80,15,143)
		var title:=label_for(Text.label(id),33)
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		title.name="Title"
		titles[id]=title
		button.add_child(title)
		card_band(title,.03,.97,145,200)
		counts[id]=label_for("",29)
		counts[id].horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		button.add_child(counts[id])
		card_band(counts[id],.03,.97,198,243)
		var buy:=Button.new()
		buy.name="Buy"
		buy.add_theme_font_size_override("font_size",31)
		button.add_child(buy)
		buy.pressed.connect(quote.bind(id))
		card_band(buy,.06,.94,250,344)
		var price:=Art.centered_caption(buy,Art.glyph("coin"))
		price.text=str(Inventory.ITEMS[id][0])
		buy.tooltip_text=tr("Buy · %d") % Inventory.ITEMS[id][0]
		buy_actions[id]=buy

func set_filter(mode:String) -> void:
	active_filter=mode
	for tab in filters.get_children():
		tab.theme_type_variation=(&"Ember" if mode=="Rush" else &"Primary") if tab.text==mode else &"Quiet"
	sections.shop_common[0].visible=mode=="All"
	sections.shop_rush[0].visible=mode=="All"
	sections.shop_common[1].visible=mode!="Rush"
	sections.shop_rush[1].visible=mode!="Classic"
	scroll.scroll_vertical=0

func card_band(control: Control, left: float, right: float, top: float, bottom: float, anchor_y := 0.0) -> void:
	Art.place(control, Rect2(left, anchor_y, right - left, 0))
	control.offset_top = top
	control.offset_bottom = bottom

func open() -> void:
	item = ""
	ticket.clear()
	locked = not store.ensure_inventory()
	mouse_dragged = false
	show()
	refresh(Text.label("shop_failed") if locked else "")
	set_filter("All")
	back_button.grab_focus()

func refresh(message := "") -> void:
	var snapshot: Dictionary = store.last_snapshot
	var bag: Dictionary = snapshot.get("inventory", {}).get("stock", {})
	var coins: int = snapshot.get("coins", 0)
	wallet.set_balance(coins)
	notice.text = message
	notice.visible = not message.is_empty()
	for id in cards:
		titles[id].text = Text.label(id)
		var count: int = bag.get(id, 0)
		var reason := ""
		if count >= Inventory.CAP: reason = Text.label("shop_limit")
		elif coins < Inventory.ITEMS[id][0]: reason = Text.label("shop_short")
		counts[id].text = Text.label("shop_count") % count
		cards[id].tooltip_text = Text.label(id+"_help")+"  "+reason
		if count == 0: cards[id].tooltip_text += "  "+Text.label("video_item_pending")
		cards[id].disabled = locked or not bag.has(id)
		buy_actions[id].disabled=cards[id].disabled or reason!=""
		buy_actions[id].theme_type_variation=&"Quiet" if buy_actions[id].disabled else &"ClassicCard"

	scroll.visible = item.is_empty()
	detail.visible = not item.is_empty()
	layout.get_node("QuotePanel").visible=detail.visible
	filters.visible=item.is_empty()
	back_button.visible=item.is_empty()
	if layout.has_node("SectionNav"): layout.get_node("SectionNav").visible=catalog_nav_allowed and item.is_empty()
	back_button.tooltip_text=Text.label("shop_back") if item.is_empty() else Text.label("shop_cancel")
	if detail.visible:
		detail_art.texture=Art.booster(item)
		question.text = Text.label("shop_question") % [Text.label(item), Inventory.ITEMS[item][0], bag[item]]
		question.text += "\n"+Text.label(item+"_help")
		var missing:int=Inventory.ITEMS[item][0]-coins
		if missing>0: question.text+="\n"+tr("Need %d more coins") % missing
		elif bag[item]>=Inventory.CAP: question.text+="\n"+Text.label("shop_limit")
		quote_caption.text=tr("Buy · %d") % Inventory.ITEMS[item][0]
		confirm.tooltip_text=quote_caption.text
		if get_theme_color("bg","Flow").get_luminance()>.5:
			quote_caption.add_theme_color_override("font_color",get_theme_color("muted","Flow") if missing>0 or bag[item]>=Inventory.CAP or locked else Color.WHITE)
		else: quote_caption.add_theme_color_override("font_color",Color("102942") if missing<=0 and bag[item]<Inventory.CAP and not locked else Color.WHITE)
		confirm.disabled = locked or cards[item].disabled or coins<Inventory.ITEMS[item][0] or bag[item]>=Inventory.CAP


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
	detail.get_child(0).grab_focus()

func confirm_purchase(expected: Dictionary) -> void:
	if not can_interact() or item.is_empty() or ticket.is_empty() or confirm.disabled or ticket != expected: return
	var id := item
	var intent := ticket
	item = ""
	ticket = {}
	var ok: bool = store.inventory_operation("buy", id, intent)
	if ok:
		Art.reveal(cards[id])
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
