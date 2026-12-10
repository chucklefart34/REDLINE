class_name GarageWorld
extends Node3D
## The workshop: a small concrete garage at night. Your car sits on the floor at its real ride
## height and fitment (lowering, wheel size and offset all show). Drag to orbit the camera.

var cam: ChaseCamera
var display: Node3D
var _anchor: Node3D
var _dragging := false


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
	_box(Vector3(14, 0.2, 12), Vector3(0, -0.1, 0), floor_m)
	var wall := Art.mat("garage_wall", Color(0.34, 0.33, 0.31), 0.0, 0.95)
	_box(Vector3(14, 5, 0.3), Vector3(0, 2.5, -6), wall)
	_box(Vector3(0.3, 5, 12), Vector3(-7, 2.5, 0), wall)
	_box(Vector3(0.3, 5, 12), Vector3(7, 2.5, 0), wall)
	_box(Vector3(14, 0.3, 12), Vector3(0, 5.1, 0), Art.mat("garage_ceiling", Color(0.18, 0.18, 0.18), 0.0, 1.0))
	# Roller door half open at the front, sodium street light spilling in.
	_box(Vector3(5.5, 2.2, 0.15), Vector3(0, 3.9, 6), Art.mat("door", Color(0.45, 0.46, 0.47), 0.5, 0.5))
	_box(Vector3(4.2, 5, 0.3), Vector3(-4.9, 2.5, 6), wall)
	_box(Vector3(4.2, 5, 0.3), Vector3(4.9, 2.5, 6), wall)
	var street := OmniLight3D.new()
	street.light_color = Art.SODIUM
	street.light_energy = 3.0
	street.omni_range = 14.0
	street.position = Vector3(0, 4.5, 10)
	add_child(street)
	# Fluorescent tubes
	for x in [-2.5, 0.0, 2.5]:
		_box(Vector3(0.18, 0.06, 2.2), Vector3(float(x), 4.9, 0), Art.emissive("tube", Color(0.9, 0.95, 1.0), 5.0))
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
	_box(Vector3(1.4, 1.0, 0.6), Vector3(-5.8, 0.5, -5.3), red)
	_box(Vector3(1.4, 0.6, 0.6), Vector3(-5.8, 1.3, -5.3), red)
	_box(Vector3(3.0, 0.9, 0.8), Vector3(2.5, 0.45, -5.4), Art.mat("bench", Color(0.3, 0.25, 0.18), 0.0, 0.8))
	for k in 4:
		var tyre := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.31
		tm.bottom_radius = 0.31
		tm.height = 0.2
		tyre.mesh = tm
		tyre.material_override = Art.mat("tire_stack", Color(0.03, 0.03, 0.03), 0.0, 0.8)
		tyre.position = Vector3(5.8, 0.1 + k * 0.21, -4.8)
		add_child(tyre)
	_box(Vector3(0.12, 2.2, 0.12), Vector3(-3.1, 1.1, -1.2), Art.mat("lift", Color(0.15, 0.35, 0.6), 0.5, 0.4))
	_box(Vector3(0.12, 2.2, 0.12), Vector3(3.1, 1.1, -1.2), Art.mat("lift", Color(0.15, 0.35, 0.6), 0.5, 0.4))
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
	display = CarDisplay.build(b)
	add_child(display)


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


func _box(size: Vector3, pos: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Art.box_mesh(size)
	mi.material_override = m
	mi.position = pos
	add_child(mi)
