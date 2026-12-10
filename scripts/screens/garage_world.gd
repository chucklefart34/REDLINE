class_name GarageWorld
extends Node3D
## The workshop: a small concrete garage at night. Your car sits on the floor at its real ride
## height and fitment (lowering, wheel size and offset all show). Drag to orbit the camera.

var cam: ChaseCamera
var display: CarDisplay
var hood_open := false
var _focus_target := Vector3.ZERO
var _anchor: Node3D
var _dragging := false
const LIFT_H := 1.3
var lifted := false
var wheel_off := false
var _lift_h := 0.0
var _lift: Node3D
var _pads: Array[Node3D] = []
var _arms: Array[MeshInstance3D] = []
var _last_parts := {}
var _last_vehicle := ""
var _work_light: SpotLight3D


func _ready() -> void:
	var env := Art.night_environment()
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.52)
	env.environment.ambient_light_energy = 0.35
	env.environment.fog_density = 0.01
	add_child(env)
	var floor_m := StandardMaterial3D.new()
	floor_m.albedo_color = Color(0.42, 0.41, 0.39)
	floor_m.albedo_texture = Art.noise_texture()
	floor_m.uv1_triplanar = true
	floor_m.uv1_scale = Vector3(0.3, 0.3, 0.3)
	floor_m.roughness = 0.35
	floor_m.metallic = 0.1
	_box(Vector3(22, 0.2, 20), Vector3(0, -0.1, 0), floor_m)
	var wall := Art.mat("garage_wall", Color(0.34, 0.33, 0.31), 0.0, 0.95)
	_box(Vector3(22, 5.5, 0.3), Vector3(0, 2.75, -10), wall)
	_box(Vector3(0.3, 5.5, 20), Vector3(-11, 2.75, 0), wall)
	_box(Vector3(0.3, 5.5, 20), Vector3(11, 2.75, 0), wall)
	_box(Vector3(22, 0.3, 20), Vector3(0, 5.6, 0), Art.mat("garage_ceiling", Color(0.18, 0.18, 0.18), 0.0, 1.0))
	# Roller door half open at the front, sodium street light spilling in.
	_box(Vector3(6.5, 2.6, 0.15), Vector3(0, 4.2, 10), Art.mat("door", Color(0.45, 0.46, 0.47), 0.5, 0.5))
	_box(Vector3(7.75, 5.5, 0.3), Vector3(-7.125, 2.75, 10), wall)
	_box(Vector3(7.75, 5.5, 0.3), Vector3(7.125, 2.75, 10), wall)
	var street := OmniLight3D.new()
	street.light_color = Art.SODIUM
	street.light_energy = 3.0
	street.omni_range = 14.0
	street.position = Vector3(0, 4.5, 14)
	add_child(street)
	# Fluorescent tubes
	for x in [-2.5, 0.0, 2.5]:
		_box(Vector3(0.18, 0.06, 2.2), Vector3(float(x), 5.4, 0), Art.emissive("tube", Color(0.9, 0.95, 1.0), 5.0))
	for x in [-2.5, 2.5]:
		var l := OmniLight3D.new()
		l.light_color = Color(0.88, 0.94, 1.0)
		l.light_energy = 2.2
		l.omni_range = 10.0
		l.position = Vector3(float(x), 4.4, 0)
		add_child(l)
	var key := SpotLight3D.new()
	key.light_color = Color(1.0, 0.95, 0.9)
	key.light_energy = 3.0
	key.spot_range = 12.0
	key.spot_angle = 40.0
	key.shadow_enabled = true
	add_child(key)
	key.look_at_from_position(Vector3(3.5, 4.6, 3.5), Vector3(0, 0.5, 0), Vector3.UP)
	# Props: tool chests, tyre stack, workbench, engine stand.
	var red := Art.mat("toolchest", Color(0.55, 0.06, 0.05), 0.4, 0.35)
	_box(Vector3(1.4, 1.0, 0.6), Vector3(-9.5, 0.5, -9.3), red)
	_box(Vector3(1.4, 0.6, 0.6), Vector3(-9.5, 1.3, -9.3), red)
	_box(Vector3(3.0, 0.9, 0.8), Vector3(3.5, 0.45, -9.4), Art.mat("bench", Color(0.3, 0.25, 0.18), 0.0, 0.8))
	for k in 4:
		var tyre := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.31
		tm.bottom_radius = 0.31
		tm.height = 0.2
		tyre.mesh = tm
		tyre.material_override = Art.mat("tire_stack", Color(0.03, 0.03, 0.03), 0.0, 0.8)
		tyre.position = Vector3(9.8, 0.1 + k * 0.21, -8.8)
		add_child(tyre)
	_build_lift()
	_anchor = Node3D.new()
	add_child(_anchor)
	cam = ChaseCamera.new()
	cam.mode = ChaseCamera.Mode.ORBIT
	cam.target = _anchor
	cam.orbit_dist = 6.2
	cam.orbit_pitch = 0.16
	add_child(cam)
	cam.current = true
	show_car(GameState.build)
	GameState.changed.connect(func() -> void: show_car(GameState.build))


