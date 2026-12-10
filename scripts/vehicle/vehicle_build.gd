class_name VehicleBuild
extends RefCounted
## One physical car the player owns: a chassis plus the individual components installed in it.
## This is the object that is lost when a car is destroyed (Milestone 7).

signal changed

var vehicle_id: String = ""
var def: Dictionary = {}
## slot -> {"id": String, "condition": float 0..1}
var installed: Dictionary = {}
## Player tuning (only honoured when the installed parts allow it), e.g.
## {"boost_bar": 0.8, "rev_limit": 8200, "final_drive": 4.6, "ratios": [3.1, 2.0, ...]}
var tune: Dictionary = {}
## Chassis/body integrity 0..1. Reaching 0 means the car is totaled (permanently lost).
var body_condition := 1.0
var paint := Color(0.86, 0.85, 0.8)
var mileage_km := 0.0
## Where the body has been hit, 0..1 per zone. Drives the dents, hanging bumpers and broken lights
## you see on the car. Reset by a body repair.
## Engine family swapped in ("" = factory engine). See EngineSwaps.
var engine_swap := ""
var dents := {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0}
## Suspension knocked out of line by hits: degrees of toe-out per corner (fl, fr, rl, rr). Bent
## arms pull the car to one side and scrub tyres until a body shop straightens them.
var bent := {"fl": 0.0, "fr": 0.0, "rl": 0.0, "rr": 0.0}


static func create_stock(id: String) -> VehicleBuild:
	var b := VehicleBuild.new()
	b.vehicle_id = id
	b.def = PartsDatabase.get_vehicle(id)
	var bc: Array = b.def.get("body_color", [0.86, 0.85, 0.8])
	b.paint = Color(float(bc[0]), float(bc[1]), float(bc[2]))
	var start: Dictionary = b.def.get("starting_parts", {})
	for slot: String in start.keys():
		var e: Dictionary = start[slot]
		b.installed[slot] = {"id": String(e["id"]), "condition": float(e.get("condition", 1.0))}
	return b


static func from_dict(d: Dictionary) -> VehicleBuild:
	var id := String(d.get("vehicle_id", ""))
	if PartsDatabase.get_vehicle(id).is_empty():
		return null
	var b := VehicleBuild.new()
	b.vehicle_id = id
	b.def = PartsDatabase.get_vehicle(id)
	b.engine_swap = String(d.get("engine_swap", ""))
	if b.engine_swap != "":
		b.def = b.def.duplicate()
		b.def["engine_family"] = b.engine_swap
	var inst: Dictionary = d.get("installed", {})
	for slot: String in inst.keys():
		var e: Dictionary = inst[slot]
		var pid := String(e.get("id", ""))
		if not PartsDatabase.get_part(pid).is_empty():
			b.installed[slot] = {"id": pid, "condition": clampf(float(e.get("condition", 1.0)), 0.0, 1.0)}
	var t: Variant = d.get("tune", {})
	if t is Dictionary:
		b.tune = t
	b.body_condition = clampf(float(d.get("body", 1.0)), 0.0, 1.0)
	b.mileage_km = float(d.get("mileage_km", 0.0))
	var bd: Variant = d.get("bent", {})
	if bd is Dictionary:
		for k: String in b.bent.keys():
			b.bent[k] = clampf(float((bd as Dictionary).get(k, 0.0)), 0.0, 6.0)
	var dd: Variant = d.get("dents", {})
	if dd is Dictionary:
		for k: String in b.dents.keys():
			b.dents[k] = clampf(float((dd as Dictionary).get(k, 0.0)), 0.0, 1.0)
	var pc: Variant = d.get("paint", [])
	if pc is Array and (pc as Array).size() >= 3:
		b.paint = Color(float(pc[0]), float(pc[1]), float(pc[2]))
	return b


func to_dict() -> Dictionary:
	return {"vehicle_id": vehicle_id, "engine_swap": engine_swap, "installed": installed.duplicate(true), "tune": tune.duplicate(true),
		"body": body_condition, "mileage_km": mileage_km, "dents": dents.duplicate(), "bent": bent.duplicate(), "paint": [paint.r, paint.g, paint.b]}


func display_name() -> String:
	return "%s (%d)" % [String(def.get("name", vehicle_id)), int(def.get("year", 0))]


func add_dent(zone: String, amount: float) -> void:
	dents[zone] = clampf(float(dents.get(zone, 0.0)) + amount, 0.0, 1.0)


func total_bent() -> float:
	return float(bent["fl"]) + float(bent["fr"]) + float(bent["rl"]) + float(bent["rr"])


func clear_bent() -> void:
	for k: String in bent.keys():
		bent[k] = 0.0


func clear_dents() -> void:
	for k: String in dents.keys():
		dents[k] = 0.0


func tune_value(key: String, default_value: float) -> float:
	return float(tune.get(key, default_value))


func set_tune(key: String, value: Variant) -> void:
	tune[key] = value
	changed.emit()


func is_optional_slot(slot: String) -> bool:
	var opt: Array = def.get("optional_slots", [])
	return opt.has(slot)


func slots() -> Array:
	return def.get("slots", [])


func has_part(slot: String) -> bool:
	return installed.has(slot)


func part(slot: String) -> Dictionary:
	if not installed.has(slot):
		return {}
	return PartsDatabase.get_part(String(installed[slot]["id"]))


func part_id(slot: String) -> String:
	return String(installed[slot]["id"]) if installed.has(slot) else ""


func condition(slot: String) -> float:
	return float(installed[slot]["condition"]) if installed.has(slot) else 0.0


func stat(slot: String, key: String, default_value: float = 0.0) -> float:
	var p := part(slot)
	if p.is_empty():
		return default_value
	var stats: Dictionary = p.get("stats", {})
	return float(stats.get(key, default_value))


func stat_array(slot: String, key: String) -> Array:
	var p := part(slot)
	if p.is_empty():
		return []
	var stats: Dictionary = p.get("stats", {})
	var v: Variant = stats.get(key, [])
	return v if v is Array else []


## Installs a part. Returns false if the part doesn't exist or belongs to another slot.
func install(slot: String, id: String, cond: float = 1.0) -> bool:
	var p := PartsDatabase.get_part(id)
	if p.is_empty() or String(p.get("slot", "")) != slot:
		return false
	installed[slot] = {"id": id, "condition": clampf(cond, 0.0, 1.0)}
	changed.emit()
	return true


## Removes a part and returns its entry (so it can go into the parts inventory later).
func remove(slot: String) -> Dictionary:
	if not installed.has(slot):
		return {}
	var e: Dictionary = installed[slot]
	installed.erase(slot)
	changed.emit()
	return e


func total_mass() -> float:
	var m := float(def.get("chassis_mass", 800.0))
	for slot: String in installed.keys():
		m += float(part(slot).get("weight", 0.0))
	return m


## Rough value of everything installed (used later by the economy and loss screens).
func parts_value() -> float:
	var v := 0.0
	for slot: String in installed.keys():
		v += float(part(slot).get("price", 0.0)) * (0.3 + 0.7 * condition(slot))
	return v
