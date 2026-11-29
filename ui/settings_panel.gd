extends ColorRect

signal dismissed
signal requested(key: String, enabled: bool)

const LABELS := {"music":"Music", "sfx":"Sound effects", "vibration":"Vibration"}
var switches := {}
@onready var layout: Control = $Layout

func _ready() -> void:
	for key in LABELS:
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 178
		$Layout/Rows.add_child(row)
		var label := Label.new()
		label.text = LABELS[key]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size",52)
		row.add_child(label)
		var toggle := Button.new()
		toggle.name = key
		toggle.toggle_mode = true
		toggle.custom_minimum_size.x = 240
		toggle.tooltip_text = LABELS[key]
		row.add_child(toggle)
		switches[key] = toggle
		toggle.toggled.connect(func(enabled: bool): requested.emit(key,enabled))
	$Layout/Back.pressed.connect(dismissed.emit)
	resized.connect(update_layout)
	update_layout()

func update_layout() -> void:
	preload("res://ui/safe_layout.gd").apply(self,layout,1200)

func refresh(values: Dictionary, message := "") -> void:
	for key in switches:
		var button: Button = switches[key]
		button.set_pressed_no_signal(values[key])
		button.text = "On" if values[key] else "Off"
		button.theme_type_variation = &"Primary" if values[key] else &"Button"
	$Layout/Notice.text = message
