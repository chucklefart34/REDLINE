class_name EngineModel
extends RefCounted
## Full-load engine model assembled from installed components.
##
## torque(rpm) = displacement x 98 Nm/L x VE(rpm, cam) x efficiency(compression) x condition x fuel calibration
## then power is soft-capped by airflow (most restrictive of head/intake/throttle/header/exhaust)
## and by the fuel system (injectors x cylinders, fuel pump).
## Rev limit = lowest of ECU, cams, valve springs, rods, crank, pistons, timing, oil pump.
##
## Constants are mirrored in tools/validate_sim.py, which checks the numbers and the lessons.

const NM_PER_LITRE_REF := 98.0
const CR_REF := 9.5
const IDLE_RPM := 900.0
const HP_PER_KW := 1.341
const INJ_HP_PER_CC := 0.152    # hp one cc/min of injector supports (BSFC 0.5, 80% duty)
const PUMP_HP_PER_LPH := 1.9
const ENGINE_SLOTS := ["block", "crankshaft", "rods", "pistons", "head", "camshaft", "valve_springs", "timing",
		"intake_manifold", "throttle_body", "injectors", "fuel_pump", "exhaust_manifold", "exhaust",
		"ecu", "radiator", "water_pump", "oil_pump"]
const FLOW_SLOTS := ["head", "intake_manifold", "throttle_body", "exhaust_manifold", "exhaust"]
const STRENGTH_SLOTS := ["block", "pistons", "rods", "crankshaft"]
const CORE_SLOTS := ["block", "pistons", "head", "camshaft", "valve_springs", "rods", "crankshaft"]

var complete := false
var missing: PackedStringArray = []
var displacement_l := 1.6
var cylinders := 4
var compression := 9.5
var cam_profile := 0.45
var flow_hp := 0.0
var flow_limiter := ""
var fuel_hp := 0.0
var fuel_ratio := 1.0           # fuel delivered / fuel the ECU thinks it's delivering
var rev_limit := 7000.0
var rev_limit_source := ""
var cam_rpm_capability := 0.0
var condition_factor := 1.0
var weakest_strength_nm := 0.0
var weakest_part := ""
var cooling_kw := 0.0
var inertia := 0.15             # flywheel + crank, kg*m^2

var peak_torque_nm := 0.0
var peak_torque_rpm := 0.0
var peak_power_kw := 0.0
var peak_power_rpm := 0.0
var notes: Array[Dictionary] = []  # {"severity": 0 info / 1 warning / 2 critical, "slot": String, "text": String}


func configure(b: VehicleBuild) -> void:
	notes.clear()
	missing.clear()
	for s: String in ENGINE_SLOTS:
		if not b.has_part(s):
			missing.append(s)
	complete = missing.is_empty()
	if not complete:
		peak_power_kw = 0.0
		peak_torque_nm = 0.0
		return

	displacement_l = b.stat("block", "displacement_l", 1.6)
	cylinders = int(b.stat("block", "cylinders", 4))
	compression = b.stat("pistons", "compression", 9.5)
	cam_profile = clampf(b.stat("camshaft", "profile", 0.45) + b.stat("intake_manifold", "profile_shift", 0.0), 0.0, 1.0)

	var flows: Array[float] = []
	var lowest := INF
	for s: String in FLOW_SLOTS:
		var f := b.stat(s, "airflow_hp", 150.0)
		flows.append(f)
		if f < lowest:
			lowest = f
			flow_limiter = s
	flow_hp = _soft_min(flows, 6.0)

	var limits := {
		"ecu": b.stat("ecu", "rev_limit", 7000.0),
		"camshaft": b.stat("camshaft", "rpm_limit", 8000.0),
		"valve_springs": b.stat("valve_springs", "rpm_limit", 8000.0),
		"rods": b.stat("rods", "rpm_limit", 8000.0),
		"crankshaft": b.stat("crankshaft", "rpm_limit", 8000.0),
		"pistons": b.stat("pistons", "rpm_limit", 8000.0),
		"timing": b.stat("timing", "rpm_limit", 8000.0),
		"oil_pump": b.stat("oil_pump", "rpm_limit", 8000.0),
	}
	rev_limit = INF
	for k: String in limits.keys():
		if float(limits[k]) < rev_limit:
			rev_limit = float(limits[k])
			rev_limit_source = k
	cam_rpm_capability = float(limits["camshaft"])

	var inj_cc := b.stat("injectors", "cc_min", 220.0)
	fuel_hp = minf(inj_cc * cylinders * INJ_HP_PER_CC, b.stat("fuel_pump", "lph", 90.0) * PUMP_HP_PER_LPH)
	var tunable := b.stat("ecu", "tunable", 0.0) > 0.5
	var cal_cc := inj_cc if tunable else b.stat("ecu", "calibrated_cc", 220.0)
	fuel_ratio = inj_cc / maxf(cal_cc, 1.0)

	var csum := 0.0
	for s: String in CORE_SLOTS:
		csum += b.condition(s)
	condition_factor = 0.8 + 0.2 * csum / CORE_SLOTS.size()

	weakest_strength_nm = INF
	for s: String in STRENGTH_SLOTS:
		var st := b.stat(s, "strength_nm", 999.0)
		if st < weakest_strength_nm:
			weakest_strength_nm = st
			weakest_part = s

	cooling_kw = b.stat("radiator", "cooling_kw", 70.0) * b.stat("water_pump", "flow", 1.0) * (0.6 + 0.4 * b.condition("radiator"))
	inertia = b.stat("flywheel", "inertia", 0.12) + b.stat("crankshaft", "inertia", 0.04)

	_scan_curve()
	_inspect(b)


