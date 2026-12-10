extends Node
## Headless integration tests. Run:  godot --headless --fixed-fps 120 res://tests/test_runner.tscn
## Exits 0 when every check passes, 1 otherwise. CI runs this before exporting builds.

var _fails := 0


func _ready() -> void:
	print("== REDLINE integration tests ==")
	GameState.new_career("standard")
	SaveManager.set_setting("free_roam_time", "night")
	print("  TIME %.0f s before _test_data" % (Time.get_ticks_msec() / 1000.0))
	await _test_data()
	print("  TIME %.0f s before _test_spec_lessons" % (Time.get_ticks_msec() / 1000.0))
	await _test_spec_lessons()
	print("  TIME %.0f s before _test_diff" % (Time.get_ticks_msec() / 1000.0))
	await _test_diff()
	print("  TIME %.0f s before _test_drive" % (Time.get_ticks_msec() / 1000.0))
	await _test_drive()
	print("  TIME %.0f s before _test_turbo_drive" % (Time.get_ticks_msec() / 1000.0))
	await _test_turbo_drive()
	print("  TIME %.0f s before _test_thermal" % (Time.get_ticks_msec() / 1000.0))
	await _test_thermal()
	print("  TIME %.0f s before _test_tracks" % (Time.get_ticks_msec() / 1000.0))
	await _test_tracks()
	print("  TIME %.0f s before _test_economy" % (Time.get_ticks_msec() / 1000.0))
	await _test_economy()
	print("  TIME %.0f s before _test_damage_and_loss" % (Time.get_ticks_msec() / 1000.0))
	await _test_damage_and_loss()
	print("  TIME %.0f s before _test_race_loop" % (Time.get_ticks_msec() / 1000.0))
	await _test_race_loop()
	print("  TIME %.0f s before _test_screens" % (Time.get_ticks_msec() / 1000.0))
	await _test_screens()
	print("  TIME %.0f s before _test_lineup" % (Time.get_ticks_msec() / 1000.0))
	await _test_lineup()
	print("  TIME %.0f s before _test_powertrain" % (Time.get_ticks_msec() / 1000.0))
	await _test_powertrain()
	print("  TIME %.0f s before _test_tyres_brakes_arb" % (Time.get_ticks_msec() / 1000.0))
	await _test_tyres_brakes_arb()
	print("  TIME %.0f s before _test_engine_bay" % (Time.get_ticks_msec() / 1000.0))
	await _test_engine_bay()
	print("  TIME %.0f s before _test_dealership" % (Time.get_ticks_msec() / 1000.0))
	await _test_dealership()
	print("  TIME %.0f s before _test_visible_damage" % (Time.get_ticks_msec() / 1000.0))
	await _test_visible_damage()
	print("  TIME %.0f s before _test_alignment" % (Time.get_ticks_msec() / 1000.0))
	await _test_alignment()
	print("  TIME %.0f s before _test_garage_lift" % (Time.get_ticks_msec() / 1000.0))
	await _test_garage_lift()
	print("  TIME %.0f s before _test_time_of_day" % (Time.get_ticks_msec() / 1000.0))
	await _test_time_of_day()
	print("  TIME %.0f s before _test_rivals" % (Time.get_ticks_msec() / 1000.0))
	await _test_rivals()
	print("  TIME %.0f s before _test_rain" % (Time.get_ticks_msec() / 1000.0))
	await _test_rain()
	print("  TIME %.0f s before _test_damage_depth" % (Time.get_ticks_msec() / 1000.0))
	await _test_damage_depth()
	print("  TIME %.0f s before _test_progression" % (Time.get_ticks_msec() / 1000.0))
	await _test_progression()
	print("  TIME %.0f s before _test_free_roam_world" % (Time.get_ticks_msec() / 1000.0))
	await _test_free_roam_world()
	print("  TIME %.0f s before _test_phone" % (Time.get_ticks_msec() / 1000.0))
	await _test_phone()
	print("  TIME %.0f s before _test_save_roundtrip" % (Time.get_ticks_msec() / 1000.0))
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
	print("  INFO turbo 0-100 %.1f s, boost at 1 s %.2f, peak %.2f bar, at %s v=%.1f gear %s" % [t100, at1, peak, str(car.global_position.round()), car.speed_ms, car.gear_label()])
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
	var old_exhaust := GameState.build.part_id("exhaust")
	check(GameState.buy_and_install("exhaust", "takuma_catback_225"), "buy & fit a part")
	check(GameState.money == m1 - 560, "part price deducted")
	check(GameState.inventory.size() == 1 and String(GameState.inventory[0]["id"]) == old_exhaust, "old part goes to storage (%s)" % old_exhaust)
	var sold := GameState.sell_inventory(0)
	check(sold > 0 and GameState.inventory.is_empty(), "sell used part for %s" % UITheme.money(sold))
	GameState.build.installed["clutch"]["condition"] = 0.4
	var cost := Economy.repair_cost(GameState.build.part_id("clutch"), 0.4)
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
	for s in ["menu", "garage", "events", "settings", "results", "controls"]:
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



func _test_lineup() -> void:
	for vid: String in PartsDatabase.vehicles.keys():
		var b := VehicleBuild.create_stock(vid)
		for slot: String in b.installed.keys():
			b.installed[slot]["condition"] = 1.0
		var s := VehicleSpec.from_build(b)
		var crit := 0
		for n: Dictionary in s.notes:
			crit += 1 if int(n["severity"]) == 2 else 0
		check(s.drivable and crit == 0, "%s: drivable, no critical issues (%d hp, %d kg)" % [vid, int(s.engine.peak_hp()), int(s.mass_kg)])
		var fr := _drive_session(b)
		var car := fr.car
		for i in 60:
			await get_tree().physics_frame
		var start := car.global_position
		car.ai_throttle = 1.0
		for i in 480:
			await get_tree().physics_frame
		var moved := (car.global_position - start).dot(car.global_transform.basis.z)
		check(moved > 20.0 and car.pt.running, "%s drives (%.0f m in 4 s, %s)" % [vid, moved, String(b.def.get("layout", ""))])
		fr.queue_free()
		await get_tree().process_frame


