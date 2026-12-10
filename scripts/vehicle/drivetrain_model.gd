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
var ratios_adjustable := false
var fd_adjustable := false
const FD_MIN := 3.9
const FD_MAX := 5.1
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
	var stock_ratios := b.stat_array("transmission", "ratios")
	ratios_adjustable = b.stat("transmission", "adjustable", 0.0) > 0.5
	var tuned: Variant = b.tune.get("ratios", [])
	for i in stock_ratios.size():
		var r := float(stock_ratios[i])
		if ratios_adjustable and tuned is Array and i < (tuned as Array).size():
			# Gear sets are available within +/-20% of the base ratio.
			r = clampf(float(tuned[i]), r * 0.8, r * 1.2)
		ratios.append(r)
	reverse_ratio = b.stat("transmission", "reverse", 3.5)
	gearbox_torque_limit = b.stat("transmission", "torque_limit", 250.0)
	shift_time = b.stat("transmission", "shift_time", 0.3)
	final_drive = b.stat("differential", "final_drive", 4.1)
	fd_adjustable = b.stat("differential", "adjustable_fd", 0.0) > 0.5
	if fd_adjustable:
		final_drive = clampf(b.tune_value("final_drive", final_drive), FD_MIN, FD_MAX)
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
	for i in range(1, ratios.size()):
		if ratios[i] >= ratios[i - 1]:
			notes.append({"severity": 1, "slot": "transmission", "text": "Gear %d (%.2f) is not taller than gear %d (%.2f): the upshift gains nothing. Each gear should be a step taller." % [i + 1, ratios[i], i, ratios[i - 1]]})
	if not ratios.is_empty() and engine.complete:
		# rpm drop on each upshift, at the rev limit
		var worst := 0.0
		for i in range(1, ratios.size()):
			worst = maxf(worst, engine.rev_limit * (1.0 - ratios[i] / ratios[i - 1]))
		if worst > 2600.0:
			notes.append({"severity": 0, "slot": "transmission", "text": "Shifting at the limiter drops up to %d rpm (to %d rpm). Wide gaps hurt a peaky engine; closer ratios keep it in the powerband (%d–%d rpm)." % [int(worst), int(engine.rev_limit - worst), int(engine.peak_torque_rpm), int(engine.peak_power_rpm)]})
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


## Splits drive force between the two driven wheels like a differential.
## grip_a/grip_b: 0..1 how well each wheel is holding (1 = gripping, 0 = spinning/airborne).
## Open diff: equal torque, so total is limited by the wheel that grips LEAST.
## LSD: the gripping wheel can carry up to `bias` times the slipping wheel's torque.
static func split_force(total: float, grip_a: float, grip_b: float, lock: float) -> Vector2:
	var sgn := signf(total)
	total = absf(total)
	var half := total * 0.5
	var lo := minf(grip_a, grip_b)
	if lo >= 0.95:
		return Vector2(half, half) * sgn
	var floor_force := half * maxf(lo, 0.15)
	if lock <= 0.0:
		return Vector2(floor_force, floor_force) * sgn
	var bias := 1.0 + lock * 4.0
	var strong := minf(total - floor_force, floor_force * bias)
	if grip_a < grip_b:
		return Vector2(floor_force, strong) * sgn
	return Vector2(strong, floor_force) * sgn
