extends RefCounted

const Base := preload("res://ui/gameplay_theme.tres")
const LIGHT := {"bg":"f3f6f3","paper":"142c31","muted":"3d565c","mint":"00604e","accent":"117463","coral":"b33737","dot":"afc4be","gold":"855400","track":"708b85","patrol":"bb2633","ghost":"6245ad"}

static var palettes := {}
static var chinese: SystemFont
static var font_checked := false

static func chinese_font() -> SystemFont:
	if not font_checked:
		font_checked = true
		var families := OS.get_system_fonts()
		for family in ["Noto Sans CJK SC","Microsoft YaHei","Noto Sans SC","PingFang SC","Droid Sans Fallback"]:
			if family in families:
				chinese = SystemFont.new()
				chinese.font_names = PackedStringArray([family])
				break
	return chinese

static func create(mode:String) -> Theme:
	var light := mode == "light" or (mode == "system" and DisplayServer.is_dark_mode_supported() and not DisplayServer.is_dark_mode())
	return for_script(light,TranslationServer.get_locale().begins_with("zh"))

static func for_script(light:bool,cjk:bool) -> Theme:
	var key := int(light) + 2 * int(cjk)
	if not palettes.has(key):
		var result:Theme = Base.duplicate(true)
		if cjk and chinese_font() != null:
			result.default_font = chinese
		preload("res://ui/neon/neon.gd").style(result,light)
		palettes[key] = result
	return palettes[key]

static func apply(root:Control, palette:Theme) -> void:
	if root.theme != palette: root.theme = palette
	var bg := palette.get_color("bg","Flow")
	RenderingServer.set_default_clear_color(bg)
	for node in root.find_children("*","Control",true,false):
		if node.theme != null and node.theme != palette: node.theme = palette
		if node is ColorRect:
			node.color = Color(bg,node.color.a)