func _test_powertrain() -> void:
	var fr := _drive_session(_fresh_build())
	var car := fr.car
	for i in 60:
		await get_tree().physics_frame
	check(car.pt.running and absf(car.pt.rpm - EngineModel.IDLE_RPM) < 250.0, "engine idles in gear at standstill (auto clutch) (%.0f rpm)" % car.pt.rpm)
	car.ai_throttle = 0.6
	var min_rpm := 9999.0
	for i in 240:
		await get_tree().physics_frame
		min_rpm = minf(min_rpm, car.pt.rpm)
	check(min_rpm > 600.0 and car.speed_ms > 3.0, "auto clutch launches without bogging (min %.0f rpm)" % min_rpm)
	# Downshift rev-match: rpm should rise toward the lower gear's speed during the shift.
	car.set_auto(false)
	car.ai_throttle = 1.0
	while car.pt.gear < 3:
		if car.pt.rpm > 6500.0 and not car.pt.shifting():
			car.pt.request_shift(car.pt.gear + 1)
		await get_tree().physics_frame
	car.ai_throttle = 0.0
	while car.pt.rpm > 3600.0:
		await get_tree().physics_frame
	var before := car.pt.rpm
	car.pt.request_shift(2)
	var peak := before
	for i in 60:
		await get_tree().physics_frame
		peak = maxf(peak, car.pt.rpm)
	check(car.pt.gear == 2 and peak > before + 500.0, "downshift blips to match revs (%.0f -> %.0f rpm)" % [before, peak])
	# Manual clutch pedal: dumping the clutch at a standstill without throttle stalls the engine.
	car.reset_to(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-380, 0.7, 0)))
	for i in 30:
		await get_tree().physics_frame
	car.set_auto(false)
	car.pt.clutch_pedal = 1.0
	car.pt.select_gear(1)
	car.pt.clutch_pedal = 0.0
	car.ai_throttle = 0.0
	for i in 60:
		car.pt.clutch_pedal = 0.0
		car.pt.step(1.0 / 120.0, 0.0, 0.0, 0.0, 1.0, false)
	check(not car.pt.running, "manual clutch: dumping it at standstill stalls the engine")
	car.pt.clutch_pedal = 1.0
	car.pt.step(1.0 / 120.0, 0.0, 0.0, 0.0, 1.0, false)
	check(car.pt.running, "pressing the clutch restarts the engine")
	car.pt.clutch_pedal = 0.0
	check(not car.pt.select_gear(3), "H-shifter: changing gear without the clutch grinds (refused)")
	car.pt.clutch_pedal = -1.0
	fr.queue_free()
	await get_tree().process_frame


func _test_tyres_brakes_arb() -> void:
	var b := _fresh_build()
	b.install("tires", "gripline_rcomp_205_50_15")
	b.install("wheels", "stancelab_mesh_15x7")
	var fr := _drive_session(b)
	var car := fr.car
	await get_tree().physics_frame
	car.tyre_c = Vector2(30, 30)
	var cold := car._tyre_grip(30.0)
	var warm := car._tyre_grip(92.0)
	check(cold < warm - 0.1, "R-comps grip far less cold (%.2f) than warm (%.2f)" % [cold, warm])
	car.speed_ms = 30.0
	car.brake_input = 1.0
	for i in 600:
		car._update_brakes(1.0 / 120.0)
	check(car.brake_c > 300.0, "hard braking heats the brakes (%.0f C)" % car.brake_c)
	car.brake_c = 600.0
	car._update_brakes(0.0)
	check(car.brake_fade > 0.1, "overheated organic pads fade (%.0f%% loss)" % (car.brake_fade * 100.0))
	fr.queue_free()
	await get_tree().process_frame
	# Anti-roll bars: stiffer bars = less body roll in the same steady turn.
	var rolls: Array[float] = []
	for bars in ["kestrel_sway_oem", "stancelab_sway_adj"]:
		var rb := _fresh_build()
		rb.install("sway_bars", bars)
		var f2 := _drive_session(rb)
		var c2 := f2.car
		c2.reset_to(Transform3D(Basis(), Vector3(0, 0.7, 50)))
		for i in 60:
			await get_tree().physics_frame
		c2.ai_throttle = 0.5
		for i in 240:
			await get_tree().physics_frame
		c2.ai_steer = 0.6
		c2.ai_throttle = 0.35
		var roll_sum := 0.0
		for i in 240:
			await get_tree().physics_frame
			if i > 120:
				roll_sum += absf(c2.global_transform.basis.x.y)
		rolls.append(roll_sum / 120.0)
		f2.queue_free()
		await get_tree().process_frame
	check(rolls[1] < rolls[0] * 0.95, "stiffer anti-roll bars reduce body roll (%.4f -> %.4f)" % [rolls[0], rolls[1]])


