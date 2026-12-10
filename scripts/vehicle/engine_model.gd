class_name EngineModel
extends RefCounted
## Full-load engine model assembled from installed components.
##
## NA torque(rpm) = displacement x 98 Nm/L x VE(rpm, cam) x efficiency(compression) x condition x fuel calibration
## Forced induction multiplies charge density: pressure ratio x (inlet temp / charge temp), where
## compressing air heats it and an intercooler takes some of that heat back out.
## Knock index = compression x PR^0.45 x (1 + charge heat/300). Above the limit the ECU must pull
## timing (tunable ECU) or the engine detonates (stock ECU, no knock control).
## Power is then soft-capped by airflow (scaled by pressure ratio), compressor size and fuel system.
## Rev limit = lowest of ECU (or the tuned limit), cams, springs, rods, crank, pistons, timing, oil pump.
##
## Constants are mirrored in tools/validate_sim.py, which checks the numbers and the lessons.

const NM_PER_LITRE_REF := 98.0
const CR_REF := 9.5
const IDLE_RPM := 900.0
const HP_PER_KW := 1.341
const INJ_HP_PER_CC := 0.152    # hp one cc/min of injector supports (BSFC 0.5, 80% duty)
const PUMP_HP_PER_LPH := 1.9
const INLET_K := 300.0
const KNOCK_LIMIT := 13.5       # knock index a 98 RON fuel tolerates
const ENGINE_SLOTS := ["block", "crankshaft", "rods", "pistons", "head", "camshaft", "valve_springs", "timing",
		"intake_manifold", "throttle_body", "injectors", "fuel_pump", "exhaust_manifold", "exhaust",
		"ecu", "radiator", "water_pump", "oil_pump"]
const FLOW_SLOTS := ["head", "intake_manifold", "throttle_body", "exhaust_manifold", "exhaust"]
const STRENGTH_SLOTS := ["block", "pistons", "rods", "crankshaft"]
const CORE_SLOTS := ["block", "pistons", "head", "camshaft", "valve_springs", "rods", "crankshaft"]

enum Induction { NA, TURBO, SUPERCHARGER }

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
var ecu_tunable := false
var ecu_boost_aware := false      # factory turbo ECUs: boost fuelling + knock control, but not adjustable
var rev_limit := 7000.0
var rev_limit_source := ""
var mech_rev_limit := 8000.0    # lowest mechanical limit (ECU excluded)
var cam_rpm_capability := 0.0
var condition_factor := 1.0
var weakest_strength_nm := 0.0
var weakest_part := ""
var cooling_kw := 0.0
var heat_factor := 0.75         # fraction of brake power that ends up in the coolant
var inertia := 0.15             # flywheel + crank, kg*m^2