func show_car(b: VehicleBuild) -> void:
	if display != null:
		display.queue_free()
		display = null
	if b == null:
		return
	display = CarDisplay.create(b)
	add_child(display)
	display.position.y = _lift_h
	if hood_open:
		display.body.open_hood(true, false)
	if wheel_off:
		display.set_wheel_off(0, true, false)
	# Fit animation for whatever just changed on the same car.
	var now := {}
	for slot: String in b.installed.keys():
		now[slot] = b.part_id(slot)
	if _last_vehicle == b.vehicle_id:
		for slot: String in now.keys():
			if String(_last_parts.get(slot, "")) != String(now[slot]):
				_play_install(slot)
				break
	_last_parts = now
	_last_vehicle = b.vehicle_id


## Point the camera at the engine bay, optionally highlighting one part.
func focus_part(slot: String) -> void:
	if display == null:
		return
	if not hood_open:
		set_hood(true)
	display.bay.highlight(slot)
	var target := display.bay.focus_point(slot) if slot != "" and display.bay.slots.has(slot) else display.bay_centre()
	_move_anchor(target)
	cam.auto_orbit = false
	cam.orbit_dist = 2.4
	cam.orbit_pitch = 0.75
	cam.orbit_yaw = 0.55


func focus_overview() -> void:
	if display != null:
		display.bay.highlight("")
	_move_anchor(Vector3(0, _lift_h, 0) if _lift_h > 0.01 else Vector3.ZERO)
	cam.orbit_dist = 6.2
	cam.orbit_pitch = 0.16
	cam.auto_orbit = true


func set_hood(open: bool) -> void:
	hood_open = open
	if display != null:
		display.open_hood(open)


func show_wear(on: bool) -> void:
	if display != null:
		display.bay.show_wear(on)


