extends Node

const Words:=preload("res://ui/interface_language.gd")
const Palette:=preload("res://ui/flow_palette.gd")
static var complete:=false
var glyphs:=PackedInt32Array()
var cursor:=0
var handle:=RID()

func _ready() -> void:
	set_process(false)
	if complete: return
	RenderingServer.frame_post_draw.connect(func(): set_process(true),CONNECT_ONE_SHOT)

func _process(_delta:float) -> void:
	if complete:
		set_process(false)
		return
	if get_parent().suspended or get_parent().unfocused: return
	if not handle.is_valid():
		var font:=Palette.chinese_font()
		if font==null:
			complete=true
			return
		Palette.for_script(false,true)
		Palette.for_script(true,true)
		handle=font.get_rids()[0]
		var chars:={}
		for pair in Words.MESSAGES.values(): collect(pair[1],chars)
		for key in Words.BoosterText.STRINGS: collect(Words.BoosterText.label(key,"zh_CN"),chars)
		glyphs=PackedInt32Array(chars.keys())
	var server:=TextServerManager.get_primary_interface()
	var started:=Time.get_ticks_usec()
	while cursor<glyphs.size() and Time.get_ticks_usec()-started<700:
		var glyph:=server.font_get_glyph_index(handle,40,glyphs[cursor],0)
		if glyph: server.font_render_glyph(handle,Vector2i(40,0),glyph)
		cursor+=1
	complete=cursor==glyphs.size()

func collect(value:String,chars:Dictionary) -> void:
	for code in value.to_utf32_buffer().to_int32_array():
		if code>=0x3000: chars[code]=true
