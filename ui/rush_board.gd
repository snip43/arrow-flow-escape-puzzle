extends "res://ui/board.gd"

const Attempt := preload("res://game/rush_attempt.gd")
var attempt: Attempt
const RED := Color("#ff625f")

func spacing() -> float:
	return minf(size.x / (model.size.x + 2.1), size.y / (model.size.y + 2.1))

func handle_pointer(event: InputEvent) -> void:
	if not is_visible_in_tree() or attempt == null or attempt.paused: return
	locked = attempt.state != attempt.State.ACTIVE
	super.handle_pointer(event)

func paint(segments: PackedVector2Array, radius: float, color: Color) -> void:
	var r := spacing() * radius
	for i in range(0, segments.size(), 2):
		var a := center(segments[i])
		var b := center(segments[i+1])
		draw_line(a,b,color,2*r,true)
		draw_circle(a,r,color,true,-1,true)
		draw_circle(b,r,color,true,-1,true)

func _draw() -> void:
	if attempt == null or attempt.patrol == null: return
	var track = attempt.patrol
	var line := PackedVector2Array()
	for i in 161:
		line.append(center(track.point(track.perimeter*i/160.0)))
	draw_polyline(line,Color("#41525d"),maxf(2,spacing()*0.032),true)
	for x in model.size.x:
		for y in model.size.y:
			draw_circle(center(Vector2(x,y)), spacing()*0.027,get_theme_color("dot","Flow"),true,-1,true)
	for id in model.ids():
		var path := PackedVector2Array(model.path_for(id))
		if attempt.moving == id: path = attempt.motion.section(attempt.distance)
		var axis := (path[-1]-path[-2]).normalized()
		paint(track.strokes(path,axis),track.PLAYER_RADIUS, RED if attempt.flash == id else get_theme_color("mint","Flow"))
	paint(track.shape(float(attempt.tick)/attempt.HZ),track.radius,RED)
	if track.companion != null:
		paint(track.companion.shape(float(attempt.tick)/attempt.HZ),track.companion.radius,RED)
