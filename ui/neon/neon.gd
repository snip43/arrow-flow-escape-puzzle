extends RefCounted

const DARK := {"bg":"040a1b","surface":"101d35","raised":"162542","paper":"f3f8ff","muted":"b5c5db","track":"283d65","mint":"8df8f6","accent":"22e6f5","gold":"ffc64b","dot":"254565","patrol":"ff496d","coral":"ff607f","ghost":"ee58f5"}
const LIGHT := {"bg":"f4f7ff","surface":"ffffff","raised":"e8edfc","paper":"102042","muted":"42577d","track":"879ec7","mint":"087c92","accent":"007e9b","gold":"a86600","dot":"b9c7dc","patrol":"c62248","coral":"c62248","ghost":"9f219f"}
const DARK_BG := preload("res://ui/neon/assets/backgrounds/dark.png")
const LIGHT_BG := preload("res://ui/neon/assets/backgrounds/light.png")
const LOGO := preload("res://ui/neon/assets/branding/logo.png")
const EMBLEM := preload("res://ui/neon/assets/branding/app_icon_512.png")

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

static func style(palette:Theme,light:bool) -> void:
	var tokens:Dictionary=LIGHT if light else DARK
	for key in tokens: palette.set_color(key,"Flow",Color(tokens[key]))
	var accent:=Color(tokens.accent)
	var text:=Color(tokens.paper)
	var surface:=Color(tokens.surface)
	for type in ["Button","Primary","RushCard","Quiet","Nav"]:
		if type!="Button": palette.set_type_variation(type,"Button")
		var edge:=Color(tokens.ghost) if type=="RushCard" else accent
		var full:bool=type=="Primary"
		var quiet:bool=type in ["Quiet","Nav"]
		var fill:=edge if full else surface.lerp(edge,0.10 if quiet else 0.15)
		for state in ["normal","hover","pressed","disabled"]:
			var face:=fill
			if state=="hover": face=fill.lerp(edge.lightened(0.35),0.22)
			if state=="pressed": face=fill.lerp(edge,0.45).darkened(0.12)
			if state=="disabled": face=Color(tokens.raised)
			var rim:=edge if not quiet else surface.lerp(edge,0.35)
			palette.set_stylebox(state,type,box(face,rim if state!="disabled" else Color(tokens.track),32,not quiet and state!="disabled"))
		var focus:=box(Color.TRANSPARENT,Color(tokens.gold),32)
		focus.draw_center=false
		focus.set_border_width_all(4)
		palette.set_stylebox("focus",type,focus)
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:
			palette.set_color(state,type,(Color.WHITE if light else Color("031923")) if full else text)
		palette.set_color("font_disabled_color",type,Color(tokens.muted))
	for type in ["Label","Caption","Wordmark"]:
		palette.set_color("font_color",type,Color(tokens.muted) if type=="Caption" else text)
	palette.set_stylebox("panel","PanelContainer",box(surface,Color(tokens.track),30))
	palette.set_stylebox("background","ProgressBar",box(Color(tokens.raised),Color(tokens.track),12))
	palette.set_stylebox("fill","ProgressBar",box(accent,accent,12))

static func image(parent:Control,id:String,texture:Texture2D) -> TextureRect:
	var pic:=TextureRect.new()
	pic.name=id
	pic.texture=texture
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

