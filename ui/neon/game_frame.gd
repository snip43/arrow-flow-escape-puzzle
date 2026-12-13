extends RefCounted

const Neon:=preload("res://ui/neon/neon.gd")

static func band(node:Control,left:float,right:float,top:int,bottom:int) -> void:
	node.anchor_left=left
	node.anchor_right=right
	node.anchor_top=0
	node.anchor_bottom=0
	node.offset_left=0
	node.offset_right=0
	node.offset_top=top
	node.offset_bottom=bottom

static func install(layout:Control,board:Control,rush:bool) -> void:
	var frame:=PanelContainer.new()
	frame.name="BoardFrame"
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layout.add_child(frame)
	layout.move_child(frame,0)
	var restyle:=func():
		var surface:=layout.get_theme_color("surface","Flow")
		var edge:=layout.get_theme_color("coral" if rush else "accent","Flow")
		frame.add_theme_stylebox_override("panel",Neon.box(surface,edge,28,true))
	layout.theme_changed.connect(restyle)
	restyle.call()
	var sync:=func():
		frame.position=board.position-Vector2(4,4)
		frame.size=board.size+Vector2(8,8)
	board.item_rect_changed.connect(sync)
	sync.call()
	var back:Button=layout.get_node("Footer/Back" if rush else "Back")
	var restart:Button=layout.get_node("Footer/Restart" if rush else "Restart")
	var settings:Button=layout.get_node("HeaderSettings")
	if rush:
		layout.get_node("Footer").set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for entry in [[back,"back",0.0],[restart,"restart",.72],[settings,"settings",.865]]:
		var button:Button=entry[0]
		button.text=""
		button.icon=Neon.glyph(entry[1])
		button.tooltip_text=tr_key(layout,entry[1])
		button.theme_type_variation=&"Quiet"
		button.expand_icon=true
		button.flat=false
		button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width",57)
		band(button,entry[2],float(entry[2])+.135,0,128)
	var level:Label=layout.get_node("Heading" if rush else "Level")
	var wallet:Label=layout.get_node("RushWallet" if rush else "Wallet")
	band(level,.14,.445,0,128)
	level.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	level.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	level.add_theme_font_size_override("font_size",41)
	band(wallet,.45,.705,0,128)
	wallet.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	wallet.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var tier:Label
	var track:ProgressBar
	if rush:
		tier=Label.new()
		tier.name="Tier"
		layout.add_child(tier)
		track=ProgressBar.new()
		track.name="RushTrack"
		track.show_percentage=false
		layout.add_child(track)
	else:
		layout.get_node("Mark").hide()
		layout.get_node("Brand").hide()
		tier=layout.get_node("Tier")
		track=layout.get_node("Track")
	band(layout.get_node("Lives"),0,.15,144,207)
	band(tier,.31,.69,144,207)
	tier.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	tier.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tier.add_theme_font_size_override("font_size",36)
	var count:Label=layout.get_node("Info" if rush else "Count")
	band(count,.69,1,144,207)
	count.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	count.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	count.add_theme_font_size_override("font_size",32)
	band(track,0,1,220,238)
	var advice_labels:Array[Label]=[]
	for key in (["Instruction","ActiveEffects"] if rush else ["Tutorial","SaveNotice"]):
		var label:Label=layout.get_node(key)
		advice_labels.append(label)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size",34)
	var reserve_advice:=func():
		var label:=advice_labels[0]
		var line:=ceili(label.get_theme_font("font").get_height(label.get_theme_font_size("font_size")))
		var bottom:=248+maxi(97,2*line+label.get_theme_constant("line_spacing"))
		for advice in advice_labels: band(advice,0,1,248,bottom)
		band(layout.get_node("MovementNotice"),0,1,248,bottom)
		board.offset_top=bottom+13
	layout.theme_changed.connect(reserve_advice)
	reserve_advice.call()
	board.offset_bottom=-254

static func tr_key(node:Control,key:String) -> String:
	return node.tr({"back":"Back","restart":"Restart","settings":"Settings"}[key])