## Net full-throttle torque in Nm at a given rpm.
func torque_at(rpm: float) -> float:
	if not complete:
		return 0.0
	rpm = clampf(rpm, IDLE_RPM * 0.5, rev_limit)
	var kw := _raw_kw(rpm)
	kw = _soft_cap(kw, flow_hp / HP_PER_KW, 8.0)
	kw = _soft_cap(kw, fuel_hp / HP_PER_KW, 12.0)
	return kw * 9549.0 / rpm


## Pumping + friction losses when the throttle is closed (engine braking), Nm.
func engine_brake_torque(rpm: float) -> float:
	return (8.0 + rpm * 0.0025) * displacement_l / 1.6


func power_hp(rpm: float) -> float:
	return torque_at(rpm) * rpm / 9549.0 * HP_PER_KW


func peak_hp() -> float:
	return peak_power_kw * HP_PER_KW


func calibration_factor() -> float:
	var r := fuel_ratio
	if r >= 1.0:
		return maxf(0.35, 1.0 - 0.9 * pow(r - 1.0, 1.3))
	var d := 1.0 - r
	return maxf(0.35, 1.0 + 0.4 * d - 2.5 * d * d)


func _raw_kw(rpm: float) -> float:
	var peak := lerpf(3800.0, 6800.0, cam_profile)
	var width := lerpf(3400.0, 2300.0, cam_profile)
	var x := (rpm - peak) / width
	var ve := maxf(0.3, lerpf(0.88, 0.97, cam_profile) * exp(-0.5 * x * x))
	var eff := (1.0 - pow(compression, -0.3)) / (1.0 - pow(CR_REF, -0.3))
	var t := displacement_l * NM_PER_LITRE_REF * ve * eff * condition_factor * calibration_factor()
	return t * rpm / 9549.0


func _scan_curve() -> void:
	peak_torque_nm = 0.0
	peak_power_kw = 0.0
	var rpm := 1000.0
	while rpm <= rev_limit:
		var t := torque_at(rpm)
		var kw := t * rpm / 9549.0
		if t > peak_torque_nm:
			peak_torque_nm = t
			peak_torque_rpm = rpm
		if kw > peak_power_kw:
			peak_power_kw = kw
			peak_power_rpm = rpm
		rpm += 50.0


