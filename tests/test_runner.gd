extends Node
## Headless integration tests. Run:  godot --headless --fixed-fps 120 res://tests/test_runner.tscn
## Exits 0 when every check passes, 1 otherwise. CI runs this before exporting builds.

var _fails := 0


func _ready() -> void:
	print("== REDLINE integration tests ==")
	GameState.new_career("standard")
	await _test_data()
	await _test_spec_lessons()
	await _test_diff()
	await _test_drive()
	await _test_turbo_drive()
	await _test_thermal()
	await _test_tracks()
	await _test_economy()
	await _test_damage_and_loss()
	await _test_race_loop()
	await _test_screens()
	await _test_save_roundtrip()
	print("RESULT: %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
	get_tree().quit(1 if _fails > 0 else 0)


func check(cond: bool, msg: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + msg)
	if not cond:
		_fails += 1


func _fresh_build() -> VehicleBuild:
	var b := VehicleBuild.create_stock("hoshino_kestrel_87")
	for slot: String in b.installed.keys():
		b.installed[slot]["condition"] = 1.0
	return b


func _test_data() -> void:
	check(PartsDatabase.parts.size() > 60, "parts database loaded (%d)" % PartsDatabase.parts.size())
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
	var w := VehicleBuild.create_stock("hoshino_kestrel_87")
	w.install("wheels", "stancelab_mesh_15x7")
	check(not VehicleSpec.from_build(w).drivable, "mismatched tyre/rim blocks driving")
	await get_tree().process_frame


func _test_diff() -> void:
	var even := DrivetrainModel.split_force(1000.0, 1.0, 1.0, 0.0)
	check(is_equal_approx(even.x, 500.0), "diff: equal split when both wheels grip")
	var open := DrivetrainModel.split_force(1000.0, 0.1, 1.0, 0.0)
	check(open.x + open.y < 400.0, "open diff: one spinning wheel kills drive")
	var lsd := DrivetrainModel.split_force(1000.0, 0.1, 1.0, 0.5)
	check(lsd.y > lsd.x * 2.0, "LSD sends torque to the gripping wheel")
	await get_tree().process_frame


## Free-roam session with a given build; the caller frees it.
func _drive_session(b: VehicleBuild) -> FreeRoamSession:
	var fr := FreeRoamSession.new()
	add_child(fr)
	fr.start_free_roam(b)
	fr.car.player_controlled = false
	fr.car.set_auto(true)
	# Long clear run along the z=0 road, heading +X.
	fr.car.reset_to(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-380, 0.7, 0)))
	return fr


func _test_drive() -> void:
	var fr := _drive_session(_fresh_build())
	var car := fr.car
	for i in 120:
		await get_tree().physics_frame
	check(absf(car.global_position.y) < 0.1, "car settles at ride height (origin y %.3f)" % car.global_position.y)
	var start := car.global_position
	var fwd := car.global_transform.basis.z
	car.ai_throttle = 1.0
	var t := 0.0
	var t100 := -1.0
	var max_rpm := 0.0
	var max_gear := 1
	while t < 14.0 and car.speed_ms * 3.6 < 101.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		max_rpm = maxf(max_rpm, car.engine_rpm)
		max_gear = maxi(max_gear, car.gear)
		if t100 < 0.0 and car.speed_ms * 3.6 >= 100.0:
			t100 = t
	car.ai_throttle = 0.0
	check((car.global_position - start).dot(fwd) > 50.0, "throttle drives the car forward")
	check(max_gear >= 3, "automatic gearbox upshifts (gear %d)" % max_gear)
	check(max_rpm <= car.spec.engine.rev_limit + 200.0, "rev limiter holds (%.0f rpm)" % max_rpm)
	print("  INFO 0-100 km/h: %.1f s" % t100)
	check(t100 > 6.0 and t100 < 12.0, "0-100 time plausible")
	var bstart := car.global_position
	car.ai_brake = 1.0
	var bt := 0.0
	while car.speed_ms > 0.5 and bt < 8.0:
		await get_tree().physics_frame
		bt += 1.0 / 120.0
	car.ai_brake = 0.0
	var bd := car.global_position.distance_to(bstart)
	print("  INFO 100-0 km/h: %.0f m" % bd)
	check(bd > 30.0 and bd < 70.0, "stopping distance plausible")
	var yaw0 := car.global_rotation.y
	car.ai_throttle = 0.4
	car.ai_steer = 1.0
	for i in 360:
		await get_tree().physics_frame
	car.ai_throttle = 0.0
	car.ai_steer = 0.0
	check(wrapf(car.global_rotation.y - yaw0, -PI, PI) > 0.2, "steering left turns left")
	check(float(car.trip["distance_m"]) > 100.0, "trip distance recorded (%.0f m)" % float(car.trip["distance_m"]))
	fr.queue_free()
	await get_tree().process_frame