func _test_engine_bay() -> void:
	var b := _fresh_build()
	var cd := CarDisplay.create(b)
	add_child(cd)
	await get_tree().process_frame
	check(cd.bay.slots.has("head") and cd.bay.slots.has("radiator") and cd.bay.slots.has("injectors"), "engine bay shows head, radiator, injectors")
	var piston: MeshInstance3D = cd.bay.slots["pistons"][0]
	check(not piston.visible, "internals hidden normally")
	cd.bay.highlight("pistons")
	check(piston.visible and piston.material_overlay != null, "selecting pistons shows them in x-ray, highlighted")
	cd.body.open_hood(true, false)
	check(cd.body.hood_pivot.rotation.x > 1.0, "hood opens")
	var stock_col: Color = (cd.bay.slots["head"][0] as MeshInstance3D).material_override.albedo_color
	cd.queue_free()
	b.install("head", "sakai_head_ported")
	var cd2 := CarDisplay.create(b)
	add_child(cd2)
	var new_col: Color = (cd2.bay.slots["head"][0] as MeshInstance3D).material_override.albedo_color
	check(new_col.v > stock_col.v + 0.1, "ported head looks different (polished) after the swap")
	var worn := _fresh_build()
	worn.installed["radiator"]["condition"] = 0.1
	var cd3 := CarDisplay.create(worn)
	add_child(cd3)
	var wc: Color = (cd3.bay.slots["radiator"][0] as MeshInstance3D).material_override.albedo_color
	var nc: Color = (cd2.bay.slots["radiator"][0] as MeshInstance3D).material_override.albedo_color
	check(wc.v < nc.v, "a worn radiator looks corroded")
	cd3.bay.show_wear(true)
	check((cd3.bay.slots["radiator"][0] as MeshInstance3D).material_overlay != null, "wear check flags parts that need replacing")
	for vid: String in PartsDatabase.vehicles.keys():
		var vd := CarDisplay.create(VehicleBuild.create_stock(vid))
		add_child(vd)
		check(vd.bay.slots.size() > 12, "%s engine bay builds (%d part groups)" % [vid, vd.bay.slots.size()])
		vd.queue_free()
	cd2.queue_free()
	cd3.queue_free()
	check(UITheme.font_heading() != ThemeDB.fallback_font, "custom heading font loads")
	await get_tree().process_frame


func _test_dealership() -> void:
	GameState.new_career("standard")
	var stock := GameState.dealer_stock()
	check(stock.size() == PartsDatabase.vehicles.size(), "dealer lists every model")
	var locked := 0
	for e: Dictionary in stock:
		locked += 0 if bool(e["unlocked"]) else 1
	check(locked >= 2, "higher-tier models are locked at 0 reputation (%d locked)" % locked)
	# On foot at the used lot: buying spawns the car there.
	var fr := FreeRoamSession.new()
	add_child(fr)
	fr.start_free_roam(null, true)
	await get_tree().process_frame
	check(fr.on_foot and fr._shop != null, "no car: start on foot with the used lot open")
	var offer: Dictionary = GameState.lot_offers[0]
	var err := fr.buy("lot", offer)
	await get_tree().process_frame
	check(err == "" and fr.car != null and GameState.build != null, "buying at the lot spawns your new car")
	check(fr.car.global_position.distance_to(fr.map.locations["lot"]["exit"].origin) < 3.0, "new car waits at the lot exit")
	# Trade-in at the dealer for the cheapest unlocked model.
	GameState.money = 20000
	var first: Dictionary = GameState.dealer_stock()[0]
	var credit := Economy.car_value(GameState.build)
	var m0 := GameState.money
	err = fr.buy("dealer", first)
	await get_tree().process_frame
	check(err == "", "dealer purchase with trade-in")
	check(GameState.money == m0 + credit - int(first["price"]), "trade-in credit applied (%s)" % UITheme.money(credit))
	check(String(GameState.history[0].get("outcome", "")).begins_with("Traded in"), "old run ends as traded in")
	# Driving into the marker shows the prompt.
	fr.car.reset_to(Transform3D(Basis(), fr.map.locations["dealer"]["pos"] + Vector3.UP * 0.7))
	for i in 30:
		await get_tree().physics_frame
	await get_tree().process_frame
	check(fr._near == "dealer", "pulling into the dealership marker offers to enter")
	fr.queue_free()
	GameState.new_career("standard")
	await get_tree().process_frame


func _test_visible_damage() -> void:
	var b := _fresh_build()
	DamageModel.impact(b, 60000.0, Vector3(0, 0, 1))
	check(float(b.dents["front"]) > 0.5 and float(b.dents["rear"]) == 0.0, "a front hit dents the front zone (%.2f)" % float(b.dents["front"]))
	var cd := CarDisplay.create(b)
	add_child(cd)
	await get_tree().process_frame
	var clean := CarDisplay.create(_fresh_build())
	add_child(clean)
	await get_tree().process_frame
	var shell_d: MeshInstance3D = cd.body.get_node("Shell")
	var shell_c: MeshInstance3D = clean.body.get_node("Shell")
	var vd: PackedVector3Array = shell_d.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var vc: PackedVector3Array = shell_c.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var max_front := -99.0
	var max_front_c := -99.0
	for i in vd.size():
		max_front = maxf(max_front, vd[i].z)
		max_front_c = maxf(max_front_c, vc[i].z)
	check(max_front < max_front_c - 0.05, "the nose is crushed back (%.2f m)" % (max_front_c - max_front))
	check(cd.body.bumper_state["front"] == 1 and absf(cd.body.bumper_f.rotation.z) > 0.1, "front bumper hangs off one side")
	check(cd.body.broken["head_l"] or cd.body.broken["head_r"], "a headlight is smashed")
	check(not cd.body.broken["tail_l"] and not cd.body.broken["tail_r"], "tail lights untouched by a front hit")
	b.dents["front"] = 0.95
	cd.body.apply_damage(b.dents)
	check(cd.body.bumper_state["front"] == 2 and not cd.body.bumper_f.visible, "a big enough hit knocks the bumper off")
	check(cd.body.headlights_working() == 0, "both headlights out")
	cd.queue_free()
	clean.queue_free()
	# Persist + repair
	var rt := VehicleBuild.from_dict(b.to_dict())
	check(absf(float(rt.dents["front"]) - 0.95) < 0.001, "dents survive save/load")
	GameState.build = rt
	GameState.money = 50000
	GameState.repair_body()
	check(float(GameState.build.dents["front"]) == 0.0, "body repair straightens the panels")
	# Live: smoke and steam
	var sb := _fresh_build()
	sb.installed["radiator"]["condition"] = 0.1
	sb.installed["pistons"]["condition"] = 0.1
	var fr := _drive_session(sb)
	await get_tree().physics_frame
	fr.car.throttle = 1.0
	var lv := fr.car.fx.levels()
	check(float(lv["steam"]) > 0.5, "a holed radiator steams (%.2f)" % float(lv["steam"]))
	check(float(lv["oil_smoke"]) > 0.3, "worn pistons smoke under load (%.2f)" % float(lv["oil_smoke"]))
	check(fr.car.fx.tyre.size() >= 2, "tyre smoke emitters on the driven wheels")
	# Live crash: the session dents the car and a big hit throws the bumper on the road.
	fr.car.linear_velocity = fr.car.global_transform.basis.z * 20.0
	fr._on_impact(200000.0, Vector3(0, 0, 1))
	await get_tree().physics_frame
	check(fr.car.body.bumper_state["front"] == 2 and fr.car.body.bumper_f == null, "bumper falls off the moving car")
	check(get_tree().current_scene.find_child("LooseBumper", true, false) != null, "loose bumper lands in the world")
	check(fr.car.headlight == null or fr.car.headlight.light_energy < 6.0, "smashed lamps light less")
	fr.queue_free()
	GameState.new_career("standard")
	await get_tree().process_frame