var induction: int = Induction.NA
var boost_target := 0.0         # bar, full-throttle steady state
var boost_max := 0.0
var spool_start := 3000.0
var spool_full := 4500.0
var compressor_hp := 0.0
var boost_lag := 0.0            # seconds (time constant)
var parasitic_kw := 0.0
var compressor_eff := 0.72
var ic_eff := 0.0
var ic_drop := 0.0
var knock_index_peak := 0.0
var detonation := false         # knocking with no knock control: engine damage in races (M6)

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

	ecu_tunable = b.stat("ecu", "tunable", 0.0) > 0.5
	ecu_boost_aware = ecu_tunable or b.stat("ecu", "boost_aware", 0.0) > 0.5
	var ecu_limit := b.stat("ecu", "rev_limit", 7000.0)
	if ecu_tunable:
		ecu_limit = clampf(b.tune_value("rev_limit", ecu_limit), 4000.0, ecu_limit)
	var limits := {
		"ecu": ecu_limit,
		"camshaft": b.stat("camshaft", "rpm_limit", 8000.0),
		"valve_springs": b.stat("valve_springs", "rpm_limit", 8000.0),
		"rods": b.stat("rods", "rpm_limit", 8000.0),
		"crankshaft": b.stat("crankshaft", "rpm_limit", 8000.0),
		"pistons": b.stat("pistons", "rpm_limit", 8000.0),
		"timing": b.stat("timing", "rpm_limit", 8000.0),
		"oil_pump": b.stat("oil_pump", "rpm_limit", 8000.0),
	}
	rev_limit = INF
	mech_rev_limit = INF
	for k: String in limits.keys():
		var v := float(limits[k])
		if v < rev_limit:
			rev_limit = v
			rev_limit_source = k
		if k != "ecu" and v < mech_rev_limit:
			mech_rev_limit = v
	cam_rpm_capability = float(limits["camshaft"])

	var inj_cc := b.stat("injectors", "cc_min", 220.0)
	fuel_hp = minf(inj_cc * cylinders * INJ_HP_PER_CC, b.stat("fuel_pump", "lph", 90.0) * PUMP_HP_PER_LPH)
	var cal_cc := inj_cc if ecu_tunable else b.stat("ecu", "calibrated_cc", 220.0)
	fuel_ratio = inj_cc / maxf(cal_cc, 1.0)

	# Forced induction
	induction = Induction.NA
	boost_target = 0.0
	parasitic_kw = 0.0
	compressor_hp = 0.0
	boost_lag = 0.0
	ic_eff = 0.0
	ic_drop = 0.0
	if b.has_part("forced_induction"):
		induction = int(b.stat("forced_induction", "type", 1))
		boost_max = b.stat("forced_induction", "max_boost", 1.0)
		var default_boost := b.stat("forced_induction", "default_boost", 0.5)
		boost_target = clampf(b.tune_value("boost_bar", default_boost), 0.2, boost_max) if ecu_tunable else default_boost
		spool_start = b.stat("forced_induction", "spool_start", 3000.0)
		spool_full = b.stat("forced_induction", "spool_full", 4500.0)
		compressor_hp = b.stat("forced_induction", "compressor_hp", 250.0)
		boost_lag = b.stat("forced_induction", "lag", 0.8)
		parasitic_kw = b.stat("forced_induction", "parasitic_kw", 0.0)
		compressor_eff = 0.72 if induction == Induction.TURBO else 0.55
		boost_target *= (0.75 + 0.25 * b.condition("forced_induction"))
		if b.has_part("intercooler"):
			ic_eff = b.stat("intercooler", "efficiency", 0.6) * (0.8 + 0.2 * b.condition("intercooler"))
			ic_drop = b.stat("intercooler", "pressure_drop", 0.04)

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
	heat_factor = 0.75 * (1.15 if induction == Induction.TURBO else 1.0)
	inertia = b.stat("flywheel", "inertia", 0.12) + b.stat("crankshaft", "inertia", 0.04)

	_scan_curve()
	_inspect(b)


## Steady-state full-throttle boost (bar) at an rpm.
func boost_at(rpm: float) -> float:
	if induction == Induction.NA:
		return 0.0
	var f := smoothstep(spool_start, spool_full, rpm)
	if induction == Induction.SUPERCHARGER:
		f = lerpf(0.35, 1.0, f)
	return maxf(0.0, boost_target * f - ic_drop * f)


## Charge temperature rise after the intercooler (K) for a pressure ratio.
func charge_heat(pr: float) -> float:
	if pr <= 1.0:
		return 0.0
	var dt := INLET_K * (pow(pr, 0.286) - 1.0) / compressor_eff
	return dt * (1.0 - ic_eff)


func knock_index(pr: float) -> float:
	return compression * pow(pr, 0.45) * (1.0 + charge_heat(pr) / INLET_K)


## Net full-throttle torque in Nm. boost_frac (0..1) is how spooled the turbo currently is.
func torque_at(rpm: float, boost_frac: float = 1.0) -> float:
	if not complete:
		return 0.0
	rpm = clampf(rpm, IDLE_RPM * 0.5, rev_limit)
	var pr := 1.0 + boost_at(rpm) * clampf(boost_frac, 0.0, 1.0)
	var density := pr * INLET_K / (INLET_K + charge_heat(pr))
	var fuel_r := fuel_ratio
	if pr > 1.0 and not ecu_boost_aware:
		fuel_r = fuel_ratio / pr   # stock ECU doesn't know about boost: same fuel, far more air
	var kw := _raw_kw(rpm, fuel_r) * density * _knock_factor(pr)
	kw = _soft_cap(kw, flow_hp * pr / HP_PER_KW, 8.0)
	if induction != Induction.NA:
		kw = _soft_cap(kw, compressor_hp / HP_PER_KW, 6.0)
	kw = _soft_cap(kw, fuel_hp / HP_PER_KW, 12.0)
	kw -= parasitic_kw * pow(rpm / rev_limit, 2.0)
	return kw * 9549.0 / rpm


