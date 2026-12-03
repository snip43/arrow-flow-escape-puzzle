extends HBoxContainer

signal selected(item:String)
const Text = preload("res://ui/rush_text.gd")
const Bag = preload("res://game/booster_inventory.gd")
const PAGES := [["hint","portal","eraser"],["freeze","slow","shield"],["reverse","ghost","pulse"]]
var slots: Array[Button] = []
var page := 0
var pages := 1
var interactive := true
const Art:=preload("res://ui/neon/neon.gd")
var stock := {}
var revision := -1
var last_item := ""
var last_press_ms := -1000
var presses := {}

func _ready() -> void:
	anchor_right = 1
	anchor_top = 1
	anchor_bottom = 1
	offset_top = -296
	offset_bottom = -162
	add_theme_constant_override("separation",10)
	for index in 3:
		var button := Button.new()
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size",30)
		button.expand_icon=true
		button.add_theme_constant_override("icon_max_width",76)
		button.button_down.connect(func(): presses[index] = [page,revision])
		button.pressed.connect(activate.bind(index))
		button.clip_text = true
		add_child(button)
		var icon:=Art.image(button,"Art",null)
		Art.place(icon,Rect2(.12,.04,.76,.69))
		var title:=Label.new()
		title.name="Title"
		title.mouse_filter=MOUSE_FILTER_IGNORE
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size",27)
		button.add_child(title)
		Art.place(title,Rect2(.02,.67,.96,.31))
		var number:=Label.new()
		number.name="Stock"
		number.mouse_filter=MOUSE_FILTER_IGNORE
		number.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		number.add_theme_font_size_override("font_size",31)
		button.add_child(number)
		Art.place(number,Rect2(.65,.04,.30,.42))
		slots.append(button)
	if pages > 1:
		var next := Button.new()
		next.name = "Page"
		next.custom_minimum_size.x = 152
		next.pressed.connect(func(): page = (page+1)%pages; refresh(stock))
		add_child(next)
	refresh(stock)

func activate(index:int) -> void:
	var current := [page,revision]
	var valid:bool = presses.get(index,current)==current
	presses.erase(index)
	if not valid or not interactive or not is_visible_in_tree(): return
	var item:String = PAGES[page][index]
	var now := Time.get_ticks_msec()
	if item==last_item and now-last_press_ms<400: return
	last_item=item
	last_press_ms=now
	selected.emit(item)

func refresh(counts:Dictionary, profile_revision := -1) -> void:
	if profile_revision >= 0: revision = profile_revision
	stock = counts
	for i in slots.size():
		var item:String = PAGES[page][i]
		var count:int = counts.get(item,Bag.ITEMS[item][1])
		slots[i].get_node("Art").texture = Art.booster(item)
		slots[i].get_node("Title").text = Text.label(item)
		slots[i].get_node("Stock").text = str(count) if count else "+"
		slots[i].tooltip_text = Text.label(item+"_help")
	if has_node("Page"): $Page.text = "%d/%d ›" % [page+1,pages]

func set_interactive(enabled:bool) -> void:
	interactive=enabled
	for slot in slots:
		slot.disabled=not enabled
		slot.get_node("Art").modulate=Color(1,1,1,1 if enabled else .78)
	if has_node("Page"): $Page.disabled=not enabled
	if not enabled: presses.clear()
