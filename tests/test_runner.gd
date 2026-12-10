extends Node
## Headless integration tests. Run:  godot --headless res://tests/test_runner.tscn
## Exits with code 0 when every check passes, 1 otherwise. Used by CI before exporting builds.

var _fails := 0
var _main: Node


func _ready() -> void:
	print("== REDLINE integration tests ==")
	await _test_data()
	await _test_spec_lessons()
	await _test_drive()
	await _test_save_roundtrip()
	await _test_diff()
	await _test_turbo_drive()
	await _test_thermal()
	await _test_bench_ui()
	print("RESULT: %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
	get_tree().quit(1 if _fails > 0 else 0)


func check(cond: bool, msg: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + msg)
	if not cond:
		_fails += 1


func _test_data() -> void:
	check(PartsDatabase.parts.size() > 50, "parts database loaded (%d)" % PartsDatabase.parts.size())
	var b := VehicleBuild.create_stock("hoshino_kestrel_87")
	var required := 0
	for slot: String in b.slots():
		if not b.is_optional_slot(slot):
			required += 1
	check(b.installed.size() == required, "stock build fills every required slot")
	await get_tree().process_frame


func _test_spec_lessons() -> void:
	var s := VehicleSpec.from_build(VehicleBuild.create_stock("hoshino_kestrel_87"))
	check(s.drivable, "stock car is drivable")
	check(s.engine.peak_hp() > 95.0 and s.engine.peak_hp() < 125.0, "stock power %.0f hp matches validator" % s.engine.peak_hp())
	var b := VehicleBuild.create_stock("hoshino_kestrel_87")
	b.install("injectors", "vexel_inj_330")
	var s2 := VehicleSpec.from_build(b)
	check(s2.engine.peak_hp() < s.engine.peak_hp() * 0.85, "big injectors on stock ECU lose power")
	var crit := false
	for n: Dictionary in s2.notes:
		if int(n["severity"]) == 2 and String(n["slot"]) == "injectors":
			crit = true
	check(crit, "inspection flags the ECU/injector mismatch")
	var w := VehicleBuild.create_stock("hoshino_kestrel_87")
	w.install("wheels", "stancelab_mesh_15x7")
	check(not VehicleSpec.from_build(w).drivable, "mismatched tyre/rim blocks driving")
	await get_tree().process_frame


func _test_drive() -> void:
	SaveManager.data["current_build"] = {}
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	await get_tree().physics_frame
	var car: CarController = _main.car
	# Open infield, 280 m of clear run along +Z.
	car.global_transform = Transform3D(Basis(), Vector3(0, 0.6, -140))
	var start := car.global_position
	var fwd := car.global_transform.basis.z
	# Let it settle on its suspension.
	for i in 120:
		await get_tree().physics_frame
	var settle_y := car.global_position.y
	check(settle_y > -0.3 and settle_y < 0.6, "car settles on its wheels (origin y %.2f)" % settle_y)
	Input.action_press("accelerate", 1.0)
	var t := 0.0
	var t100 := -1.0
	var max_rpm := 0.0
	var max_gear := 1
	while t < 14.0 and car.speed_ms * 3.6 < 101.0:
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		max_rpm = maxf(max_rpm, car.engine_rpm)
		max_gear = maxi(max_gear, car.gear)
		if int(t * 120.0) % 120 == 0:
			print("    t=%4.1f v=%5.1f km/h gear=%s rpm=%4.0f slip=%s spin=%s" % [t, car.speed_ms * 3.6, car.gear_label(), car.engine_rpm, car.clutch_slipping, car.wheelspin])
		if t100 < 0.0 and car.speed_ms * 3.6 >= 100.0:
			t100 = t
	Input.action_release("accelerate")
	var moved := (car.global_position - start).dot(fwd)
	check(moved > 50.0, "throttle drives the car FORWARD (%.0f m)" % moved)
	check(car.speed_ms > 0.0, "speed is positive going forward (%.0f km/h)" % (car.speed_ms * 3.6))
	check(max_gear >= 3, "automatic gearbox upshifts (reached gear %d)" % max_gear)
	check(max_rpm <= car.spec.engine.rev_limit + 200.0, "rev limiter holds (%.0f rpm max)" % max_rpm)
	print("  INFO 0-100 km/h: %s s" % ("%.1f" % t100 if t100 > 0.0 else "not reached"))
	check(t100 > 6.0 and t100 < 14.0, "0-100 time in a plausible range")
	var up := car.global_transform.basis.y
	check(up.y > 0.9, "car stays upright")
	# Braking from speed
	var v0 := car.speed_ms
	var bstart := car.global_position
	Input.action_press("brake", 1.0)
	var bt := 0.0
	while car.speed_ms > 0.5 and bt < 8.0:
		await get_tree().physics_frame
		bt += 1.0 / Engine.physics_ticks_per_second
	print("  INFO braking from %.0f km/h took %.1f s" % [v0 * 3.6, bt])
	for i in 30:
		await get_tree().physics_frame
	Input.action_release("brake")
	var bdist := car.global_position.distance_to(bstart)
	print("  INFO stopping distance %.0f m" % bdist)
	check(bdist > 30.0 and bdist < 70.0, "100-0 stopping distance plausible for worn pads/tyres")
	check(absf(car.speed_ms) < 2.0, "brakes stop the car (%.1f km/h)" % (absf(car.speed_ms) * 3.6))
	# Steering: drive slowly and turn left
	car.global_transform = Transform3D(Basis(), Vector3(0, 0.6, -140))
	car.linear_velocity = Vector3.ZERO
	await get_tree().physics_frame
	var yaw0 := car.global_rotation.y
	Input.action_press("accelerate", 0.4)
	Input.action_press("steer_left", 1.0)
	for i in 360:
		await get_tree().physics_frame
		if i % 60 == 0:
			print("    steer t=%.1f v=%.1f km/h steer=%.2f yaw=%.2f" % [i / 120.0, car.speed_ms * 3.6, car.steer, car.global_rotation.y - yaw0])
	Input.action_release("accelerate")
	Input.action_release("steer_left")
	var dyaw := wrapf(car.global_rotation.y - yaw0, -PI, PI)
	check(dyaw > 0.2, "steer_left turns the car left (yaw %+.2f rad)" % dyaw)
	_main.queue_free()
	await get_tree().process_frame


func _test_save_roundtrip() -> void:
	var b := VehicleBuild.create_stock("hoshino_kestrel_87")
	b.install("camshaft", "orochi_cam_264")
	SaveManager.data["current_build"] = b.to_dict()
	check(SaveManager.save_game(), "save written")
	SaveManager.data = {}
	check(SaveManager.load_game(), "save loads and passes integrity check")
	var b2 := VehicleBuild.from_dict(SaveManager.data.get("current_build", {}))
	check(b2 != null and b2.part_id("camshaft") == "orochi_cam_264", "build survives save/load")
	await get_tree().process_frame


func _test_diff() -> void:
	var even := DrivetrainModel.split_force(1000.0, 1.0, 1.0, 0.0)
	check(is_equal_approx(even.x, 500.0) and is_equal_approx(even.y, 500.0), "diff: equal split when both wheels grip")
	var open := DrivetrainModel.split_force(1000.0, 0.1, 1.0, 0.0)
	check(open.x + open.y < 400.0, "open diff: one spinning wheel kills total drive (%.0f N)" % (open.x + open.y))
	var lsd := DrivetrainModel.split_force(1000.0, 0.1, 1.0, 0.5)
	check(lsd.y > lsd.x * 2.0 and lsd.x + lsd.y > open.x + open.y * 1.5, "LSD sends torque to the gripping wheel (%.0f / %.0f N)" % [lsd.x, lsd.y])
	var rev := DrivetrainModel.split_force(-1000.0, 0.1, 1.0, 0.5)
	check(rev.x < 0.0 and rev.y < 0.0, "diff split keeps sign in reverse")
	await get_tree().process_frame


func _turbo_build() -> VehicleBuild:
	var b := VehicleBuild.create_stock("hoshino_kestrel_87")
	b.install("forced_induction", "takuma_tr25_turbo")
	b.install("exhaust_manifold", "sakai_turbo_manifold")
	b.install("intercooler", "polar_ic_fmic")
	b.install("ecu", "redwire_ecu_standalone")
	b.install("injectors", "vexel_inj_330")
	b.install("fuel_pump", "vexel_fuelpump_190")
	b.install("clutch", "takuma_clutch_stage2")
	b.install("timing", "hk16_timing_oem")
	return b


func _test_turbo_drive() -> void:
	var b := _turbo_build()
	var s := VehicleSpec.from_build(b)
	check(s.drivable, "turbo build is drivable")
	check(s.engine.peak_hp() > 145.0, "turbo build makes more power (%.0f hp)" % s.engine.peak_hp())
	var stock_ecu := _turbo_build()
	stock_ecu.install("ecu", "hk16_ecu_oem")
	var crit := false
	for n: Dictionary in VehicleSpec.from_build(stock_ecu).notes:
		if int(n["severity"]) == 2 and String(n["slot"]) == "ecu":
			crit = true
	check(crit, "inspection: turbo on stock ECU is critical")
	b.tune["boost_bar"] = 0.9
	check(VehicleSpec.from_build(b).engine.boost_target > s.engine.boost_target, "tuned boost is honoured")
	b.tune.erase("boost_bar")
	SaveManager.data["current_build"] = b.to_dict()
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	await get_tree().physics_frame
	var car: CarController = _main.car
	car.global_transform = Transform3D(Basis(), Vector3(0, 0.6, -140))
	for i in 120:
		await get_tree().physics_frame
	Input.action_press("accelerate", 1.0)
	var t := 0.0
	var t100 := -1.0
	var peak_boost := 0.0
	var boost_at_1s := -1.0
	while t < 12.0 and car.speed_ms * 3.6 < 101.0:
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		peak_boost = maxf(peak_boost, car.boost_bar)
		if boost_at_1s < 0.0 and t >= 1.0:
			boost_at_1s = car.boost_bar
		if t100 < 0.0 and car.speed_ms * 3.6 >= 100.0:
			t100 = t
	Input.action_release("accelerate")
	print("  INFO turbo 0-100 km/h %.1f s, boost after 1 s %.2f bar, peak %.2f bar" % [t100, boost_at_1s, peak_boost])
	check(peak_boost > 0.4, "boost builds while driving")
	check(boost_at_1s < peak_boost * 0.6, "turbo lag: little boost in the first second")
	check(t100 > 0.0 and t100 < 8.5, "turbo build is quicker to 100 km/h than stock")
	_main.queue_free()
	await get_tree().process_frame


func _test_thermal() -> void:
	# Sit still at full throttle in neutral vs. pulling hard in a low gear at low speed:
	# use a car with a weak radiator and big power, held against the brakes (dyno-style load).
	var b := _turbo_build()
	b.tune["boost_bar"] = 1.0
	b.installed["radiator"]["condition"] = 0.2
	SaveManager.data["current_build"] = b.to_dict()
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	await get_tree().physics_frame
	var car: CarController = _main.car
	car.global_transform = Transform3D(Basis(), Vector3(0, 0.6, -140))
	for i in 60:
		await get_tree().physics_frame
	var t0 := car.coolant_c
	# Simulate sustained high load at low airflow directly through the thermal model.
	for i in 1200:
		car.power_kw = car.spec.engine.peak_power_kw * 0.8
		car._update_thermal(1.0 / 120.0)
	print("  INFO coolant %.0f -> %.0f C after 10 s heavy load at standstill airflow" % [t0, car.coolant_c])
	check(car.coolant_c > t0 + 10.0, "coolant temperature rises under sustained load with poor airflow")
	for i in 3600:
		car.power_kw = 0.0
		car._update_thermal(1.0 / 120.0)
	check(car.coolant_c < 100.0, "engine cools back down off throttle (%.0f C)" % car.coolant_c)
	_main.queue_free()
	await get_tree().process_frame


func _test_bench_ui() -> void:
	var b := _turbo_build()
	b.install("transmission", "takuma_t50_closeratio")
	b.install("differential", "takuma_lsd_430")
	var bench := GarageBench.new()
	add_child(bench)
	for portrait in [false, true]:
		UIManager.is_portrait = portrait
		bench.open(b, VehicleSpec.from_build(b))
		await get_tree().process_frame
		await get_tree().process_frame
		var sliders := bench.find_children("*", "HSlider", true, false)
		var opts := bench.find_children("*", "OptionButton", true, false)
		check(opts.size() == b.slots().size(), "bench (%s) lists every slot (%d)" % ["portrait" if portrait else "landscape", opts.size()])
		check(sliders.size() == 8, "bench (%s) shows rev/boost/final-drive/5 gear sliders (%d)" % ["portrait" if portrait else "landscape", sliders.size()])
	bench._set_gear_ratio(3.4, 0)
	var s2 := VehicleSpec.from_build(b)
	check(is_equal_approx(s2.drivetrain.ratios[0], 3.4), "gear ratio tune is applied (1st = %.2f)" % s2.drivetrain.ratios[0])
	bench.queue_free()
	UIManager.is_portrait = false
	await get_tree().process_frame
