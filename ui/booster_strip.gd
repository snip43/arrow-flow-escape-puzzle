extends VBoxContainer

signal selected(item:String)
const Text = preload("res://ui/rush_text.gd")
const Bag = preload("res://game/booster_inventory.gd")
const PAGES := [["hint","portal","eraser"],["freeze","slow","shield"],["reverse","ghost","pulse"]]
var slots: Array[Button] = []
var expanded := false
var items:Array = []
var interactive := true
var moving := false
var wait_label := Label.new()
var wait_timer := Timer.new()

func set_moving(value:bool) -> void:
	moving=value

func clear_wait() -> void:
	wait_timer.stop()
	wait_label.hide()

func show_wait() -> void:
	if not wait_timer.is_stopped(): return
	wait_label.text=tr("Wait for movement to finish")
	wait_label.add_theme_stylebox_override("normal",Art.box(get_theme_color("bg","Flow"),get_theme_color("bg","Flow"),8))
	wait_label.show()
	wait_timer.start()

const Art:=preload("res://ui/neon/neon.gd")
var stock := {}
var shown_locale := ""
var revision := -1
var last_item := ""
var last_press_ms := -1000
var presses := {}

func _ready() -> void:
	wait_label.name="MovementNotice"
	wait_label.mouse_filter=MOUSE_FILTER_IGNORE
	wait_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	wait_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	wait_label.add_theme_font_size_override("font_size",34)
	wait_label.z_index=1
	wait_label.hide()
	get_parent().add_child(wait_label)
	wait_timer.one_shot=true
	wait_timer.wait_time=.65
	wait_timer.timeout.connect(wait_label.hide)
	add_child(wait_timer)
	anchor_right = 1
	anchor_top = 1
	anchor_bottom = 1
	offset_top=-222
	offset_bottom=-10
	items=PAGES[0].duplicate()
	if expanded: items.append("special")
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",22)
	row.size_flags_vertical=SIZE_EXPAND_FILL
	add_child(row)
	for index in items.size():
		var button := Button.new()
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size",30)
		button.expand_icon=true
		button.add_theme_constant_override("icon_max_width",76)
		button.button_down.connect(func(): presses[index] = [revision,moving])
		button.pressed.connect(activate.bind(index))
		button.clip_text = true
		row.add_child(button)
		var icon:=Art.image(button,"Art",null)
		Art.place(icon,Rect2(.21,.09,.58,.47))
		if items[index]=="special":
			var tint:=func(): icon.self_modulate=Color("d85238") if get_theme_color("bg","Flow").get_luminance()>.5 else Color.WHITE
			theme_changed.connect(tint)
			tint.call()
		var title:=Label.new()
		title.name="Title"
		title.mouse_filter=MOUSE_FILTER_IGNORE
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size",31 if expanded else 34)
		button.add_child(title)
		Art.place(title,Rect2(.02,.59,.96,.24))
		var number:=Label.new()
		number.name="Stock"
		number.mouse_filter=MOUSE_FILTER_IGNORE
		number.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		number.add_theme_font_size_override("font_size",31)
		button.add_child(number)
		Art.place(number,Rect2(.72,.06,.21,.23))
		slots.append(button)
	refresh(stock)

func activate(index:int) -> void:
	var press:Array=presses.get(index,[revision,moving])
	presses.erase(index)
	if not interactive or not is_visible_in_tree(): return
	if moving:
		show_wait()
		return
	if press[1] or press[0]!=revision: return
	clear_wait()
	var item:String = items[index]
	var now := Time.get_ticks_msec()
	if item==last_item and now-last_press_ms<400: return
	last_item=item
	last_press_ms=now
	selected.emit(item)

func refresh(counts:Dictionary, profile_revision := -1) -> void:
	if profile_revision >= 0: revision = profile_revision
	var locale:=TranslationServer.get_locale()
	if shown_locale==locale and stock==counts: return
	shown_locale=locale
	stock=counts.duplicate()
	for i in slots.size():
		var item:String = items[i]
		if item=="special":
			slots[i].get_node("Art").texture=Art.glyph("rush")
			slots[i].get_node("Title").text="Rush"
			slots[i].tooltip_text=Text.label("shop_rush")
			continue
		var count:int = counts.get(item,Bag.ITEMS[item][1])
		var icon:TextureRect = slots[i].get_node("Art")
		var last:int = icon.get_meta("stock",count)
		if icon.get_meta("item",item)==item and last>count and icon.is_visible_in_tree():
			icon.self_modulate=Color(.6,1,1)
			icon.create_tween().tween_property(icon,"self_modulate",Color.WHITE,.18)
		icon.set_meta("item",item)
		icon.set_meta("stock",count)
		icon.texture = Art.booster(item)
		slots[i].get_node("Title").text = Text.label(item)
		slots[i].get_node("Stock").text = str(count) if count else "+"
		slots[i].tooltip_text = Text.label(item+"_help")

func set_interactive(enabled:bool) -> void:
	if interactive==enabled: return
	interactive=enabled
	for slot in slots:
		slot.disabled=not enabled
		slot.get_node("Art").modulate=Color(1,1,1,1 if enabled else .78)
	if not enabled: presses.clear()
