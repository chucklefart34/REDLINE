class_name RaceGen
extends RefCounted
## Procedural content for runs: event offers, "rogue" tracks and rival cars.
## Everything is seeded, so an event always produces the same track.

const TIERS := [
	{"name": "Night Meet", "entry": 150, "prizes": [900, 500, 250], "rep": 20, "rivals": 3, "skill": 0.84},
	{"name": "Bayshore Series", "entry": 400, "prizes": [2100, 1150, 550], "rep": 35, "rivals": 4, "skill": 0.88},
	{"name": "Wangan Invitational", "entry": 900, "prizes": [4600, 2400, 1100], "rep": 55, "rivals": 5, "skill": 0.92},
	{"name": "Redline Kings", "entry": 1800, "prizes": [9500, 4800, 2200], "rep": 80, "rivals": 5, "skill": 0.96},
]
const PLACES := ["Daikoku", "Honmoku", "Shiomi", "Ariake", "Kawasaki Port", "Haneda Bay", "Minato", "Oi Wharf", "Tatsumi", "Shibaura"]
const DRIVERS := ["Kenji", "Mika", "Ryo", "Sora", "Daisuke", "Haru", "Yui", "Takumi-san", "Nao", "Ren", "Aki", "Jun"]
const PAINTS := [Color(0.86, 0.85, 0.8), Color(0.08, 0.08, 0.09), Color(0.55, 0.06, 0.06), Color(0.12, 0.2, 0.42),
		Color(0.7, 0.7, 0.72), Color(0.08, 0.25, 0.18), Color(0.85, 0.55, 0.1), Color(0.4, 0.42, 0.45)]
const ROAD_WIDTH := 11.0


static func make_offers(tier: int, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array = []
	for i in 3:
		# One easier event, one at your level, one that's a stretch.
		var t := clampi(tier - 1 + i, 0, TIERS.size() - 1)
		var info: Dictionary = TIERS[t]
		var circuit := rng.randf() < 0.5
		var place: String = PLACES[rng.randi() % PLACES.size()]
		var ev := {
			"tier": t,
			"title": "%s — %s %s" % [info["name"], place, "Circuit" if circuit else "Sprint"],
			"type": "circuit" if circuit else "sprint",
			"laps": 2 + (rng.randi() % 2) if circuit else 1,
			"length_m": rng.randf_range(2000.0, 2900.0) if circuit else rng.randf_range(3800.0, 5600.0),
			"entry": int(info["entry"]),
			"prizes": info["prizes"],
			"rep": int(info["rep"]),
			"rivals": int(info["rivals"]),
			"skill": float(info["skill"]),
			"seed": rng.randi(),
		}
		out.append(ev)
	return out


## Generates the centreline of a track. Returns {"points": PackedVector3Array, "closed": bool, "length": float}.
static func make_track(ev: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ev.get("seed", 1))
	var length := float(ev.get("length_m", 3000.0))
	if String(ev.get("type", "sprint")) == "circuit":
		return _circuit(rng, length)
	for attempt in 30:
		var t := _sprint(rng, length)
		if not t.is_empty():
			return t
	return _circuit(rng, length)


## Star-shaped closed loop: radius varies with angle, so it can never cross itself.
static func _circuit(rng: RandomNumberGenerator, length: float) -> Dictionary:
	var n := 12
	var base_r := length / TAU
	var radii: Array[float] = []
	for i in n:
		radii.append(base_r * rng.randf_range(0.62, 1.25))
	# Smooth so corners don't get too tight.
	for it in 2:
		var sm: Array[float] = []
		for i in n:
			sm.append((radii[(i - 1 + n) % n] + radii[i] * 2.0 + radii[(i + 1) % n]) * 0.25)
		radii = sm
	var ctrl: Array[Vector3] = []
	var phase := rng.randf() * TAU
	for i in n:
		var a := phase + TAU * float(i) / float(n) + rng.randf_range(-0.12, 0.12)
		ctrl.append(Vector3(cos(a) * radii[i], 0.0, sin(a) * radii[i]))
	var pts := _catmull(ctrl, true, 4.0)
	return {"points": pts, "closed": true, "length": _path_length(pts, true)}


## Point-to-point: random sequence of straights and arcs, rejected if it crosses itself.
static func _sprint(rng: RandomNumberGenerator, length: float) -> Dictionary:
	var pts := PackedVector3Array()
	var pos := Vector3.ZERO
	var heading := 0.0
	var total := 0.0
	pts.append(pos)
	var last_dir := 1.0
	while total < length:
		if rng.randf() < 0.4:
			var seg := rng.randf_range(80.0, 320.0)
			var steps := int(seg / 4.0)
			for k in steps:
				pos += Vector3(sin(heading), 0, cos(heading)) * 4.0
				pts.append(pos)
			total += seg
		else:
			var radius := rng.randf_range(45.0, 260.0)
			var ang := deg_to_rad(rng.randf_range(25.0, 100.0))
			var dir := -last_dir if rng.randf() < 0.7 else last_dir
			last_dir = dir
			var arc := radius * ang
			var steps := maxi(2, int(arc / 4.0))
			for k in steps:
				heading += dir * ang / float(steps)
				pos += Vector3(sin(heading), 0, cos(heading)) * (arc / float(steps))
				pts.append(pos)
			total += arc
	# Self-intersection check (ignoring nearby points along the path).
	var min_gap := ROAD_WIDTH * 4.0
	for i in range(0, pts.size(), 3):
		for j in range(i + 40, pts.size(), 3):
			if pts[i].distance_to(pts[j]) < min_gap:
				return {}
	return {"points": pts, "closed": false, "length": total}


static func _catmull(ctrl: Array[Vector3], closed: bool, spacing: float) -> PackedVector3Array:
	var dense := PackedVector3Array()
	var n := ctrl.size()
	for i in n:
		var p0 := ctrl[(i - 1 + n) % n]
		var p1 := ctrl[i]
		var p2 := ctrl[(i + 1) % n]
		var p3 := ctrl[(i + 2) % n]
		var seg := p1.distance_to(p2)
		var steps := maxi(4, int(seg / 1.0))
		for k in steps:
			var t := float(k) / float(steps)
			var t2 := t * t
			var t3 := t2 * t
			dense.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	# Resample evenly.
	var out := PackedVector3Array()
	out.append(dense[0])
	var acc := 0.0
	for i in range(1, dense.size()):
		acc += dense[i].distance_to(dense[i - 1])
		if acc >= spacing:
			out.append(dense[i])
			acc = 0.0
	return out


static func _path_length(pts: PackedVector3Array, closed: bool) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i].distance_to(pts[i - 1])
	if closed and pts.size() > 1:
		l += pts[0].distance_to(pts[pts.size() - 1])
	return l


