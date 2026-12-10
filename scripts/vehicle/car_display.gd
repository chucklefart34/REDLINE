class_name CarDisplay
extends Node3D
## Static (non-physics) car for the garage, dealership and lot, posed exactly as it would sit on its
## suspension (same ride height, wheel size, track and offsets as the driving car), with an
## openable hood over a detailed EngineBay.

var build: VehicleBuild
var body: CarBody
var bay: EngineBay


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
	var chassis := Node3D.new()
	chassis.name = "Chassis"
	chassis.position = Vector3(0, s.tire_radius - CarBody.WHEEL_Y - s.drop_m, 0)
	add_child(chassis)
	body = CarVisual.build(s)
	body.set_headlights(true)
	chassis.add_child(body)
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
		if i < 2:
			w.rotation.y = 0.12
		add_child(w)
	if build.body_condition < 0.7:
		body.paint_mat.roughness = lerpf(0.3, 0.75, 1.0 - build.body_condition)
		body.paint_mat.albedo_color = build.paint.darkened((0.7 - build.body_condition) * 0.5)


func open_hood(open: bool) -> void:
	body.open_hood(open)


func bay_centre() -> Vector3:
	var info := body.bay_info
	return body.global_position + Vector3(0, float(info.get("top_y", 0.7)) - 0.1, (float(info.get("z_rear", 0.6)) + float(info.get("z_front", 2.0))) * 0.5)
