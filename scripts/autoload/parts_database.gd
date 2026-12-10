extends Node
## PartsDatabase (autoload)
## Loads every part and vehicle definition from JSON so new content needs no code changes.

const PARTS_PATH := "res://data/parts.json"
const VEHICLES_PATH := "res://data/vehicles.json"

## Human-readable names for slots, used by UI and inspection text.
const SLOT_NAMES := {
	"block": "Engine block", "crankshaft": "Crankshaft", "rods": "Connecting rods", "pistons": "Pistons",
	"head": "Cylinder head", "camshaft": "Camshafts", "valve_springs": "Valve springs", "timing": "Timing belt",
	"intake_manifold": "Intake manifold", "throttle_body": "Throttle body", "injectors": "Fuel injectors",
	"fuel_pump": "Fuel pump", "exhaust_manifold": "Exhaust manifold", "exhaust": "Exhaust system",
	"ecu": "ECU", "radiator": "Radiator", "water_pump": "Water pump", "oil_pump": "Oil pump",
	"engine_mounts": "Engine mounts", "transmission": "Transmission", "clutch": "Clutch",
	"flywheel": "Flywheel", "differential": "Differential", "tires": "Tyres", "wheels": "Wheels",
	"forced_induction": "Turbo / supercharger", "intercooler": "Intercooler",
	"springs": "Springs", "dampers": "Dampers", "sway_bars": "Anti-roll bars", "brake_pads": "Brake pads", "rotors": "Brake rotors",
}

var parts: Dictionary = {}     # id -> Dictionary
var vehicles: Dictionary = {}  # id -> Dictionary
var brands: Dictionary = {}    # id -> Dictionary


func _ready() -> void:
	reload()


func reload() -> void:
	parts.clear()
	vehicles.clear()
	var p: Variant = _read_json(PARTS_PATH)
	if p is Dictionary:
		brands = p.get("brands", {})
		for part: Dictionary in p.get("parts", []):
			parts[String(part["id"])] = part
	var v: Variant = _read_json(VEHICLES_PATH)
	if v is Dictionary:
		for veh: Dictionary in v.get("vehicles", []):
			vehicles[String(veh["id"])] = veh
	print("[PartsDatabase] loaded %d parts, %d vehicles" % [parts.size(), vehicles.size()])


func get_part(id: String) -> Dictionary:
	return parts.get(id, {})


func get_vehicle(id: String) -> Dictionary:
	return vehicles.get(id, {})


func brand_name(brand_id: String) -> String:
	var b: Dictionary = brands.get(brand_id, {})
	return String(b.get("name", brand_id))


func slot_name(slot: String) -> String:
	return String(SLOT_NAMES.get(slot, slot.capitalize()))


## All parts for a slot that fit this vehicle (by platform or engine family). Empty "fits" = universal.
func compatible_parts(slot: String, vehicle: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tags: Array = [vehicle.get("platform", ""), vehicle.get("engine_family", "")]
	for part: Dictionary in parts.values():
		if String(part.get("slot", "")) != slot:
			continue
		var fits: Array = part.get("fits", [])
		var ok := fits.is_empty()
		for t in tags:
			if fits.has(t):
				ok = true
		if ok:
			out.append(part)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("price", 0)) < float(b.get("price", 0)))
	return out


func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("[PartsDatabase] cannot open %s (error %d)" % [path, FileAccess.get_open_error()])
		return null
	var data: Variant = JSON.parse_string(f.get_as_text())
	if data == null:
		push_error("[PartsDatabase] invalid JSON in %s" % path)
	return data
