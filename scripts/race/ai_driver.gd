class_name AIDriver
extends Node
## Drives a CarController along a path using the same physics as the player.
## Speed planning: for each point ahead, the cornering limit is v = sqrt(mu * g * R) (scaled by
## skill); the car must be able to brake down to it in the distance available.
##
## Racecraft on top of that:
## - Overtaking: a slower car ahead in my lane -> pick the side with room and go around; don't
##   ram it while there's no gap (dirty drivers lean on you instead).
## - Defending: a car closing from behind -> move onto its line. Clean drivers make one move and
##   hold it; dirty drivers weave and squeeze you when you're alongside.
## - Pressure: someone right behind or alongside raises the chance of a mistake (braking too
##   late, lifting, a twitch of the wheel). Low composure = more mistakes.
## Personalities set the numbers: clean, dirty, nervous, steady.

const LANE_MAX := 3.3
const PERSONALITIES := {
	"clean": {"aggression": 0.35, "composure": 0.8, "label": "Clean"},
	"dirty": {"aggression": 0.95, "composure": 0.6, "label": "Dirty"},
	"nervous": {"aggression": 0.25, "composure": 0.25, "label": "Nervous"},
	"steady": {"aggression": 0.55, "composure": 0.95, "label": "Steady"},
}

var car: CarController
var path: PackedVector3Array
var closed := true
var skill := 0.9          # fraction of the grip limit the driver dares to use
var lane := 0.0           # preferred lateral offset (m, + = left)
var name_tag := "Rival"
var index := 0
var active := true
var personality := "clean"
var max_speed := 999.0          # cruise cap (free-roam traffic)
var aggression := 0.4
var composure := 0.8
var others: Array = []          # other racers' CarControllers
var mode := "cruise"            # cruise / overtake / defend / mistake (for HUD + tests)
var mistakes := 0
var overtakes_tried := 0
var _lane_target := 0.0
var _base_lane := 0.0
var _mistake_t := 0.0
var _mistake_kind := ""
var _defend_lock := 0.0
var _pass_car: CarController = null
var _pass_lane := 0.0
var _commit_t := 0.0
var _rng := RandomNumberGenerator.new()

var _radius := PackedFloat32Array()
var _left := PackedVector3Array()
var _stuck := 0.0


func setup(c: CarController, pts: PackedVector3Array, is_closed: bool, lefts: PackedVector3Array) -> void:
	car = c
	path = pts
	closed = is_closed
	_left = lefts
	car.player_controlled = false
	car.set_auto(true)
	_radius.resize(path.size())
	for i in path.size():
		_radius[i] = _curve_radius(i)
	_rng.seed = hash([name_tag, path.size()])


func set_personality(p: String) -> void:
	personality = p if PERSONALITIES.has(p) else "clean"
	var d: Dictionary = PERSONALITIES[personality]
	aggression = float(d["aggression"])
	composure = float(d["composure"])


func set_lane(l: float) -> void:
	lane = l
	_base_lane = l
	_lane_target = l


func _curve_radius(i: int) -> float:
	var n := path.size()
	var a := path[_wrap(i - 4)]
	var b := path[i]
	var c := path[_wrap(i + 4)]
	var ab := a.distance_to(b)
	var bc := b.distance_to(c)
	var ca := c.distance_to(a)
	var area := absf((b - a).cross(c - a).y) * 0.5
	if area < 0.01:
		return 10000.0
	return (ab * bc * ca) / (4.0 * area)


func _wrap(i: int) -> int:
	var n := path.size()
	if closed:
		return (i % n + n) % n
	return clampi(i, 0, n - 1)