## Mechanic's inspection: explains, in plain language, what the build is doing and why.
func _inspect(b: VehicleBuild) -> void:
	if fuel_ratio > 1.05:
		_note(2, "injectors", "The injectors flow %d cc/min but the ECU is calibrated for %d cc. It's delivering about %d%% too much fuel: a rich mixture that wastes power and fouls plugs. Fit a tunable ECU or go back to matching injectors." % [
			int(b.stat("injectors", "cc_min")), int(b.stat("ecu", "calibrated_cc")), int(round((fuel_ratio - 1.0) * 100.0))])
	elif fuel_ratio < 0.95:
		_note(2, "injectors", "The engine is running lean (too little fuel for the air). Lean mixtures burn hotter and can cause detonation and melted pistons.")

	var raw_peak := 0.0
	var rpm := 2000.0
	while rpm <= rev_limit:
		raw_peak = maxf(raw_peak, _soft_cap(_raw_kw(rpm), flow_hp / HP_PER_KW, 8.0) * HP_PER_KW)
		rpm += 100.0
	if raw_peak > fuel_hp * 0.92:
		_note(1, "fuel_pump", "The fuel system is at its limit (supports ~%d hp, engine wants ~%d hp). At high rpm it will run lean and lose power. Bigger injectors (with ECU calibration) or a higher-flow pump are needed." % [int(fuel_hp), int(raw_peak)])

	_note(0, flow_limiter, "Most restrictive airflow part: %s (%d hp worth of flow). Engines are air pumps — upgrades elsewhere are capped by this." % [
		PartsDatabase.slot_name(flow_limiter).to_lower(), int(b.stat(flow_limiter, "airflow_hp"))])
	_note(0, rev_limit_source, "Rev limit %d rpm, set by the %s." % [int(rev_limit), PartsDatabase.slot_name(rev_limit_source).to_lower()])
	if cam_rpm_capability > rev_limit + 300.0:
		_note(1, rev_limit_source, "Your camshafts can make power up to %d rpm, but the %s won't let the engine rev past %d. You're leaving top-end power on the table." % [
			int(cam_rpm_capability), PartsDatabase.slot_name(rev_limit_source).to_lower(), int(rev_limit)])
	if cam_profile > 0.7:
		_note(0, "camshaft", "Aggressive cam timing: strong top end, weak below ~%d rpm and a lumpy idle. Shorter gearing helps keep it on cam." % int(lerpf(3800.0, 6800.0, cam_profile) - 1500.0))

	var stress := peak_torque_nm / maxf(weakest_strength_nm, 1.0)
	if stress > 1.0:
		_note(2, weakest_part, "Peak torque (%d Nm) exceeds what the %s can survive (%d Nm). Expect a failure under load." % [int(peak_torque_nm), PartsDatabase.slot_name(weakest_part).to_lower(), int(weakest_strength_nm)])
	elif stress > 0.85:
		_note(1, weakest_part, "Torque is at %d%% of the %s's strength. Little safety margin left." % [int(stress * 100.0), PartsDatabase.slot_name(weakest_part).to_lower()])

	var heat := peak_power_kw * 0.75
	if cooling_kw < heat:
		_note(1, "radiator", "Cooling can reject ~%d kW but sustained full throttle makes ~%d kW of waste heat. Expect overheating in long events." % [int(cooling_kw), int(heat)])

	if b.condition("timing") < 0.4:
		_note(2, "timing", "Timing belt is cracked and glazed (%d%%). This is an interference engine: if it snaps, valves hit pistons. Replace before racing." % int(b.condition("timing") * 100.0))
	for s: String in ENGINE_SLOTS:
		var c := b.condition(s)
		if c < 0.5 and s != "timing":
			_note(1, s, "%s is badly worn (%d%%)." % [PartsDatabase.slot_name(s), int(c * 100.0)])
	if condition_factor < 0.95:
		_note(0, "pistons", "Worn internals are costing ~%d%% power (low compression from tired rings and valves)." % int(round((1.0 - condition_factor) * 100.0)))


func _note(severity: int, slot: String, text: String) -> void:
	notes.append({"severity": severity, "slot": slot, "text": text})


## Normalised soft minimum: equal inputs return that value; the smallest input dominates.
static func _soft_min(values: Array[float], p: float) -> float:
	var s := 0.0
	for v in values:
		s += pow(v, -p)
	s /= float(values.size())
	return pow(s, -1.0 / p)


static func _soft_cap(x: float, cap: float, n: float) -> float:
	return x / pow(1.0 + pow(x / cap, n), 1.0 / n)
