extends "res://ui/classic_boosters.gd"

const Text := preload("res://ui/rush_text.gd")
const Effects := preload("res://game/rush_effects.gd")
func _ready() -> void:
	for item in Effects.EXPANSION+preload("res://game/rush_shared.gd").ITEMS:
		item_names[item]=Text.label(item)
	super._ready()
