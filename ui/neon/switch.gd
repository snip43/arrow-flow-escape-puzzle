extends Button
var position_ratio:=0.0
var slide:Tween

func set_value(enabled:bool) -> void:
	if slide: slide.kill()
	var end:=1.0 if enabled else 0.0
	if is_visible_in_tree():
		slide=create_tween()
		slide.tween_method(move_thumb,position_ratio,end,.17)
	else: move_thumb(end)

func move_thumb(value:float) -> void:
	position_ratio=value
	queue_redraw()

func _draw() -> void:
	var track:=Rect2(Vector2(size.x*.13,size.y*.31),Vector2(size.x*.74,size.y*.38))
	var r:=track.size.y*.5
	var left:=Vector2(track.position.x+r,size.y*.5)
	var right:=Vector2(track.end.x-r,size.y*.5)
	var tone:=get_theme_color("track","Flow").lerp(get_theme_color("accent","Flow"),position_ratio)
	draw_line(left,right,tone,2*r,true)
	draw_circle(left,r,tone)
	draw_circle(right,r,tone)
	draw_circle(left.lerp(right,position_ratio),r*.79,get_theme_color("paper","Flow"))
