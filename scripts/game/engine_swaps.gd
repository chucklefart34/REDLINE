class_name EngineSwaps
extends RefCounted
## Engine swaps between the cars' engine families. A swap is a used engine from a breaker
## (block to ECU, with its own turbo if it has one) plus mounts and labour. Your old engine
## goes to the scrapyard. Everything else stays, which is the catch: a twin-turbo I6 in a car
## with a 220 Nm gearbox and stock brakes will find the weak links quickly.
##
## Only longitudinal (front-engine, rear-drive) platforms take swaps here; the Mira's transverse
## front-drive layout doesn't.

const SWAPS := {
	"hk16": {"name": "HK16 1.6 DOHC", "platforms": ["vesper", "strada"], "labour": 900,
		"blurb": "Light, revvy and simple. Less power, less weight over the nose."},
	"ak20": {"name": "AK20T 2.0 turbo", "platforms": ["kestrel", "strada"], "labour": 1400,
		"blurb": "The Vesper's turbo four. Strong mid-range, room to grow on boost."},
	"kg25": {"name": "KG25DET 2.5 twin-turbo I6", "platforms": ["kestrel", "vesper"], "labour": 2200,
		"blurb": "The Strada's twin-turbo six: smooth, huge torque, and long. Custom mounts included."},
}
const USED_ENGINE := 0.6        # a breaker's engine costs this fraction of new parts
const SCRAP_VALUE := 0.3        # what your old engine fetches


static func family_of(b: VehicleBuild) -> String:
	return String(b.def.get("engine_family", ""))


## Slot -> stock part id for an engine family: parts that fit only that family, OEM ones.
static func stock_set(family: String) -> Dictionary:
	var out := {}
	for p: Dictionary in PartsDatabase.parts.values():
		var fits: Array = p.get("fits", [])
		if fits.size() != 1 or String(fits[0]) != family:
			continue
		var id := String(p["id"])
		if not id.ends_with("_oem"):
			continue
		var slot := String(p["slot"])
		if slot == "forced_induction" and not id.begins_with(family):
			continue
		if not out.has(slot) or float(p.get("price", 0)) < float(PartsDatabase.get_part(out[slot]).get("price", 0)):
			out[slot] = id
	return out


## Engine slots currently filled with parts that only fit the car's current engine family
## (plus the forced-induction slot, which comes and goes with the engine).
static func engine_slots(b: VehicleBuild) -> Array:
	var fam := family_of(b)
	var out: Array = []
	for slot: String in b.installed.keys():
		var fits: Array = b.part(slot).get("fits", [])
		if fits.has(fam) or slot == "forced_induction":
			out.append(slot)
	return out


static func available(b: VehicleBuild) -> Array:
	var out: Array = []
	var plat := String(b.def.get("platform", ""))
	for fam: String in SWAPS.keys():
		if fam == family_of(b):
			continue
		if (SWAPS[fam]["platforms"] as Array).has(plat):
			out.append(fam)
	return out


static func price(fam: String) -> int:
	var total := 0
	for id: String in stock_set(fam).values():
		total += Economy.part_price(id)
	return int(total * USED_ENGINE) + int(SWAPS[fam]["labour"])


static func scrap_value(b: VehicleBuild) -> int:
	var v := 0.0
	for slot: String in engine_slots(b):
		v += Economy.part_price(b.part_id(slot)) * b.condition(slot)
	return int(v * SCRAP_VALUE)


## Performs the swap on the build (no money handling). Used engines come at 70-90% condition.
static func apply(b: VehicleBuild, fam: String, rng: RandomNumberGenerator) -> void:
	for slot: String in engine_slots(b):
		b.installed.erase(slot)
	b.engine_swap = fam
	b.def = b.def.duplicate()
	b.def["engine_family"] = fam
	for slot: String in stock_set(fam):
		b.install(slot, String(stock_set(fam)[slot]), rng.randf_range(0.7, 0.9))
	b.tune.erase("boost_bar")
	b.tune.erase("rev_limit")
