class_name DrivetrainModel
extends RefCounted
## Gearbox, clutch, flywheel and differential. Turns engine torque into wheel force and
## defines the speed available in each gear.

const EFFICIENCY_MANUAL := 0.88

var complete := false
var missing: PackedStringArray = []
var ratios: Array[float] = []
var reverse_ratio := 3.5
var final_drive := 4.1
var clutch_capacity_nm := 200.0
var gearbox_torque_limit := 250.0
var shift_time := 0.3
var lsd_lock := 0.0
var efficiency := EFFICIENCY_MANUAL
var notes: Array[Dictionary] = []


func configure(b: VehicleBuild, engine: EngineModel) -> void:
	notes.clear()
	missing.clear()
	for s: String in ["transmission", "clutch", "flywheel", "differential"]:
		if not b.has_part(s):
			missing.append(s)
	complete = missing.is_empty()
	if not complete:
		return
	ratios.clear()
	for r in b.stat_array("transmission", "ratios"):
		ratios.append(float(r))
	reverse_ratio = b.stat("transmission", "reverse", 3.5)
	gearbox_torque_limit = b.stat("transmission", "torque_limit", 250.0)
	shift_time = b.stat("transmission", "shift_time", 0.3)
	final_drive = b.stat("differential", "final_drive", 4.1)
	lsd_lock = b.stat("differential", "lsd_lock", 0.0)
	# A worn clutch has glazed friction material and weaker springs: less torque before it slips.
	clutch_capacity_nm = b.stat("clutch", "capacity_nm", 180.0) * (0.7 + 0.3 * b.condition("clutch"))
	efficiency = EFFICIENCY_MANUAL * (0.96 + 0.04 * b.condition("transmission"))

	if engine.complete:
		if engine.peak_torque_nm > clutch_capacity_nm:
			notes.append({"severity": 1, "slot": "clutch", "text": "The clutch holds ~%d Nm (worn to %d%%) but the engine makes %d Nm. It will slip under full throttle, wasting power and burning the friction material." % [
				int(clutch_capacity_nm), int(b.condition("clutch") * 100.0), int(engine.peak_torque_nm)]})
		if engine.peak_torque_nm > gearbox_torque_limit:
			notes.append({"severity": 2, "slot": "transmission", "text": "Engine torque exceeds the gearbox rating (%d Nm). Gear teeth or synchros will fail." % int(gearbox_torque_limit)})
	if lsd_lock <= 0.0:
		notes.append({"severity": 0, "slot": "differential", "text": "Open differential: in tight corners the unloaded inside wheel spins and power goes nowhere. A limited-slip diff fixes this."})


func gear_count() -> int:
	return ratios.size()


## Overall ratio engine:wheel for a gear (1..n), negative for reverse (-1), 0 for neutral.
func overall_ratio(gear: int) -> float:
	if gear == 0 or ratios.is_empty():
		return 0.0
	if gear < 0:
		return -reverse_ratio * final_drive
	return ratios[clampi(gear, 1, ratios.size()) - 1] * final_drive


## Road speed (m/s) at an engine rpm in a gear.
func speed_at(gear: int, rpm: float, tire_radius: float) -> float:
	var r := absf(overall_ratio(gear))
	if r <= 0.0:
		return 0.0
	return rpm / r * TAU / 60.0 * tire_radius
