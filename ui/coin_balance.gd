extends Label

const Coin:=preload("res://ui/neon/glyphs/coin.svg")
const Art:=preload("res://ui/neon/neon.gd")
var previous:=-1
var flash:Tween
var content_rect:=Rect2()

func set_balance(value:int) -> void:
	if previous>=0 and previous!=value and is_visible_in_tree():
		if flash: flash.kill()
		self_modulate=Color(1,.82,.52)
		flash=create_tween()
		flash.tween_property(self,"self_modulate",Color.WHITE,.20)
	previous=value
	tooltip_text=tr("Balance · %d") % value
	queue_redraw()

func _draw() -> void:
	if previous<0 or size.x<80: return
	var light:=get_theme_color("bg","Flow").get_luminance()>.5
	var font:=get_theme_font("font")
	var amount:=str(previous)
	var px:=get_theme_font_size("font_size")
	var icon:=52 if amount.length()<7 else 42
	var gap:=8
	var pad:=11
	var width:=font.get_string_size(amount,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	while px>14 and width+icon+gap+2*pad>size.x:
		px-=1
		width=font.get_string_size(amount,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var w:=width+icon+gap+2*pad
	var cy:=size.y*.5
	content_rect=Rect2(size.x-w,cy-37,w,74)
	var style:=Art.box(Color("fff6dc" if light else "302942"),Color("e4ad38" if light else "946d32"),37)
	draw_style_box(style,content_rect)
	draw_texture_rect(Coin,Rect2(content_rect.position.x+pad,cy-icon*.5,icon,icon),false)
	var baseline:=cy+(font.get_ascent(px)-font.get_descent(px))*.5
	draw_string(font,Vector2(size.x-pad-width,baseline),amount,HORIZONTAL_ALIGNMENT_LEFT,-1,px,get_theme_color("gold","Flow"))
