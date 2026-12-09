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

func _ready() -> void:
	var logo:=Neon.image(self,"Brand",Neon.LOGO)
	Neon.place(logo,Rect2(.07,.06,.86,.141))
	var hero:=Neon.image(self,"Emblem",Neon.EMBLEM)
	Neon.place(hero,Rect2(.32,.211,.36,.153))
	var breathe:=hero.create_tween().set_loops()
	breathe.tween_property(hero,"self_modulate",Color(.84,.94,1),1.9)
	breathe.tween_property(hero,"self_modulate",Color.WHITE,1.9)
	var wallet:=Coins.new()
	wallet.name="Wallet"
	wallet.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	wallet.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	wallet.add_theme_font_size_override("font_size",37)
	add_child(wallet)
	Neon.place(wallet,Rect2(.72,.0,.255,.053))
	Neon.place(label("Progress",35),Rect2(.03,.377,.94,.038))
	var track:=ProgressBar.new()
	track.name="Track"
	track.show_percentage=false
	add_child(track)
	Neon.place(track,Rect2(.16,.421,.68,.011))
	var play:=button("Play","Continue","Primary",52)
	play.text=""
	play_caption=Neon.centered_caption(play,Neon.glyph("play"))
	play_caption.add_theme_color_override("font_color",Color("0d3640"))
	Neon.place(play,Rect2(.045,.448,.91,.087))
	for data in [["Classic","Classic","classic",.02,.55],["Rush","Rush","rush",.505,.55],["Timed","Time attack","clock",.02,.677],["Opposite","In reverse","reverse",.505,.677]]:
		var key:String=data[0]
		var card:=button(key,"",{"Classic":"ClassicCard","Rush":"RushCard","Timed":"TimedCard","Opposite":"ReverseCard"}[key],42)
		Neon.place(card,Rect2(data[3],data[4],.475,.117),4)
		var icon:=Neon.image(card,"Icon",Neon.glyph(data[2]))
		Neon.place(icon,Rect2(.06,.13,.18,.74))
		var title:=card_label(card,"Title",data[1],39)
		Neon.place(title,Rect2(.28,.13,.70,.42))
		var count:=card_label(card,"Detail","",30)
		count.theme_type_variation=&"Caption"
		Neon.place(count,Rect2(.28,.54,.70,.30))
		icon.self_modulate=Color("ffd47c") if key=="Timed" else (Color("d7a1ff") if key=="Opposite" else Color.WHITE)
		card.disabled=key in ["Timed","Opposite"]
		mode_buttons[key]=card
		mode_counts[key]=count
	var video:=button("Video","+100 Coins · Video soon","Quiet",34)
	video.icon=Neon.glyph("video")
	video.disabled=true
	Neon.place(video,Rect2(.03,.802,.94,.075))
	var notice:=label("SaveNotice",27)
	Neon.place(notice,Rect2(.01,.878,.98,.026))
	notice.hide()
	nav=preload("res://ui/neon/navigation.gd").build(self,"Home",true)
	$Home.focus_mode=Control.FOCUS_NONE
	refresh(0,0,"classic")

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
	mode_counts.Timed.text=tr("Soon")
	mode_counts.Opposite.text=tr("Soon")
	var light:=get_theme_color("bg","Flow").get_luminance()>.5
	$Wallet.add_theme_stylebox_override("normal",Neon.box(get_theme_color("surface","Flow"),get_theme_color("gold","Flow"),25))
	for key in mode_buttons:
		mode_buttons[key].get_node("Icon").self_modulate=Color("456181") if light else Color.WHITE
