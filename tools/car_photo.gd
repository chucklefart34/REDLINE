extends Node3D
## Debug: renders the car from several angles to /tmp/car_*.png.  Run via tools/car_photo.tscn
func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.25, 0.27, 0.3)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.65)
	e.ambient_light_energy = 0.6
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.light_energy = 1.3
	add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor_mi.mesh = pm
	add_child(floor_mi)
	var b := VehicleBuild.create_stock("hoshino_kestrel_87")
	var args := OS.get_cmdline_user_args()
	if args.has("--slammed"):
		b.install("springs", "stancelab_coilover_springs")
		b.install("wheels", "kinetic_forged_15x8")
		b.install("tires", "gripline_rcomp_205_50_15")
	add_child(CarDisplay.build(b))
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	var views := {"side": Vector3(7.5, 0.9, 0.0), "front34": Vector3(4.5, 1.6, 5.5), "rear34": Vector3(-4.5, 1.4, -5.5), "top": Vector3(0.01, 9, 0.5)}
	for k in views.keys():
		cam.look_at_from_position(views[k], Vector3(0, 0.6, 0), Vector3.UP)
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/car_%s.png" % k)
	get_tree().quit()
