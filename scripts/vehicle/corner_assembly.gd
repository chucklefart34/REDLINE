class_name CornerAssembly
extends Node3D
## One corner's running gear for the garage: hub, upright, strut with its coil spring, lower arm,
## anti-roll bar link and (on driven wheels) the CV axle. The brake disc and caliper are moved in
## from the wheel so they stay put when the wheel comes off. Parts age with their condition like
## the engine bay does, so a tired damper or a rusty spring shows.

const RUST := Color(0.3, 0.15, 0.07)

var build: VehicleBuild
var slots: Dictionary = {}      # slot -> Array[MeshInstance3D]
var out_sign := 1.0


## centre: wheel centre in the car display's space. Front = steering axle.
static func create(b: VehicleBuild, centre: Vector3, left: bool, front: bool, tire_r: float) -> CornerAssembly:
	var c := CornerAssembly.new()
	c.name = "Corner"
	c.build = b
	c.position = centre
	c.out_sign = 1.0 if left else -1.0
	c._build(front, tire_r)
	return c


func _mat(base: Color, metal: float, rough: float, slot: String) -> StandardMaterial3D:
	var cond := build.condition(slot) if build.has_part(slot) else 1.0
	var wear := 1.0 - cond
	var m := StandardMaterial3D.new()
	m.albedo_color = base.lerp(RUST, wear * 0.7).darkened(wear * 0.25)
	m.metallic = metal * (1.0 - wear * 0.6)
	m.roughness = lerpf(rough, 0.95, wear * 0.8)
	return m