func _test_alignment() -> void:
	check(Alignment.lateral_mult(-2.5) > Alignment.lateral_mult(0.0) and Alignment.lateral_mult(-2.5) > Alignment.lateral_mult(-4.5), "cornering grip peaks near -2.5 deg camber")
	check(Alignment.long_mult(-3.5) < Alignment.long_mult(-0.5), "big camber costs braking/traction grip")
	var b := _fresh_build()
	var r := Alignment.range_of(b, "camber_f")
	check(r.y - r.x <= 1.01, "stock bolts: only ±0.5 deg of camber adjustment")
	check(not Alignment.adjustable(b, "caster"), "stock caster is fixed")
	b.set_tune("camber_f", -4.0)
	check(Alignment.value(b, "camber_f") >= r.x - 0.001, "camber setting clamped to what the hardware allows (%.1f)" % Alignment.value(b, "camber_f"))
	b.install("springs", "stancelab_lowering_springs")
	check(Alignment.stock_value(b, "camber_f") < -1.5, "lowering springs pull camber negative by themselves (%.1f)" % Alignment.stock_value(b, "camber_f"))
	b.install("springs", "stancelab_coilover_springs")
	check(Alignment.adjustable(b, "caster") and Alignment.range_of(b, "camber_f").x <= -4.0, "camber plates unlock the full range")
	b.set_tune("camber_f", -4.0)
	b.set_tune("toe_f", 2.0)
	check(Alignment.tyre_wear_mult(b) > 1.3, "aggressive camber + toe wears tyres faster (x%.2f)" % Alignment.tyre_wear_mult(b))
	check(Alignment.notes(b).size() > 0, "mechanic explains the alignment")
	# Physics: same steady turn, more lateral grip with sensible camber.
	for cam in [0.5, -2.5]:
		var ab := _fresh_build()
		ab.install("springs", "stancelab_coilover_springs")
		ab.set_tune("camber_f", cam)
		ab.set_tune("camber_r", cam)
		var fr := _drive_session(ab)
		fr.car.reset_to(Transform3D(Basis(), Vector3(0, 0.7, 50)))
		check(absf(fr.car._cam.x - cam) < 0.01, "car uses the tuned camber (%.1f)" % fr.car._cam.x)
		var ang: Vector2 = fr.car._wheel_angles[0]
		check(signf(ang.x) == signf(-cam) or cam == 0.0, "wheel visual leans with camber")
		fr.queue_free()
		await get_tree().process_frame
	# Caliper stays still while the wheel turns.
	var fr2 := _drive_session(_fresh_build())
	fr2.car.ai_throttle = 0.6
	for i in 90:
		await get_tree().physics_frame
	await get_tree().process_frame
	var cal: Node3D = fr2.car._calipers[0]
	var up_before := cal.global_transform.basis.y
	for i in 20:
		await get_tree().physics_frame
	await get_tree().process_frame
	check(cal.global_transform.basis.y.dot(up_before) > 0.98, "brake caliper doesn't spin with the wheel")
	fr2.queue_free()
	await get_tree().process_frame


func _test_garage_lift() -> void:
	GameState.build = _fresh_build()
	var gw := GarageWorld.new()
	add_child(gw)
	await get_tree().process_frame
	check(gw.display != null and gw.display.corners.size() == 4, "car has four suspension corners")
	check(gw.display.corners[0].slots.has("springs") and gw.display.corners[0].slots.has("rotors"), "corner shows spring, damper and brake disc")
	gw.set_lift(true)
	for i in 120:
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	check(gw.display.position.y > 1.0, "lift raises the car (%.2f m)" % gw.display.position.y)
	var w0 := gw.display.wheels[0].position
	gw.set_wheel_off(true)
	await get_tree().create_timer(1.2).timeout
	check(gw.display.wheels[0].position.distance_to(w0) > 0.5, "front-left wheel comes off")
	var rotor_left_on_hub := false
	for n in gw.display.corners[0].slots.get("rotors", []):
		rotor_left_on_hub = true
	check(rotor_left_on_hub, "brake disc stays on the hub")
	# Install animation: swapping springs plays on the corner.
	GameState.build.install("springs", "stancelab_lowering_springs")
	GameState.save()
	await get_tree().process_frame
	var spring: Node3D = gw.display.corners[0].get_node("Spring")
	await get_tree().create_timer(0.05).timeout
	check(spring != null, "new springs shown on the corner")
	gw.set_wheel_off(false)
	gw.set_lift(false)
	await get_tree().create_timer(2.0).timeout
	check(gw.display.position.y < 0.01, "lift comes back down")
	gw.queue_free()
	GameState.new_career("standard")
	await get_tree().process_frame


