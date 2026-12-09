extends "res://ui/classic_boosters.gd"

const Text := preload("res://ui/rush_text.gd")
const Effects := preload("res://game/rush_effects.gd")
func _ready() -> void:
	for item in Effects.EXPANSION+preload("res://game/rush_shared.gd").ITEMS:
		item_names[item]=Text.label(item)
	super._ready()

func refresh(stock:Dictionary,coins:int,free_arrow:bool,hint_available:bool,notice:="",unavailable:={}) -> void:
	super.refresh(stock,coins,free_arrow,hint_available,notice,unavailable)
	for item in preload("res://game/rush_shared.gd").ITEMS:
		buttons[item].hide()
