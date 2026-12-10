class_name DamageModel
extends RefCounted
## Turns what happened on track into mechanical consequences.
## - impact():      crashes damage the body and whatever sits in that corner of the car
## - live_tick():   failures that can happen DURING a race (timing belt, detonation, overheating, over-torque)
## - post_race():   wear from distance, braking, wheelspin and abuse
## Every consequence produces a plain-language line for the mechanic's report.

const FRONT_PARTS := ["radiator", "intercooler", "engine_mounts"]


static func difficulty_mult() -> float:
	match GameState.difficulty:
		"hardcore":
			return 1.0
		"iron":
			return 1.3
	return 0.8


static func impact(b: VehicleBuild, energy_j: float, local_dir: Vector3) -> String:
	var dmg := energy_j / 240000.0 * difficulty_mult()
	if dmg < 0.008:
		return ""
	b.body_condition = maxf(0.0, b.body_condition - dmg)
	var area := "Side"
	# Visible damage: the zone takes roughly 3x the chassis loss, so a hard hit shows clearly.
	var zone := "left" if local_dir.x > 0.0 else "right"
	if local_dir.z > 0.55:
		zone = "front"
	elif local_dir.z < -0.55:
		zone = "rear"
	b.add_dent(zone, dmg * 3.0)
	if local_dir.z > 0.55:
		area = "Front"
		for s: String in FRONT_PARTS:
			_hurt(b, s, dmg * 0.9)
	elif local_dir.z < -0.55:
		area = "Rear"
		_hurt(b, "exhaust", dmg * 0.8)
		_hurt(b, "differential", dmg * 0.2)
	else:
		for s: String in ["wheels", "springs", "dampers", "tires"]:
			_hurt(b, s, dmg * 0.5)
	# Hits near a wheel bend the arms: side hits, and the outer corners of front/rear hits.
	var corner := ("f" if local_dir.z >= 0.0 else "r") + ("l" if local_dir.x > 0.0 else "r")
	var bend := 0.0
	if area == "Side":
		bend = dmg * 9.0
	elif absf(local_dir.x) > 0.3:
		bend = dmg * 4.0
	if bend > 0.15:
		b.bent[corner] = clampf(float(b.bent[corner]) + bend, 0.0, 6.0)
	var bent_txt := (", %s suspension knocked %.1f° out of line" % [{"fl": "front-left", "fr": "front-right", "rl": "rear-left", "rr": "rear-right"}[corner], bend]) if bend > 0.15 else ""
	return "%s impact at %d km/h equivalent: body -%d%%%s%s" % [area, int(sqrt(2.0 * energy_j / 1000.0) * 3.6),
		int(dmg * 100.0), " (radiator and front-end parts hit)" if area == "Front" else (" (suspension and wheels knocked)" if area == "Side" else ""), bent_txt]


## Returns {} or {"text": ..., "fatal": bool} when something breaks during the race.
static func live_tick(car: CarController, delta: float, rng: RandomNumberGenerator) -> Dictionary:
	if car.engine_dead or car.spec == null:
		return {}
	var b := car.spec.build
	var e := car.spec.engine
	var m := difficulty_mult()

	# Timing belt: a worn belt can snap at high rpm. Interference engine = valves meet pistons.
	var tb := b.condition("timing")
	if tb < 0.35 and car.engine_rpm > 5000.0:
		var hazard := (0.35 - tb) * 0.08 * (car.engine_rpm / 7000.0) * m
		if rng.randf() < hazard * delta:
			for s: String in ["timing", "head", "camshaft", "valve_springs", "pistons"]:
				_set_cond(b, s, 0.0)
			return {"fatal": true, "text": "TIMING BELT SNAPPED at %d rpm. The valves hit the pistons: head, cams, springs and pistons destroyed." % int(car.engine_rpm)}

	var pr := 1.0 + car.boost_bar
	var full_load := car.throttle > 0.7
	# Detonation: knocking with no knock control hammers the pistons.
	if full_load and e.induction != EngineModel.Induction.NA and not e.ecu_boost_aware and e.knock_index(pr) > EngineModel.KNOCK_LIMIT:
		_hurt(b, "pistons", 0.05 * delta * m)
		if b.condition("pistons") <= Economy.DESTROYED:
			_hurt(b, "block", 0.4)
			return {"fatal": true, "text": "DETONATION burned a hole through a piston. Engine dead. (Boost on a stock ECU: no fuel or timing control.)"}
	# Running lean (fuel ratio below calibration) melts things.
	if full_load and e.fuel_ratio < 0.95:
		_hurt(b, "pistons", 0.03 * delta * m)

	# Overheating: head warps, then the gasket goes.
	if car.coolant_c > 118.0:
		_hurt(b, "head", 0.012 * delta * m)
		_hurt(b, "water_pump", 0.006 * delta * m)
	if car.coolant_c > 126.0:
		car.overheat_crit_s += delta
		if car.overheat_crit_s > 5.0:
			_set_cond(b, "head", 0.02)
			return {"fatal": true, "text": "HEAD GASKET BLOWN after running at %d°C. White smoke, coolant in the oil." % int(car.coolant_c)}

	# Over-torque: running more torque than the weakest internal part can take.
	var t_now := e.torque_at(car.engine_rpm, car.boost_frac) * car.throttle
	if t_now > e.weakest_strength_nm:
		var hazard := (t_now / e.weakest_strength_nm - 0.95) * 0.12 * m
		if rng.randf() < hazard * delta:
			_set_cond(b, e.weakest_part, 0.0)
			if e.weakest_part == "rods" or e.weakest_part == "crankshaft":
				_set_cond(b, "block", 0.0)
				return {"fatal": true, "text": "CONNECTING ROD FAILURE at %d Nm (rods rated %d Nm). It went through the side of the block." % [int(t_now), int(e.weakest_strength_nm)]}
			return {"fatal": true, "text": "The %s failed under %d Nm (rated %d Nm). Engine dead." % [PartsDatabase.slot_name(e.weakest_part).to_lower(), int(t_now), int(e.weakest_strength_nm)]}
	if t_now > car.spec.drivetrain.gearbox_torque_limit * 1.05:
		if rng.randf() < 0.04 * delta * m:
			_set_cond(b, "transmission", 0.0)
			return {"fatal": true, "text": "GEARBOX FAILURE: stripped gear teeth (gearbox rated %d Nm)." % int(car.spec.drivetrain.gearbox_torque_limit)}

	if car.clutch_slipping and car.throttle > 0.5:
		_hurt(b, "clutch", 0.008 * delta * m)
		if b.condition("clutch") <= Economy.DESTROYED:
			return {"fatal": true, "text": "CLUTCH BURNED OUT. No drive."}
	return {}


