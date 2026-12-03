extends Control

const Neon:=preload("res://ui/neon/neon.gd")
const Coins:=preload("res://ui/coin_balance.gd")
var background:TextureRect
var classic_count:=0
var rush_count:=0
var current_mode:="classic"
var mode_counts:={}
var mode_buttons:={}
var nav:={}
var progress_tween:Tween

func _ready() -> void:
	background=Neon.image(self,"Backdrop",Neon.DARK_BG)
	background.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	background.offset_left=-50
	background.offset_right=50
	background.offset_top=-48
	background.offset_bottom=48
	var logo:=Neon.image(self,"Brand",Neon.LOGO)
	Neon.place(logo,Rect2(.13,.063,.74,.129))
	var hero:=Neon.image(self,"Emblem",Neon.EMBLEM)
	Neon.place(hero,Rect2(.33,.208,.34,.16))
	var edge:=ShaderMaterial.new()
	edge.shader=preload("res://ui/neon/art_edge.gdshader")
	hero.material=edge
	logo.material=edge
	var wallet:=Coins.new()
	wallet.name="Wallet"
	wallet.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	wallet.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	wallet.add_theme_font_size_override("font_size",37)
	add_child(wallet)
	Neon.place(wallet,Rect2(.56,.0,.42,.055))
	Neon.place(label("Progress",35),Rect2(.03,.377,.94,.038))
	var track:=ProgressBar.new()
	track.name="Track"
	track.show_percentage=false
	add_child(track)
	Neon.place(track,Rect2(.16,.421,.68,.011))
	var play:=button("Play","Continue","Primary",52)
	play.icon=Neon.glyph("play")
	Neon.place(play,Rect2(.045,.448,.91,.087))
	for data in [["Classic","Classic","classic",.02,.55],["Rush","Rush","rush",.505,.55],["Timed","Time attack","clock",.02,.677],["Opposite","In reverse","reverse",.505,.677]]:
		var key:String=data[0]
		var card:=button(key,"","RushCard" if key=="Rush" else "Button",42)
		Neon.place(card,Rect2(data[3],data[4],.475,.117),4)
		var icon:=Neon.image(card,"Icon",Neon.glyph(data[2]))
		Neon.place(icon,Rect2(.06,.13,.18,.74))
		var title:=card_label(card,"Title",data[1],39)
		Neon.place(title,Rect2(.28,.13,.70,.42))
		var count:=card_label(card,"Detail","",30)
		count.theme_type_variation=&"Caption"
		Neon.place(count,Rect2(.28,.54,.70,.30))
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
	var entries:=[["Home","Home","home"],["Levels","Levels","levels"],["Shop","Shop","shop"],["Collection","Sticker album","stickers"],["Settings","Settings","settings"]]
	for index in entries.size():
		var entry:Array=entries[index]
		var tab:=button(entry[0],"","Nav",28)
		Neon.place(tab,Rect2(index*.2,.905,.2,.09),3)
		var icon:=Neon.image(tab,"Icon",Neon.glyph(entry[2]))
		Neon.place(icon,Rect2(.24,.09,.52,.44))
		var title:=card_label(tab,"Title",entry[1],27)
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		Neon.place(title,Rect2(0,.53,1,.43))
		nav[entry[0]]=tab
	$Home.disabled=true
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
	$Play.text=tr("Continue") if count<100 else tr("Replay levels")
	mode_counts.Classic.text="%d / 100" % classic
	mode_counts.Rush.text="%d / 100" % rush
	mode_counts.Timed.text=tr("Soon")
	mode_counts.Opposite.text=tr("Soon")
	background.texture=Neon.LIGHT_BG if get_theme_color("bg","Flow").get_luminance()>.5 else Neon.DARK_BG

