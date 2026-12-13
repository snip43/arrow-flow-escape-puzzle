extends "res://ui/classic_boosters.gd"

const Text := preload("res://ui/rush_text.gd")
const Effects := preload("res://game/rush_effects.gd")
func _ready() -> void:
	for item in Effects.EXPANSION+preload("res://game/rush_shared.gd").ITEMS:
		item_names[item]=Text.label(item)
	super._ready()
	for item in Effects.EXPANSION+["freeze","slow","shield"]:
		var card:Button=buttons[item]
		card.custom_minimum_size.y=270
		Art.place(card.get_node("Art"),Rect2(.2,.04,.6,.40))
		Art.place(card.get_node("Title"),Rect2(.01,.44,.98,.21))
		var action:Label=card.get_node("Action")
		action.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		Art.place(action,Rect2(.065,.685,.87,.25))
		var row:=HBoxContainer.new()
		row.name="Row"
		row.mouse_filter=MOUSE_FILTER_IGNORE
		row.alignment=BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation",10)
		action.add_child(row)
		row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		Art.image(row,"Coin",Art.glyph("coin")).custom_minimum_size=Vector2(40,40)
		var label:=Label.new()
		label.name="Caption"
		label.mouse_filter=MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size",29)
		row.add_child(label)

func refresh(stock:Dictionary,coins:int,free_arrow:bool,hint_available:bool,notice:="",unavailable:={}) -> void:
	super.refresh(stock,coins,free_arrow,hint_available,notice,unavailable)
	for item in preload("res://game/rush_shared.gd").ITEMS:
		buttons[item].hide()
	for item in Effects.EXPANSION+["freeze","slow","shield"]:
		var card:Button=buttons[item]
		var action:Label=card.get_node("Action")
		var owned:bool=stock[item]>0
		card.get_node("Stock").visible=owned
		action.get_node("Row/Coin").visible=not owned
		var label:Label=action.get_node("Row/Caption")
		label.text=action.text
		action.text=""
		var tone:=get_theme_color("muted" if card.disabled else ("accent" if owned else "gold"),"Flow")
		var face:=Art.box(get_theme_color("surface","Flow"),tone,21)
		face.content_margin_left=10
		face.content_margin_right=10
		label.add_theme_color_override("font_color",tone)
		action.add_theme_stylebox_override("normal",face)
