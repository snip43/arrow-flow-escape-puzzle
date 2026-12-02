extends ColorRect

signal selected(item: String)
signal buy_confirmed
signal dismissed

const Inventory := preload("res://game/booster_inventory.gd")
const NAMES := {"hint":"Лампочка","portal":"Портал","eraser":"Ластик"}
const DESCRIPTIONS := {"hint":"Подсветить свободную стрелку на 5 секунд",
	"portal":"Выпустить одну свободную стрелку","eraser":"Выбрать и стереть стрелку"}
var buttons := {}
var message := Label.new()
var cancel := Button.new()
var confirm := Button.new()
var purchase := ""
var layout := VBoxContainer.new()
var item_names:=NAMES.duplicate()
var descriptions:=DESCRIPTIONS.duplicate()
var heading:="Бустеры Classic"

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("#101d27")
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.alignment=BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation",22)
	var title := Label.new()
	title.text=heading
	title.add_theme_font_size_override("font_size",64)
	layout.add_child(title)
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size.y=100
	message.add_theme_font_size_override("font_size",36)
	layout.add_child(message)
	for item in item_names:
		var b:=Button.new()
		b.name=item
		b.custom_minimum_size.y=144
		b.add_theme_font_size_override("font_size",42)
		b.tooltip_text=descriptions[item]
		layout.add_child(b)
		buttons[item]=b
		b.pressed.connect(selected.emit.bind(item))
	confirm.name="Buy"
	confirm.custom_minimum_size.y=144
	confirm.pressed.connect(buy_confirmed.emit)
	layout.add_child(confirm)
	cancel.text="Назад"
	cancel.custom_minimum_size.y=126
	cancel.pressed.connect(dismissed.emit)
	layout.add_child(cancel)
	resized.connect(resize_panel)
	resize_panel()

func resize_panel() -> void:
	preload("res://ui/safe_layout.gd").apply(self,layout,1080)

func refresh(stock: Dictionary, coins: int, free_arrow: bool, hint_available: bool, notice := "", unavailable := {}) -> void:
	message.text=notice if notice!="" else "Монеты · %d" % coins
	for item in buttons:
		var b: Button=buttons[item]
		b.visible=purchase==""
		b.disabled=unavailable.get(item,false) or (item=="hint" and not hint_available) or (item=="portal" and not free_arrow)
		if purchase==item:
			var price: int=Inventory.ITEMS[item][0]
			message.text="%s · %d Coins. На счёте %d." % [item_names[item],price,coins] if notice=="" else notice
			confirm.text="Купить за %d Coins" % price
			confirm.disabled=coins<price
		elif stock[item]==0:
			b.text="%s · 0   Купить…" % item_names[item]
		else:
			b.text="%s · %d" % [item_names[item],stock[item]]
	cancel.text="Отмена" if purchase!="" else "Назад"
	confirm.visible=purchase!=""
