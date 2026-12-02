extends HBoxContainer

signal selected(item:String)
const Text = preload("res://ui/rush_text.gd")
const Bag = preload("res://game/booster_inventory.gd")
const PAGES := [["hint","portal","eraser"],["freeze","slow","shield"],["reverse","ghost","pulse"]]
var slots: Array[Button] = []
var page := 0
var pages := 1
var stock := {}

func _ready() -> void:
	anchor_right = 1
	anchor_top = 1
	anchor_bottom = 1
	offset_top = -292
	offset_bottom = -168
	add_theme_constant_override("separation",10)
	for index in 3:
		var button := Button.new()
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size",32)
		button.pressed.connect(func(): selected.emit(PAGES[page][index]))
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

func refresh(counts:Dictionary) -> void:
	stock = counts
	for i in slots.size():
		var item:String = PAGES[page][i]
		var count:int = counts.get(item,Bag.ITEMS[item][1])
		slots[i].text = "%s %s" % [Text.label(item), str(count) if count else "+"]
		slots[i].tooltip_text = Text.label(item+"_help")
	if has_node("Page"): $Page.text = "%d/%d ›" % [page+1,pages]
