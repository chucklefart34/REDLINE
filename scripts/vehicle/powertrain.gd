class_name Powertrain
extends RefCounted
## Engine + clutch + gearbox dynamics.
## - The engine is a flywheel with its own inertia: rpm changes from (engine torque - clutch torque).
## - The clutch passes up to (engagement x capacity) Nm. When slip is small and torque fits, it locks
##   and the engine is tied to the wheels; otherwise it slips smoothly (no snapping rpm).
## - Shifts: torque cut + declutch, gear change half way, rev-match blip on downshifts, smooth re-engage.
## - With a real clutch pedal (wheel setups) the engine can stall and gears can grind.

const STALL_RPM := 450.0
const LOCK_SLIP := 60.0

var engine: EngineModel
var dt: DrivetrainModel
var rpm := EngineModel.IDLE_RPM
var running := true
var gear := 1
var target_gear := 1
var clutch := 0.0            # engagement, 0 = disengaged, 1 = fully engaged
var clutch_pedal := -1.0     # 0..1 pedal travel from a real pedal; -1 = automatic clutch
var auto_rev_match := true
var locked := false
var slipping := false
var limiter := false
var shift_left := 0.0
var shift_total := 0.3
var throttle_eff := 0.0
var input_rpm := 0.0
var clutch_torque := 0.0
var _alpha := 0.0            # filtered input-shaft acceleration (rad/s^2)
var _prev_in_rpm := 0.0


func setup(e: EngineModel, d: DrivetrainModel) -> void:
	engine = e
	dt = d
	gear = 1 if d.gear_count() > 0 else 0
	target_gear = gear


func shifting() -> bool:
	return shift_left > 0.0


## Sequential / automatic shift request. Returns false if refused.
func request_shift(g: int) -> bool:
	g = clampi(g, -1, dt.gear_count())
	if g == gear or shifting():
		return false
	target_gear = g
	shift_total = dt.shift_time
	shift_left = shift_total
	return true


## Direct gear selection (H-shifter). Needs the clutch in unless it's neutral.
func select_gear(g: int) -> bool:
	g = clampi(g, -1, dt.gear_count())
	if g == gear:
		return true
	if g != 0 and clutch_pedal >= 0.0 and clutch_pedal < 0.6:
		return false   # grind: no clutch
	gear = g
	target_gear = g
	return true


## One physics step. wheel_rpm: average driven-wheel rpm (absolute). Returns torque at the gearbox input.
func step(delta: float, throttle: float, wheel_rpm: float, boost_frac: float, derate: float, dead: bool) -> float:
	var ratio := absf(dt.overall_ratio(gear))
	input_rpm = wheel_rpm * ratio
	throttle_eff = throttle

	# --- Shift sequence (automatic clutch) ---
	if shifting():
		shift_left -= delta
		var half := shift_total * 0.5
		if shift_left <= half and gear != target_gear:
			gear = target_gear
			ratio = absf(dt.overall_ratio(gear))
			input_rpm = wheel_rpm * ratio
		if gear != target_gear:
			clutch = 0.0
			throttle_eff = 0.0
		else:
			clutch = clampf(1.0 - shift_left / half, 0.0, 1.0) if clutch_pedal < 0.0 else clutch
			# Rev-match: blip the throttle so the engine meets the new gear's speed.
			throttle_eff = clampf((input_rpm - rpm) / 1500.0, 0.0, 0.8) if auto_rev_match else 0.0
		if shift_left <= 0.0:
			shift_left = 0.0

	# --- Clutch engagement ---
	if clutch_pedal >= 0.0:
		clutch = 1.0 - clutch_pedal
	elif not shifting():
		if gear == 0 or not running:
			clutch = 0.0
		else:
			var launch_rpm := EngineModel.IDLE_RPM + 400.0 + throttle * 2400.0
			if rpm < EngineModel.IDLE_RPM * 0.8 and input_rpm < EngineModel.IDLE_RPM:
				clutch = move_toward(clutch, 0.0, delta * 25.0)   # anti-stall: release fast
			elif input_rpm < launch_rpm - 150.0:
				var want := clampf((rpm - EngineModel.IDLE_RPM - 150.0) / maxf(launch_rpm - EngineModel.IDLE_RPM - 150.0, 1.0), 0.0, 1.0)
				if throttle < 0.05:
					want = 0.0 if input_rpm < EngineModel.IDLE_RPM * 0.95 else 1.0
				clutch = move_toward(clutch, want, delta * 5.0)
			else:
				clutch = move_toward(clutch, 1.0, delta * 6.0)

	# --- Engine torque ---
	if limiter and rpm < engine.rev_limit - 180.0:
		limiter = false
	if rpm >= engine.rev_limit:
		limiter = true
	var thr := throttle_eff
	if running and not dead:
		thr = maxf(thr, clampf((EngineModel.IDLE_RPM - rpm) / 300.0, 0.0, 0.35))   # idle control
	if limiter:
		thr = 0.0
	var t_engine := -engine.engine_brake_torque(rpm) * (1.5 if not running or dead else (1.0 - thr))
	if running and not dead:
		t_engine += engine.torque_at(maxf(rpm, 600.0), boost_frac) * thr * derate

	# --- Clutch torque ---
	var cap := clutch * dt.clutch_capacity_nm
	var slip := rpm - input_rpm
	clutch_torque = 0.0
	if gear == 0 or cap <= 1.0:
		locked = false
	else:
		if locked and absf(t_engine) > cap * 1.03:
			locked = false
		elif not locked and absf(slip) < LOCK_SLIP and absf(t_engine) <= cap:
			locked = true
		if locked:
			clutch_torque = t_engine
		else:
			clutch_torque = cap * clampf(slip / 140.0, -1.0, 1.0)

	# Engine inertia: free engine accelerates from net torque; a locked engine follows the wheels and
	# its inertia soaks up some torque whenever the car accelerates (lighter flywheel = quicker car).
	var in_alpha := (input_rpm - _prev_in_rpm) / maxf(delta, 0.0001) * TAU / 60.0
	_prev_in_rpm = input_rpm
	_alpha = lerpf(_alpha, in_alpha, 0.15)
	if locked:
		rpm = input_rpm
		var inertial := engine.inertia * _alpha
		clutch_torque -= clampf(inertial, -absf(clutch_torque) * 0.5, absf(clutch_torque) * 0.5)
	else:
		rpm += (t_engine - clutch_torque) / maxf(engine.inertia, 0.02) * delta * 60.0 / TAU
	rpm = clampf(rpm, 0.0, engine.rev_limit + 400.0)
	slipping = not locked and gear != 0 and clutch > 0.05 and absf(slip) > 80.0

	# --- Stall / restart (only possible with a real clutch pedal) ---
	if running and clutch_pedal >= 0.0 and gear != 0 and clutch > 0.6 and rpm < STALL_RPM:
		running = false
	if not running and not dead and (clutch_pedal < 0.0 or clutch_pedal > 0.8):
		running = true
		rpm = maxf(rpm, EngineModel.IDLE_RPM)
	if dead:
		running = false
	return clutch_torque
