extends Control

signal tapped(id: String)
signal gesture_cancelled

const Tap := preload("res://game/tap_tracker.gd")
const Model := preload("res://game/board_model.gd")
var model: Model
var tap := Tap.new()
var locked := false
var exiting := ""
var flights := {}

const Motion := preload("res://game/arrow_motion.gd")
const HIT_RADIUS := 0.38
const SLOP := 0.24
var motion: Motion
var distance := 0.0
var erasing := ""
var opacity := 1.0
var clip := Control.new()
var ink := Node2D.new()
var zoom_factor := 1.0
var pan := Vector2.ZERO
var contacts := {}
var transforming := false
var first_press := Vector2.ZERO

func _ready() -> void:
	clip_contents = true
	resized.connect(clamp_view)
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.clip_contents = true
	add_child(clip)
	clip.add_child(ink)
	ink.draw.connect(draw_arrows)

var hinted := ""
var flashed := ""
var feedback: Tween

func spacing() -> float:
	return zoom_factor * minf(size.x / (model.size.x + 0.6), size.y / (model.size.y + 0.6))

func center(cell: Vector2) -> Vector2:
	return size * 0.5 + pan + (cell + Vector2.ONE * 0.5 - Vector2(model.size) * 0.5) * spacing()

func clamp_view() -> void:
	var limit := size * (zoom_factor - 1.0) * 0.5
	pan = pan.clamp(-limit, limit)
	queue_redraw()

func clear_contacts() -> void:
	contacts.clear()
	transforming = false
	tap.clear()

func reset_view() -> bool:
	var changed := zoom_factor != 1.0
	clear_contacts()
	zoom_factor = 1.0
	pan = Vector2.ZERO
	queue_redraw()
	return changed

func track_view(event: InputEvent) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION: return false
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if not locked and Rect2(Vector2.ZERO,size).has_point(event.position):
				contacts[event.index] = event.position
				if contacts.size() == 1: first_press = event.position
				if contacts.size() == 2:
					transforming = true
					tap.clear()
					gesture_cancelled.emit()
			return transforming
		var handled := transforming
		contacts.erase(event.index)
		if contacts.is_empty(): transforming = false
		return handled
	if not event is InputEventScreenDrag or not contacts.has(event.index): return false
	var previous: Vector2 = contacts[event.index]
	contacts[event.index] = event.position
	if contacts.size() == 2:
		var ids := contacts.keys()
		var other: Vector2 = contacts[ids[1] if ids[0] == event.index else ids[0]]
		var separation := previous.distance_to(other)
		if separation >= 2.0:
			var before := (previous + other - size) * 0.5
			var after: Vector2 = (event.position + other - size) * 0.5
			var next_zoom := clampf(zoom_factor * event.position.distance_to(other) / separation, 1.0, 3.0)
			pan = after - (before - pan) * (next_zoom / zoom_factor)
			zoom_factor = next_zoom
	elif contacts.size() == 1 and zoom_factor > 1.0:
		if not transforming and first_press.distance_to(event.position) > minf(18.0, spacing()*SLOP):
			transforming = true
			tap.clear()
			gesture_cancelled.emit()
		if transforming: pan += event.position - previous
	if transforming: clamp_view()
	return transforming

func hit(pos: Vector2) -> String:
	var best := INF
	var winner := ""
	for id in model.ids():
		var path := model.path_for(id)
		var distance := INF
		for i in range(1, path.size()):
			var closest := Geometry2D.get_closest_point_to_segment(pos, center(path[i-1]), center(path[i]))
			distance = minf(distance, pos.distance_to(closest))
		if distance > spacing() * HIT_RADIUS:
			continue
		if is_equal_approx(distance, best):
			winner = ""
		elif distance < best:
			best = distance
			winner = id
	return winner

func _input(event: InputEvent) -> void:
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		handle_pointer(make_input_local(event))

func handle_pointer(event: InputEvent) -> void:
	if model == null or not is_visible_in_tree():
		return
	if track_view(event): return
	if tap.feed(event, spacing() * SLOP, not locked and Rect2(Vector2.ZERO, size).has_point(event.position)) and not locked:
		var id := hit(event.position)
		if id != "" and hit(tap.start) == id:
			tapped.emit(id)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_VISIBILITY_CHANGED] and tap:
		clear_contacts()

func reset_visuals(reset_input := true) -> void:
	if feedback:
		feedback.kill()
	if reset_input:
		tap.clear()
	locked = false
	exiting = ""
	erasing = ""
	opacity = 1.0
	motion = null
	distance = 0.0
	flashed = ""
	queue_redraw()

func reject(id: String) -> void:
	if feedback:
		feedback.kill()
	flashed = id
	queue_redraw()
	feedback = create_tween()
	feedback.tween_interval(0.22)
	feedback.tween_callback(func(): flashed = ""; queue_redraw())

func advance(value: float) -> void:
	distance = value
	queue_redraw()

func fade_arrow(value: float) -> void:
	opacity=value
	queue_redraw()

func _draw() -> void:
	if model == null:
		return
	var s := spacing()
	var field := Rect2(center(Vector2i.ZERO) - Vector2.ONE * s * 0.5, Vector2(model.size) * s)
	var dot := get_theme_color("dot","Flow")
	for x in model.size.x:
		for y in model.size.y:
			draw_circle(center(Vector2i(x,y)), s * 0.028, dot, true, -1, true)
	clip.position = field.position
	clip.size = field.size
	ink.position = -field.position
	ink.queue_redraw()

func draw_arrows() -> void:
	var s := spacing()
	for id in model.ids():
		var path := PackedVector2Array(model.path_for(id))
		if flights.has(id):
			path = flights[id].motion.section(flights[id].distance)
		elif exiting == id:
			path = motion.section(distance)
		var color := get_theme_color("coral" if flashed == id else "mint","Flow")
		var stroke := s * (0.165 if flashed == id else 0.138)
		if id == hinted:
			color = get_theme_color("gold","Flow")
			stroke = s * 0.21
			ink.draw_arc(center(path[0]),s*0.21,0,TAU,32,color,s*0.055,true)
		if id==erasing: color.a*=opacity
		var head := center(path[-1])
		var axis := (head - center(path[-2])).normalized()
		var side := axis.orthogonal()
		for i in range(path.size()-1):
			var point := center(path[i])
			var end := center(path[i+1])
			ink.draw_line(point, end, color, stroke, true)
			ink.draw_circle(point, stroke * 0.5, color, true, -1, true)
		var geometry:=preload("res://game/perimeter_patrol.gd")
		var base:=head-axis*s*geometry.FIN
		for sign_value in [-1.0,1.0]:
			ink.draw_line(base+side*s*geometry.WING*sign_value,head,color,stroke,true)
		ink.draw_circle(head,stroke*.5,color,true,-1,true)