func _test_time_of_day() -> void:
	var a := Atmosphere.create("dusk")
	add_child(a)
	check(a.sun.visible and a.sun.light_color.g < 0.7, "dusk: low orange sun")
	a.apply("dawn")
	check(a.env_node.environment.fog_density > 0.0035, "dawn: morning mist")
	check(float(Art.building_material().get_shader_parameter("lit_ratio")) < 0.2, "dawn: most windows dark")
	a.apply("night")
	check(not a.sun.visible and float(Art.building_material().get_shader_parameter("lit_ratio")) > 0.25, "night: no sun, city lit")
	a.queue_free()
	check(Atmosphere.ambient_for("dawn") < Atmosphere.ambient_for("dusk"), "dawn air is colder than dusk")
	var offers := RaceGen.make_offers(1, 99)
	var times := {}
	for k in 30:
		for ev: Dictionary in RaceGen.make_offers(1, k):
			times[String(ev["time"])] = true
	check(times.size() == 3 and offers[0].has("time"), "events run at night, dusk and dawn")
	SaveManager.set_setting("free_roam_time", "dawn")
	var fr := _drive_session(_fresh_build())
	check(absf(fr.car.ambient_c - 13.0) < 0.1 and fr.car.tyre_c.x < 40.0, "dawn: cold air (%.0f C), cold tyres (%.0f C)" % [fr.car.ambient_c, fr.car.tyre_c.x])
	fr.queue_free()
	SaveManager.set_setting("free_roam_time", "night")
	Atmosphere.current = "night"
	await get_tree().process_frame


func _test_rivals() -> void:
	GameState.new_career("standard")
	check(GameState.rivals.size() == 5, "five named rivals on the roster")
	check(AIDriver.mistake_rate(0.25, 1.0) > 5.0 * AIDriver.mistake_rate(0.95, 1.0), "nervous drivers crack under pressure far more than steady ones")
	check(AIDriver.mistake_rate(0.25, 0.0) < 0.01, "no pressure, almost no mistakes")
	GameState.buy_car({"price": 0, "build": _fresh_build().to_dict()})
	# A race with Kaz (dirty) in it; the player car is driven by an AI too.
	var ev := {"tier": 0, "title": "Test Sprint", "type": "sprint", "laps": 1, "length_m": 1900.0, "entry": 0,
		"prizes": [900, 500, 250], "rep": 20, "rivals": 3, "skill": 0.85, "seed": 4242, "rival_id": "kaz", "time": "night"}
	var rs := RaceSession.new()
	add_child(rs)
	rs.start_race(ev, GameState.build)
	check(not rs.nemesis.is_empty() and String(rs._nemesis_racer["name"]).contains("Redzone"), "named rival is on the grid")
	var nem_ai: AIDriver = rs._nemesis_racer["ai"]
	check(nem_ai.personality == "dirty" and nem_ai.aggression > 0.8, "rival drives with their personality")
	check(nem_ai.others.size() == 4, "AI sees every car in the race")
	# Make the back-row AI much quicker than the front row so it has to get past.
	var slow: AIDriver = rs.racers[0]["ai"]
	var fast: AIDriver = rs.racers[2]["ai"]
	slow.skill = 0.45
	slow.set_personality("clean")
	fast.skill = 1.0
	fast.set_personality("steady")
	var pai := AIDriver.new()
	rs.add_child(pai)
	pai.setup(rs.car, rs.track.points, rs.track.closed, rs.track.lefts)
	pai.index = int(rs.racers[3]["index"])
	var holder: Array = []
	rs.exit_requested.connect(_on_race_exit.bind(holder))
	var t := 0.0
	var modes := {}
	var got_past := false
	while holder.is_empty() and t < 150.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		for r: Dictionary in rs.racers:
			if r["ai"] != null:
				modes[(r["ai"] as AIDriver).mode] = true
		if float(rs.racers[2]["progress"]) > float(rs.racers[0]["progress"]) + 5.0:
			got_past = true
	check(fast.overtakes_tried > 0, "quick driver goes for overtakes (%d tries)" % fast.overtakes_tried)
	check(got_past, "and gets past the slow car")
	check(modes.has("overtake") and modes.has("defend"), "AI overtakes and defends during a race (%s)" % str(modes.keys()))
	if not holder.is_empty():
		var result: Dictionary = holder[0]
		check(result.has("rival_pos"), "result records where the rival finished (P%d)" % int(result.get("rival_pos", 0)))
		GameState.apply_race_result(ev, result)
		var kaz := GameState.rival_by_id("kaz")
		check(int(kaz["met"]) == 1 and int(kaz["heat"]) == 1, "rival remembers the race")
		check(GameState.last_result.has("rival") and String(GameState.last_result["rival"]["line"]) != "", "rival has something to say afterwards")
	rs.queue_free()
	await get_tree().process_frame
	# Enough heat -> pink slip offered. Winning hands you their keys.
	var kaz2 := GameState.rival_by_id("kaz")
	kaz2["heat"] = Rivals.PINK_HEAT
	GameState.refresh_events()
	var pink: Dictionary = {}
	for e: Dictionary in GameState.event_offers:
		if bool(e.get("pink_slip", false)):
			pink = e
	check(not pink.is_empty() and int(pink["entry"]) == 0, "a heated rival calls you out for pink slips")
	var their_vid := String(kaz2["build"]["vehicle_id"])
	GameState.apply_race_result(pink, {"position": 1, "dnf": false, "rival_pos": 2, "time": 100.0, "racers": 2})
	check(GameState.last_result.has("pink_win"), "win the pink slip")
	var m0 := GameState.money
	GameState.claim_pink_slip(true)
	check(GameState.build.vehicle_id == their_vid and GameState.money > m0, "keep their car, sell yours")
	check(int(GameState.rival_by_id("kaz")["heat"]) == 0, "rivalry cools after a pink slip")
	# Lose one and they drive off in your car, no insurance.
	var mine := GameState.build.vehicle_id
	GameState.rival_by_id("kaz")["heat"] = Rivals.PINK_HEAT
	var m1 := GameState.money
	GameState.apply_race_result(Rivals.pink_slip_event(GameState.rival_by_id("kaz"), 0, 77), {"position": 2, "dnf": false, "rival_pos": 1, "time": 100.0, "racers": 2})
	check(GameState.build == null and GameState.money == m1, "lose a pink slip: car gone, no insurance (%d -> %d)" % [m1, GameState.money])
	check(String(GameState.rival_by_id("kaz")["build"]["vehicle_id"]) == mine and bool(GameState.rival_by_id("kaz")["car_from_you"]), "the rival now drives your old car")
	var rt := GameState.to_dict()
	check((rt["rivals"] as Array).size() == 5, "rivals are saved")
	GameState.new_career("standard")
	await get_tree().process_frame


