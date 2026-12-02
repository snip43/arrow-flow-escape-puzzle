extends ColorRect

signal selected(item: String)
signal buy_confirmed
signal dismissed
signal shop_requested

const Inventory := preload("res://game/booster_inventory.gd")
const NAMES := {"hint":"Лампочка","portal":"Портал","eraser":"Ластик"}
const DESCRIPTIONS := {"hint":"Подсветить свободную стрелку на 5 секунд",
	"portal":"Выпустить одну свободную стрелку","eraser":"Выбрать и стереть стрелку"}
var buttons := {}
var message := Label.new()
var cancel := Button.new()
var shop_button := Button.new()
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
	add_child(shop_button)
	shop_button.text = preload("res://ui/rush_text.gd").label("shop")
	shop_button.add_theme_font_size_override("font_size", 40)
	shop_button.pressed.connect(shop_requested.emit)
	resized.connect(resize_panel)
	resize_panel()

func resize_panel() -> void:
	preload("res://ui/safe_layout.gd").apply(self,layout,1080)
	shop_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	shop_button.offset_right = layout.offset_right
	shop_button.offset_left = shop_button.offset_right - 330
	shop_button.offset_bottom = layout.offset_bottom
	shop_button.offset_top = shop_button.offset_bottom - 136

func refresh(stock: Dictionary, coins: int, free_arrow: bool, hint_available: bool, notice := "", unavailable := {}) -> void:
	var strings := preload("res://ui/rush_text.gd")
	message.text=notice if notice!="" else tr("Balance · %d") % coins
	for item in buttons:
		var b: Button=buttons[item]
		var item_label:String = strings.label(item)
		b.tooltip_text = strings.label(item+"_help")
		b.visible=purchase==""
		b.disabled=unavailable.get(item,false) or (item=="hint" and not hint_available) or (item=="portal" and not free_arrow)
		if purchase==item:
			var price: int=Inventory.ITEMS[item][0]
			message.text=tr("%s · %d Coins. Balance %d.") % [item_label,price,coins] if notice=="" else notice
			confirm.text=strings.label("shop_confirm") % price
			confirm.disabled=coins<price
		elif stock[item]==0:
			b.text=tr("%s · 0   Buy…") % item_label
		else:
			b.text="%s · %d" % [item_label,stock[item]]
	cancel.text="Отмена" if purchase!="" else "Назад"
	confirm.visible=purchase!=""
	shop_button.visible=purchase.is_empty()
