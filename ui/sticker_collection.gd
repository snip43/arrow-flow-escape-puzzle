extends ColorRect

signal dismissed
const Album = preload("res://game/sticker_album.gd")
const TITLES := {
	"first":["Первая победа","First win","首胜"],"classic":["Уровни Classic","Classic levels","经典关卡"],
	"rush":["Уровни Rush","Rush levels","Rush 关卡"],"clean":["Без потери жизни","No lives lost","无损通关"],
	"unassisted":["Без бустеров","Without boosters","不使用道具"],"best":["Победы подряд","Win streak","连续胜利"],
	"fast":["Быстрее 30 секунд","Within 30 seconds","30 秒内通关"],"morning":["Утренняя победа","Morning win","清晨胜利"],
	"day":["Дневная победа","Daytime win","日间胜利"],"night":["Ночная победа","Night win","夜间胜利"],
	"daily_best":["Дни подряд","Daily streak","连续登录"]}
var layout := VBoxContainer.new()
var grid := GridContainer.new()
var heading := Label.new()
var streak := Label.new()
var close_button := Button.new()
var toast := Label.new()
var timer:Tween

class Sticker extends Control:
	var variant := 0
	var collected := false
	func _draw() -> void:
		var middle := size*0.5
		var count := 5+variant%4
		var color := get_theme_color("gold" if collected else "muted","Flow")
		var corners := PackedVector2Array()
		for i in count*2:
			var radius := minf(size.x,size.y)*(0.43 if i%2==0 else 0.32)
			corners.append(middle+Vector2.UP.rotated(TAU*i/(2*count))*radius)
		if collected:
			draw_colored_polygon(corners,color)
			draw_circle(middle,minf(size.x,size.y)*0.10,get_theme_color("bg","Flow"),true,-1,true)
		else:
			corners.append(corners[0])
			draw_polyline(corners,color,3,true)

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(layout)
	layout.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation",24)
	layout.add_child(heading)
	heading.add_theme_font_size_override("font_size",65)
	layout.add_child(streak)
	var scroll := preload("res://scenes/level_scroll.tscn").instantiate()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(scroll)
	grid.columns = 2
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(grid)
	layout.add_child(close_button)
	close_button.custom_minimum_size.y = 138
	close_button.pressed.connect(dismissed.emit)
	resized.connect(func(): preload("res://ui/safe_layout.gd").apply(self,layout,1200))
	preload("res://ui/safe_layout.gd").apply(self,layout,1200)
	toast.mouse_filter = MOUSE_FILTER_IGNORE
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_font_size_override("font_size",32)
	toast.hide()

func title(key:String) -> String:
	var locale := TranslationServer.get_locale()
	return TITLES[key][1 if locale.begins_with("en") else (2 if locale.begins_with("zh") else 0)]

func announce(keys:Array) -> void:
	if not toast.is_inside_tree(): return
	if timer: timer.kill()
	var id:String = keys[0]
	var kind := id.left(id.rfind("_"))
	toast.text = "★ %s" % title(kind)
	if keys.size()>1: toast.text += "  +%d" % (keys.size()-1)
	toast.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	toast.offset_top = 2
	toast.offset_bottom = 40
	toast.get_parent().move_child(toast,-1)
	toast.show()
	timer = create_tween()
	timer.tween_interval(2.5)
	timer.tween_callback(toast.hide)

func open(album:Album) -> void:
	album.restore()
	heading.text = tr("Sticker album")
	streak.text = "Classic  %d     Rush  %d     ·     %s  %d" % [album.values.classic_streak,album.values.rush_streak,title("daily_best"),album.values.daily]
	if not album.last_error.is_empty(): streak.text = tr(album.last_error)
	close_button.text = tr("Back")
	for card in grid.get_children(): card.free()
	for key in Album.THRESHOLDS:
		for threshold in Album.THRESHOLDS[key]:
			var card := HBoxContainer.new()
			card.size_flags_horizontal = SIZE_EXPAND_FILL
			card.custom_minimum_size.y = 146
			grid.add_child(card)
			var badge := Sticker.new()
			badge.variant = grid.get_child_count()-1
			badge.collected = album.values[key]>=threshold
			badge.custom_minimum_size.x = 78
			card.add_child(badge)
			var label := Label.new()
			label.text = "%s\n%d / %d" % [title(key),mini(album.values[key],threshold),threshold]
			label.add_theme_font_size_override("font_size",30)
			card.add_child(label)
	show()
	close_button.grab_focus()
