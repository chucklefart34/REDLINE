class_name CarVisual
extends RefCounted
## Car visuals built from the spec: the lofted CarBody plus wheels whose tyre size, rim
## diameter/width, offset and design all come from the installed parts.
## Wheel styles: 0 = steel (painted disc, round holes), 1 = mesh/multi-spoke, 2 = deep-dish forged.

static var _mat_cache: Dictionary = {}


## Stock tyre radius of a vehicle definition (sets the size of the wheel arches).
static func stock_tire_radius(def: Dictionary) -> float:
	var sp: Dictionary = def.get("starting_parts", {})
	var t: Dictionary = sp.get("tires", {})
	var part := PartsDatabase.get_part(String(t.get("id", "")))
	if part.is_empty():
		return 0.29
	var st: Dictionary = part.get("stats", {})
	return (float(st.get("rim_in", 14)) * 25.4 / 2.0 + float(st.get("width_mm", 185)) * float(st.get("aspect", 60)) / 100.0) / 1000.0


static func build(s: VehicleSpec) -> CarBody:
	return CarBody.create(s.build.def, s.build.paint, stock_tire_radius(s.build.def))


static func build_wheel(s: VehicleSpec, left_side: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "WheelVisual"
	var out_sign := 1.0 if left_side else -1.0
	var tire_w := s.tire_width_mm / 1000.0
	var rim_r := s.wheel_diameter_in * 0.0127
	var rim_w := s.wheel_width_in * 0.0254
	var style := int(s.build.stat("wheels", "style", 1.0))
	var rot := Vector3(0, 0, PI / 2.0)

	_cyl(root, s.tire_radius, tire_w, Vector3.ZERO, rot, _mat("tire", Color(0.03, 0.03, 0.03), 0.0, 0.85), 36)
	_cyl(root, s.tire_radius - 0.022, tire_w + 0.024, Vector3.ZERO, rot, _mat("tire_side", Color(0.045, 0.045, 0.045), 0.0, 0.75), 36)

	var rim_col := Color(0.62, 0.63, 0.66)
	var face_col := Color(0.58, 0.59, 0.62)
	if style == 0:
		rim_col = Color(0.75, 0.75, 0.73)
		face_col = Color(0.82, 0.82, 0.8)
	elif style == 2:
		rim_col = Color(0.86, 0.87, 0.89)
		face_col = Color(0.16, 0.16, 0.18)
	var dish := 0.0
	if style == 2:
		dish = clampf((35.0 - s.wheel_offset_mm) / 600.0 + 0.02, 0.02, 0.075)
	var face_x := out_sign * (maxf(rim_w, tire_w) * 0.5 + 0.004)
	_cyl(root, rim_r, 0.02, Vector3(face_x, 0, 0), rot, _mat("lip_%d" % style, rim_col, 0.95, 0.15), 36)
	# Lip lies a little proud of the tyre shoulder; the barrel shows on deep dish wheels.
	if dish > 0.0:
		_cyl(root, rim_r - 0.012, dish * 2.0, Vector3(face_x - out_sign * dish, 0, 0), rot, _mat("barrel", rim_col.darkened(0.2), 0.9, 0.2), 32)
	_cyl(root, rim_r - 0.02, 0.012, Vector3(face_x - out_sign * (0.02 + dish), 0, 0), rot, _mat("face_%d" % style, face_col.darkened(0.6), 0.6, 0.5), 28)
	var spoke_mat := _mat("spoke_%d" % style, face_col, 0.9, 0.25)
	var sx := face_x - out_sign * (0.012 + dish * 0.9)
	if style == 0:
		_cyl(root, rim_r - 0.025, 0.01, Vector3(sx, 0, 0), rot, spoke_mat, 28)
		for i in 8:
			var a := TAU * i / 8.0
			_cyl(root, rim_r * 0.12, 0.014, Vector3(sx + out_sign * 0.002, cos(a) * rim_r * 0.6, sin(a) * rim_r * 0.6), rot, _mat("hole", Color(0.02, 0.02, 0.02), 0.0, 0.9), 12)
	else:
		var count := 6 if style == 2 else 10
		var thick := 0.05 if style == 2 else 0.016
		for i in count:
			var spoke := MeshInstance3D.new()
			spoke.mesh = Art.box_mesh(Vector3(0.02, rim_r * 1.88, thick))
			spoke.material_override = spoke_mat
			spoke.position = Vector3(sx, 0, 0)
			spoke.rotation = Vector3(TAU * i / float(count * (1 if style == 2 else 2)), 0, 0)
			root.add_child(spoke)
		# Lug nuts
		for i in 4:
			var a := TAU * i / 4.0 + 0.4
			_cyl(root, 0.012, 0.03, Vector3(sx + out_sign * 0.012, cos(a) * 0.06, sin(a) * 0.06), rot, _mat("lug", Color(0.7, 0.7, 0.72), 1.0, 0.2), 6)
	_cyl(root, 0.045, 0.03, Vector3(sx + out_sign * 0.01, 0, 0), rot, _mat("cap", Color(0.75, 0.75, 0.77), 0.9, 0.2), 16)
	# Brake rotor + caliper behind the face.
	var rotor_r := s.build.stat("rotors", "diameter_mm", 242.0) / 2000.0
	var rotor := _cyl(root, rotor_r, 0.022, Vector3(-out_sign * 0.03, 0, 0), rot, _mat("rotor", Color(0.35, 0.35, 0.36), 0.8, 0.45), 24)
	rotor.name = "Rotor"
	var hat := _cyl(rotor, rotor_r * 0.45, 0.05, Vector3(0, -out_sign * 0.02, 0), Vector3.ZERO, _mat("rotor_hat", Color(0.25, 0.25, 0.26), 0.7, 0.5), 18)
	hat.name = "Hat"
	var big_brake := rotor_r > 0.14
	var caliper := MeshInstance3D.new()
	caliper.name = "Caliper"
	caliper.mesh = Art.box_mesh(Vector3(0.06, 0.12 if big_brake else 0.09, 0.08))
	caliper.material_override = _mat("caliper_big" if big_brake else "caliper", Color(0.75, 0.1, 0.06) if big_brake else Color(0.2, 0.2, 0.2), 0.3, 0.4)
	caliper.position = Vector3(-out_sign * 0.03, rotor_r * 0.75, -rotor_r * 0.35)
	root.add_child(caliper)
	return root


static func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, rot: Vector3, m: Material, segs: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _mat(key: String, c: Color, metal: float, rough: float) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	_mat_cache[key] = m
	return m


## Pulls the caliper out of a wheel visual so it can sit still while the wheel spins (or stay on
## the hub when the wheel is taken off). Returns a holder node at the same place as the wheel.
static func split_caliper(wheel_root: Node3D) -> Node3D:
	var holder := Node3D.new()
	holder.name = "BrakeStatic"
	var cal := wheel_root.get_node_or_null("Caliper")
	if cal != null:
		wheel_root.remove_child(cal)
		holder.add_child(cal)
	return holder


## Same for the rotor (garage wheel-off view): the disc stays on the hub.
static func split_rotor(wheel_root: Node3D, holder: Node3D) -> void:
	var r := wheel_root.get_node_or_null("Rotor")
	if r != null:
		wheel_root.remove_child(r)
		holder.add_child(r)
