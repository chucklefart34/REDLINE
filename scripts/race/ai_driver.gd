class_name AIDriver
extends Node
## Drives a CarController along a path using the same physics as the player.
## Speed planning: for each point ahead, the cornering limit is v = sqrt(mu * g * R) (scaled by
## skill); the car must be able to brake down to it in the distance available.

var car: CarController
var path: PackedVector3Array
var closed := true
var skill := 0.9          # fraction of the grip limit the driver dares to use
var lane := 0.0           # preferred lateral offset (m, + = left)
var name_tag := "Rival"
var index := 0
var active := true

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
	var look := 7.0 + v * 0.55
	var ti := _wrap(index + int(look / 4.0))
	var target := path[ti] + _left[ti] * lane
	var local := car.to_local(target)
	var angle := atan2(local.x, local.z)
	car.ai_steer = clampf(angle * 2.4, -1.0, 1.0)

	# Speed planning over the next ~150 m.
	var mu := car.spec.grip_mu * VehicleSpec.GRIP_SCALE * 0.9
	var target_v := 90.0
	var brake_decel := 7.5 * skill
	for k in range(1, 40):
		var j := _wrap(index + k)
		var dist := float(k) * 4.0
		var v_corner := sqrt(mu * 9.81 * _radius[j]) * skill
		target_v = minf(target_v, sqrt(v_corner * v_corner + 2.0 * brake_decel * dist))
	if not closed and index >= path.size() - 3:
		target_v = 0.0
	var err := target_v - v
	car.ai_throttle = clampf(err * 0.35 + 0.2, 0.0, 1.0) if err > -0.5 else 0.0
	car.ai_brake = clampf(-err * 0.25, 0.0, 1.0) if err < -1.5 else 0.0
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