func _move_anchor(target: Vector3) -> void:
	var tw := create_tween()
	tw.tween_property(_anchor, "position", target - Vector3(0, 0.5, 0) if target != Vector3.ZERO else Vector3.ZERO, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Screens call this to keep the car visible beside their panel.
func set_view_offset(offset: Vector3) -> void:
	_anchor.position = offset


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_dragging = (event as InputEventScreenTouch).pressed
		cam.auto_orbit = false
	elif event is InputEventScreenDrag and _dragging:
		var d := (event as InputEventScreenDrag).relative
		cam.orbit_yaw -= d.x * 0.008
		cam.orbit_pitch = clampf(cam.orbit_pitch + d.y * 0.005, 0.02, 0.9)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam.orbit_dist = maxf(3.0, cam.orbit_dist - 0.3)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam.orbit_dist = minf(9.0, cam.orbit_dist + 0.3)


func _box(size: Vector3, pos: Vector3, m: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Art.box_mesh(size)
	mi.material_override = m
	mi.position = pos
	(parent if parent != null else self).add_child(mi)
	return mi


# --- Lift -----------------------------------------------------------------------------------

## Scissor lift: a base plate on the floor, two pads that come up under the sills, and crossed
## arms that open as it rises.
func _build_lift() -> void:
	_lift = Node3D.new()
	_lift.name = "Lift"
	add_child(_lift)
	var blue := Art.mat("lift", Color(0.15, 0.35, 0.6), 0.5, 0.4)
	var dark := Art.mat("lift_dark", Color(0.08, 0.08, 0.09), 0.3, 0.6)
	var stripe := Art.mat("lift_stripe", Color(0.95, 0.75, 0.1), 0.0, 0.6)
	for sx in [-0.62, 0.62]:
		_box(Vector3(0.36, 0.04, 2.6), Vector3(sx, 0.02, 0), dark, _lift)
		var pad := Node3D.new()
		pad.position = Vector3(sx, 0.07, 0)
		_lift.add_child(pad)
		_box(Vector3(0.34, 0.06, 2.4), Vector3.ZERO, blue, pad)
		_box(Vector3(0.36, 0.015, 0.2), Vector3(0, 0.03, 1.1), stripe, pad)
		_box(Vector3(0.36, 0.015, 0.2), Vector3(0, 0.03, -1.1), stripe, pad)
		_pads.append(pad)
		for k in 2:
			var arm := _box(Vector3(0.06, 0.05, 2.3), Vector3(sx, 0.05, 0), blue, _lift)
			arm.set_meta("dir", 1.0 if k == 0 else -1.0)
			_arms.append(arm)


## Height the pads must reach to touch the sills with the car sitting on its wheels.
func _sill_y() -> float:
	if display == null:
		return 0.3
	return display.chassis.position.y + 0.17


func _set_lift_height(h: float) -> void:
	_lift_h = h
	var pad_y := maxf(0.07, _sill_y() + h - 0.03) if h > 0.001 or lifted else 0.07
	for p in _pads:
		p.position.y = pad_y
	var half := pad_y * 0.5
	for a in _arms:
		var ang := asin(clampf(pad_y / 2.3, 0.0, 1.0))
		a.position.y = half
		a.rotation.x = ang * float(a.get_meta("dir"))
	if display != null:
		display.position.y = h


func _lift_anim(v: float) -> void:
	_set_lift_height(v)


func set_lift(up: bool) -> void:
	if up == lifted:
		return
	if not up and wheel_off:
		set_wheel_off(false)
	lifted = up
	var tw := create_tween()
	if up:
		tw.tween_method(_lift_anim, 0.0, LIFT_H, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		tw.tween_method(_lift_anim, _lift_h, 0.0, 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(func() -> void: _set_lift_height(0.0))
	var target := Vector3(0, LIFT_H if up else 0.0, 0)
	var at := create_tween()
	at.tween_property(_anchor, "position", target, 1.6).set_trans(Tween.TRANS_SINE)
	cam.orbit_pitch = -0.05 if up else 0.16


## Front-left wheel off, camera on the corner: spring, damper, disc, caliper, arms.
func set_wheel_off(off: bool) -> void:
	if display == null:
		return
	wheel_off = off
	if off and not lifted:
		set_lift(true)
		await get_tree().create_timer(1.7).timeout
	if display == null or wheel_off != off:
		return
	display.set_wheel_off(0, off)
	if off:
		focus_corner()
	elif _work_light != null:
		_work_light.visible = false


func focus_corner() -> void:
	if display == null or display.corners.is_empty():
		return
	var fp := display.corners[0].focus_point()
	_move_anchor(fp)
	cam.auto_orbit = false
	cam.orbit_dist = 2.6
	cam.orbit_pitch = 0.12
	cam.orbit_yaw = 1.15
	# Hand lamp on a stand, aimed into the wheel well.
	if _work_light == null:
		_work_light = SpotLight3D.new()
		_work_light.light_color = Color(1.0, 0.96, 0.88)
		_work_light.light_energy = 3.0
		_work_light.spot_range = 5.0
		_work_light.spot_angle = 35.0
		add_child(_work_light)
	_work_light.visible = true
	_work_light.look_at_from_position(fp + Vector3(1.6, 0.6, 1.1), fp, Vector3.UP)


func _play_install(slot: String) -> void:
	if display == null:
		return
	if display.bay != null and display.bay.slots.has(slot):
		if not hood_open:
			set_hood(true)
		focus_part(slot)
		display.animate_install(slot)
	elif display.corner_slot(slot):
		if not wheel_off:
			await set_wheel_off(true)
		if display != null:
			display.animate_install(slot)
	elif slot == "wheels" or slot == "tires":
		display.animate_install(slot)
