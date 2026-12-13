extends RefCounted

const DARK := {"bg":"040a1b","surface":"101d35","raised":"162542","paper":"f3f8ff","muted":"b5c5db","track":"283d65","mint":"8df8f6","accent":"22e6f5","gold":"ffc64b","dot":"254565","patrol":"ff496d","coral":"ff607f","ghost":"ee58f5"}
const LIGHT := {"bg":"ffffff","surface":"ffffff","raised":"eef1f5","paper":"101e32","muted":"41536a","track":"8593a3","mint":"00786f","accent":"00786f","gold":"925600","dot":"b5c3cd","patrol":"ca281e","coral":"c33b1e","ghost":"7927b9"}
const DARK_BG := preload("res://ui/neon/assets/backgrounds/dark.png")
const LOGO := preload("res://ui/neon/assets/branding/logo.png")
const EMBLEM := preload("res://ui/neon/assets/branding/app_icon_512.png")

const GLASS:=preload("res://ui/neon/surfaces/glass.svg")
const PEARL:=preload("res://ui/neon/surfaces/pearl.svg")
const ACTION:=preload("res://ui/neon/surfaces/action.svg")
const EMBER:=preload("res://ui/neon/surfaces/ember.svg")
const RUBY:=preload("res://ui/neon/surfaces/ruby.svg")
const LAGOON:=preload("res://ui/neon/surfaces/lagoon.svg")
const BUTTONS:=["Button","Primary","RushCard","Quiet","Nav","Ember","ClassicCard","TimedCard","ReverseCard"]
static var keyboard_focus:=false

static func skin_box(skin:Texture2D,tint:Color) -> StyleBoxTexture:
	var face:=StyleBoxTexture.new()
	face.texture=skin
	face.modulate_color=tint
	for side in [SIDE_TOP,SIDE_BOTTOM,SIDE_LEFT,SIDE_RIGHT]:
		face.set_texture_margin(side,31)
		face.set_content_margin(side,12)
	return face

static func set_keyboard_focus(palette:Theme,enabled:bool) -> void:
	keyboard_focus=enabled
	var ring:=box(Color.TRANSPARENT,palette.get_color("accent","Flow"),23)
	ring.draw_center=false
	ring.set_border_width_all(4)
	for type in BUTTONS:
		palette.set_stylebox("focus",type,ring if enabled else StyleBoxEmpty.new())

const NAV_HEIGHT:=150
const BACK_SIZE:=124

static func top_back(btn:Button) -> void:
	back_icon(btn)
	btn.custom_minimum_size=Vector2(BACK_SIZE,BACK_SIZE)
	btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	btn.size=btn.custom_minimum_size

static func centered_caption(button:Button,texture:Texture2D) -> Label:
	var center:=CenterContainer.new()
	button.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var row:=HBoxContainer.new()
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",12)
	center.add_child(row)
	var symbol:=image(row,"Symbol",texture)
	symbol.custom_minimum_size=Vector2(44,44)
	var caption:=Label.new()
	caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override("font_size",button.get_theme_font_size("font_size"))
	row.add_child(caption)
	return caption

static func back_icon(btn:Button) -> void:
	btn.text=""
	btn.tooltip_text="Back"
	btn.icon=glyph("back")
	btn.expand_icon=true
	btn.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_constant_override("icon_max_width",55)
	btn.theme_type_variation=&"Quiet"

static func reveal(node:Control) -> void:
	node.modulate.a=.52
	node.create_tween().tween_property(node,"modulate:a",1.0,.16)

static func box(fill:Color, edge:Color, radius:int, glow:=false) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=fill
	style.border_color=edge
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.corner_detail=10
	style.content_margin_left=12
	style.content_margin_right=12
	if glow:
		style.shadow_color=Color(edge,0.30)
		style.shadow_size=8
	return style

static func white_face(kind:String,state:String) -> StyleBoxFlat:
	var color:=Color(LIGHT.coral if kind in ["RushCard","Ember"] else LIGHT.accent)
	var action:=kind in ["Primary","Ember"]
	var edge:=color if action or kind in ["ClassicCard","RushCard"] else Color("8294a8")
	var fill:=color if action else Color.WHITE
	if state=="disabled":
		fill=Color("edf0f4")
		edge=Color("bfccd7")
	elif state in ["pressed","hover_pressed","hover"]:
		fill=fill.darkened(.12) if action else Color("e7f5f4")
	var face:=box(fill,edge,27)
	face.shadow_color=Color("10274b19")
	face.shadow_offset=Vector2(0,4)
	face.shadow_size=7
	face.border_width_bottom=5 if state!="pressed" else 2
	return face