## Pumping + friction losses when the throttle is closed (engine braking), Nm.
func engine_brake_torque(rpm: float) -> float:
	return (8.0 + rpm * 0.0025) * displacement_l / 1.6


func power_hp(rpm: float, boost_frac: float = 1.0) -> float:
	return torque_at(rpm, boost_frac) * rpm / 9549.0 * HP_PER_KW


func peak_hp() -> float:
	return peak_power_kw * HP_PER_KW


static func calibration_factor_for(r: float) -> float:
	if r >= 1.0:
		return maxf(0.35, 1.0 - 0.9 * pow(r - 1.0, 1.3))
	var d := 1.0 - r
	return maxf(0.35, 1.0 + 0.4 * d - 2.5 * d * d)


func calibration_factor() -> float:
	return calibration_factor_for(fuel_ratio)


func _knock_factor(pr: float) -> float:
	var k := knock_index(pr)
	if k <= KNOCK_LIMIT:
		return 1.0
	return 1.0 - minf(0.3, (k - KNOCK_LIMIT) * 0.1)


func _raw_kw(rpm: float, fuel_r: float) -> float:
	var peak := lerpf(3800.0, 6800.0, cam_profile)
	var width := lerpf(3400.0, 2300.0, cam_profile)
	# Torque falls off more gently below the peak than above it (where flow and valve timing run out).
	var x := (rpm - peak) / (width * 1.4 if rpm < peak else width)
	var ve := maxf(0.3, lerpf(0.88, 0.97, cam_profile) * exp(-0.5 * x * x))
	var eff := (1.0 - pow(compression, -0.3)) / (1.0 - pow(CR_REF, -0.3))
	var t := displacement_l * NM_PER_LITRE_REF * ve * eff * condition_factor * calibration_factor_for(fuel_r)
	return t * rpm / 9549.0


func _scan_curve() -> void:
	peak_torque_nm = 0.0
	peak_power_kw = 0.0
	knock_index_peak = 0.0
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
		knock_index_peak = maxf(knock_index_peak, knock_index(1.0 + boost_at(rpm)))
		rpm += 50.0
	detonation = knock_index_peak > KNOCK_LIMIT and not ecu_boost_aware


