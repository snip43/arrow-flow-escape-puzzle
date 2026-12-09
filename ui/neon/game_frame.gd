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
	var brand:=Neon.image(layout,"GameLogo",Neon.LOGO)
	band(brand,.29,.71,0,84)
	var settings:Button=layout.get_node("HeaderSettings")
	settings.icon=Neon.glyph("settings")
	settings.text=""
	settings.expand_icon=true
	settings.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	settings.add_theme_constant_override("icon_max_width",55)
	settings.flat=false
	band(settings,.55,.68,0,98)
	var wallet:Label
	if rush:
		wallet=layout.get_node("RushWallet")
		var footer:HBoxContainer=layout.get_node("Footer")
		band(footer,0,.31,0,138)
		footer.add_theme_constant_override("separation",5)
		footer.get_node("Settings").hide()
		for key in ["Back","Restart"]:
			var nav:Button=footer.get_node(key)
			nav.text=""
			nav.tooltip_text=key
			nav.icon=Neon.glyph("back" if key=="Back" else "restart")
			nav.expand_icon=true
			nav.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
			nav.add_theme_constant_override("icon_max_width",52)
		var track:=ProgressBar.new()
		track.name="RushTrack"
		track.show_percentage=false
		layout.add_child(track)
		band(track,.03,.62,272,280)
		band(brand,.32,.57,0,90)
		band(settings,.58,.705,0,138)
		band(layout.get_node("Heading"),0,.29,145,214)
		layout.get_node("Heading").add_theme_font_size_override("font_size",51)
		band(layout.get_node("Info"),0,.67,217,276)
		layout.get_node("Info").add_theme_font_size_override("font_size",34)
		band(layout.get_node("Lives"),.30,.63,148,209)
		layout.get_node("Lives").horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
		layout.get_node("Lives").add_theme_font_size_override("font_size",32)
		band(layout.get_node("Boosters"),.66,1,145,279)
		for key in ["Instruction", "ActiveEffects"]:
			var label: Label = layout.get_node(key)
			label.add_theme_font_size_override("font_size", 38)
			band(label, 0, 1, 281, 360)
	else:
		var back:Button=layout.get_node("Back")
		Neon.back_icon(back)
		band(back,0,.14,0,98)
		band(brand,.18,.54,0,92)
		layout.get_node("Mark").hide()
		layout.get_node("Brand").hide()
		wallet=layout.get_node("Wallet")
		band(layout.get_node("SaveNotice"),0,1,100,173)
		band(layout.get_node("Level"),0,.66,92,166)
		layout.get_node("Level").add_theme_font_size_override("font_size",50)
		band(layout.get_node("Tier"),.65,1,100,172)
		band(layout.get_node("Lives"),0,.38,174,238)
		band(layout.get_node("Track"),.40,.67,200,218)
		band(layout.get_node("Count"),.68,1,174,239)
		band(layout.get_node("Tutorial"),0,1,238,308)
		layout.get_node("Tutorial").add_theme_font_size_override("font_size",29)
	band(wallet,.71,1,4,86)
	wallet.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	wallet.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