## A rival's car: the same platform, upgraded according to the event tier.
static func rival_build(tier: int, rng: RandomNumberGenerator) -> VehicleBuild:
	var b := VehicleBuild.create_stock("hoshino_kestrel_87")
	b.paint = PAINTS[rng.randi() % PAINTS.size()]
	for slot: String in b.installed.keys():
		b.installed[slot]["condition"] = rng.randf_range(0.75, 1.0)
	b.install("timing", "hk16_timing_oem", 1.0)
	if tier >= 1:
		b.install("exhaust", "takuma_catback_225")
		b.install("tires", "gripline_sport_195_55_15")
		b.install("wheels", "stancelab_mesh_15x7")
		b.install("camshaft", "orochi_cam_264")
		b.install("ecu", "redwire_ecu_standalone")
		b.install("valve_springs", "orochi_springs_uprated")
		b.install("springs", "stancelab_lowering_springs")
		b.install("dampers", "stancelab_dampers_sport")
	if tier >= 2:
		b.install("forced_induction", "takuma_tr25_turbo")
		b.install("exhaust_manifold", "sakai_turbo_manifold")
		b.install("intercooler", "polar_ic_fmic")
		b.install("injectors", "vexel_inj_330")
		b.install("fuel_pump", "vexel_fuelpump_190")
		b.install("clutch", "takuma_clutch_stage2")
		b.install("differential", "takuma_lsd_430")
		b.install("camshaft", "hk16_cam_oem")
	if tier >= 3:
		b.install("rods", "kinetic_rods_hbeam")
		b.install("pistons", "kinetic_pistons_105")
		b.tune["boost_bar"] = 0.75
		b.install("tires", "gripline_rcomp_205_50_15")
		b.install("brake_pads", "ironbridge_pads_sport")
	return b


## Used cars for sale. Cheaper cars hide more wear.
static func make_lot(seed_value: int, money: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array = []
	for i in 3:
		var quality := rng.randf_range(0.3, 0.92)
		var b := VehicleBuild.create_stock("hoshino_kestrel_87")
		b.paint = PAINTS[rng.randi() % PAINTS.size()]
		for slot: String in b.installed.keys():
			b.installed[slot]["condition"] = clampf(quality + rng.randf_range(-0.3, 0.15), 0.12, 1.0)
		b.body_condition = clampf(quality + rng.randf_range(-0.1, 0.2), 0.35, 1.0)
		b.mileage_km = roundf(lerpf(260000.0, 60000.0, quality) + rng.randf_range(-20000.0, 20000.0))
		var price := int(900.0 + 3200.0 * quality) / 50 * 50
		out.append({"build": b.to_dict(), "price": price, "quality": quality,
			"blurb": _lot_blurb(quality, rng)})
	out.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return int(a["price"]) < int(c["price"]))
	if money < int(out[0]["price"]):
		# Never leave the player stranded: there's always a scrapyard special they can afford.
		var junk := VehicleBuild.create_stock("hoshino_kestrel_87")
		junk.paint = Color(0.45, 0.43, 0.4)
		for slot: String in junk.installed.keys():
			junk.installed[slot]["condition"] = rng.randf_range(0.15, 0.5)
		junk.body_condition = 0.45
		junk.mileage_km = 310000.0
		out.push_front({"build": junk.to_dict(), "price": maxi(0, money), "quality": 0.2,
			"blurb": "Scrapyard special. Runs. Mostly. The seller just wants it gone."})
	return out


static func _lot_blurb(q: float, rng: RandomNumberGenerator) -> String:
	var good := ["One owner, garage kept, service book stamped.", "Mostly original. Previous owner was a careful commuter.", "Clean car, honest miles."]
	var mid := ["Daily driven. Some wear, nothing scary on the test drive.", "Ex-drift car put back to stock. Ask about the clutch.", "Runs well, cosmetically tired."]
	var bad := ["Project car. 'Just needs a timing belt.'", "Sat in a field for three years. Starts on the second try.", "Sold as seen. Smells of coolant."]
	var pool: Array = good if q > 0.72 else (mid if q > 0.48 else bad)
	return String(pool[rng.randi() % pool.size()])