func _turbo_build() -> VehicleBuild:
	var b := _fresh_build()
	b.install("forced_induction", "takuma_tr25_turbo")
	b.install("exhaust_manifold", "sakai_turbo_manifold")
	b.install("intercooler", "polar_ic_fmic")
	b.install("ecu", "redwire_ecu_standalone")
	b.install("injectors", "vexel_inj_330")
	b.install("fuel_pump", "vexel_fuelpump_190")
	b.install("clutch", "takuma_clutch_stage2")
	return b


func _test_turbo_drive() -> void:
	var b := _turbo_build()
	var s := VehicleSpec.from_build(b)
	check(s.engine.peak_hp() > 145.0, "turbo build makes more power (%.0f hp)" % s.engine.peak_hp())
	var fr := _drive_session(b)
	var car := fr.car
	for i in 120:
		await get_tree().physics_frame
	car.ai_throttle = 1.0
	var t := 0.0
	var t100 := -1.0
	var peak := 0.0
	var at1 := -1.0
	while t < 12.0 and car.speed_ms * 3.6 < 101.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		peak = maxf(peak, car.boost_bar)
		if at1 < 0.0 and t >= 1.0:
			at1 = car.boost_bar
		if t100 < 0.0 and car.speed_ms * 3.6 >= 100.0:
			t100 = t
	print("  INFO turbo 0-100 %.1f s, boost at 1 s %.2f, peak %.2f bar" % [t100, at1, peak])
	check(peak > 0.4 and at1 < peak * 0.6, "boost builds with lag")
	check(t100 > 0.0 and t100 < 8.5, "turbo build is quicker")
	fr.queue_free()
	await get_tree().process_frame


func _test_thermal() -> void:
	var b := _turbo_build()
	b.tune["boost_bar"] = 1.0
	b.installed["radiator"]["condition"] = 0.2
	var fr := _drive_session(b)
	var car := fr.car
	await get_tree().physics_frame
	var t0 := car.coolant_c
	for i in 1200:
		car.power_kw = car.spec.engine.peak_power_kw * 0.8
		car._update_thermal(1.0 / 120.0)
	check(car.coolant_c > t0 + 10.0, "coolant rises under sustained load (%.0f C)" % car.coolant_c)
	for i in 3600:
		car.power_kw = 0.0
		car._update_thermal(1.0 / 120.0)
	check(car.coolant_c < 100.0, "engine cools off throttle (%.0f C)" % car.coolant_c)
	fr.queue_free()
	await get_tree().process_frame


