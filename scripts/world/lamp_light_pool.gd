class_name LampLightPool
extends Node3D
## Object pool of real OmniLights. Mobile GPUs can't afford hundreds of lights, so a handful
## jump to whichever street lamps are nearest the camera; distant lamps rely on emissive heads
## and the painted light pools on the road.

const POOL_SIZE := 6
const UPDATE_EVERY := 0.2

var lamps: Array[Vector3] = []
var _lights: Array[OmniLight3D] = []
var _timer := 0.0
var _energy_k := 1.0


var _size := POOL_SIZE


func _ready() -> void:
	add_to_group("lamp_pool")
	_size = Quality.lamp_lights()
	for i in POOL_SIZE:
		var l := OmniLight3D.new()
		l.light_color = Art.SODIUM
		l.light_energy = 3.4 * _energy_k
		l.omni_range = 28.0
		l.omni_attenuation = 1.2
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append(l)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or lamps.is_empty():
		return
	_timer = UPDATE_EVERY
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c := cam.global_position
	# Partial selection of the nearest lamps.
	var best: Array = []
	for p in lamps:
		var d := p.distance_squared_to(c)
		if best.size() < _size:
			best.append([d, p])
			best.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		elif d < float(best[_size - 1][0]):
			best[POOL_SIZE - 1] = [d, p]
			best.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for i in _lights.size():
		if i < best.size():
			_lights[i].global_position = best[i][1]
			_lights[i].visible = true
		else:
			_lights[i].visible = false


## Dimmer lamps at dusk and dawn (the sun does the work).
func set_energy(k: float) -> void:
	_energy_k = k
	for l in _lights:
		l.light_energy = 3.4 * k


## Fewer real lights on lower quality (the spares stay hidden).
func set_pool_size(n: int) -> void:
	_size = clampi(n, 1, POOL_SIZE)
	_timer = 0.0
	for i in _lights.size():
		if i >= _size:
			_lights[i].visible = false
