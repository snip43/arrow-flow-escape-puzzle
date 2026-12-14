extends SceneTree
# Desktop-only A/B viewer. No app scene, campaign session, store or reward handlers.
const Pilot := preload("res://tests/stage2k1/boards.gd")
const Neon := preload("res://ui/neon/neon.gd")
const ClassicGame := preload("res://scenes/game.tscn")
const RushBoard := preload("res://ui/rush_board.gd")
const CANVAS := Vector2i(1160,860)
const INK := Color("ebf3ff")
const AQUA := Color("5ce6cd")
const SKY := Color("8ec5ff")
const MUTED := Color("abbdd2")

class SingleLevel extends "res://levels/level_catalog.gd":
	var board:Dictionary
	func get_level(_id:int) -> Dictionary: return board

var page:=Control.new()
var tabs:=[]
var hosts:=[]
var captions:=[]
var buttons:=[]
var views:=[]
var controllers:=[]
var selected:=0
var active:=-1
var is_rush:=false
var measuring:=false
var note:Label
var started_ms:=0
var first_ms:=-1
var last_side:=-1

func _initialize() -> void:
	call_deferred("open")

func panel(bounds:Rect2,fill:Color,line:Color) -> Panel:
	var p:=Panel.new()
	p.position=bounds.position
	p.size=bounds.size
	p.add_theme_stylebox_override("panel",Neon.box(fill,line,16))
	page.add_child(p)
	return p

func label(text:String,bounds:Rect2,px:int,tint:Color) -> Label:
	var l:=Label.new()
	l.position=bounds.position
	l.size=bounds.size
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.text=text
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",tint)
	page.add_child(l)
	return l

func button(text:String,bounds:Rect2,action:Callable) -> Button:
	var b:=Button.new()
	b.text=text
	b.position=bounds.position
	b.size=bounds.size
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",18)
	b.add_theme_color_override("font_color",INK)
	b.add_theme_stylebox_override("hover",Neon.box(Color("243b5d"),SKY,12))
	b.pressed.connect(action)
	page.add_child(b)
	return b

func open() -> void:
	root.title="Arrow Flow  ·  2K.1  ·  Предпросмотр без сохранений"
	root.content_scale_size=CANVAS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background:=ColorRect.new()
	background.color=Color("080f20")
	page.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.theme=preload("res://ui/gameplay_theme.tres").duplicate()
	Neon.style(page.theme,false)
	label("ARROW FLOW",Rect2(30,11,205,46),28,AQUA)
	label("2K.1    /    Сравнение уровней",Rect2(242,12,450,44),21,INK)
	label("Игра без сохранений и наград",Rect2(832,12,315,44),18,MUTED)
	for i in Pilot.PAIRS.size():
		var pair:Array=Pilot.PAIRS[i]
		tabs.append(button("%s %d"%pair,Rect2(30+i*123,68,116,44),choose.bind(i)))
	for i in 2:
		var x:=30+i*559
		var tone:=SKY if i==0 else AQUA
		panel(Rect2(x,131,541,665),Color("101d35"),Color("273f60"))
		label("A   /   Было" if i==0 else "B   /   Пилот",Rect2(x+19,143,190,44),24,tone)
		captions.append(label("",Rect2(x+217,144,316,42),18,MUTED))
		var host:=Control.new()
		host.position=Vector2(x+12,195)
		host.size=Vector2(517,526)
		page.add_child(host)
		hosts.append(host)
		buttons.append(button("",Rect2(x+16,734,509,47),start.bind(i)))
	note=label("",Rect2(33,803,1100,45),18,MUTED)
	measuring=OS.get_cmdline_user_args().has("capture")
	choose(0)
	if measuring: await smoke()

func choose(i:int) -> void:
	selected=i
	for j in tabs.size():
		var on:=i==j
		tabs[j].add_theme_stylebox_override("normal",Neon.box(Color("154658") if on else Color("14233b"),AQUA if on else Color("304561"),12))
	start(-1)