func _test_tracks() -> void:
	var ok_c := 0
	var ok_s := 0
	for seed_value in [1, 22, 333, 4444, 55555]:
		var c := RaceGen.make_track({"type": "circuit", "length_m": 2500.0, "seed": seed_value})
		if bool(c["closed"]) and float(c["length"]) > 1500.0 and float(c["length"]) < 4500.0:
			ok_c += 1
		var s := RaceGen.make_track({"type": "sprint", "length_m": 4500.0, "seed": seed_value})
		if not bool(s["closed"]) and float(s["length"]) >= 4400.0:
			ok_s += 1
	check(ok_c == 5, "circuits generate for 5 seeds (%d)" % ok_c)
	check(ok_s == 5, "sprints generate without self-intersection for 5 seeds (%d)" % ok_s)
	var a := RaceGen.make_track({"type": "sprint", "length_m": 4000.0, "seed": 9})
	var b := RaceGen.make_track({"type": "sprint", "length_m": 4000.0, "seed": 9})
	check((a["points"] as PackedVector3Array) == (b["points"] as PackedVector3Array), "tracks are deterministic per seed")
	var offers := RaceGen.make_offers(0, 42)
	check(offers.size() == 3 and int(offers[2]["tier"]) == 1, "event board: easy / even / stretch")
	await get_tree().process_frame


func _test_economy() -> void:
	GameState.new_career("standard")
	var offer: Dictionary = GameState.lot_offers[0]
	var money0 := GameState.money
	check(GameState.buy_car(offer), "can buy a used car")
	check(GameState.money == money0 - int(offer["price"]), "car price deducted")
	var m1 := GameState.money
	check(GameState.buy_and_install("exhaust", "takuma_catback_225"), "buy & fit a part")
	check(GameState.money == m1 - 560, "part price deducted")
	check(GameState.inventory.size() == 1 and String(GameState.inventory[0]["id"]) == "kestrel_exhaust_oem", "old part goes to storage")
	var sold := GameState.sell_inventory(0)
	check(sold > 0 and GameState.inventory.is_empty(), "sell used part for %s" % UITheme.money(sold))
	GameState.build.installed["clutch"]["condition"] = 0.4
	var cost := Economy.repair_cost("kestrel_clutch_oem", 0.4)
	var m2 := GameState.money
	check(GameState.repair_part("clutch") and GameState.money == m2 - cost and GameState.build.condition("clutch") == 1.0, "repair restores condition for %s" % UITheme.money(cost))
	GameState.build.installed["pistons"]["condition"] = 0.0
	check(not GameState.repair_part("pistons"), "destroyed parts can't be repaired, only replaced")
	await get_tree().process_frame


func _test_damage_and_loss() -> void:
	var b := _fresh_build()
	var line := DamageModel.impact(b, 120000.0, Vector3(0, 0, 1))
	check(b.body_condition < 1.0 and line.begins_with("Front"), "front impact damages body: " + line)
	check(b.condition("radiator") < 1.0, "front impact hits the radiator")
	var w := DamageModel.post_race(b, {"distance_m": 5000.0, "brake_kj": 6000.0, "slip_s": 10.0}, {"limiter_s": 8.0})
	check(b.condition("tires") < 1.0 and b.condition("brake_pads") < 1.0 and w.size() > 2, "post-race wear applied (%d lines)" % w.size())
	var fr := _drive_session(_fresh_build())
	var car := fr.car
	car.spec.build.installed["timing"]["condition"] = 0.05
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ev := {}
	for i in 6000:
		car.engine_rpm = 7000.0
		ev = DamageModel.live_tick(car, 1.0 / 60.0, rng)
		if not ev.is_empty():
			break
	check(not ev.is_empty() and String(ev["text"]).contains("TIMING BELT"), "worn timing belt snaps at high rpm")
	check(car.spec.build.condition("pistons") == 0.0, "snapped belt destroys pistons (interference engine)")
	fr.queue_free()
	GameState.new_career("standard")
	GameState.buy_car(GameState.lot_offers[0])
	GameState.reputation = 77
	GameState.build.body_condition = 0.0
	GameState.apply_race_result({"prizes": [100, 50, 25], "rep": 10}, {"position": 4, "dnf": true})
	check(GameState.build == null and String(GameState.last_result["lost"]) != "", "totaled car is permanently lost")
	check(GameState.reputation == 77 and not GameState.history.is_empty(), "reputation and run history persist after loss")
	check(not GameState.lot_offers.is_empty(), "a new used-car lot is ready")
	await get_tree().process_frame


