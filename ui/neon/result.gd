extends ColorRect

signal action(id:String)
const Art:=preload("res://ui/neon/neon.gd")
const Stars:=preload("res://ui/neon/glyphs/victory.svg")
const Heart:=preload("res://ui/neon/glyphs/defeat.svg")
var art:TextureRect
var heading:=Label.new()
var detail:=Label.new()
var reward:=Label.new()
var coin:TextureRect
var pill:=PanelContainer.new()
var notice:=Label.new()
var buttons:={}
var celebration:=0.0
var sparks:=Control.new()
var stars:Array[TextureRect]=[]
var entrance:Tween

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	Art.backdrop(self)
	art=Art.image(self,"Emblem",Stars)
	Art.place(art,Rect2(.10,.17,.80,.22))
	for i in 3:
		var region:=AtlasTexture.new()
		region.atlas=Stars
		region.region=Rect2(i*140,0,140,180)
		stars.append(Art.image(art,"Star%d"%i,region))
	art.resized.connect(arrange_stars)
	arrange_stars()
	add_child(sparks)
	sparks.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	sparks.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sparks.draw.connect(draw_sparks)
	for entry in [[notice,.09,.066,30],[heading,.38,.082,67],[detail,.468,.07,37]]:
		var node:Label=entry[0]
		node.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		node.add_theme_font_size_override("font_size",entry[3])
		add_child(node)
		Art.place(node,Rect2(.04,entry[1],.92,entry[2]))
	# Let the row measure the localized receipt and leave a real icon gap.
	reward.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var center:=CenterContainer.new()
	center.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(center)
	Art.place(center,Rect2(.04,.54,.92,.065))
	center.add_child(pill)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",15)
	pill.add_child(row)
	coin=Art.image(row,"Coin",Art.glyph("coin"))
	coin.custom_minimum_size=Vector2(54,54)
	row.add_child(reward)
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
	$Atmosphere.visible=color.get_luminance()<.5
	art.texture=null if won else Heart
	for star in stars: star.visible=won
	heading.add_theme_color_override("font_color",get_theme_color("gold" if won else "coral","Flow"))
	heading.text=tr("Level cleared!") if won else tr("Out of lives")
	detail.text="%s %d   ·   %s" % [tr("Level"),level,stats]
	coin.visible=won and coins!="" and coins!="0 Coins"
	reward.text=tr("Reward already collected") if won and coins=="0 Coins" else coins
	reward.add_theme_color_override("font_color",get_theme_color("gold","Flow"))
	var style:=Art.box(get_theme_color("surface","Flow"),get_theme_color("gold","Flow"),42,true)
	style.content_margin_left=30
	style.content_margin_top=12
	style.content_margin_bottom=12
	style.content_margin_right=30
	pill.add_theme_stylebox_override("panel",style)
	var px:=43
	var font:=reward.get_theme_font("font")
	var constant_width:=style.get_minimum_size().x+(69 if coin.visible else 0)
	var w:=constant_width+font.get_string_size(reward.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	while w>size.x*.91 and px>25:
		px-=1
		w=constant_width+font.get_string_size(reward.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	reward.add_theme_font_size_override("font_size",px)
	reward.visible=won and reward.text!=""
	pill.visible=reward.visible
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
		if entrance: entrance.kill()
		show()
		entrance=create_tween().set_parallel(true)
		modulate.a=0.0
		entrance.tween_property(self,"modulate:a",1.0,.14)
		for node in [heading,detail,pill]:
			node.modulate.a=0.0 if won else 1.0
			if won: entrance.tween_property(node,"modulate:a",1.0,.18).set_delay(.68 if node==reward else .52)
		if won:
			arrange_stars()
			for i in 3:
				var star:=stars[[0,2,1][i]]
				star.scale=Vector2(.35,.35)
				star.modulate.a=0
				entrance.tween_property(star,"modulate:a",1.0,.13).set_delay(.08+.17*i)
				entrance.tween_property(star,"scale",Vector2.ONE,.34).set_delay(.08+.17*i).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		for btn in buttons.values():
			btn.modulate.a=.58 if won else 1.0
			if won: entrance.tween_property(btn,"modulate:a",1.0,.23).set_delay(.71)
		celebration=1.0 if won else 0.0
		set_process(won)

func arrange_stars() -> void:
	var k:=minf(art.size.x/420,art.size.y/180)
	var start:=(art.size-Vector2(420,180)*k)*.5
	for i in stars.size():
		stars[i].size=Vector2(140,180)*k
		stars[i].position=start+Vector2(140*i*k,0)
		stars[i].pivot_offset=stars[i].size*.5

func _process(delta:float) -> void:
	celebration=maxf(0.0,celebration-delta)
	sparks.queue_redraw()
	if celebration==0.0: set_process(false)

func draw_sparks() -> void:
	if celebration<=0 or celebration>.48: return
	var t:=1.0-celebration/.48
	var center:=art.position+art.size*.5
	var gold:=get_theme_color("gold","Flow")
	sparks.draw_circle(center,art.size.y*(.25+.18*t),Color(gold,.13*(1.0-t)))
	for i in 16:
		var ray:=Vector2.from_angle(i*TAU/16)
		var pos:=center+ray*Vector2(art.size.x*.37,art.size.y*.35)*(.7+.45*t)
		sparks.draw_line(pos,pos+ray*11,Color(gold,1.0-t),3,true)