func _brake_distance(b: VehicleBuild) -> float:
	var fr := _drive_session(b)
	await get_tree().physics_frame
	fr.car.linear_velocity = fr.car.global_transform.basis.z * 27.0
	for i in 30:
		fr.car.linear_velocity = fr.car.global_transform.basis.z * 27.0
		await get_tree().physics_frame
	var p0 := fr.car.global_position
	fr.car.ai_throttle = 0.0
	fr.car.ai_brake = 1.0
	var t := 0.0
	while fr.car.speed_ms > 0.5 and t < 15.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
	var d := fr.car.global_position.distance_to(p0)
	fr.queue_free()
	await get_tree().process_frame
	return d


func _test_rain() -> void:
	var street := Atmosphere.wet_grip(70.0, 0.0, 1.0, 20.0, 1.0)
	var rcomp := Atmosphere.wet_grip(92.0, 0.0, 1.0, 20.0, 1.0)
	check(street < 1.0 and rcomp < street - 0.15, "wet: street tyres %.2f, R-comps %.2f of dry grip" % [street, rcomp])
	check(Atmosphere.wet_grip(70.0, 0.0, 0.2, 20.0, 1.0) < street - 0.1, "bald tyres are worse in the wet")
	check(Atmosphere.wet_grip(70.0, 0.0, 0.3, 45.0, 1.0) < Atmosphere.wet_grip(70.0, 0.0, 0.3, 20.0, 1.0) - 0.05, "worn tyres aquaplane at speed")
	check(Atmosphere.wet_grip(92.0, 0.0, 1.0, 45.0, 0.0) == 1.0, "dry road: no change")
	SaveManager.set_setting("free_roam_weather", "dry")
	var dry := await _brake_distance(_fresh_build())
	SaveManager.set_setting("free_roam_weather", "rain")
	var wet_d := await _brake_distance(_fresh_build())
	check(wet_d > dry * 1.15, "braking from 97 km/h: %.1f m dry, %.1f m wet" % [dry, wet_d])
	var fr := _drive_session(_fresh_build())
	await get_tree().process_frame
	await get_tree().process_frame
	check(fr.map.atmosphere.raining and fr.map.atmosphere.rain.emitting, "rain falls")
	var soaked := false
	for k: String in Art._cache.keys():
		if k.begins_with("road_"):
			soaked = float((Art._cache[k] as ShaderMaterial).get_shader_parameter("wet")) >= 0.99
	check(soaked, "road soaked")
	check(fr.car.body.wipers_on, "wipers on")
	var a0 := fr.car.body.wipers[0].basis
	await get_tree().create_timer(0.3).timeout
	check(not fr.car.body.wipers[0].basis.is_equal_approx(a0), "wipers sweep")
	fr._toggle_rain()
	for i in 3:
		await get_tree().physics_frame
	check(not fr.map.atmosphere.raining and fr.car.wet == 0.0, "rain stops from the pause menu, road grip back (raining=%s wet=%.1f weather=%s paused=%s)" % [fr.map.atmosphere.raining, fr.car.wet, Atmosphere.weather, get_tree().paused])
	fr.queue_free()
	SaveManager.set_setting("free_roam_weather", "dry")
	Atmosphere.weather = "dry"
	var offers: Array = []
	for k in 40:
		offers.append_array(RaceGen.make_offers(1, k))
	var rainy := offers.filter(func(e: Dictionary) -> bool: return String(e.get("weather", "")) == "rain").size()
	check(rainy > 10 and rainy < 60, "about a quarter of events are wet (%d of %d)" % [rainy, offers.size()])
	await get_tree().process_frame


func _test_damage_depth() -> void:
	var b := _fresh_build()
	var line := DamageModel.impact(b, 70000.0, Vector3(1, 0, 0.2))
	check(float(b.bent["fl"]) > 1.0 and line.contains("out of line"), "a side hit bends the front-left arm (%.1f°): %s" % [float(b.bent["fl"]), line])
	var ang := Alignment.wheel_angles(b, true, true, 15.0)
	var ang_r := Alignment.wheel_angles(b, true, false, 15.0)
	check(absf(ang.y) > absf(ang_r.y) + 0.01, "bent wheel visibly toes out")
	check(Alignment.bent_pull(b).x > 0.02, "car pulls toward the bent side")
	check(Alignment.notes(b).size() > 0 and Alignment.tyre_wear_mult(b) > 1.2, "mechanic flags it; tyre wear up")
	# Drive straight hands-off: the car drifts left.
	var fr := _drive_session(b)
	fr.car.player_controlled = false
	fr.car.set_auto(true)
	fr.car.ai_steer = 0.0
	fr.car.ai_throttle = 1.0
	var p0 := fr.car.global_position
	var fwd := fr.car.global_transform.basis.z
	var left := fr.car.global_transform.basis.x
	for i in 960:
		await get_tree().physics_frame
	var dp := fr.car.global_position - p0
	check(dp.dot(left) > 0.8, "hands off the wheel, it wanders %.1f m to the bent side over %.0f m" % [dp.dot(left), dp.dot(fwd)])
	fr.queue_free()
	await get_tree().process_frame
	# Visuals: scrapes, cracked glass, popped hood, missing mirror
	var vb := _fresh_build()
	vb.dents = {"front": 0.7, "rear": 0.0, "left": 0.6, "right": 0.0}
	var cd := CarDisplay.create(vb)
	add_child(cd)
	await get_tree().process_frame
	check(cd.body._scrapes != null and cd.body._scrapes.mesh.get_faces().size() > 9, "scraped paint shows on the dents")
	check(cd.body.cracked and cd.body._cracks != null, "windscreen cracked")
	check(cd.body.hood_popped and cd.body.hood_pivot.rotation.x > 0.02, "hood popped open")
	check(not (cd.body.mirrors["left"] as Node3D).visible and (cd.body.mirrors["right"] as Node3D).visible, "left mirror knocked off")
	cd.queue_free()
	# Repairs
	GameState.new_career("standard")
	GameState.buy_car({"price": 0, "build": b.to_dict()})
	GameState.money = 20000
	var c := Economy.straighten_cost(GameState.build)
	check(c > 150, "straightening costs $%d" % c)
	check(GameState.repair_suspension() and GameState.build.total_bent() == 0.0, "body shop straightens the arm")
	var vr := VehicleBuild.from_dict(vb.to_dict())
	vr.bent["rr"] = 2.0
	check(float(VehicleBuild.from_dict(vr.to_dict()).bent["rr"]) == 2.0, "bent arms are saved")
	check(Economy.panel_cost(vr) > Economy.body_repair_cost(vr.body_condition), "dents cost panel work even when the chassis is fine")
	GameState.new_career("standard")
	await get_tree().process_frame


