class_name CarDisplay
extends RefCounted
## Static (non-physics) version of a car for the garage and menus, posed exactly as it would sit
## on its suspension: same ride height, wheel size, track width and offsets as the driving car.


static func build(b: VehicleBuild) -> Node3D:
	var s := VehicleSpec.from_build(b)
	var root := Node3D.new()
	root.name = "CarDisplay"
	var d := b.def
	var wb := float(d.get("wheelbase", 2.4))
	var body := CarBody.create(b.paint)
	body.set_headlights(true)
	# Chassis origin sits (tyre radius - stock wheel height - drop) above the floor.
	var origin_y := s.tire_radius - CarBody.WHEEL_Y - s.drop_m
	body.position = Vector3(0, origin_y, 0)
	root.add_child(body)
	var track_f := float(d.get("track_front", 1.42)) / 2.0 + s.track_delta_m
	var track_r := float(d.get("track_rear", 1.42)) / 2.0 + s.track_delta_m
	var pos := [Vector3(track_f, 0, wb / 2.0), Vector3(-track_f, 0, wb / 2.0), Vector3(track_r, 0, -wb / 2.0), Vector3(-track_r, 0, -wb / 2.0)]
	for i in 4:
		var w := CarVisual.build_wheel(s, i % 2 == 0)
		var p: Vector3 = pos[i]
		w.position = Vector3(p.x, s.tire_radius, p.z)
		if i < 2:
			w.rotation.y = 0.12   # a little steering lock, like a parked show car
		root.add_child(w)
	# Damage shows: a battered body gets darker, duller paint.
	if b.body_condition < 0.7:
		body.paint_mat.roughness = lerpf(0.3, 0.75, 1.0 - b.body_condition)
		body.paint_mat.albedo_color = b.paint.darkened((0.7 - b.body_condition) * 0.5)
	return root
