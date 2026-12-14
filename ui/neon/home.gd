extends Control

const Neon:=preload("res://ui/neon/neon.gd")
const Coins:=preload("res://ui/coin_balance.gd")
var play_caption:Label
var classic_count:=0
var rush_count:=0
var current_mode:="classic"
var mode_counts:={}
var mode_buttons:={}
var nav:={}
var progress_tween:Tween

const MODES := [
	["Classic","Classic","classic","ClassicCard"],
	["Rush","Rush","rush","RushCard"],
	["Timed","Time Attack","clock","TimedCard"],
	["Opposite","HomeReverse","reverse","ReverseCard"],
	["Mosaic","Mosaic","","TimedCard"],
	["Infinite","Infinite","","TimedCard"],
]
const PREVIEW_COLORS := {
	"Timed":["885600","ffcf69"], "Opposite":["7235af","d6a0ff"],
	"Mosaic":["b32068","ff8ac6"], "Infinite":["185abd","77beff"],
}

func _ready() -> void:
	var brand:=HBoxContainer.new()
	brand.name="Brand"
	brand.alignment=BoxContainer.ALIGNMENT_CENTER
	brand.add_theme_constant_override("separation",28)
	add_child(brand)
	Neon.place(brand,Rect2(0,.062,1,.125))
	for word in ["ARROW","FLOW"]:
		var mark:=card_label(brand,word,word,119)
		mark.add_theme_constant_override("outline_size",4)
	var wallet:=Coins.new()
	wallet.name="Wallet"
	wallet.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	wallet.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	wallet.add_theme_font_size_override("font_size",37)
	add_child(wallet)
	Neon.place(wallet,Rect2(.61,.0,.37,.06))
	Neon.place(label("Progress",35),Rect2(.03,.195,.94,.05))
	var track:=ProgressBar.new()
	track.name="Track"
	track.show_percentage=false
	add_child(track)
	Neon.place(track,Rect2(.14,.254,.72,.012))
	var play:=button("Play","Continue","Primary",52)
	play.text=""
	play_caption=Neon.centered_caption(play,Neon.glyph("play"))
	play_caption.add_theme_color_override("font_color",Color("0d3640"))
	Neon.place(play,Rect2(.02,.292,.96,.099))
	for data in MODES:
		var key:String=data[0]
		var card:=button(key,"",data[3],42)
		var icon:=Neon.image(card,"Icon",null if data[2]=="" else Neon.glyph(data[2]))
		Neon.place(icon,Rect2(.055,.13,.19,.74))
		if data[2]=="": icon.draw.connect(draw_preview.bind(icon,key))
		var title:=card_label(card,"Title",data[1],39)
		Neon.place(title,Rect2(.285,.14,.69,.40))
		var count:=card_label(card,"Detail","",32)
		count.theme_type_variation=&"Caption"
		Neon.place(count,Rect2(.285,.54,.69,.30))
		if PREVIEW_COLORS.has(key):
			card.disabled=true
			card.focus_mode=Control.FOCUS_NONE
		mode_buttons[key]=card
		mode_counts[key]=count
	var notice:=label("SaveNotice",27)
	notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	# Establish the wrapping width before the first translated warning arrives.
	notice.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	notice.offset_left=10
	notice.offset_right=-10
	notice.offset_top=-Neon.NAV_HEIGHT-110
	notice.offset_bottom=-Neon.NAV_HEIGHT-20
	notice.hide()
	nav=preload("res://ui/neon/navigation.gd").build(self,"Home",true)
	$Home.focus_mode=Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	get_parent().resized.connect(arrange)
	notice.visibility_changed.connect(arrange)
	arrange()
	refresh(0,0,"classic")

func arrange() -> void:
	# Work inside the safe layout. On very short windows fit the whole canvas.
	var bounds:Vector2=get_parent().size
	if bounds.x<=0 or bounds.y<=0: return
	var fit:=minf(1.0,minf(bounds.y/1360.0,bounds.x/940.0))
	scale=Vector2.ONE*fit
	size=Vector2(maxf(940,bounds.x),bounds.y/fit)
	position=Vector2((bounds.x-size.x*fit)*.5,0)
	var gap:=20.0
	var bottom:=size.y-Neon.NAV_HEIGHT-gap
	if $SaveNotice.visible:
		bottom-=90
	var top:=ceilf($Play.get_rect().end.y)+gap*1.5
	var cell:=Vector2(floorf((size.x-3*gap)/2),floorf((bottom-top-2*gap)/3))
	for i in MODES.size():
		var card:Button=mode_buttons[MODES[i][0]]
		card.size=cell
		card.position=Vector2(gap,top)+Vector2(i%2,floori(i/2.0))*(cell+Vector2.ONE*gap)

