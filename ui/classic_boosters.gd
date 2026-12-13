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

const Art:=preload("res://ui/neon/neon.gd")
const Copy:=preload("res://ui/rush_text.gd")
var grid:=GridContainer.new()
var sheet:=PanelContainer.new()
var heading_label:=Label.new()
var illustration:=TextureRect.new()
var quote_caption:Label

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color=Color(0.015,0.025,0.065,.78)
	var center:=CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.add_child(sheet)
	sheet.add_child(layout)
	layout.add_theme_constant_override("separation",18)
	var header:=HBoxContainer.new()
	layout.add_child(header)
	heading_label.size_flags_horizontal=SIZE_EXPAND_FILL
	heading_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	heading_label.add_theme_font_size_override("font_size",50)
	header.add_child(heading_label)
	cancel.text="×"
	cancel.tooltip_text="Back"
	cancel.custom_minimum_size=Vector2(94,94)
	cancel.pressed.connect(dismissed.emit)
	header.add_child(cancel)
	layout.add_child(illustration)
	illustration.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	illustration.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	illustration.custom_minimum_size.y=196
	message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_font_size_override("font_size",34)
	layout.add_child(message)
	grid.columns=3
	grid.add_theme_constant_override("h_separation",20)
	grid.add_theme_constant_override("v_separation",18)
	layout.add_child(grid)
	for item in item_names:
		var b:=Button.new()
		b.name=item
		b.custom_minimum_size.y=230
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		b.clip_text=true
		grid.add_child(b)
		buttons[item]=b
		b.pressed.connect(selected.emit.bind(item))
		Art.place(Art.image(b,"Art",Art.booster(item)),Rect2(.19,.05,.62,.45))
		for key in ["Title","Action","Stock"]:
			var caption:=Label.new()
			caption.name=key
			caption.mouse_filter=MOUSE_FILTER_IGNORE
			caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			caption.add_theme_font_size_override("font_size",35 if key=="Title" else 29)
			b.add_child(caption)
			if key=="Title": Art.place(caption,Rect2(.02,.49,.96,.22))
			elif key=="Action": Art.place(caption,Rect2(.02,.72,.96,.20))
			else: Art.place(caption,Rect2(.72,.04,.24,.18))
		var info:=Button.new()
		info.text="i"
		info.tooltip_text=Copy.label(item+"_help")
		info.flat=true
		info.add_theme_font_size_override("font_size",32)
		b.add_child(info)
		Art.place(info,Rect2(.01,.02,.24,.27))
		info.pressed.connect(func(): message.text=Copy.label(item+"_help"))
	confirm.name="Buy"
	confirm.custom_minimum_size.y=120
	confirm.theme_type_variation=&"Primary"
	confirm.pressed.connect(buy_confirmed.emit)
	layout.add_child(confirm)
	quote_caption=Art.centered_caption(confirm,Art.glyph("coin"))
	layout.add_child(shop_button)
	shop_button.custom_minimum_size.y=108
	shop_button.pressed.connect(shop_requested.emit)
	resized.connect(resize_panel)
	visibility_changed.connect(func():
		if visible: Art.reveal(sheet))
	resize_panel()

func resize_panel() -> void:
	sheet.custom_minimum_size.x=minf(1050,maxf(0,size.x-96))

func refresh(stock:Dictionary,coins:int,free_arrow:bool,hint_available:bool,notice:="",unavailable:={}) -> void:
	heading_label.text=(Copy.label("shop_rush") if item_names.size()>3 else tr("Classic boosters")) if purchase.is_empty() else Copy.label(purchase)
	message.text=notice if notice!="" else tr("Balance · %d") % coins
	grid.visible=purchase.is_empty()
	shop_button.visible=grid.visible
	shop_button.text=Copy.label("shop")
	confirm.visible=not grid.visible
	illustration.visible=confirm.visible
	for item in buttons:
		var b:Button=buttons[item]
		b.visible=grid.visible
		b.tooltip_text=Copy.label(item+"_help")
		b.disabled=unavailable.get(item,false) or (item=="hint" and not hint_available) or (item=="portal" and not free_arrow)
		b.get_node("Title").text=Copy.label(item)
		b.get_node("Stock").text="×%d" % stock[item]
		b.get_node("Action").text=tr("Apply") if stock[item]>0 else tr("Buy · %d") % Inventory.ITEMS[item][0]
	if not purchase.is_empty():
		var price:int=Inventory.ITEMS[purchase][0]
		illustration.texture=Art.booster(purchase)
		quote_caption.text=tr("Buy · %d") % price
		confirm.tooltip_text=quote_caption.text
		confirm.disabled=coins<price
		quote_caption.add_theme_color_override("font_color",get_theme_color("muted","Flow") if confirm.disabled else confirm.get_theme_color("font_color","Primary"))
		message.text=Copy.label(purchase+"_help")+"\n"+(tr("Balance · %d") % coins)
		if coins<price: message.text+="\n"+tr("Need %d more coins") % (price-coins)
		if notice!="": message.text+="\n"+notice
