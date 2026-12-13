extends ColorRect

signal chosen_language(code:String)
var language_modal:=Control.new()
const Art:=preload("res://ui/neon/neon.gd")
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
	$Layout/Rows.add_theme_constant_override("separation",25)
	$Layout/Rows.offset_left=20
	$Layout/Rows.offset_right=-20
	art.top_back($Layout/Back)
	$Layout/Title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	$Layout/Title.add_theme_font_size_override("font_size",62)
	$Layout/Rows.anchor_top=.135
	$Layout/Rows.anchor_bottom=.135
	preload("res://ui/neon/game_frame.gd").band($Layout/Title,.14,.86,0,124)
	$Layout/Title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var version:=Label.new()
	version.name="Version"
	layout.add_child(version)
	version.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	version.text="RomiQo Lab   ·   v"+str(ProjectSettings.get_setting("application/config/version"))
	version.add_theme_font_size_override("font_size",32)
	art.place(version,Rect2(.08,.81,.84,.055))
	for key in LABELS:
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 124
		var tile:=PanelContainer.new()
		tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tile.add_theme_constant_override("separation",20)
		$Layout/Rows.add_child(tile)
		tile.add_child(row)
		var symbol:=TextureRect.new()
		symbol.texture=art.glyph(key)
		symbol.custom_minimum_size.x=100
		symbol.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		symbol.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(symbol)
		var recolor:=func(): symbol.self_modulate=Color("356080") if get_theme_color("bg","Flow").get_luminance()>.5 else Color.WHITE
		theme_changed.connect(recolor)
		recolor.call()
		var label := Label.new()
		label.text = LABELS[key]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size",52)
		row.add_child(label)
		var toggle:=preload("res://ui/neon/switch.gd").new()
		toggle.name = key
		toggle.toggle_mode = true
		toggle.flat=true
		for state in ["normal","hover","pressed","hover_pressed"]:
			toggle.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		toggle.custom_minimum_size.x = 162
		toggle.add_theme_font_size_override("font_size",42)
		toggle.tooltip_text = LABELS[key]
		row.add_child(toggle)
		switches[key] = toggle
		toggle.toggled.connect(func(enabled: bool): requested.emit(key,enabled))
	for key in ["appearance","language"]:
		var button := Button.new()
		button.custom_minimum_size.y = 116
		$Layout/Rows.add_child(button)
		display_buttons[key] = button
		button.pressed.connect(func():
			if key=="language":
				layout.process_mode=Node.PROCESS_MODE_DISABLED
				language_modal.show()
				art.reveal(language_modal)
				language_modal.find_child("Close",true,false).grab_focus()
			else: display_requested.emit(key))
	$Layout/Back.pressed.connect(dismissed.emit)
	$Layout/Inventory.pressed.connect(inventory_requested.emit)
	add_child(language_modal)
	language_modal.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dim:=ColorRect.new()
	dim.color=Color(.02,.03,.06,.76)
	language_modal.add_child(dim)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center:=CenterContainer.new()
	language_modal.add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel:=PanelContainer.new()
	center.add_child(panel)
	var choices:=VBoxContainer.new()
	panel.add_child(choices)
	choices.add_theme_constant_override("separation",18)
	var close:=Button.new()
	close.name="Close"
	close.text="×"
	close.pressed.connect(close_languages)
	var head:=HBoxContainer.new()
	choices.add_child(head)
	var title:=Label.new()
	title.text="Language"
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal=SIZE_EXPAND_FILL
	head.add_child(title)
	close.custom_minimum_size=Vector2(94,94)
	head.add_child(close)
	for code in ["en","ru","zh_CN"]:
		var option:=Button.new()
		option.text={"en":"English","ru":"Русский","zh_CN":"简体中文"}[code]
		option.custom_minimum_size=Vector2(610,120)
		choices.add_child(option)
		option.pressed.connect(func():
			close_languages()
			chosen_language.emit(code))
	language_modal.hide()
	resized.connect(update_layout)
	update_layout()

func close_languages() -> void:
	language_modal.hide()
	layout.process_mode=Node.PROCESS_MODE_INHERIT
	layout.show()
	display_buttons.language.grab_focus()

func update_layout() -> void:
	preload("res://ui/safe_layout.gd").apply(self,layout,1200)

func refresh_display(values:Dictionary) -> void:
	display_buttons.appearance.icon=Art.glyph("sun" if values.appearance=="light" else "moon")
	display_buttons.appearance.text = "%s · %s" % [tr("Theme"),tr({"dark":"Dark","light":"Light","system":"System"}[values.appearance])]
	display_buttons.language.text = "%s · %s" % [tr("Language"),{"ru":"Русский","en":"English","zh_CN":"简体中文"}[values.language]]

func refresh(values: Dictionary, message := "") -> void:
	for key in switches:
		var button = switches[key]
		button.set_pressed_no_signal(values[key])
		button.set_value(values[key])
		button.tooltip_text=tr(LABELS[key])+" · "+tr("On" if values[key] else "Off")
		button.theme_type_variation=&"Quiet"
	$Layout/Notice.text = message

func show_inventory(text: String) -> void:
	$Layout/Title.text = "Бустеры"
	$Layout/Rows.hide()
	$Layout/Notice.hide()
	$Layout/Inventory.hide()
	$Layout/Stock.text = text
	$Layout/Stock.show()

func show_options(_allow_inventory: bool) -> void:
	$Layout/Stock.hide()
	$Layout/Title.text = "Settings"
	$Layout/Rows.show()
	$Layout/Notice.show()
	$Layout/Inventory.hide()
