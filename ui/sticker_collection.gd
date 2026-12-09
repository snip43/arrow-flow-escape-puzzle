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

const Art:=preload("res://ui/neon/neon.gd")
const Shade:=preload("res://ui/neon/silhouette.gdshader")
var counter:=Label.new()
var progress:=ProgressBar.new()
var award:TextureRect
var detail:=PanelContainer.new()
var detail_art:TextureRect
var detail_text:=Label.new()
var scroll:=preload("res://scenes/level_scroll.tscn").instantiate()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(layout)
	layout.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation",24)
	var header:=HBoxContainer.new()
	layout.add_child(header)
	header.add_child(close_button)
	Art.back_icon(close_button)
	close_button.custom_minimum_size=Vector2(Art.BACK_SIZE,Art.BACK_SIZE)
	header.add_child(heading)
	heading.size_flags_horizontal=SIZE_EXPAND_FILL
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var spacer:=Control.new()
	spacer.custom_minimum_size.x=Art.BACK_SIZE
	header.add_child(spacer)
	heading.add_theme_font_size_override("font_size",65)
	layout.add_child(streak)
	layout.add_child(counter)
	counter.add_theme_font_size_override("font_size",38)
	layout.add_child(progress)
	progress.show_percentage=false
	progress.max_value=21
	progress.custom_minimum_size.y=32
	streak.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	streak.add_theme_font_size_override("font_size",32)
	grid.add_theme_constant_override("h_separation",16)
	grid.add_theme_constant_override("v_separation",16)
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(scroll)
	grid.columns = 3
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(grid)

	close_button.pressed.connect(dismissed.emit)
	resized.connect(func(): preload("res://ui/safe_layout.gd").apply(self,layout,1200))
	preload("res://ui/safe_layout.gd").apply(self,layout,1200)
	toast.mouse_filter = MOUSE_FILTER_IGNORE
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_font_size_override("font_size",32)
	award=Art.image(toast,"Award",null)
	toast.hide()
	theme_changed.connect(style_toast)
	add_child(detail)
	Art.place(detail,Rect2(.08,.24,.84,.52))
	var content:=VBoxContainer.new()
	content.alignment=BoxContainer.ALIGNMENT_CENTER
	detail.add_child(content)
	detail_art=Art.image(content,"Art",null)
	detail_art.custom_minimum_size.y=260
	content.add_child(detail_text)
	detail_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	detail_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var back:=Button.new()
	back.text="×"
	back.tooltip_text="Back"
	back.size_flags_horizontal=SIZE_SHRINK_END
	back.custom_minimum_size=Vector2(100,100)
	back.pressed.connect(close_detail)
	content.add_child(back)
	content.move_child(back,0)
	detail.hide()

func close_detail() -> void:
	detail.hide()
	layout.show()

func inspect_sticker(card:Button,key:String,threshold:int,value:int) -> void:
	detail_art.texture=card.get_node("Art").texture
	detail_art.material=card.get_node("Art").material
	detail_art.self_modulate=card.get_node("Art").self_modulate
	detail_text.text="%s\n%d / %d" % [title(key),mini(value,threshold),threshold]
	layout.hide()
	detail.show()

func title(key:String) -> String:
	var locale := TranslationServer.get_locale()
	return TITLES[key][1 if locale.begins_with("en") else (2 if locale.begins_with("zh") else 0)]

func style_toast() -> void:
	var surface:=get_theme_color("surface","Flow") if has_theme_color("surface","Flow") else Color(Art.DARK.surface)
	var accent:=get_theme_color("accent","Flow") if has_theme_color("accent","Flow") else Color(Art.DARK.accent)
	var ink:=get_theme_color("paper","Flow") if has_theme_color("paper","Flow") else Color(Art.DARK.paper)
	toast.add_theme_stylebox_override("normal",Art.box(surface,accent,30,true))
	toast.add_theme_color_override("font_color",ink)
	toast.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

func announce(keys:Array) -> void:
	if not toast.is_inside_tree(): return
	if timer: timer.kill()
	var id:String = keys[0]
	var kind := id.left(id.rfind("_"))
	toast.text = title(kind)
	award.texture=load("res://ui/neon/assets/stickers/%s.png" % id)
	if keys.size()>1: toast.text += "  +%d" % (keys.size()-1)
	toast.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	toast.offset_left=100
	toast.offset_right=-100
	toast.offset_top=30
	toast.offset_bottom=132
	style_toast()
	Art.place(award,Rect2(.025,.05,.16,.9))
	toast.get_parent().move_child(toast,-1)
	toast.show()
	timer = create_tween()
	toast.modulate.a=0
	timer.tween_property(toast,"modulate:a",1.0,.14)
	timer.tween_interval(2.15)
	timer.tween_property(toast,"modulate:a",0.0,.18)
	timer.tween_callback(toast.hide)

func open(album:Album) -> void:
	close_detail()
	album.restore()
	heading.text = tr("Sticker album")
	streak.text = "Classic  %d     Rush  %d     ·     %s  %d" % [album.values.classic_streak,album.values.rush_streak,title("daily_best"),album.values.daily]
	streak.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	streak.text+="\n"+tr("Best streak")+"  "+str(album.values.best)
	counter.text="%d / 21" % album.earned(album.values).size()
	progress.value=album.earned(album.values).size()
	scroll.scroll_vertical=0
	if not album.last_error.is_empty(): streak.text = tr(album.last_error)
	Art.back_icon(close_button)
	for card in grid.get_children(): card.free()
	for key in Album.THRESHOLDS:
		for threshold in Album.THRESHOLDS[key]:
			var id:="%s_%d" % [key,threshold]
			var card:=Button.new()
			card.name=id
			card.mouse_filter=MOUSE_FILTER_PASS
			card.size_flags_horizontal=SIZE_EXPAND_FILL
			card.custom_minimum_size.y=282
			var unlocked:bool=album.values[key]>=threshold
			card.theme_type_variation=&"ClassicCard" if unlocked else &"Quiet"
			if unlocked:
				var light:=get_theme_color("bg","Flow").get_luminance()>.5
				var face:=Art.box(Color("fff5df" if light else "122e3d"),get_theme_color("gold","Flow"),26,true)
				card.add_theme_stylebox_override("normal",face)
			card.pressed.connect(inspect_sticker.bind(card,key,threshold,album.values[key]))
			grid.add_child(card)
			var badge:=Art.image(card,"Art",load("res://ui/neon/assets/stickers/%s.png" % id))
			Art.place(badge,Rect2(.09,.055,.82,.50))
			if not unlocked:
				var mat:=ShaderMaterial.new()
				mat.shader=Shade
				badge.self_modulate=get_theme_color("muted","Flow").darkened(.22)
				badge.material=mat
			var label:=Label.new()
			label.text=title(key)
			label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			label.add_theme_font_size_override("font_size",27)
			card.add_child(label)
			Art.place(label,Rect2(.04,.57,.92,.22))
			var count:=Label.new()
			count.text="%d / %d" % [mini(album.values[key],threshold),threshold]
			count.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			count.add_theme_font_size_override("font_size",25)
			card.add_child(count)
			Art.place(count,Rect2(.05,.79,.90,.14))
	show()
	close_button.grab_focus()
