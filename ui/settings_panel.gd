extends ColorRect

signal dismissed
signal inventory_requested
signal display_requested(key:String)
signal requested(key: String, enabled: bool)

const LABELS := {"music":"Music", "sfx":"Sound effects", "vibration":"Vibration"}
var switches := {}
var display_buttons := {}
@onready var layout: Control = $Layout

func _ready() -> void:
	var art:=preload("res://ui/neon/neon.gd")
	$Layout/Mark.hide()
	var logo:=art.image(layout,"Logo",art.LOGO)
	art.place(logo,Rect2(.25,.02,.5,.105))
	$Layout/Title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	$Layout/Title.add_theme_font_size_override("font_size",72)
	$Layout/Title.anchor_top=.14
	$Layout/Title.anchor_bottom=.14
	var version:=Label.new()
	version.name="Version"
	layout.add_child(version)
	version.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	version.text="v"+str(ProjectSettings.get_setting("application/config/version"))
	version.add_theme_font_size_override("font_size",32)
	art.place(version,Rect2(.08,.735,.84,.055))
	for key in LABELS:
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 122
		var tile:=PanelContainer.new()
		tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		$Layout/Rows.add_child(tile)
		tile.add_child(row)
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
	for key in ["appearance","language"]:
		var button := Button.new()
		button.custom_minimum_size.y = 116
		$Layout/Rows.add_child(button)
		display_buttons[key] = button
		button.pressed.connect(func(): display_requested.emit(key))
	$Layout/Back.pressed.connect(dismissed.emit)
	$Layout/Inventory.pressed.connect(inventory_requested.emit)
	resized.connect(update_layout)
	update_layout()

func update_layout() -> void:
	preload("res://ui/safe_layout.gd").apply(self,layout,1200)

func refresh_display(values:Dictionary) -> void:
	display_buttons.appearance.text = "%s · %s" % [tr("Theme"),tr({"dark":"Dark","light":"Light","system":"System"}[values.appearance])]
	display_buttons.language.text = "%s · %s" % [tr("Language"),{"ru":"Русский","en":"English","zh_CN":"简体中文"}[values.language]]

func refresh(values: Dictionary, message := "") -> void:
	for key in switches:
		var button: Button = switches[key]
		button.set_pressed_no_signal(values[key])
		button.text = "On" if values[key] else "Off"
		button.theme_type_variation = &"Primary" if values[key] else &"Button"
	$Layout/Notice.text = message

func show_inventory(text: String) -> void:
	$Layout/Title.text = tr("Бустеры")
	$Layout/Rows.hide()
	$Layout/Notice.hide()
	$Layout/Inventory.hide()
	$Layout/Stock.text = text
	$Layout/Stock.show()

func show_options(allow_inventory: bool) -> void:
	$Layout/Stock.hide()
	$Layout/Title.text = tr("Settings")
	$Layout/Rows.show()
	$Layout/Notice.show()
	$Layout/Inventory.visible = allow_inventory
