extends HBoxContainer

signal selected(item:String)
const Text = preload("res://ui/rush_text.gd")
const Bag = preload("res://game/booster_inventory.gd")
const PAGES := [["hint","portal","eraser"],["freeze","slow","shield"],["reverse","ghost","pulse"]]
var slots: Array[Button] = []
var page := 0
var pages := 1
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
		button.add_theme_font_size_override("font_size",32)
		button.button_down.connect(func(): presses[index] = [page,revision])
		button.pressed.connect(activate.bind(index))
		button.clip_text = true
		add_child(button)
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
	if not valid or not is_visible_in_tree(): return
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
		slots[i].text = "%s %s" % [Text.label(item), str(count) if count else "+"]
		slots[i].tooltip_text = Text.label(item+"_help")
	if has_node("Page"): $Page.text = "%d/%d ›" % [page+1,pages]