func draw_preview(icon:TextureRect,key:String) -> void:
	var unit:=minf(icon.size.x,icon.size.y)
	if key=="Mosaic":
		# Four separate tesserae, with the last one turned.
		for i in 4:
			var center:=Vector2(-.21 if i%2==0 else .21,-.21 if i<2 else .21)
			icon.draw_set_transform(icon.size*.5+center*unit,.38 if i==3 else 0.0)
			var tile:=Rect2(Vector2.ONE*(-.16*unit),Vector2.ONE*(.32*unit))
			icon.draw_rect(tile,Color(1,1,1,.25+i*.16))
			icon.draw_rect(tile,Color.WHITE,false,.038*unit,true)
	else:
		var path:=PackedVector2Array()
		for i in 97:
			var t:=TAU*i/96
			path.append(icon.size*.5+Vector2(.43*cos(t),.22*sin(2*t))*unit)
		icon.draw_polyline(path,Color(1,1,1,.2),.135*unit,true)
		icon.draw_polyline(path,Color.WHITE,.075*unit,true)

func label(id:String,font_size:int) -> Label:
	var node:=card_label(self,id,"",font_size)
	node.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return node

func card_label(parent:Control,id:String,key:String,font_size:int) -> Label:
	var node:=Label.new()
	node.name=id
	node.text=key
	node.mouse_filter=MOUSE_FILTER_IGNORE
	node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size",font_size)
	parent.add_child(node)
	return node

func button(id:String,key:String,variant:String,font_size:int) -> Button:
	var node:=Button.new()
	node.name=id
	node.text=key
	node.theme_type_variation=variant
	node.add_theme_font_size_override("font_size",font_size)
	add_child(node)
	node.button_down.connect(func(): node.self_modulate=Color(.87,.92,1))
	node.button_up.connect(func(): node.create_tween().tween_property(node,"self_modulate",Color.WHITE,.10))
	return node

func refresh(classic:int,rush:int,mode:String) -> void:
	current_mode=mode
	classic_count=classic
	rush_count=rush
	var count:=rush if mode=="rush" else classic
	$Progress.text=("%s   ·   %d / 100" % ["Rush" if mode=="rush" else "Classic",count])
	if progress_tween: progress_tween.kill()
	if is_visible_in_tree() and $Track.value!=count:
		progress_tween=create_tween()
		progress_tween.tween_property($Track,"value",float(count),.16)
	else: $Track.value=count
	play_caption.text=tr("Continue") if count<100 else tr("Replay levels")
	$Play.tooltip_text=play_caption.text
	mode_counts.Classic.text="%d / 100" % classic
	mode_counts.Rush.text="%d / 100" % rush
	var light:=get_theme_color("bg","Flow").get_luminance()>.5
	var ink:=get_theme_color("coral" if mode=="rush" else "accent","Flow")
	for mark in $Brand.get_children():
		var tone:=get_theme_color("paper" if mark.name=="ARROW" else "accent","Flow")
		mark.add_theme_color_override("font_color",tone)
		mark.add_theme_color_override("font_outline_color",tone)
	$Play.theme_type_variation=&"Ember" if mode=="rush" else &"Primary"
	play_caption.add_theme_color_override("font_color",Color.WHITE if light else Color("0d263b"))
	play_caption.get_node("../Symbol").self_modulate=Color.WHITE if light else Color("0d263b")
	$Progress.add_theme_color_override("font_color",ink)
	$Track.add_theme_stylebox_override("fill",Neon.box(ink,ink,10))
	for key in mode_buttons:
		var tone:=get_theme_color("accent" if key=="Classic" else "coral","Flow")
		var tint:=Color.WHITE
		if PREVIEW_COLORS.has(key):
			mode_counts[key].text=tr("Coming soon")
			tone=Color(PREVIEW_COLORS[key][0 if light else 1])
			if key in ["Mosaic","Infinite"]: tint=tone
			elif light: tint=Color("af9073") if key=="Timed" else Color("ae8ed2")
		elif light:
			tint=Color("35706c" if key=="Classic" else "d87155")
		else:
			tone=Color("40efdf" if key=="Classic" else "ff906b")
		mode_buttons[key].get_node("Title").add_theme_color_override("font_color",tone)
		mode_buttons[key].get_node("Icon").self_modulate=tint
