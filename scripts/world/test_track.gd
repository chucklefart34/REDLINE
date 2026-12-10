class_name TestTrack
extends Node3D
## Night-time industrial test area: a closed loop circuit with a long straight, a hairpin,
## a sweeper, cones for a slalom, and street lights. Fictional, closed venue.

const ROAD_WIDTH := 12.0

var spawn_transform := Transform3D(Basis(), Vector3(0, 0.6, 0))


func _ready() -> void:
	_environment()
	_ground()
	_circuit()
	_slalom()
	_lights()


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.03, 0.04, 0.09)
	sm.sky_horizon_color = Color(0.22, 0.16, 0.2)
	sm.ground_bottom_color = Color(0.02, 0.02, 0.02)
	sm.ground_horizon_color = Color(0.12, 0.1, 0.12)
	sm.sun_angle_max = 1.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.1, 0.14)
	env.fog_density = 0.004
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.65, 0.7, 0.95)
	moon.light_energy = 0.55
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 80.0
	moon.rotation = Vector3(deg_to_rad(-50), deg_to_rad(35), 0)
	add_child(moon)


func _ground() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1200, 2, 1200)
	shape.shape = box
	shape.position = Vector3(0, -1, 0)
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1200, 1200)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.09, 0.09, 0.1)
	m.roughness = 0.95
	mi.material_override = m
	body.add_child(mi)
	add_child(body)


## Rounded-rectangle circuit drawn as road segments (visual), with kerbs and barriers (solid).
func _circuit() -> void:
	var pts := _circuit_points()
	var road := StandardMaterial3D.new()
	road.albedo_color = Color(0.16, 0.16, 0.17)
	road.roughness = 0.75
	var line := StandardMaterial3D.new()
	line.albedo_color = Color(0.85, 0.85, 0.8)
	var barrier := StandardMaterial3D.new()
	barrier.albedo_color = Color(0.55, 0.55, 0.52)
	var kerb_a := StandardMaterial3D.new()
	kerb_a.albedo_color = Color(0.75, 0.1, 0.08)
	var kerb_b := StandardMaterial3D.new()
	kerb_b.albedo_color = Color(0.9, 0.9, 0.9)
	for i in pts.size():
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % pts.size()]
		var mid := (a + b) * 0.5
		var length := a.distance_to(b) + 0.4
		var yaw := atan2(b.x - a.x, b.z - a.z)
		var rot := Basis(Vector3.UP, yaw)
		var side := rot.x
		_slab(Vector3(ROAD_WIDTH, 0.02, length), mid + Vector3(0, 0.01, 0), rot, road)
		if i % 2 == 0:
			_slab(Vector3(0.15, 0.022, length * 0.5), mid + Vector3(0, 0.012, 0), rot, line)
		for sgn in [-1.0, 1.0]:
			_slab(Vector3(0.6, 0.04, length), mid + side * (ROAD_WIDTH * 0.5 + 0.3) * sgn + Vector3(0, 0.02, 0), rot, kerb_a if i % 2 == 0 else kerb_b)
			_wall(Vector3(0.4, 0.9, length), mid + side * (ROAD_WIDTH * 0.5 + 4.0) * sgn + Vector3(0, 0.45, 0), rot, barrier)
	var a0: Vector3 = pts[0]
	var b0: Vector3 = pts[1]
	spawn_transform = Transform3D(Basis(Vector3.UP, atan2(b0.x - a0.x, b0.z - a0.z)), a0 + Vector3(0, 0.6, 0))


func _circuit_points() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var half_x := 70.0
	var half_z := 160.0
	var radii := [38.0, 16.0, 38.0, 30.0]   # corner radii: sweeper, hairpin, sweeper, medium
	var corners := [Vector2(half_x, half_z), Vector2(-half_x, half_z), Vector2(-half_x, -half_z), Vector2(half_x, -half_z)]
	var start_angles := [0.0, PI / 2.0, PI, PI * 1.5]
	for c in 4:
		var r: float = radii[c]
		var corner: Vector2 = corners[c]
		var centre := corner - Vector2(signf(corner.x), signf(corner.y)) * r
		var steps := int(r / 2.5) + 6
		for k in steps + 1:
			var ang: float = float(start_angles[c]) + (PI / 2.0) * float(k) / float(steps)
			pts.append(Vector3(centre.x + cos(ang) * r, 0, centre.y + sin(ang) * r))
	# Straights are implied between corner arcs; subdivide long gaps so the road follows them.
	var out: Array[Vector3] = []
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		out.append(a)
		var n := int(a.distance_to(b) / 12.0)
		for k in range(1, n):
			out.append(a.lerp(b, float(k) / float(n)))
	# Drive anticlockwise starting mid-way down the right straight.
	var start := 0
	var best := INF
	for i in out.size():
		var d := out[i].distance_to(Vector3(half_x, 0, 0))
		if d < best:
			best = d
			start = i
	var ordered: Array[Vector3] = []
	for i in out.size():
		ordered.append(out[(start + i) % out.size()])
	return ordered


func _slalom() -> void:
	var cone_mat := StandardMaterial3D.new()
	cone_mat.albedo_color = Color(1.0, 0.4, 0.05)
	cone_mat.emission_enabled = true
	cone_mat.emission = Color(0.4, 0.12, 0.0)
	for i in 8:
		var cone := RigidBody3D.new()
		cone.mass = 2.0
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.18
		cyl.height = 0.5
		cs.shape = cyl
		cs.position = Vector3(0, 0.25, 0)
		cone.add_child(cs)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.03
		cm.bottom_radius = 0.2
		cm.height = 0.5
		mi.mesh = cm
		mi.material_override = cone_mat
		mi.position = Vector3(0, 0.25, 0)
		cone.add_child(mi)
		cone.position = Vector3(-70.0 + (2.0 if i % 2 == 0 else -2.0), 0.05, 60.0 - i * 16.0)
		add_child(cone)


func _lights() -> void:
	var pole := StandardMaterial3D.new()
	pole.albedo_color = Color(0.3, 0.3, 0.3)
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(1.0, 0.8, 0.5)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.75, 0.4)
	lamp.emission_energy_multiplier = 4.0
	var spots := [Vector3(80, 0, 100), Vector3(80, 0, -60), Vector3(-80, 0, 100), Vector3(-80, 0, -60), Vector3(0, 0, 175), Vector3(0, 0, -175)]
	for p in spots:
		var pos: Vector3 = p
		_slab(Vector3(0.25, 8.0, 0.25), pos + Vector3(0, 4.0, 0), Basis(), pole)
		_slab(Vector3(1.2, 0.2, 0.5), pos + Vector3(0, 8.0, 0), Basis(), lamp)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.78, 0.5)
		light.light_energy = 3.0
		light.omni_range = 40.0
		light.position = pos + Vector3(0, 7.6, 0)
		add_child(light)


func _slab(size: Vector3, pos: Vector3, rot: Basis, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.transform = Transform3D(rot, pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _wall(size: Vector3, pos: Vector3, rot: Basis, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.transform = Transform3D(rot, pos)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)
