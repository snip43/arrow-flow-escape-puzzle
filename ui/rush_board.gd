extends "res://ui/board.gd"

const Attempt := preload("res://game/rush_attempt.gd")
var attempt: Attempt

func spacing() -> float:
	return zoom_factor * minf(size.x / (model.size.x + 2.1), size.y / (model.size.y + 2.1))

func handle_pointer(event: InputEvent) -> void:
	if not is_visible_in_tree() or attempt == null or attempt.paused: return
	locked = attempt.state not in [attempt.State.ACTIVE,attempt.State.MOVING]
	super.handle_pointer(event)
	if tap.cancelled: gesture_cancelled.emit()

const Strokes:=preload("res://ui/rush_strokes.gd")
var stationary:=MeshInstance2D.new()
var mobile:=MeshInstance2D.new()
var static_key:=[]
var moving_key:=[]
var scale_px:=0.0
var origin_px:=Vector2.ZERO

func _ready() -> void:
	super._ready()
	clip.hide()
	var shader:=Shader.new()
	shader.code="shader_type canvas_item; void fragment(){float d=length(UV); float w=max(fwidth(d),0.001); COLOR.a *= 1.0-smoothstep(1.0-0.5*w,1.0+0.5*w,d);}"
	var brush:=ShaderMaterial.new()
	brush.shader=shader
	for layer in [stationary,mobile]:
		layer.material=brush
		add_child(layer)

func paint(batch:Strokes,segments:PackedVector2Array,r:float,tint:Color) -> void:
	for i in range(0,segments.size(),2):
		batch.line(origin_px+segments[i]*scale_px,origin_px+segments[i+1]*scale_px,r*scale_px,tint)

func _draw() -> void:
	if attempt==null or attempt.patrol==null:return
	var track=attempt.patrol
	var red := get_theme_color("patrol","Flow") if has_theme_color("patrol","Flow") else Color("#ff625f")
	scale_px=spacing()
	origin_px=center(Vector2.ZERO)
	var stationary_state:=[attempt.generation,size,origin_px,scale_px,model.ids().size(),attempt.flights.keys(),attempt.flash,attempt.hint_id]
	if stationary_state!=static_key:
		static_key=stationary_state
		var batch:=Strokes.new()
		var r:=maxf(2,scale_px*.032)*.5
		var previous:=origin_px+Vector2(track.point(0))*scale_px
		for i in range(1,161):
			var point:=origin_px+Vector2(track.point(i*track.perimeter/160))*scale_px
			batch.line(previous,point,r,get_theme_color("track","Flow") if has_theme_color("track","Flow") else Color("#41525d"))
			previous=point
		var tint:=get_theme_color("dot","Flow")
		for x in model.size.x:
			for y in model.size.y:
				batch.dot(origin_px+Vector2(x,y)*scale_px,scale_px*.027,tint)
		for id in model.ids():
			if attempt.flights.has(id):continue
			var path:=PackedVector2Array(model.path_for(id))
			var direction:Vector2=(path[-1]-path[-2]).normalized()
			var arrow_color:=get_theme_color("gold","Flow") if attempt.hint_id==id else get_theme_color("mint","Flow")
			paint(batch,track.strokes(path,direction),track.PLAYER_RADIUS,red if attempt.flash==id else arrow_color)
		stationary.mesh=batch.mesh()
	var dynamic_state:=[attempt.generation,size,origin_px,scale_px,attempt.flights.keys(),attempt.distance,attempt.phase_time(),track.reversed,attempt.pulse_ticks>0,attempt.ghost_flight]
	if dynamic_state!=moving_key:
		moving_key=dynamic_state
		var batch:=Strokes.new()
		for flight in attempt.flights.values():
			var path:PackedVector2Array=flight.motion.section(flight.distance)
			var flight_color:=get_theme_color("ghost","Flow") if attempt.ghost_flight else get_theme_color("mint","Flow")
			paint(batch,track.strokes(path,(path[-1]-path[-2]).normalized()),track.PLAYER_RADIUS,flight_color)
		if attempt.pulse_ticks==0:
			paint(batch,track.shape(attempt.phase_time()),track.radius,red)
			if track.companion!=null:
				paint(batch,track.companion.shape(attempt.phase_time()),track.companion.radius,red)
		mobile.mesh=batch.mesh()