func _part(slot: String, mesh: Mesh, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	add_child(mi)
	if slot != "":
		if not slots.has(slot):
			slots[slot] = []
		slots[slot].append(mi)
	return mi


func _build(front: bool, tire_r: float) -> void:
	var o := out_sign
	var steel := Color(0.32, 0.33, 0.35)
	var layout := String(build.def.get("layout", "FR"))
	var driven := (front and layout == "FF") or (not front and layout != "FF") or layout == "AWD"
	# Hub and upright (knuckle)
	_part("", _cyl(0.075, 0.07, 18), Vector3(-o * 0.075, 0, 0), Vector3(0, 0, PI / 2.0), _mat(steel, 0.7, 0.4, ""))
	_part("", Art.box_mesh(Vector3(0.06, 0.32, 0.09)), Vector3(-o * 0.14, 0.02, 0), Vector3.ZERO, _mat(steel.darkened(0.2), 0.5, 0.5, ""))
	# Lower control arm (wishbone) to the subframe
	var arm := _part("", Art.box_mesh(Vector3(0.42, 0.035, 0.07)), Vector3(-o * 0.36, -0.14, 0), Vector3(0, 0, o * -0.05), _mat(Color(0.12, 0.12, 0.13), 0.4, 0.6, ""))
	arm.name = "LowerArm"
	_part("", Art.box_mesh(Vector3(0.38, 0.035, 0.06)), Vector3(-o * 0.34, -0.14, -0.2), Vector3(0, o * 0.5, 0), _mat(Color(0.12, 0.12, 0.13), 0.4, 0.6, ""))
	# Strut: damper body + piston rod, leaning in at the top
	var lean := o * 0.12
	var damp_col := Color(0.85, 0.65, 0.1) if build.part_id("dampers").contains("sport") else Color(0.15, 0.15, 0.16)
	var top := Vector3(-o * 0.26, tire_r * 1.35, 0)
	var bottom := Vector3(-o * 0.17, 0.08, 0)
	var mid := (top + bottom) * 0.5
	var length := top.distance_to(bottom)
	_part("dampers", _cyl(0.028, length * 0.6, 14), bottom.lerp(top, 0.3), Vector3(0, 0, lean), _mat(damp_col, 0.6, 0.35, "dampers"))
	_part("dampers", _cyl(0.011, length * 0.5, 8), bottom.lerp(top, 0.75), Vector3(0, 0, lean), _mat(Color(0.8, 0.8, 0.82), 1.0, 0.15, "dampers"))
	# Coil spring around the strut
	var coil := build.part_id("springs")
	var spring_col := Color(0.8, 0.12, 0.1) if coil.contains("coilover") else (Color(0.15, 0.35, 0.75) if coil.contains("lowering") else Color(0.08, 0.09, 0.08))
	var turns := 5.0 if not coil.contains("coilover") else 7.0
	var spring := _part("springs", _coil(0.068, 0.012, length * 0.5, turns), bottom.lerp(top, 0.62), Vector3(0, 0, lean), _mat(spring_col, 0.5, 0.35, "springs"))
	spring.name = "Spring"
	# Spring seat / top mount
	_part("", _cyl(0.085, 0.015, 18), bottom.lerp(top, 0.37), Vector3(0, 0, lean), _mat(steel, 0.6, 0.4, ""))
	_part("", _cyl(0.07, 0.03, 18), top, Vector3(0, 0, lean), _mat(Color(0.1, 0.1, 0.1), 0.2, 0.7, ""))
	# Anti-roll bar drop link
	_part("sway_bars", _cyl(0.008, 0.22, 6), Vector3(-o * 0.22, -0.02, 0.12), Vector3.ZERO, _mat(Color(0.12, 0.12, 0.12), 0.4, 0.6, "sway_bars"))
	_part("sway_bars", _cyl(0.013, 0.4, 8), Vector3(-o * 0.4, -0.13, 0.13), Vector3(0, 0, PI / 2.0), _mat(Color(0.14, 0.14, 0.15), 0.4, 0.6, "sway_bars"))
	# Wheel-well liner: dark plastic behind the running gear, closes off the view into the bay.
	var liner := Art.mat("liner", Color(0.03, 0.03, 0.03), 0.0, 0.95)
	_part("", Art.box_mesh(Vector3(0.02, 0.62, 0.95)), Vector3(-o * 0.5, 0.12, 0), Vector3.ZERO, liner)
	_part("", Art.box_mesh(Vector3(0.36, 0.02, 0.95)), Vector3(-o * 0.32, tire_r + 0.16, 0), Vector3.ZERO, liner)
	# CV axle on driven corners
	if driven:
		_part("", _cyl(0.018, 0.45, 10), Vector3(-o * 0.37, 0.0, 0), Vector3(0, 0, PI / 2.0), _mat(Color(0.2, 0.2, 0.21), 0.6, 0.4, ""))
		_part("", _cyl(0.04, 0.09, 12), Vector3(-o * 0.2, 0.0, 0), Vector3(0, 0, PI / 2.0), _mat(Color(0.05, 0.05, 0.05), 0.0, 0.8, ""))


## Pulls the brake disc and caliper out of the wheel so they stay on the hub.
func adopt_brakes(wheel_root: Node3D) -> void:
	var holder := CarVisual.split_caliper(wheel_root)
	CarVisual.split_rotor(wheel_root, holder)
	holder.position = wheel_root.position - position
	holder.basis = wheel_root.basis
	add_child(holder)
	for ch in holder.get_children():
		var key := "rotors" if ch.name == "Rotor" else "brake_pads"
		if ch.name == "Rotor":
			(ch as MeshInstance3D).material_override = _mat(Color(0.42, 0.42, 0.43), 0.8, 0.4, "rotors")
		if not slots.has(key):
			slots[key] = []
		slots[key].append(ch)


func focus_point() -> Vector3:
	return global_position + Vector3(-out_sign * 0.15, 0.15, 0)


func _cyl(r: float, h: float, segs: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


## Helix tube along local Y, centred on the origin.
static func _coil(radius: float, wire: float, height: float, turns: float) -> ArrayMesh:
	var kit := MeshKit.new()
	var steps := int(turns * 20.0)
	var sides := 6
	var prev: Array[Vector3] = []
	var prev_n: Array[Vector3] = []
	for i in steps + 1:
		var t := float(i) / float(steps)
		var a := t * turns * TAU
		var c := Vector3(cos(a) * radius, (t - 0.5) * height, sin(a) * radius)
		var tangent := Vector3(-sin(a) * radius * turns * TAU, height, cos(a) * radius * turns * TAU).normalized()
		var n1 := Vector3(cos(a), 0, sin(a))
		var n2 := tangent.cross(n1).normalized()
		var ring: Array[Vector3] = []
		var rn: Array[Vector3] = []
		for k in sides:
			var b := TAU * k / float(sides)
			var n := n1 * cos(b) + n2 * sin(b)
			ring.append(c + n * wire)
			rn.append(n)
		if not prev.is_empty():
			for k in sides:
				var k2 := (k + 1) % sides
				kit.quad(prev[k], ring[k], ring[k2], prev[k2], prev_n[k], rn[k], rn[k2], prev_n[k2])
		prev = ring
		prev_n = rn
	return kit.to_mesh()