static func style(palette:Theme,light:bool) -> void:
	var tokens:Dictionary=LIGHT if light else DARK
	for key in tokens: palette.set_color(key,"Flow",Color(tokens[key]))
	var accent:=Color(tokens.accent)
	var text:=Color(tokens.paper)
	var surface:=Color(tokens.surface)
	for type in BUTTONS:
		if type!="Button": palette.set_type_variation(type,"Button")
		var primary:bool=type in ["Primary","Ember"]
		var skin:Texture2D=PEARL if light else GLASS
		if primary: skin=ACTION if type=="Primary" else EMBER
		var tint:Color=Color.WHITE
		if type=="RushCard": skin=RUBY
		if type=="ClassicCard": skin=LAGOON
		if type in ["ClassicCard","RushCard"] and light: skin=PEARL
		if type=="RushCard" and light: tint=Color("ffe1d4")
		if type=="ClassicCard" and light: tint=Color("cdfff7")
		if type=="Quiet" or type=="Nav": tint=Color("d6e0ef")
		for state in ["normal","hover","pressed","disabled","hover_pressed"]:
			var tone:=tint
			if state=="hover": tone=tint.lightened(.14)
			if state in ["pressed","hover_pressed"]: tone=tint.darkened(.19)
			if state=="disabled": tone=Color("c2c9d7") if light else Color("96a2b5")
			palette.set_stylebox(state,type,white_face(type,state) if light else skin_box((PEARL if light else GLASS) if state=="disabled" else skin,tone))
		for state in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
			palette.set_color(state,type,(Color.WHITE if light else Color("0a2638")) if primary else text)
		palette.set_color("font_disabled_color",type,Color(tokens.muted))
		if light: palette.set_color("icon_disabled_color",type,Color("4d6580"))
		var icon_tint:=Color("345479") if light or primary else Color.WHITE
		for key in ["icon_normal_color","icon_pressed_color","icon_hover_color","icon_focus_color"]:
			palette.set_color(key,type,icon_tint)
	set_keyboard_focus(palette,keyboard_focus)
	for state in ["grabber","grabber_highlight","grabber_pressed"]:
		var thumb:=box(Color(tokens.track),Color(tokens.track),4)
		thumb.content_margin_left=4
		thumb.content_margin_right=4
		palette.set_stylebox(state,"VScrollBar",thumb)
	var rail:=box(surface,surface,4)
	rail.content_margin_left=4
	rail.content_margin_right=4
	palette.set_stylebox("scroll","VScrollBar",rail)
	for type in ["Label","Caption","Wordmark"]:
		palette.set_color("font_color",type,Color(tokens.muted) if type=="Caption" else text)
	var panel:=box(surface,Color(tokens.track),26,true)
	for side in [SIDE_TOP,SIDE_BOTTOM,SIDE_LEFT,SIDE_RIGHT]: panel.set_content_margin(side,22)
	palette.set_stylebox("panel","PanelContainer",panel)
	palette.set_stylebox("background","ProgressBar",box(Color(tokens.raised),Color(tokens.track),12))
	palette.set_stylebox("fill","ProgressBar",box(accent,accent,12))

static func backdrop(host:Control) -> void:
	var plane:=image(host,"Atmosphere",DARK_BG)
	host.move_child(plane,0)
	plane.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	place(plane,Rect2(-.12,-.12,1.24,1.24))
	var update:=func():
		plane.visible=host.get_theme_color("bg","Flow").get_luminance()<=.5
	host.theme_changed.connect(update)
	host.visibility_changed.connect(update)
	update.call()

static func image(parent:Control,id:String,texture:Texture2D) -> TextureRect:
	var pic:=TextureRect.new()
	pic.name=id
	pic.texture=texture
	if texture==LOGO or texture==EMBLEM:
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://ui/neon/art_edge.gdshader")
		mat.set_shader_parameter("wordmark",texture==LOGO)
		pic.material=mat
		if texture==LOGO:
			var update:=func(): mat.set_shader_parameter("daylight",parent.get_theme_color("bg","Flow").get_luminance()>.5)
			parent.theme_changed.connect(update)
			update.call()
	pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(pic)
	return pic

static func place(control:Control,rect:Rect2,inset:=0) -> void:
	control.anchor_left=rect.position.x
	control.anchor_top=rect.position.y
	control.anchor_right=rect.end.x
	control.anchor_bottom=rect.end.y
	control.offset_left=inset
	control.offset_top=inset
	control.offset_right=-inset
	control.offset_bottom=-inset

static func glyph(key:String) -> Texture2D:
	return load("res://ui/neon/glyphs/%s.svg" % key)

static func booster(key:String) -> Texture2D:
	return load("res://ui/neon/assets/boosters/%s.png" % key)