func _physics_process(delta: float) -> void:
	if car == null or not is_instance_valid(car) or path.is_empty():
		return
	if not active:
		car.ai_throttle = 0.0
		car.ai_brake = 1.0
		return
	index = nearest_index(car.global_position, index, path, closed)
	var v := maxf(car.speed_ms, 0.0)
	var follow_v := _racecraft(delta, v)
	lane = move_toward(lane, _lane_target, delta * (1.6 + aggression * 1.4))
	var look := 7.0 + v * 0.55
	var ti := _wrap(index + int(look / 4.0))
	var target := path[ti] + _left[ti] * lane
	var local := car.to_local(target)
	var angle := atan2(local.x, local.z)
	var steer := angle * 2.4
	if _mistake_t > 0.0 and _mistake_kind == "twitch":
		steer += sin(_mistake_t * 22.0) * 0.35
	car.ai_steer = clampf(steer, -1.0, 1.0)

	# Speed planning over the next ~150 m.
	var mu := car.spec.grip_mu * VehicleSpec.GRIP_SCALE * 0.9 * car.wet_grip_factor()
	var target_v := 90.0
	var sk := skill * (1.14 if _mistake_t > 0.0 and _mistake_kind == "late_brake" else 1.0)
	var brake_decel := 7.5 * sk
	for k in range(1, 40):
		var j := _wrap(index + k)
		var dist := float(k) * 4.0
		var v_corner := sqrt(mu * 9.81 * _radius[j]) * sk
		target_v = minf(target_v, sqrt(v_corner * v_corner + 2.0 * brake_decel * dist))
	target_v = minf(minf(target_v, follow_v), max_speed)
	if not closed and index >= path.size() - 3:
		target_v = 0.0
	var err := target_v - v
	car.ai_throttle = clampf(err * 0.35 + 0.2, 0.0, 1.0) if err > -0.5 else 0.0
	car.ai_brake = clampf(-err * 0.25, 0.0, 1.0) if err < -1.5 else 0.0
	if _mistake_t > 0.0 and _mistake_kind == "lift":
		car.ai_throttle = 0.0
	car.ai_handbrake = false

	# Stuck against a wall: back off and reset onto the road.
	if v < 1.0 and not car.frozen:
		_stuck += delta
		if _stuck > 3.0:
			_stuck = 0.0
			var f := Basis(Vector3.UP, atan2((path[_wrap(index + 1)] - path[index]).x, (path[_wrap(index + 1)] - path[index]).z))
			car.reset_to(Transform3D(f, path[index] + _left[index] * lane + Vector3.UP * 0.6))
	else:
		_stuck = 0.0


## Mistakes per second for a driver with this composure under this much pressure (0..1).
static func mistake_rate(comp: float, pressure: float) -> float:
	return 0.004 + (1.0 - comp) * 0.22 * pressure


## Lateral offset (m, + = left of the centreline) of a world point at path index i.
func _lat_at(p: Vector3, i: int) -> float:
	return (p - path[i]).dot(_left[i])


