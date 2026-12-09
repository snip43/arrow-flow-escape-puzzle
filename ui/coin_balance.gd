extends Label

var previous := -1
var flash:Tween

func set_balance(value: int) -> void:
	if previous >= 0 and previous != value and is_visible_in_tree():
		if flash: flash.kill()
		self_modulate = Color(1,.82,.52)
		flash = create_tween()
		flash.tween_property(self,"self_modulate",Color.WHITE,.20)
	previous=value
	text = str(value)
	tooltip_text = tr("Balance · %d") % value
	queue_redraw()

func _draw() -> void:
	var font := get_theme_font("font")
	var width := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,get_theme_font_size("font_size")).x
	var point := Vector2(size.x-width-28,size.y/2)
	draw_texture_rect(preload("res://ui/neon/glyphs/coin.svg"),Rect2(point-Vector2(19,19),Vector2(38,38)),false)