func _on_race_exit(r: Dictionary, holder: Array) -> void:
	holder.append(r)


func _test_race_loop() -> void:
	GameState.new_career("standard")
	GameState.buy_car({"price": 0, "build": _fresh_build().to_dict()})
	var ev := {"tier": 0, "title": "Test Sprint", "type": "sprint", "laps": 1, "length_m": 1200.0, "entry": 150,
		"prizes": [900, 500, 250], "rep": 20, "rivals": 2, "skill": 0.85, "seed": 12345}
	var money0 := GameState.money
	check(GameState.enter_event(ev), "pay entry fee")
	var rs := RaceSession.new()
	add_child(rs)
	rs.start_race(ev, GameState.build)
	check(rs.racers.size() == 3, "grid has player + 2 rivals")
	check(rs.car.frozen, "cars held during countdown")
	var ai := AIDriver.new()
	rs.add_child(ai)
	ai.setup(rs.car, rs.track.points, rs.track.closed, rs.track.lefts)
	ai.index = int(rs.racers[2]["index"])
	var holder: Array = []
	rs.exit_requested.connect(_on_race_exit.bind(holder))
	var t := 0.0
	var moved := false
	while holder.is_empty() and t < 150.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		if t > 8.0 and not moved:
			moved = rs.car.speed_ms > 5.0
	check(moved, "race starts after the countdown and cars move")
	check(not holder.is_empty(), "race finishes (%.0f s simulated)" % t)
	if not holder.is_empty():
		var result: Dictionary = holder[0]
		print("  INFO result: P%d dnf=%s time %.1f" % [int(result["position"]), result["dnf"], float(result["time"])])
		GameState.apply_race_result(ev, result)
		check(GameState.money >= money0 - 150, "prize/entry accounted (money %d -> %d)" % [money0, GameState.money])
		check(int(GameState.run["races"]) == 1, "run counts the race")
		check(float(result["distance_m"]) > 500.0, "race distance tracked for wear (%.0f m)" % float(result["distance_m"]))
	rs.queue_free()
	await get_tree().process_frame


func _test_screens() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	for s in ["menu", "garage", "events", "lot", "settings", "results"]:
		main.goto(s)
		await get_tree().process_frame
		await get_tree().process_frame
		check(main._screen != null and main._screen.get_child_count() > 0, "screen '%s' builds" % s)
	main.goto("garage")
	await get_tree().process_frame
	for tab in 5:
		GarageScreen.tab = tab
		main._screen.rebuild()
		await get_tree().process_frame
		check(main._screen.content.get_child_count() > 1, "garage tab %d builds" % tab)
	UIManager.is_portrait = true
	main._screen.rebuild()
	await get_tree().process_frame
	check(main._screen.content.get_child_count() > 1, "garage builds in portrait")
	UIManager.is_portrait = false
	GarageScreen.tab = 0
	main.queue_free()
	await get_tree().process_frame


func _test_save_roundtrip() -> void:
	GameState.new_career("hardcore")
	GameState.buy_car(GameState.lot_offers[0])
	GameState.build.install("camshaft", "orochi_cam_264")
	GameState.money = 4321
	GameState.save()
	GameState.money = 0
	GameState.build = null
	check(SaveManager.load_game(), "save loads and passes integrity check")
	GameState.load_state()
	check(GameState.money == 4321 and GameState.difficulty == "hardcore", "money and difficulty persist")
	check(GameState.build != null and GameState.build.part_id("camshaft") == "orochi_cam_264", "car and parts persist")
	GameState.new_career("standard")
	await get_tree().process_frame
