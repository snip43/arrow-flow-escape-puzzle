extends ColorRect

signal dismissed
const Album = preload("res://game/sticker_album.gd")
const TITLES := {
	"first":["Первая победа","First win","首胜"],"classic":["Уровни Classic","Classic levels","经典关卡"],
	"rush":["Уровни Rush","Rush levels","Rush 关卡"],"clean":["Без потери жизни","No lives lost","无损通关"],
	"unassisted":["Без бустеров","Without boosters","不使用道具"],"best":["Победы подряд","Win streak","连续胜利"],
	"fast":["За 30 секунд","Within 30 seconds","30 秒内通关"],"morning":["Утренняя победа","Morning win","清晨胜利"],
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
var counter:=Label.new()
var progress:=ProgressBar.new()
const Medal:=preload("res://ui/neon/medal.gd")
var award:=Medal.new()
var active:Array[Medal]=[]
var waiting:Array[String]=[]
var overflow:=0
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
	grid.add_theme_constant_override("v_separation",7)
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(scroll)
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(grid)

	close_button.pressed.connect(dismissed.emit)
	resized.connect(func(): preload("res://ui/safe_layout.gd").apply(self,layout,1200))
	preload("res://ui/safe_layout.gd").apply(self,layout,1200)
	toast.mouse_filter = MOUSE_FILTER_IGNORE
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_font_size_override("font_size",32)
	toast.add_child(award)
	Art.place(award,Rect2(.018,.045,.155,.91))
	scroll.get_v_scroll_bar().value_changed.connect(func(_v): stop_medals())
	visibility_changed.connect(stop_medals)
	theme_changed.connect(cancel_effects)
	toast.hide()
	theme_changed.connect(style_toast)
	heading.add_theme_font_size_override("font_size",57)
	counter.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	grid.columns=2

func title(key:String) -> String:
	var locale := TranslationServer.get_locale()
	return TITLES[key][1 if locale.begins_with("en") else (2 if locale.begins_with("zh") else 0)]

func style_toast() -> void:
	var surface:=get_theme_color("surface","Flow") if has_theme_color("surface","Flow") else Color(Art.DARK.surface)
	var accent:=get_theme_color("gold","Flow") if has_theme_color("gold","Flow") else Color(Art.DARK.gold)
	var ink:=get_theme_color("paper","Flow") if has_theme_color("paper","Flow") else Color(Art.DARK.paper)
	toast.add_theme_stylebox_override("normal",Art.box(surface,accent,30,true))
	toast.add_theme_color_override("font_color",ink)
	toast.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

func stop_medals() -> void:
	for badge in active:
		if is_instance_valid(badge): badge.stop()
	active.clear()

func replay(badge:Medal) -> void:
	if not badge.earned or not badge.is_visible_in_tree(): return
	active.erase(badge)
	if active.size()>=2: active.pop_front().stop()
	active.append(badge)
	badge.play()

func cancel_effects() -> void:
	stop_medals()
	if timer: timer.kill()
	waiting.clear()
	overflow=0
	award.stop()
	toast.hide()

func _notification(what:int) -> void:
	if is_node_ready() and what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		cancel_effects()

func announce(keys:Array) -> void:
	if not toast.is_inside_tree(): return
	for id in keys:
		if waiting.size()<3: waiting.append(id)
		else: overflow+=1
	if not toast.visible: next_toast()

func next_toast() -> void:
	if waiting.is_empty():
		toast.hide()
		return
	var id:String=waiting.pop_front()
	toast.text=title(id.left(id.rfind("_")))
	if waiting.is_empty() and overflow>0:
		toast.text+="  +%d"%overflow
		overflow=0
	award.setup(id,true)
	toast.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	place_toast()
	style_toast()
	toast.get_parent().move_child(toast,-1)
	toast.show()
	award.play()
	timer=create_tween()
	toast.modulate.a=0
	timer.tween_property(toast,"modulate:a",1.0,.12)
	timer.tween_interval(.84)
	timer.tween_property(toast,"modulate:a",0.0,.16)
	timer.tween_callback(next_toast)

func place_toast() -> void:
	preload("res://ui/safe_layout.gd").apply(toast.get_parent(),toast,880)
	toast.offset_top+=18
	toast.offset_bottom=toast.offset_top+104

const GOALS:={
	"first":["Завершите любой уровень","Complete any level","完成任意关卡"],
	"classic":["Пройдите уровни Classic","Clear Classic levels","完成经典关卡"],
	"rush":["Пройдите уровни Rush","Clear Rush levels","完成 Rush 关卡"],
	"clean":["Победите со всеми жизнями","Win with all lives","满生命通关"],
	"unassisted":["Победите без помощи","Win without assistance","不用辅助通关"],
	"best":["Побеждайте подряд в одном режиме","Win in one mode in a row","在同一模式中连胜"],
	"fast":["Пройдите за 30 с или быстрее","Finish in 30 seconds or less","30 秒内通关"],
	"morning":["Победите с 05:00 до 12:00","Win from 05:00 to noon","05:00 到 12:00 获胜"],
	"day":["Победите с 12:00 до 20:00","Win from noon to 20:00","12:00 到 20:00 获胜"],
	"night":["Победите с 20:00 до 05:00","Win from 20:00 to 05:00","20:00 到 05:00 获胜"],
	"daily_best":["Заходите каждый день","Visit on consecutive days","每天登录游戏"]}

func caption(card:Control,value:String,y:float,h:float,px:int,color:Color) -> void:
	var label:=Label.new()
	label.text=value
	label.mouse_filter=MOUSE_FILTER_IGNORE
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",color)
	card.add_child(label)
	Art.place(label,Rect2(.035,y,.93,h))

func open(album:Album) -> void:
	album.restore()
	heading.text="Achievements"
	var row:=album.values
	var earned:=album.earned(row).size()
	streak.text="%s    ·    Classic  %d     Rush  %d\n%s  %d     ·     %s  %d" % [
		tr("Win streaks"),row.classic_streak,row.rush_streak,tr("Best streak"),row.best,tr("Days in a row"),row.daily]
	streak.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	counter.text=tr("Earned %d of 21")%earned
	var gold:=get_theme_color("gold","Flow")
	counter.add_theme_color_override("font_color",gold)
	progress.value=earned
	progress.add_theme_stylebox_override("fill",Art.box(gold,gold,12))
	scroll.scroll_vertical=0
	if not album.last_error.is_empty(): streak.text=tr(album.last_error)
	stop_medals()
	for card in grid.get_children(): card.free()
	var locale:=TranslationServer.get_locale()
	var lang:=1 if locale.begins_with("en") else (2 if locale.begins_with("zh") else 0)
	var light:=get_theme_color("bg","Flow").get_luminance()>.5
	for key in Album.THRESHOLDS:
		for threshold in Album.THRESHOLDS[key]:
			var id:="%s_%d"%[key,threshold]
			var unlocked:bool=row[key]>=threshold
			var card:=Control.new()
			card.name=id
			card.mouse_filter=MOUSE_FILTER_IGNORE
			card.size_flags_horizontal=SIZE_EXPAND_FILL
			card.custom_minimum_size.y=410
			grid.add_child(card)
			var badge:=Medal.new()
			badge.name="Art"
			card.add_child(badge)
			Art.place(badge,Rect2(.18,0,.64,.515))
			badge.setup(id,unlocked)
			if unlocked:
				var checkmark:=Art.image(card,"Check",Art.glyph("cleared"))
				if light: checkmark.self_modulate=Color("056f58")
				Art.place(checkmark,Rect2(.735,.045,.13,.13))
				var tap:=Button.new()
				tap.name="Replay"
				tap.mouse_filter=MOUSE_FILTER_PASS
				tap.flat=true
				tap.tooltip_text=title(key)
				for state in ["normal","hover","pressed","hover_pressed"]:
					tap.add_theme_stylebox_override(state,StyleBoxEmpty.new())
				card.add_child(tap)
				Art.place(tap,Rect2(.12,0,.76,.515))
				tap.pressed.connect(replay.bind(badge))
			var suffix:=" · %d"%threshold if Album.THRESHOLDS[key].size()>1 else ""
			caption(card,title(key)+suffix,.515,.13,32,gold if unlocked else get_theme_color("paper","Flow"))
			caption(card,GOALS[key][lang],.645,.225,28,get_theme_color("muted","Flow"))
			caption(card,"%d / %d"%[mini(row[key],threshold),threshold],.87,.13,31,get_theme_color("paper","Flow"))
	show()
	close_button.grab_focus()
