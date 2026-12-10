extends Node3D
## Debug: renders every car (and an open engine bay) to /tmp/car_<id>_<view>.png.
## Run via tools/car_photo.tscn. Optional user args: --only=<vehicle_id> --slammed --bay=<slot> --damage
func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.25, 0.27, 0.3)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.65)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	add_child(floor_mi)
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	for vid: String in PartsDatabase.vehicles.keys():
		if args.has("only") and args["only"] != vid:
			continue
		var b := VehicleBuild.create_stock(vid)
		for s in b.installed.keys():
			b.installed[s]["condition"] = 1.0
		if args.has("slammed"):
			b.install("springs", "stancelab_coilover_springs")
		if args.has("damage"):
			b.dents = {"front": 0.7, "rear": 0.5, "left": 0.8, "right": 0.0}
			b.bent = {"fl": 3.0, "fr": 0.0, "rl": 0.0, "rr": 0.0}
		var cd := CarDisplay.create(b)
		add_child(cd)
		var views := {"front34": [Vector3(4.8, 1.5, 5.8), Vector3(0, 0.6, 0)], "rear34": [Vector3(-4.8, 1.4, -5.8), Vector3(0, 0.6, 0)],
			"side": [Vector3(8.0, 0.9, 0.0), Vector3(0, 0.6, 0)]}
		for k in views.keys():
			cam.look_at_from_position(views[k][0], views[k][1], Vector3.UP)
			await _shot("/tmp/car_%s_%s.png" % [vid, k])
		if args.has("wheeloff"):
			cd.set_wheel_off(0, true, false)
			var cp := cd.corners[0].global_position
			cam.look_at_from_position(cp + Vector3(1.9, 0.25, 0.9), cp + Vector3(-0.1, 0.12, 0), Vector3.UP)
			await _shot("/tmp/car_%s_corner.png" % vid)
			print("corner ", cp, " kids ", cd.corners[0].get_child_count(), " wheel ", cd.wheels[0].global_position)
			cd.body.visible = false
			await _shot("/tmp/car_%s_corner_nobody.png" % vid)
			cd.body.visible = true
		cd.body.open_hood(true, false)
		if args.has("bay"):
			cd.bay.highlight(args["bay"])
		var bc := cd.bay_centre()
		cam.look_at_from_position(bc + Vector3(1.3, 1.5, 1.6), bc, Vector3.UP)
		await _shot("/tmp/car_%s_bay.png" % vid)
		cd.queue_free()
		await get_tree().process_frame
	get_tree().quit()


func _shot(path: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
