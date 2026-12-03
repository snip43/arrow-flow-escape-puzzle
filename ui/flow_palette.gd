extends RefCounted

const Base := preload("res://ui/gameplay_theme.tres")
const LIGHT := {"bg":"f3f6f3","paper":"142c31","muted":"3d565c","mint":"00604e","accent":"117463","coral":"b33737","dot":"afc4be","gold":"855400","track":"708b85","patrol":"bb2633","ghost":"6245ad"}

static func create(mode:String) -> Theme:
	var light := mode == "light" or (mode == "system" and DisplayServer.is_dark_mode_supported() and not DisplayServer.is_dark_mode())
	var result:Theme = Base.duplicate(true)
	if TranslationServer.get_locale().begins_with("zh"):
		var families := OS.get_system_fonts()
		for family in ["Noto Sans CJK SC","Microsoft YaHei","Noto Sans SC","PingFang SC","Droid Sans Fallback"]:
			if family in families:
				var cjk := SystemFont.new()
				cjk.font_names = PackedStringArray([family])
				result.default_font = cjk
				break
	preload("res://ui/neon/neon.gd").style(result,light)
	return result

static func apply(root:Control, palette:Theme) -> void:
	root.theme = palette
	var bg := palette.get_color("bg","Flow")
	RenderingServer.set_default_clear_color(bg)
	for node in root.find_children("*","Control",true,false):
		if node.theme != null: node.theme = palette
		if node is ColorRect:
			node.color = Color(bg,node.color.a)
		if node.has_method("queue_redraw"): node.queue_redraw()
