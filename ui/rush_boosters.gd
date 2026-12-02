extends "res://ui/classic_boosters.gd"

const Text := preload("res://ui/rush_text.gd")
const Effects := preload("res://game/rush_effects.gd")
var page := 0
var switch_page := Button.new()
signal page_changed

func _ready() -> void:
	for item in Effects.EXPANSION:
		item_names[item]=Text.label(item)
		descriptions[item]=Text.label(item+"_help")
	super._ready()
	var title:Label=layout.get_child(0)
	var row:=HBoxContainer.new()
	layout.add_child(row)
	layout.move_child(row,0)
	title.reparent(row)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	switch_page.custom_minimum_size.x=175
	switch_page.add_theme_font_size_override("font_size",40)
	row.add_child(switch_page)
	switch_page.pressed.connect(func():
		if purchase.is_empty():
			page=1-page
			page_changed.emit())

func refresh(stock: Dictionary, coins: int, free_arrow: bool, hint_available: bool, notice := "", unavailable := {}) -> void:
	super.refresh(stock,coins,free_arrow,hint_available,notice,unavailable)
	switch_page.text="1/2  ›" if page==0 else "‹  2/2"
	switch_page.visible=purchase.is_empty()
	var ids:=Effects.IDS if page==0 else Effects.EXPANSION
	for item in buttons:
		buttons[item].visible=purchase.is_empty() and item in ids
