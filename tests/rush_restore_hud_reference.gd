extends SceneTree

# QA-only reference for reading the effect caption on the 720x1280 acceptance AVD.
# Rows 1–10 are the visible Pulse countdown. Row 11 is the Reverse caption.
func _initialize() -> void:
	render.call_deferred()

func render() -> void:
	root.size = Vector2i(720,1280)
	var theme := preload("res://ui/gameplay_theme.tres")
	for index in range(11):
		var label := Label.new()
		label.theme = theme
		label.add_theme_font_size_override("font_size", 40)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position = Vector2(0, index * 120)
		label.size = Vector2(1080,120)
		var seconds := index + 1
		if seconds == 11:
			label.text = "↶  Обратное направление"
		elif seconds == 1:
			label.text = "Патрули возвращаются · 1 с"
		else:
			label.text = "Импульс · %d с" % seconds
		root.add_child(label)
	await process_frame
	await RenderingServer.frame_post_draw
	var pixels := root.get_texture().get_image()
	var target := OS.get_cmdline_user_args()
	if pixels.get_size() != Vector2i(720,1280) or target.size() != 1:
		quit(1)
		return
	quit(0 if pixels.get_region(Rect2i(90,0,540,880)).save_png(target[0]) == OK else 1)
