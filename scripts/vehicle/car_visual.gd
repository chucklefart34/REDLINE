class_name CarVisual
extends RefCounted
## Car visuals built from the spec: the lofted CarBody plus wheels whose tyre size, rim
## diameter/width, offset and design all come from the installed parts.
## Wheel styles: 0 = steel (painted disc, round holes), 1 = mesh (many thin cross-spokes),
## 2 = deep-dish forged (polished lip, 6 spokes set back).

static var _mat_cache: Dictionary = {}


static func build(s: VehicleSpec) -> CarBody:
	return CarBody.create(s.build.paint)


static func build_wheel(s: VehicleSpec, left_side: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "WheelVisual"
	var out_sign := 1.0 if left_side else -1.0
	var tire_w := s.tire_width_mm / 1000.0
	var rim_r := s.wheel_diameter_in * 0.0127
	var rim_w := s.wheel_width_in * 0.0254
	var style := int(s.build.stat("wheels", "style", 1.0))

	var tire := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = s.tire_radius
	tm.bottom_radius = s.tire_radius
	tm.height = tire_w
	tm.radial_segments = 32
	tm.rings = 1
	tire.mesh = tm
	tire.material_override = _mat("tire", Color(0.03, 0.03, 0.03), 0.0, 0.85)
	tire.rotation = Vector3(0, 0, PI / 2.0)
	root.add_child(tire)
	# Rounded shoulder: a slightly smaller, wider band so the tyre doesn't look like a drum.
	var shoulder := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = s.tire_radius - 0.02
	sm.bottom_radius = s.tire_radius - 0.02
	sm.height = tire_w + 0.02
	sm.radial_segments = 32
	shoulder.mesh = sm
	shoulder.material_override = _mat("tire_side", Color(0.045, 0.045, 0.045), 0.0, 0.8)
	shoulder.rotation = tire.rotation
	root.add_child(shoulder)

	var rim_col := Color(0.62, 0.63, 0.66)
	var face_col := Color(0.55, 0.56, 0.6)
	if style == 0:
		rim_col = Color(0.72, 0.72, 0.7)
		face_col = Color(0.8, 0.8, 0.78)
	elif style == 2:
		rim_col = Color(0.85, 0.86, 0.88)
		face_col = Color(0.18, 0.18, 0.2)
	var dish := 0.0
	if style == 2:
		dish = clampf((35.0 - s.wheel_offset_mm) / 600.0 + 0.02, 0.02, 0.07)
	var face_x := out_sign * (maxf(rim_w, tire_w) * 0.5 + 0.004)
	# Barrel/lip ring
	var lip := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = rim_r
	lm.bottom_radius = rim_r
	lm.height = 0.02
	lm.radial_segments = 32
	lip.mesh = lm
	lip.material_override = _mat("lip_%d" % style, rim_col, 0.95, 0.18)
	lip.rotation = Vector3(0, 0, PI / 2.0)
	lip.position = Vector3(face_x, 0, 0)
	root.add_child(lip)
	# Recessed face
	var face := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = rim_r - 0.02
	fm.bottom_radius = rim_r - 0.02
	fm.height = 0.012
	fm.radial_segments = 28
	face.mesh = fm
	face.material_override = _mat("face_%d" % style, face_col.darkened(0.55), 0.6, 0.5)
	face.rotation = lip.rotation
	face.position = Vector3(face_x - out_sign * (0.02 + dish), 0, 0)
	root.add_child(face)
	var spoke_mat := _mat("spoke_%d" % style, face_col, 0.9, 0.25)
	var sx := face_x - out_sign * (0.012 + dish * 0.5)
	if style == 0:
		var disc := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = rim_r - 0.025
		dm.bottom_radius = rim_r - 0.025
		dm.height = 0.01
		disc.mesh = dm
		disc.material_override = spoke_mat
		disc.rotation = lip.rotation
		disc.position = Vector3(sx, 0, 0)
		root.add_child(disc)
		for i in 8:
			var a := TAU * i / 8.0
			var hole := MeshInstance3D.new()
			var hm := CylinderMesh.new()
			hm.top_radius = rim_r * 0.12
			hm.bottom_radius = rim_r * 0.12
			hm.height = 0.014
			hole.mesh = hm
			hole.material_override = _mat("hole", Color(0.02, 0.02, 0.02), 0.0, 0.9)
			hole.rotation = lip.rotation
			hole.position = Vector3(sx + out_sign * 0.002, cos(a) * rim_r * 0.6, sin(a) * rim_r * 0.6)
			root.add_child(hole)
	else:
		var count := 6 if style == 2 else 10
		var thick := 0.05 if style == 2 else 0.018
		for i in count:
			var spoke := MeshInstance3D.new()
			spoke.mesh = Art.box_mesh(Vector3(0.018, rim_r * 1.9, thick))
			spoke.material_override = spoke_mat
			spoke.position = Vector3(sx, 0, 0)
			spoke.rotation = Vector3(TAU * i / float(count * (1 if style == 2 else 2)), 0, 0)
			root.add_child(spoke)
	var cap := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.045
	cm.bottom_radius = 0.05
	cm.height = 0.03
	cap.mesh = cm
	cap.material_override = _mat("cap", Color(0.75, 0.75, 0.77), 0.9, 0.2)
	cap.rotation = lip.rotation
	cap.position = Vector3(sx + out_sign * 0.01, 0, 0)
	root.add_child(cap)
	# Brake rotor behind the face (doesn't spin visibly at speed anyway).
	var rotor := MeshInstance3D.new()
	var rotm := CylinderMesh.new()
	rotm.top_radius = s.build.stat("rotors", "diameter_mm", 242.0) / 2000.0
	rotm.bottom_radius = rotm.top_radius
	rotm.height = 0.022
	rotor.mesh = rotm
	rotor.material_override = _mat("rotor", Color(0.35, 0.35, 0.36), 0.8, 0.45)
	rotor.rotation = lip.rotation
	rotor.position = Vector3(-out_sign * 0.03, 0, 0)
	root.add_child(rotor)
	return root


static func _mat(key: String, c: Color, metal: float, rough: float) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	_mat_cache[key] = m
	return m
