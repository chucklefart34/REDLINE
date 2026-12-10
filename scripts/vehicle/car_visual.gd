class_name CarVisual
extends RefCounted
## Procedural placeholder visuals built from the spec, so fitment changes (tyre size, wheel
## diameter/width/offset, ride height) are visible immediately. Replaced by authored models in
## Milestone 9; the attachment points stay the same.

static var _mat_cache: Dictionary = {}


static func build(s: VehicleSpec) -> Node3D:
	var root := Node3D.new()
	root.name = "Body"
	var c: Array = s.build.def.get("body_color", [0.8, 0.8, 0.8])
	var paint := _paint(Color(float(c[0]), float(c[1]), float(c[2])))
	var glass := _mat("glass", Color(0.05, 0.07, 0.09), 0.2, 0.05)
	var trim := _mat("trim", Color(0.06, 0.06, 0.065), 0.0, 0.7)
	var tail := _emissive("tail", Color(0.9, 0.05, 0.03), 1.5)
	var lamp := _emissive("lamp", Color(1.0, 0.95, 0.85), 2.0)
	var amber := _emissive("amber", Color(1.0, 0.55, 0.1), 1.0)
	var chrome := _mat("chrome", Color(0.85, 0.85, 0.88), 1.0, 0.12)

	_box(root, Vector3(1.64, 0.42, 4.18), Vector3(0, 0.38, 0), paint)                 # lower body
	_box(root, Vector3(1.56, 0.08, 1.3), Vector3(0, 0.62, 1.38), paint, Vector3(0.07, 0, 0))   # hood
	_box(root, Vector3(1.38, 0.46, 1.9), Vector3(0, 0.84, -0.3), glass)              # greenhouse
	_box(root, Vector3(1.32, 0.05, 1.3), Vector3(0, 1.08, -0.38), paint)             # roof
	_box(root, Vector3(1.40, 0.36, 0.06), Vector3(0, 0.84, -1.26), paint, Vector3(-0.35, 0, 0))  # hatch frame
	_box(root, Vector3(1.66, 0.2, 0.16), Vector3(0, 0.28, 2.1), trim)                # front bumper
	_box(root, Vector3(1.66, 0.22, 0.16), Vector3(0, 0.3, -2.1), trim)               # rear bumper
	_box(root, Vector3(1.66, 0.06, 4.0), Vector3(0, 0.2, 0), trim)                   # side skirts/rocker
	_box(root, Vector3(1.5, 0.11, 0.03), Vector3(0, 0.6, -2.095), tail)              # taillight band
	for x in [-0.62, 0.62]:
		_box(root, Vector3(0.22, 0.06, 0.03), Vector3(x, 0.44, 2.105), lamp)        # driving lights
		_box(root, Vector3(0.1, 0.06, 0.03), Vector3(x * 1.2, 0.44, 2.105), amber)  # indicators
		_box(root, Vector3(0.1, 0.07, 0.14), Vector3(x * 1.25, 0.9, 0.62), trim)    # mirrors
	var tip := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.045
	cyl.height = 0.22
	tip.mesh = cyl
	tip.material_override = chrome
	tip.rotation = Vector3(PI / 2.0, 0, 0)
	tip.position = Vector3(-0.5, 0.2, -2.15)
	root.add_child(tip)
	return root


static func build_wheel(s: VehicleSpec, left_side: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "WheelVisual"
	var out_sign := 1.0 if left_side else -1.0
	var tire_w := s.tire_width_mm / 1000.0
	var rim_r := s.wheel_diameter_in * 0.0127
	var rim_w := s.wheel_width_in * 0.0254

	var tire := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = s.tire_radius
	tm.bottom_radius = s.tire_radius
	tm.height = tire_w
	tm.radial_segments = 28
	tire.mesh = tm
	tire.material_override = _mat("tire", Color(0.035, 0.035, 0.035), 0.0, 0.9)
	tire.rotation = Vector3(0, 0, PI / 2.0)
	root.add_child(tire)

	var rim := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = rim_r
	rm.bottom_radius = rim_r
	rm.height = maxf(rim_w, tire_w) + 0.004
	rm.radial_segments = 28
	rim.mesh = rm
	rim.material_override = _mat("rim", Color(0.72, 0.73, 0.75), 0.9, 0.25)
	rim.rotation = Vector3(0, 0, PI / 2.0)
	root.add_child(rim)

	# Spokes on the outer face: deeper dish for lower offsets.
	var dish := clampf((35.0 - s.wheel_offset_mm) / 1000.0, 0.0, 0.03)
	var face_x := out_sign * (rm.height / 2.0 - 0.01 - dish)
	for i in 5:
		var spoke := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.02, rim_r * 1.9, 0.035)
		spoke.mesh = bm
		spoke.material_override = _mat("spoke", Color(0.55, 0.56, 0.6), 0.9, 0.3)
		spoke.position = Vector3(face_x, 0, 0)
		spoke.rotation = Vector3(TAU * i / 10.0, 0, 0)
		root.add_child(spoke)
	var rotor := MeshInstance3D.new()
	var rotm := CylinderMesh.new()
	rotm.top_radius = s.build.stat("rotors", "diameter_mm", 242.0) / 2000.0
	rotm.bottom_radius = rotm.top_radius
	rotm.height = 0.022
	rotor.mesh = rotm
	rotor.material_override = _mat("rotor", Color(0.35, 0.35, 0.36), 0.8, 0.45)
	rotor.rotation = Vector3(0, 0, PI / 2.0)
	rotor.position = Vector3(-out_sign * 0.03, 0, 0)
	root.add_child(rotor)
	return root


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = 0.65
	m.roughness = 0.3
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.1
	return m


static func _mat(key: String, c: Color, metal: float, rough: float) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	_mat_cache[key] = m
	return m


static func _emissive(key: String, c: Color, energy: float) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	_mat_cache[key] = m
	return m