## Wear after a race or a drive. Returns report lines describing notable changes.
static func post_race(b: VehicleBuild, trip: Dictionary, stress: Dictionary) -> PackedStringArray:
	var m := difficulty_mult()
	var before := {}
	for s: String in b.installed.keys():
		before[s] = b.condition(s)
	var km := float(trip.get("distance_m", 0.0)) / 1000.0
	b.mileage_km += km
	var soft := b.stat("tires", "grip", 0.9) > 1.1
	_hurt(b, "tires", (km * 0.012 + float(trip.get("slip_s", 0.0)) * 0.004) * (1.8 if soft else 1.0) * m * Alignment.tyre_wear_mult(b))
	var pad_k := 0.7 if b.stat("brake_pads", "mu", 0.36) > 0.4 else 1.0
	var brake_wear := float(trip.get("brake_kj", 0.0)) / 100000.0 * pad_k * m
	_hurt(b, "brake_pads", brake_wear)
	_hurt(b, "rotors", brake_wear * 0.3)
	for s: String in EngineModel.CORE_SLOTS:
		_hurt(b, s, km * 0.0015 * m)
	_hurt(b, "timing", km * 0.004 * m)
	_hurt(b, "oil_pump", km * 0.001 * m)
	_hurt(b, "water_pump", km * 0.0015 * m)
	_hurt(b, "forced_induction", km * 0.003 * m)
	_hurt(b, "springs", km * 0.001 * m)
	_hurt(b, "dampers", km * 0.002 * m)
	_hurt(b, "valve_springs", float(stress.get("limiter_s", 0.0)) * 0.004 * m)
	_hurt(b, "clutch", float(stress.get("clutch_slip_s", 0.0)) * 0.003 * m)

	var lines := PackedStringArray()
	for s: String in b.installed.keys():
		var was := float(before.get(s, 1.0))
		var now := b.condition(s)
		if was - now >= 0.01:
			lines.append("%s: %d%% → %d%%" % [PartsDatabase.slot_name(s), int(was * 100.0), int(now * 100.0)])
	if float(stress.get("limiter_s", 0.0)) > 5.0:
		lines.append("Spent %d s bouncing off the limiter: hard on valve springs." % int(stress["limiter_s"]))
	if float(stress.get("overheat_s", 0.0)) > 1.0:
		lines.append("Ran hot for %d s. Watch the temperature gauge — more radiator or less heat." % int(stress["overheat_s"]))
	return lines


static func is_totaled(b: VehicleBuild) -> bool:
	return b.body_condition <= 0.0


static func engine_destroyed(b: VehicleBuild) -> bool:
	return b.condition("block") <= Economy.DESTROYED


static func _hurt(b: VehicleBuild, slot: String, amount: float) -> void:
	if b.installed.has(slot) and amount > 0.0:
		b.installed[slot]["condition"] = maxf(0.0, float(b.installed[slot]["condition"]) - amount)


static func _set_cond(b: VehicleBuild, slot: String, value: float) -> void:
	if b.installed.has(slot):
		b.installed[slot]["condition"] = value