func _test_progression() -> void:
	# Engine swap: twin-turbo six into a Kestrel.
	GameState.new_career("standard")
	GameState.buy_car({"price": 0, "build": VehicleBuild.create_stock("hoshino_kestrel_87").to_dict()})
	GameState.money = 50000
	var before := VehicleSpec.from_build(GameState.build)
	check(EngineSwaps.available(GameState.build).has("kg25") and EngineSwaps.available(GameState.build).has("ak20"), "Kestrel can take the AK20 or KG25")
	check(EngineSwaps.available(VehicleBuild.create_stock("hoshino_mira_89")).is_empty(), "front-drive Mira can't take a rear-drive swap")
	var price := EngineSwaps.price("kg25")
	check(GameState.install_swap("kg25"), "swap the KG25 in ($%d)" % price)
	var after := VehicleSpec.from_build(GameState.build)
	check(after.engine.complete and after.engine.cylinders == 6, "Kestrel now has an I6 (%d cyl)" % after.engine.cylinders)
	check(after.engine.peak_hp() > before.engine.peak_hp() * 1.45, "power (stock Kestrel exhaust and no intercooler hold it back) %d -> %d hp" % [int(before.engine.peak_hp()), int(after.engine.peak_hp())])
	check(after.drivable, "swapped car is drivable")
	check(after.engine.peak_torque_nm > GameState.build.stat("transmission", "torque_limit", 9999.0), "stock Kestrel gearbox is now the weak link")
	var rt := VehicleBuild.from_dict(GameState.build.to_dict())
	check(rt.engine_swap == "kg25" and VehicleSpec.from_build(rt).engine.cylinders == 6, "swap survives save/load")
	var shop_turbos := PartsDatabase.compatible_parts("forced_induction", rt.def).map(func(p: Dictionary) -> String: return String(p["id"]))
	check(shop_turbos.has("kg25_turbo_single") and not shop_turbos.has("takuma_tr25_turbo"), "shop now sells parts for the new engine")
	var fr := _drive_session(GameState.build)
	fr.car.ai_throttle = 1.0
	var p0 := fr.car.global_position
	for i in 480:
		await get_tree().physics_frame
	check(fr.car.global_position.distance_to(p0) > 25.0, "swapped Kestrel drives (%.0f m in 4 s)" % fr.car.global_position.distance_to(p0))
	fr.queue_free()
	await get_tree().process_frame
	# Rain tyres
	check(Atmosphere.wet_grip(62.0, 0.95, 1.0, 20.0, 1.0) > Atmosphere.wet_grip(80.0, 0.0, 1.0, 20.0, 1.0) + 0.15, "rain tyres keep grip in the wet")
	# Career arc: fifth tier, legends builds
	check(RaceGen.TIERS.size() == 5, "five tiers up to Shutoko Legends")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var legend := VehicleSpec.from_build(RaceGen.rival_build(4, rng))
	check(legend.engine.peak_hp() > 280.0 and legend.drivable, "legend-tier rivals bring %d hp" % int(legend.engine.peak_hp()))
	# The Midnight Crown
	GameState.reputation = 800
	check(not bool(GameState.crown_requirements()["ready"]), "crown locked until every rival is beaten")
	for r: Dictionary in GameState.rivals:
		r["your_wins"] = 1
	check(bool(GameState.crown_requirements()["ready"]), "crown unlocked")
	check(GameState.start_crown() and GameState.event_offers.size() == 1 and bool(GameState.event_offers[0]["crown"]), "series starts: only the crown round on offer")
	for rnd in 3:
		var ev: Dictionary = GameState.event_offers[0]
		check(String(ev["rival_id"]) == "gen", "round %d against Gen" % (rnd + 1))
		GameState.apply_race_result(ev, {"position": 1, "dnf": false, "rival_pos": 2, "time": 100.0, "racers": 6})
	check(int(GameState.career["crowns"]) == 1 and GameState.series.is_empty(), "win the series on points: crowned")
	check(GameState.last_result.has("crown") and bool(GameState.last_result["crown"]["won"]), "results screen gets the crown")
	check(GameState.event_offers.size() >= 3, "normal events resume")
	var d := GameState.to_dict()
	check(int(d["career"]["crowns"]) == 1, "career record saved")
	GameState.new_career("standard")
	await get_tree().process_frame


