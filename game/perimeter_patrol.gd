extends RefCounted

# The track runs clockwise from the top-left tangent. Distance includes the arcs.
const CORNER := 0.55
const QUARTER := PI * CORNER / 2.0
const FIN := 0.31
const WING := 0.21
const PLAYER_RADIUS := 0.075
const EPS := 0.0001
var bounds: Vector2i
var straight: Vector2
var perimeter: float
var speed: float
var initial: float
var body_length: float
var radius: float
var companion: RefCounted
var reversed := false

func set_reversed(value: bool) -> void:
	reversed = value
	if companion != null: companion.set_reversed(value)

func head_arc(time: float) -> float:
	return initial + speed * time - (body_length if reversed else 0.0)

func _init(board: Dictionary) -> void:
	bounds = board.size
	straight = Vector2(bounds) + Vector2.ONE * (1.0 - 2.0 * CORNER)
	perimeter = 2.0 * (straight.x + straight.y) + 4.0 * QUARTER
	speed = perimeter / board.lap
	initial = board.phase * perimeter
	body_length = board.length
	radius = board.radius
	if board.has("second_phase"):
		var other := board.duplicate()
		other.phase = other.second_phase
		other.erase("second_phase")
		companion = get_script().new(other)

func point(arc: float, tangent := false) -> Vector2:
	var s := fposmod(arc, perimeter)
	var origin := Vector2(-1 + CORNER, -1)
	var heading := Vector2.RIGHT
	for side in 4:
		var length := straight.x if side % 2 == 0 else straight.y
		if s <= length: return heading if tangent else origin + heading * s
		origin += heading * length
		s -= length
		var inward := Vector2(-heading.y, heading.x)
		if s <= QUARTER:
			if tangent: return heading.rotated(s / CORNER)
			return origin + inward * CORNER - inward.rotated(s / CORNER) * CORNER
		origin += (heading + inward) * CORNER
		heading = inward
		s -= QUARTER
	return Vector2.RIGHT if tangent else Vector2(-1 + CORNER, -1)

# The same rounded strokes and two fins are used for drawing and collision.
static func strokes(path: PackedVector2Array, heading: Vector2) -> PackedVector2Array:
	var ends := PackedVector2Array()
	for i in range(1,path.size()):
		ends.append(path[i-1])
		ends.append(path[i])
	var head := path[-1]
	var base := head - heading * FIN
	for sign_value in [-1.0,1.0]:
		ends.append(head)
		ends.append(base + heading.orthogonal() * WING * float(sign_value))
	return ends

func shape(time: float) -> PackedVector2Array:
	var arc := head_arc(time)
	var direction := -1.0 if reversed else 1.0
	var pieces := ceili(body_length / 0.14)
	var path := PackedVector2Array()
	for i in range(pieces + 1):
		path.append(point(arc - direction * body_length * (1.0 - float(i)/pieces)))
	return strokes(path, point(arc,true) * direction)

func clearance(motion, distance: float, time: float) -> float:
	var path: PackedVector2Array = motion.section(distance)
	var a := strokes(path, motion.direction)
	var b := shape(time)
	var nearest := INF
	for i in range(0,a.size(),2):
		for j in range(0,b.size(),2):
			var pair := Geometry2D.get_closest_points_between_segments(a[i],a[i+1],b[j],b[j+1])
			nearest = minf(nearest,pair[0].distance_squared_to(pair[1]))
	return sqrt(nearest) - PLAYER_RADIUS - radius

# Midpoint separation minus the maximum possible relative displacement bounds
# clearance over the whole interval. Subdivide only intervals that may touch.
func swept(motion, distance: float, time: float, seconds: float, exit_speed: float, margin := 0.0, rate := 1.0) -> bool:
	return swept_one(motion,distance,time,seconds,exit_speed,margin,rate) or (companion != null and companion.swept_one(motion,distance,time,seconds,exit_speed,margin,rate))

func swept_one(motion, distance: float, time: float, seconds: float, exit_speed: float, margin: float, rate := 1.0) -> bool:
	var half := seconds * 0.5
	var mid := distance + half * exit_speed
	var head: Vector2 = motion.sample(mid + motion.length)
	var midpoint_time := time + half * rate
	var red := point(head_arc(midpoint_time))
	var reach := (exit_speed + speed * absf(rate) * (1.0 + (FIN + WING) / CORNER)) * half
	# Conservative broad phase: every material point lies within these two lengths.
	if head.distance_to(red) > motion.length + body_length + 2*(FIN+WING) + radius + PLAYER_RADIUS + reach + margin:
		return false
	var gap := clearance(motion,mid,midpoint_time) - margin
	if gap > reach + EPS: return false
	if gap <= 0 or reach <= EPS: return true
	return swept_one(motion,distance,time,half,exit_speed,margin,rate) or swept_one(motion,mid,midpoint_time,half,exit_speed,margin,rate)
