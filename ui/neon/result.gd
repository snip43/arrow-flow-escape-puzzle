extends ColorRect

signal action(id:String)
const Art:=preload("res://ui/neon/neon.gd")
const Stars:=preload("res://ui/neon/glyphs/victory.svg")
const Heart:=preload("res://ui/neon/glyphs/defeat.svg")
var art:TextureRect
var heading:=Label.new()
var detail:=Label.new()
var reward:=Label.new()
var notice:=Label.new()
var buttons:={}
var celebration:=0.0
var stamp:=""

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	Art.backdrop(self)
	art=Art.image(self,"Emblem",Stars)
	Art.place(art,Rect2(.10,.17,.80,.22))
	for entry in [[notice,.09,.066,30],[heading,.38,.082,67],[detail,.468,.07,37],[reward,.54,.065,43]]:
		var node:Label=entry[0]
		node.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		node.add_theme_font_size_override("font_size",entry[3])
		add_child(node)
		Art.place(node,Rect2(.04,entry[1],.92,entry[2]))
	for key in ["next","video","continue","retry","home"]:
		var btn:=Button.new()
		btn.name=key
		btn.add_theme_font_size_override("font_size",43)
		btn.pressed.connect(func(): action.emit(key))
		add_child(btn)
		buttons[key]=btn
	hide()
	set_process(false)

func bind_button(key:String,caption:String,y:float,enabled:bool,primary:=false) -> void:
	var btn:Button=buttons[key]
	btn.show()
	btn.text=caption
	btn.disabled=not enabled
	btn.theme_type_variation=&"Primary" if primary else &"Button"
	Art.place(btn,Rect2(.10,y,.80,.082))

func present(won:bool,level:int,coins:String,can_next:bool,offer_continue:bool,can_continue:bool,stats:String) -> void:
	color=get_theme_color("bg","Flow")
	art.texture=Stars if won else Heart
	heading.add_theme_color_override("font_color",get_theme_color("gold" if won else "coral","Flow"))
	heading.text=tr("Level cleared!") if won else tr("Out of lives")
	detail.text="%s %d   ·   %s" % [tr("Level"),level,stats]
	reward.text=tr("Reward already collected") if won and coins=="0 Coins" else coins
	reward.add_theme_color_override("font_color",get_theme_color("gold","Flow"))
	reward.add_theme_stylebox_override("normal",Art.box(get_theme_color("surface","Flow"),get_theme_color("gold","Flow"),24,true))
	reward.visible=won and reward.text!=""
	for btn in buttons.values(): btn.hide()
	if won:
		bind_button("next",tr("Next level"),.63,can_next,true)
		bind_button("retry",tr("Replay"),.728,true)
		bind_button("home",tr("Main menu"),.826,true)
	else:
		bind_button("video",tr("Continue with video · soon"),.55,false)
		if offer_continue: bind_button("continue",tr("Continue · %d") % preload("res://game/economy.gd").CONTINUE_COST,.645,can_continue,true)
		bind_button("retry",tr("Restart"),.74,true,not offer_continue)
		bind_button("home",tr("Main menu"),.835,true)
	if not visible:
		art.pivot_offset=art.size*.5
		art.scale=Vector2(.89,.89)
		create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(art,"scale",Vector2.ONE,.22)
		celebration=1.0 if won else 0.0
		set_process(won)
		show()
		modulate.a=0.0
		create_tween().tween_property(self,"modulate:a",1.0,.13)

func _process(delta:float) -> void:
	celebration=maxf(0.0,celebration-delta*.7)
	queue_redraw()
	if celebration==0.0: set_process(false)

func _draw() -> void:
	if celebration<=0: return
	for i in 28:
		var t:=1.0-celebration
		var pos:=Vector2(fposmod(i*.618+t*.02*sin(i),1.0),fposmod(i*.173+t*.26,1.0)*.64)*size
		draw_line(pos,pos+Vector2(cos(i+t)*8,sin(i+t)*12),Color(get_theme_color(["gold","accent","ghost"][i%3],"Flow"),celebration),3,true)