## Mechanic's inspection: explains, in plain language, what the build is doing and why.
func _inspect(b: VehicleBuild) -> void:
	if fuel_ratio > 1.05:
		_note(2, "injectors", "The injectors flow %d cc/min but the ECU is calibrated for %d cc. It's delivering about %d%% too much fuel: a rich mixture that wastes power and fouls plugs. Fit a tunable ECU or go back to matching injectors." % [
			int(b.stat("injectors", "cc_min")), int(b.stat("ecu", "calibrated_cc")), int(round((fuel_ratio - 1.0) * 100.0))])
	elif fuel_ratio < 0.95:
		_note(2, "injectors", "The engine is running lean (too little fuel for the air). Lean mixtures burn hotter and can cause detonation and melted pistons.")

	if induction != Induction.NA:
		_inspect_boost(b)

	var raw_peak := 0.0
	var rpm := 2000.0
	while rpm <= rev_limit:
		var pr := 1.0 + boost_at(rpm)
		var want := _raw_kw(rpm, 1.0) * pr * INLET_K / (INLET_K + charge_heat(pr))
		want = _soft_cap(want, flow_hp * pr / HP_PER_KW, 8.0)
		raw_peak = maxf(raw_peak, want * HP_PER_KW)
		rpm += 100.0
	if raw_peak > fuel_hp * 0.92:
		_note(1, "fuel_pump", "The fuel system is at its limit (supports ~%d hp, engine wants ~%d hp). At high rpm it will run lean and lose power. Bigger injectors (with ECU calibration) or a higher-flow pump are needed." % [int(fuel_hp), int(raw_peak)])

	_note(0, flow_limiter, "Most restrictive airflow part: %s (%d hp worth of flow). Engines are air pumps — upgrades elsewhere are capped by this%s." % [
		PartsDatabase.slot_name(flow_limiter).to_lower(), int(b.stat(flow_limiter, "airflow_hp")),
		" (boost pushes air through restrictions, so it matters less on a boosted engine)" if induction != Induction.NA else ""])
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

	var heat := peak_power_kw * heat_factor
	if cooling_kw < heat:
		_note(1, "radiator", "Cooling can reject ~%d kW but sustained full throttle makes ~%d kW of waste heat. Expect the temperature to climb in long events." % [int(cooling_kw), int(heat)])

	if b.condition("timing") < 0.4:
		_note(2, "timing", "Timing belt is cracked and glazed (%d%%). This is an interference engine: if it snaps, valves hit pistons. Replace before racing." % int(b.condition("timing") * 100.0))
	for s: String in ENGINE_SLOTS:
		var c := b.condition(s)
		if c < 0.5 and s != "timing":
			_note(1, s, "%s is badly worn (%d%%)." % [PartsDatabase.slot_name(s), int(c * 100.0)])
	if condition_factor < 0.95:
		_note(0, "pistons", "Worn internals are costing ~%d%% power (low compression from tired rings and valves)." % int(round((1.0 - condition_factor) * 100.0)))


func _inspect_boost(b: VehicleBuild) -> void:
	var kind := "turbo" if induction == Induction.TURBO else "supercharger"
	var pr := 1.0 + boost_target
	if induction == Induction.TURBO and b.stat("exhaust_manifold", "turbo_flange", 0.0) < 0.5:
		_note(2, "exhaust_manifold", "There's nowhere to mount the turbo: it needs a turbo exhaust manifold with a flange.")
	if not ecu_boost_aware:
		_note(2, "ecu", "The stock ECU has no idea there's boost. It meters fuel for %.0f%% of the air actually entering, so the engine runs dangerously lean under boost, and it can't pull timing when it knocks. A tunable ECU is mandatory with forced induction." % (100.0 / pr))
	if detonation:
		_note(2, "pistons", "DETONATION: at %.2f bar the knock index is %.1f (limit %.1f) and nothing is controlling it. The fuel-air mix explodes instead of burning: hammered pistons, broken ring lands." % [boost_target, knock_index_peak, KNOCK_LIMIT])
	elif knock_index_peak > KNOCK_LIMIT:
		_note(1, "ecu", "Knock limit reached (index %.1f vs %.1f): the ECU is retarding ignition timing, costing power. Lower compression, a better intercooler or less boost would let it run full timing." % [knock_index_peak, KNOCK_LIMIT])
	if ic_eff <= 0.0:
		_note(1, "intercooler", "No intercooler: compressed air leaves the %s about %d°C hotter. Hot air is less dense and much more likely to knock." % [kind, int(charge_heat(pr))])
	else:
		_note(0, "intercooler", "Intercooler removes %d%% of the compression heat (charge %d°C above ambient at full boost)." % [int(ic_eff * 100.0), int(charge_heat(pr))])
	if induction == Induction.TURBO:
		_note(0, "forced_induction", "Turbo makes boost from ~%d rpm and is fully spooled at ~%d rpm. Lag: about %.1f s to build boost after you get back on the throttle." % [int(spool_start), int(spool_full), boost_lag])
	else:
		_note(0, "forced_induction", "Supercharger: boost from idle with no lag, but it takes ~%d kW to drive at the limiter." % int(parasitic_kw))
	_note(0, "forced_induction", "Boost set to %.2f bar%s." % [boost_target, " (adjustable on the Tune tab)" if ecu_tunable else " (fixed by the wastegate spring; a tunable ECU allows adjustment)"])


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
