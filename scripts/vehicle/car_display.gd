class_name CarDisplay
extends Node3D
## Static (non-physics) car for the garage, dealership and lot, posed exactly as it would sit on its
## suspension (same ride height, wheel size, track and offsets as the driving car), with an
## openable hood over a detailed EngineBay.

var build: VehicleBuild
var body: CarBody
var bay: EngineBay
var wheels: Array[Node3D] = []
var corners: Array[CornerAssembly] = []
var chassis: Node3D
var _wheel_home: Array[Transform3D] = []


static func create(b: VehicleBuild, with_bay: bool = true) -> CarDisplay:
	var cd := CarDisplay.new()
	cd.name = "CarDisplay"
	cd.build = b
	cd._build(with_bay)
	return cd


## Kept for older call sites.
static func build_node(b: VehicleBuild) -> CarDisplay:
	return create(b)


func _build(with_bay: bool) -> void:
	var s := VehicleSpec.from_build(build)
	var d := build.def
	var wb := float(d.get("wheelbase", 2.4))
	chassis = Node3D.new()
	chassis.name = "Chassis"
	chassis.position = Vector3(0, s.tire_radius - CarBody.WHEEL_Y - s.drop_m, 0)
	add_child(chassis)
	body = CarVisual.build(s)
	body.set_headlights(true)
	chassis.add_child(body)
	body.apply_damage(build.dents)
	if with_bay:
		bay = EngineBay.create(build, body.bay_info)
		chassis.add_child(bay)
	var track_f := float(d.get("track_front", 1.42)) / 2.0 + s.track_delta_m
	var track_r := float(d.get("track_rear", 1.42)) / 2.0 + s.track_delta_m
	var pos := [Vector3(track_f, 0, wb / 2.0), Vector3(-track_f, 0, wb / 2.0), Vector3(track_r, 0, -wb / 2.0), Vector3(-track_r, 0, -wb / 2.0)]
	for i in 4:
		var w := CarVisual.build_wheel(s, i % 2 == 0)
		var p: Vector3 = pos[i]
		w.position = Vector3(p.x, s.tire_radius, p.z)
		var ang := Alignment.wheel_angles(build, i < 2, i % 2 == 0, s.wheel_diameter_in)
		w.basis = Basis(Vector3.UP, ang.y + (0.12 if i < 2 else 0.0)) * Basis(Vector3.BACK, ang.x)
		# Running gear behind the wheel, in chassis space so it lifts with the body.
		var centre := Vector3(p.x, s.tire_radius, p.z) - chassis.position
		var corner := CornerAssembly.create(build, centre, i % 2 == 0, i < 2, s.tire_radius)
		chassis.add_child(corner)
		w.position -= chassis.position
		corner.adopt_brakes(w)
		w.position += chassis.position
		corners.append(corner)
		add_child(w)
		wheels.append(w)
		_wheel_home.append(w.transform)
	if build.body_condition < 0.7:
		body.paint_mat.roughness = lerpf(0.3, 0.75, 1.0 - build.body_condition)
		body.paint_mat.albedo_color = build.paint.darkened((0.7 - build.body_condition) * 0.5)


func open_hood(open: bool) -> void:
	body.open_hood(open)


func bay_centre() -> Vector3:
	var info := body.bay_info
	return body.global_position + Vector3(0, float(info.get("top_y", 0.7)) - 0.1, (float(info.get("z_rear", 0.6)) + float(info.get("z_front", 2.0))) * 0.5)


## Wheel off for the garage (index 0 = front left). The tyre stands beside the car.
func set_wheel_off(i: int, off: bool, animate: bool = true) -> void:
	if i < 0 or i >= wheels.size():
		return
	var w := wheels[i]
	var home := _wheel_home[i]
	var side := 1.0 if i % 2 == 0 else -1.0
	var target := home
	if off:
		# Out of the arch, then down to the floor beside the car, standing on its tread.
		var floor_y := -position.y + float(VehicleSpec.from_build(build).tire_radius)
		target = Transform3D(Basis(Vector3.UP, 0.35 * side), home.origin + Vector3(side * 0.75, 0, -1.25))
		target.origin.y = floor_y
	if not animate or not is_inside_tree():
		w.transform = target
		return
	var tw := create_tween()
	if off:
		var out := home
		out.origin += Vector3(side * 0.35, 0, 0)
		tw.tween_property(w, "transform", out, 0.35).set_trans(Tween.TRANS_SINE)
		tw.tween_property(w, "transform", target, 0.55).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	else:
		var out := home
		out.origin += Vector3(side * 0.35, 0, 0)
		tw.tween_property(w, "transform", out, 0.45).set_trans(Tween.TRANS_SINE)
		tw.tween_property(w, "transform", home, 0.35).set_trans(Tween.TRANS_SINE)


## Plays a fit animation on whatever represents this slot (engine bay or corners).
func animate_install(slot: String) -> bool:
	var meshes: Array = []
	if bay != null and bay.slots.has(slot):
		meshes = bay.slots[slot]
	else:
		for c in corners:
			if c.slots.has(slot):
				meshes.append_array(c.slots[slot])
	if slot == "wheels" or slot == "tires":
		meshes = wheels
	if meshes.is_empty():
		return false
	for m: Node3D in meshes:
		var home := m.position
		var from := home + (Vector3(0, 0.7, 0) if bay != null and bay.slots.has(slot) else Vector3(0.5 * signf(m.global_position.x - global_position.x), 0.1, 0))
		m.position = from
		var tw := m.create_tween()
		tw.tween_interval(0.15)
		tw.tween_property(m, "position", home, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return true


func corner_slot(slot: String) -> bool:
	return slot in ["springs", "dampers", "sway_bars", "rotors", "brake_pads"]