func _test_free_roam_world() -> void:
	GameState.new_career("standard")
	GameState.buy_car({"price": 0, "build": _fresh_build().to_dict()})
	GameState.money = 5000
	var fr := FreeRoamSession.new()
	add_child(fr)
	fr.start_free_roam(GameState.build)
	await get_tree().physics_frame
	var road := fr.map.wangan.road
	check(road.total_length > 2200.0, "Wangan loop is %.1f km" % (road.total_length / 1000.0))
	var rp := fr.map.wangan.ramp_points
	check(rp[0].y < 0.1 and rp[rp.size() - 1].y > 8.5, "on-ramp climbs from the port to deck height")
	check(fr.activities.cruisers.size() == 4, "cars cruising the loop")
	# Drive it: up the ramp and onto the expressway.
	fr.car.player_controlled = false
	fr.car.set_auto(true)
	# Up the ramp until the merge lane is level with the deck, then steer into the expressway.
	var path := PackedVector3Array()
	for p in rp:
		path.append(p)
		if p.y > 8.9 and p.x > fr.map.wangan.merge_x.x + 15.0:
			break
	var lefts := PackedVector3Array()
	for i in path.size():
		var a := path[maxi(i - 1, 0)]
		var b := path[mini(i + 1, path.size() - 1)]
		lefts.append(Vector3.UP.cross(Vector3(b.x - a.x, 0, b.z - a.z).normalized()).normalized())
	var j0 := fr.activities.nearest(path[path.size() - 1], 0)
	for k in 120:
		var idx := (j0 + 6 + k) % road.point_count()
		path.append(road.points[idx])
		lefts.append(road.lefts[idx])
	fr.car.reset_to(Transform3D(Basis(), rp[0] + Vector3(0, 0.7, -12)))
	var ai := AIDriver.new()
	fr.add_child(ai)
	ai.setup(fr.car, path, false, lefts)
	ai.skill = 0.7
	ai.max_speed = 18.0
	var on := false
	var t := 0.0
	while t < 60.0 and not on:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		on = fr.activities.on_loop(fr.car.global_position) and fr.car.global_position.y > 8.0
	check(on, "drove up the ramp and onto the expressway in %.0f s (at %s)" % [t, str(fr.car.global_position.round())])
	ai.queue_free()
	# Time trial medals pay once.
	var tg := fr.activities.targets()
	var m0 := GameState.money
	fr.activities._finish_lap(float(tg["gold"]) - 1.0)
	check(GameState.money - m0 == 4200, "gold lap pays bronze+silver+gold ($%d)" % (GameState.money - m0))
	var m1 := GameState.money
	fr.activities._finish_lap(float(tg["gold"]) - 2.0)
	check(GameState.money == m1 and float(SaveManager.setting("tt_best", 0.0)) > 0.0, "medals pay once; best lap kept")
	# Challenge a cruiser.
	var cr: Dictionary = fr.activities.cruisers[0]
	var cc: CarController = cr["car"]
	fr.car.reset_to(cc.global_transform.translated(-cc.global_transform.basis.z * 8.0 + cc.global_transform.basis.x * 3.0))
	await get_tree().physics_frame
	check(not fr.activities.challengeable().is_empty(), "pull up to a cruiser: challenge on offer")
	var m2 := GameState.money
	check(fr.activities.start_challenge(fr.activities.challengeable()) and GameState.money == m2 - 400, "wager paid")
	fr.activities.challenge["p"] = 3001.0
	fr.activities.challenge["lp"] = fr.activities._dist_on_loop(fr.car.global_position)
	fr.activities._update_challenge()
	check(fr.activities.challenge.is_empty() and GameState.money >= m2 + 400, "win the challenge, take the money")
	# Delivery
	var mass0 := fr.car.mass
	fr.car.reset_to(Transform3D(Basis(), PortMap.FREIGHT_POS + Vector3(0, 0.7, 0)))
	check(fr.activities.start_delivery() and fr.car.mass > mass0 + 100.0, "pick up a delivery: the cargo is heavy")
	var m3 := GameState.money
	var dest: Vector3 = fr.activities.delivery["pos"]
	fr.activities.knock()
	fr.car.reset_to(Transform3D(Basis(), dest + Vector3(0, 0.8, 0)))
	for i in 20:
		await get_tree().physics_frame
	check(fr.activities.delivery.is_empty() and GameState.money > m3, "deliver it: paid (less a knock) $%d" % (GameState.money - m3))
	check(absf(fr.car.mass - mass0) < 0.1, "cargo unloaded")
	fr.queue_free()
	GameState.new_career("standard")
	await get_tree().process_frame


func _test_phone() -> void:
	SaveManager.set_setting("quality", "low")
	Quality.apply(get_viewport())
	check(is_equal_approx(get_viewport().scaling_3d_scale, 0.7) and get_viewport().msaa_3d == Viewport.MSAA_DISABLED, "low quality: 70% render scale, no MSAA")
	var a := Atmosphere.create("dusk")
	add_child(a)
	check(not a.sun.shadow_enabled, "low quality: no sun shadows")
	var pool := LampLightPool.new()
	add_child(pool)
	check(pool._size == 3, "low quality: 3 real lamp lights")
	SaveManager.set_setting("quality", "high")
	Quality.apply(get_viewport())
	check(pool._size == 6 and a.sun.shadow_enabled, "switching to high applies live")
	a.queue_free()
	pool.queue_free()
	SaveManager.set_setting("battery_saver", true)
	Quality.apply(get_viewport())
	check(Engine.max_fps == 30, "battery saver caps at 30 fps")
	SaveManager.set_setting("battery_saver", false)
	Quality.apply(get_viewport())
	# Touch layouts
	var tc := TouchControls.new()
	tc.size = Vector2(1280, 720)
	add_child(tc)
	SaveManager.set_setting("touch_steer", "tilt")
	tc.relayout()
	check(not tc.zones.has("steer") and not tc.zones.has("left") and tc.zones.has("gas"), "tilt steering: no steering controls on screen")
	SaveManager.set_setting("touch_steer", "buttons")
	tc.relayout()
	check(tc.zones.has("left") and tc.zones.has("right"), "landscape steering buttons")
	var gas_x := (tc.zones["gas"] as Rect2).position.x
	SaveManager.set_setting("touch_left_handed", true)
	tc.relayout()
	check((tc.zones["gas"] as Rect2).position.x < gas_x - 500.0, "left-handed layout mirrors the pedals")
	SaveManager.set_setting("touch_size", 1.3)
	var w0 := (tc.zones["gas"] as Rect2).size.y
	tc.relayout()
	check((tc.zones["gas"] as Rect2).size.y > w0 * 1.2, "bigger controls")
	for k in ["touch_steer", "touch_left_handed", "touch_size", "quality"]:
		SaveManager.data.get("settings", {}).erase(k)
	tc.queue_free()
	await get_tree().process_frame