func start(side:int) -> void:
	active=-1
	for i in controllers.size():
		if not is_rush: controllers[i].free()
		views[i].free()
	controllers.clear()
	views.clear()
	var pair:Array=Pilot.PAIRS[selected]
	is_rush=pair[0]=="Rush"
	for i in 2:
		var data:=Pilot.get_board(pair[0],pair[1],i==1)
		if data.is_empty():
			printerr("Invalid pilot ",pair)
			quit(1)
			return
		var board
		if is_rush:
			var a:=Pilot.attempt(data,pair[1])
			a.paused=i!=side
			controllers.append(a)
			board=RushBoard.new()
			board.attempt=a
			board.model=a.model
			hosts[i].add_child(board)
			board.tapped.connect(func(key): a.launch(key,a.generation,true))
		else:
			var game:=ClassicGame.instantiate()
			var catalog:=SingleLevel.new()
			catalog.board=data
			game.catalog=catalog
			game.level_id=pair[1]
			game.hide()
			page.add_child(game)
			controllers.append(game)
			board=game.board
			board.reparent(hosts[i],false)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.set_process_input(i==side)
		views.append(board)
		board.tapped.connect(record_tap)
		var tint:=SKY if i==0 else AQUA
		buttons[i].text="Начать заново" if i==side else ("Играть в оригинал" if i==0 else "Играть в пилот")
		buttons[i].add_theme_stylebox_override("normal",Neon.box(Color("16314c"),tint,13))
		captions[i].text="%d × %d     ·     Стрелок %d"%[data.size.x,data.size.y,data.paths.size()]
	active=side
	last_side=side
	first_ms=-1
	started_ms=Time.get_ticks_msec()
	note.text="Выберите вариант. Переключение сбрасывает попытку.     A / B — играть     R — заново     Esc — выйти"

func record_tap(_id:String) -> void:
	if first_ms<0 and active>=0: first_ms=Time.get_ticks_msec()-started_ms

func _process(delta:float) -> bool:
	if active<0: return false
	var a=controllers[active]
	if is_rush:
		a.advance(delta)
		views[active].queue_redraw()
	var left:int=a.model.ids().size()
	captions[active].text="Жизни   %d     ·     Осталось   %d"%[a.lives,left]
	var first:="…" if first_ms<0 else "%.2f с"%(first_ms/1000.0)
	var stats:="Первое нажатие   %s      ·      Потеряно жизней   %d      ·      R — заново"%[first,3-a.lives]
	note.text=stats
	if left==0 or a.lives==0:
		note.text=("Поле пройдено" if left==0 else "Попытка завершена")+"      ·      "+stats
		views[active].set_process_input(false)
		active=-1
	return false

func _input(event:InputEvent) -> void:
	if measuring or not event is InputEventKey or not event.pressed or event.echo: return
	match event.keycode:
		KEY_A: start(0)
		KEY_B: start(1)
		KEY_R: start(last_side)
		KEY_ESCAPE: quit()

func smoke() -> void:
	var dest:=OS.get_environment("PILOT_OUT")
	for i in Pilot.PAIRS.size():
		tabs[i].pressed.emit()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var pic:=root.get_texture().get_image()
		var pair:Array=Pilot.PAIRS[i]
		if pic.get_size()!=CANVAS or pic.save_png(dest.path_join("%s-%d.png"%pair))!=OK:
			printerr("Capture failed ",pair)
			quit(1)
			return
		var count:int=views[0].model.ids().size()
		for side in 2:
			buttons[side].pressed.emit()
			var board=views[side]
			var b:=Pilot.get_board(pair[0],pair[1],side==1)
			var key:String=Pilot.Solver.solve(b.size,b.paths).solution[0]
			var point:Vector2=board.center(board.model.path_for(key)[-1])
			for pressed in [true,false]:
				var ev:=InputEventMouseButton.new()
				ev.position=point
				ev.pressed=pressed
				ev.button_index=MOUSE_BUTTON_LEFT
				board.handle_pointer(ev)
			var a=controllers[side]
			var flights:Dictionary=a.flights if is_rush else board.flights
			if first_ms<0 or not flights.has(key) or views[1-side].model.ids().size()!=count:
				printerr("Input failed ",pair,side)
				quit(1)
				return
			if i in [3,8]:
				await create_timer(.6).timeout
				if (is_rush and a.tick<=0) or (not is_rush and board.model.ids().size()==count):
					printerr("Motion failed ",pair,side)
					quit(1)
					return
			buttons[side].pressed.emit()
			var fresh=controllers[side]
			if fresh.model.ids().size()!=count or fresh.lives!=3 or (is_rush and fresh.tick!=0):
				quit(1)
				return
		print("A/B load, tap, reload OK ",pair)
	if not DirAccess.get_files_at("user://").is_empty():
		printerr("Unexpected user data")
		quit(1)
		return
	print("PREVIEW OK 9 pairs, 18 taps, 18 reloads, no profile files")
	quit()
