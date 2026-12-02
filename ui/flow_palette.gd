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
	if not light:
		for key in {"track":"41525d","patrol":"ff625f","ghost":"ad9bff"}:
			result.set_color(key,"Flow",Color({"track":"41525d","patrol":"ff625f","ghost":"ad9bff"}[key]))
		return result
	for key in LIGHT: result.set_color(key,"Flow",Color(LIGHT[key]))
	result.set_color("font_color","Caption",Color(LIGHT.muted))
	result.set_color("font_color","Wordmark",Color(LIGHT.accent))
	result.set_color("font_color","Label",Color(LIGHT.paper))
	for state in ["font_color","font_hover_color","font_focus_color","font_pressed_color","font_hover_pressed_color"]:
		result.set_color(state,"Button",Color(LIGHT.paper))
		result.set_color(state,"Primary",Color.WHITE)
	result.set_color("font_disabled_color","Button",Color("4f6265"))
	for type in ["Button","Primary"]:
		for state in ["normal","pressed","hover","disabled"]:
			var style:StyleBoxFlat = result.get_stylebox(state,type).duplicate()
			if type == "Primary": style.bg_color = Color("00604e" if state == "normal" else "004b3c")
			else: style.bg_color = Color("dce8e3" if state == "normal" else "cbdad5")
			result.set_stylebox(state,type,style)
		var focus:StyleBoxFlat = result.get_stylebox("focus",type).duplicate()
		focus.border_color = Color(LIGHT.gold)
		result.set_stylebox("focus",type,focus)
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