## Looks at the cars around and decides lane and any speed cap (following a car with no gap).
func _racecraft(delta: float, v: float) -> float:
	_defend_lock = maxf(0.0, _defend_lock - delta)
	var fwd := car.global_transform.basis.z
	var my_lat := _lat_at(car.global_position, index)
	var ahead: CarController = null
	var ahead_along := INF
	var behind: CarController = null
	var behind_along := -INF
	var beside: CarController = null
	var pressure := 0.0
	for ov in others:
		if ov == null or not is_instance_valid(ov) or ov == car:
			continue
		var o := ov as CarController
		var d := o.global_position - car.global_position
		var along := d.dot(fwd)
		var side := _lat_at(o.global_position, index) - my_lat
		if along > 0.0 and along < 32.0 and absf(side) < 2.4 and along < ahead_along:
			ahead = o
			ahead_along = along
		elif along < 0.0 and along > -22.0 and along > behind_along:
			behind = o
			behind_along = along
		if absf(along) < 5.0 and absf(side) < 3.4:
			beside = o
		if along < 0.0 and along > -10.0:
			pressure = maxf(pressure, 1.0 - absf(along) / 10.0)
		if absf(along) < 5.0 and absf(side) < 3.4:
			pressure = 1.0
	# Mistakes under pressure
	if _mistake_t > 0.0:
		_mistake_t -= delta
		mode = "mistake"
	else:
		var chance := mistake_rate(composure, pressure) * delta
		if v > 12.0 and _rng.randf() < chance:
			_mistake_kind = ["late_brake", "lift", "twitch"][_rng.randi() % 3]
			_mistake_t = 0.7 if _mistake_kind == "twitch" else 1.4
			mistakes += 1
	var follow_v := 999.0
	# Committed to a pass: hold the chosen side until we're past the car (or it's hopeless).
	if _pass_car != null and is_instance_valid(_pass_car):
		_commit_t -= delta
		var along_p := (_pass_car.global_position - car.global_position).dot(fwd)
		if along_p < -3.0:
			_pass_car = null
		elif _commit_t <= 0.0:
			# Door shut on that side: switch to the other side and try again.
			_pass_lane = clampf(_lat_at(_pass_car.global_position, index) - signf(_pass_lane - _lat_at(_pass_car.global_position, index)) * 3.4, -LANE_MAX, LANE_MAX)
			_commit_t = 3.0
			overtakes_tried += 1
			if along_p > 25.0:
				_pass_car = null
		else:
			_lane_target = _pass_lane
			if _mistake_t <= 0.0:
				mode = "overtake"
			var side_p := absf(_lat_at(_pass_car.global_position, index) - my_lat)
			if along_p > 0.0 and along_p < 9.0 and side_p < 2.0:
				follow_v = maxf(_pass_car.speed_ms, 0.0) + (1.5 if personality == "dirty" else -0.5)
			return follow_v
	if ahead != null:
		var closing := v - maxf(ahead.speed_ms, 0.0)
		if closing > -0.5:
			# Go around on the side with more room.
			var a_lat := _lat_at(ahead.global_position, index)
			var go_left := a_lat < 0.0
			if absf(a_lat) < 0.6:
				go_left = my_lat >= a_lat
			var t := a_lat + (3.4 if go_left else -3.4)
			if absf(t) > LANE_MAX:
				t = a_lat - (3.4 if go_left else -3.4)
			overtakes_tried += 1
			_lane_target = clampf(t, -LANE_MAX, LANE_MAX)
			_pass_car = ahead
			_pass_lane = _lane_target
			_commit_t = 4.0
			if _mistake_t <= 0.0:
				mode = "overtake"
			# No gap yet: match their speed rather than rear-ending them (dirty drivers push).
			if ahead_along < 9.0 and absf(_lat_at(ahead.global_position, index) - my_lat) < 2.0:
				follow_v = maxf(ahead.speed_ms, 0.0) + (1.5 if personality == "dirty" else -0.5)
			return follow_v
	if behind != null and aggression > 0.3 and _defend_lock <= 0.0:
		var b_lat := _lat_at(behind.global_position, index)
		var closing_b := maxf(behind.speed_ms, 0.0) - v
		# Defend only while they're still behind: once they're alongside, it's their corner.
		if closing_b > -1.0 and behind_along > -16.0 and behind_along < -5.5 and beside == null:
			_lane_target = clampf(lerpf(_base_lane, b_lat, aggression), -LANE_MAX, LANE_MAX)
			# Clean drivers make one move and hold it; dirty ones keep reacting.
			_defend_lock = 3.0 if personality == "clean" else 0.6
			if _mistake_t <= 0.0:
				mode = "defend"
			return follow_v
	if beside != null and personality == "dirty":
		# Squeeze: lean toward the car alongside.
		var s_lat := _lat_at(beside.global_position, index)
		_lane_target = clampf(my_lat + signf(s_lat - my_lat) * 0.9, -LANE_MAX, LANE_MAX)
		return follow_v
	if _defend_lock <= 0.0:
		_lane_target = move_toward(_lane_target, _base_lane, delta * 0.8)
	if _mistake_t <= 0.0:
		mode = "cruise"
	return follow_v


## Nearest path point, searching around a hint index (cheap per frame).
static func nearest_index(p: Vector3, hint: int, pts: PackedVector3Array, is_closed: bool) -> int:
	var n := pts.size()
	var best := hint
	var best_d := INF
	for k in range(-25, 40):
		var i := hint + k
		if is_closed:
			i = (i % n + n) % n
		elif i < 0 or i >= n:
			continue
		var d := Vector2(pts[i].x - p.x, pts[i].z - p.z).length_squared()
		if d < best_d:
			best_d = d
			best = i
	return best
