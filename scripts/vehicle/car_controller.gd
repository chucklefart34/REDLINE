class_name CarController
extends VehicleBody3D
## Drivable car. All physical parameters come from a VehicleSpec, so every part the player
## installs changes how the car drives. Front of the car is +Z.

signal shifted(gear: int)
signal impacted(energy_j: float, local_dir: Vector3)
signal failed(text: String)

const ATTACH_Y := 0.35         # suspension mount height above the chassis origin
const STOCK_SAG := 0.10        # static compression used to place the body at stock ride height
## Measured calibration: Godot's raycast suspension settles ~1.8x deeper than the textbook
## stiffness*compression*mass model predicts, so spring stiffness is scaled to hit the real rate.
const STIFF_CAL := 1.8
const THERMAL_MASS_KJ := 30.0  # coolant + block heat capacity, kJ/K
const AMBIENT_C := 25.0
const OVERHEAT_C := 112.0

var spec: VehicleSpec
var auto_transmission := true
var traction_control := true
var abs_enabled := true

var gear := 1                  # -1 reverse, 0 neutral, 1..n
var engine_rpm := EngineModel.IDLE_RPM
var speed_ms := 0.0            # signed, forward positive
var throttle := 0.0
var brake_input := 0.0
var steer := 0.0
var clutch_slipping := false
var limiter_active := false
var wheelspin := false
var boost_frac := 0.0          # 0..1 how spooled the compressor is
var boost_bar := 0.0           # current manifold boost
var coolant_c := 88.0
var overheating := false
var power_kw := 0.0
## Abuse counters consumed by the damage model (Milestone 6).
var stress_log := {"overheat_s": 0.0, "knock_s": 0.0, "limiter_s": 0.0, "clutch_slip_s": 0.0, "max_rpm": 0.0}
## Trip statistics for wear (distance, braking energy, wheelspin time).
var trip := {"distance_m": 0.0, "brake_kj": 0.0, "slip_s": 0.0}

## Input source. The player reads Input actions; AI drivers write these fields instead.
var player_controlled := true
var ai_throttle := 0.0
var ai_brake := 0.0
var ai_steer := 0.0
var ai_handbrake := false
## Held at the start line during the countdown.
var frozen := false
var engine_dead := false
var damage_enabled := false
var overheat_crit_s := 0.0
var body: CarBody
var headlight: SpotLight3D
var _prev_vel := Vector3.ZERO
var _impact_cooldown := 0.0
var _fail_rng := RandomNumberGenerator.new()

var _wheels: Array[VehicleWheel3D] = []
var _driven: Array[VehicleWheel3D] = []
var _rear: Array[VehicleWheel3D] = []
var _shift_timer := 0.0
var _pending_gear := 1
var _reverse_hold := 0.0
var _max_steer := 0.6
var _base_rear_slip := 1.0


func setup(s: VehicleSpec) -> void:
	spec = s
	var d := s.build.def
	mass = s.mass_kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	var wb := float(d.get("wheelbase", 2.4))
	var front_frac := float(d.get("front_weight_fraction", 0.5))
	center_of_mass = Vector3(0.0, float(d.get("cg_height", 0.5)) - s.drop_m, wb * (front_frac - 0.5))
	_max_steer = deg_to_rad(float(d.get("max_steer_deg", 32.0)))
	continuous_cd = false
	# Godot's default damping acts like a parachute; aero drag and rolling resistance are simulated instead.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.05
	can_sleep = false

	# Collision: lower body + cabin, built to the car's proportions.
	var lower := CollisionShape3D.new()
	var lb := BoxShape3D.new()
	lb.size = Vector3(1.62, 0.5, 4.15)
	lower.shape = lb
	lower.position = Vector3(0, 0.42, 0)
	add_child(lower)
	var cabin := CollisionShape3D.new()
	var cb := BoxShape3D.new()
	cb.size = Vector3(1.36, 0.45, 2.0)
	cabin.shape = cb
	cabin.position = Vector3(0, 0.9, -0.25)
	add_child(cabin)

	body = CarVisual.build(s)
	add_child(body)
	_fail_rng.randomize()

	var track_f := float(d.get("track_front", 1.42)) / 2.0 + s.track_delta_m
	var track_r := float(d.get("track_rear", 1.42)) / 2.0 + s.track_delta_m
	var positions := [
		Vector3(track_f, ATTACH_Y, wb / 2.0), Vector3(-track_f, ATTACH_Y, wb / 2.0),
		Vector3(track_r, ATTACH_Y, -wb / 2.0), Vector3(-track_r, ATTACH_Y, -wb / 2.0)]
	var layout := String(d.get("layout", "FR"))
	for i in 4:
		var w := VehicleWheel3D.new()
		var front := i < 2
		w.position = positions[i]
		w.use_as_steering = front
		w.use_as_traction = (not front and layout != "FF") or (front and (layout == "FF" or layout == "AWD"))
		w.wheel_radius = s.tire_radius
		# Godot multiplies stiffness by chassis mass, so stiffness = spring rate / total mass gives the right ride frequency.
		var rate := (s.spring_front_nmm if front else s.spring_rear_nmm) * 1000.0
		var stiff := rate / s.mass_kg * STIFF_CAL
		w.suspension_stiffness = stiff
		# With Godot's mass-scaled spring/damper, damping ratio zeta = damping / sqrt(stiffness).
		w.damping_compression = s.zeta_bump * sqrt(stiff)
		w.damping_relaxation = s.zeta_rebound * sqrt(stiff)
		var sag := 9.81 / (4.0 * stiff)
		# Rest length places the body at stock height, then the springs' drop lowers it.
		w.wheel_rest_length = maxf(0.05, sag * 2.0 + (STOCK_SAG * 0.6) - s.drop_m)
		w.suspension_travel = s.travel_m
		w.suspension_max_force = s.mass_kg * 9.81 * 1.6
		w.wheel_friction_slip = s.grip_mu * VehicleSpec.GRIP_SCALE
		w.wheel_roll_influence = 0.25
		var wv := CarVisual.build_wheel(s, i % 2 == 0)
		# Measured: Godot draws the wheel node slightly below the true ray contact
		# (about 1.2 cm + 45% of static sag), so lift the visual to sit on the road.
		wv.position.y = 0.012 + 0.45 * sag
		w.add_child(wv)
		add_child(w)
		_wheels.append(w)
		if w.use_as_traction:
			_driven.append(w)
		if not front:
			_rear.append(w)
	_base_rear_slip = _rear[0].wheel_friction_slip if not _rear.is_empty() else 1.0
	if spec.drivetrain.gear_count() == 0:
		gear = 0


func _physics_process(delta: float) -> void:
	if spec == null:
		return
	var fwd := global_transform.basis.z
	speed_ms = linear_velocity.dot(fwd)
	var thr_in := ai_throttle
	var brk_in := ai_brake
	var steer_in := ai_steer
	var handbrake := ai_handbrake
	if player_controlled:
		thr_in = Input.get_action_strength("accelerate")
		brk_in = Input.get_action_strength("brake")
		steer_in = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
		handbrake = Input.is_action_pressed("handbrake")

	if not spec.drivable or engine_dead:
		thr_in = 0.0
	if frozen:
		thr_in = 0.0
		brk_in = 1.0

	# --- Gear selection ---------------------------------------------------------
	if auto_transmission:
		_auto_reverse_logic(thr_in, brk_in, delta)
		if gear == -1:
			var t := thr_in
			thr_in = brk_in
			brk_in = t
		_auto_shift(thr_in)
	else:
		if player_controlled and Input.is_action_just_pressed("shift_up"):
			_request_shift(gear + 1)
		if player_controlled and Input.is_action_just_pressed("shift_down"):
			_request_shift(gear - 1)

	# --- Steering (speed sensitive, smoothed) -------------------------------------
	var speed_factor := clampf(absf(speed_ms) / 40.0, 0.0, 1.0)
	var max_angle := lerpf(_max_steer, _max_steer * 0.28, speed_factor)
	steer = move_toward(steer, steer_in * max_angle, delta * (2.2 + 2.0 * (1.0 - speed_factor)))
	steering = steer

	# --- Engine & clutch ----------------------------------------------------------
	_shift_timer = maxf(0.0, _shift_timer - delta)
	if _shift_timer <= 0.0 and gear != _pending_gear:
		gear = _pending_gear
		shifted.emit(gear)
	var ratio := spec.drivetrain.overall_ratio(gear)
	var eng := spec.engine
	var wheel_rpm := 0.0
	for w in _driven:
		wheel_rpm += absf(w.get_rpm())
	wheel_rpm /= maxf(1.0, float(_driven.size()))
	var body_wheel_rpm := absf(speed_ms) / (TAU * spec.tire_radius) * 60.0
	wheelspin = wheel_rpm > body_wheel_rpm * 1.2 + 40.0

	if limiter_active and engine_rpm < eng.rev_limit - 200.0:
		limiter_active = false
	if engine_rpm >= eng.rev_limit:
		limiter_active = true
	throttle = 0.0 if limiter_active else thr_in
	if traction_control and wheelspin and absf(speed_ms) > 1.0:
		throttle *= 0.35

	# --- Forced induction spool (lag) ---------------------------------------------------
	if eng.induction != EngineModel.Induction.NA:
		var target := thr_in if not limiter_active else 0.3
		if eng.induction == EngineModel.Induction.TURBO:
			# A turbo needs exhaust energy: little spool below its threshold rpm.
			target *= clampf((engine_rpm - eng.spool_start * 0.6) / (eng.spool_full - eng.spool_start * 0.6), 0.0, 1.0)
		var tau := maxf(0.02, eng.boost_lag * (1.0 if target > boost_frac else 0.4))
		boost_frac += (target - boost_frac) * (1.0 - exp(-delta / tau))
		boost_bar = eng.boost_at(engine_rpm) * boost_frac
	var derate := 1.0
	if coolant_c > OVERHEAT_C:
		derate = lerpf(1.0, 0.6, clampf((coolant_c - OVERHEAT_C) / 13.0, 0.0, 1.0))

	var coupled := ratio != 0.0 and _shift_timer <= 0.0
	clutch_slipping = false
	var drive_torque := 0.0
	if coupled:
		var coupled_rpm := wheel_rpm * absf(ratio)
		# Below this, the clutch is slipping (launching / crawling) and the engine holds its own rpm.
		var slip_rpm := EngineModel.IDLE_RPM + throttle * 2200.0
		var t_engine := 0.0
		if coupled_rpm < slip_rpm:
			# Clutch partly engaged: only throttle torque is passed on (no engine braking at a crawl).
			clutch_slipping = throttle > 0.05
			engine_rpm = move_toward(engine_rpm, slip_rpm, delta * 9000.0)
			t_engine = eng.torque_at(engine_rpm, boost_frac) * throttle * derate
		else:
			engine_rpm = coupled_rpm
			t_engine = eng.torque_at(engine_rpm, boost_frac) * throttle * derate - eng.engine_brake_torque(engine_rpm) * (1.0 - throttle)
		if t_engine > spec.drivetrain.clutch_capacity_nm:
			t_engine = spec.drivetrain.clutch_capacity_nm
			clutch_slipping = true
		drive_torque = t_engine
	else:
		# Neutral or mid-shift: the engine revs freely against its own inertia.
		var net := eng.torque_at(engine_rpm, boost_frac) * throttle * derate - eng.engine_brake_torque(engine_rpm) * 1.5
		engine_rpm += net / eng.inertia * delta * 60.0 / TAU
	engine_rpm = clampf(engine_rpm, EngineModel.IDLE_RPM, eng.rev_limit + 150.0)
	if engine_dead:
		drive_torque = minf(drive_torque, 0.0)
		engine_rpm = maxf(0.0, coupled_rpm_for_display(ratio))
	power_kw = maxf(0.0, drive_torque) * engine_rpm / 9549.0 if coupled else 0.0
	_update_thermal(delta)
	_update_stress_log(delta)

	var wheel_force := drive_torque * ratio * spec.drivetrain.efficiency / spec.tire_radius
	brake_input = brk_in

	# --- Apply forces ---------------------------------------------------------------
	var brake_total := spec.brake_force_n * brk_in
	if abs_enabled and brk_in > 0.0 and absf(speed_ms) > 3.0:
		for w in _wheels:
			if absf(w.get_rpm()) < body_wheel_rpm * 0.25:
				brake_total *= 0.7  # crude ABS: release pressure when a wheel locks
				break
	var split := _diff_split(wheel_force)
	for w in _wheels:
		var share := spec.brake_bias_front if w.use_as_steering else (1.0 - spec.brake_bias_front)
		var b_force := brake_total * share / 2.0
		if handbrake and _rear.has(w):
			b_force += spec.mass_kg * 9.81 * 0.6
		# Godot treats brake as a max impulse per physics step.
		w.brake = b_force * delta
		var e_force := 0.0
		if _driven.has(w) and b_force <= 0.0:
			e_force = split[_driven.find(w)] if _driven.size() == 2 else wheel_force / float(_driven.size())
		w.engine_force = e_force
		if _rear.has(w):
			w.wheel_friction_slip = _base_rear_slip * (0.55 if handbrake else 1.0)

	# Aerodynamic drag and rolling resistance.
	var v := linear_velocity
	var drag := 0.5 * 1.225 * spec.drag_cda * v.length_squared() + 0.013 * spec.mass_kg * 9.81 * clampf(v.length(), 0.0, 1.0)
	if v.length() > 0.1:
		apply_central_force(-v.normalized() * drag)
	_track_trip(delta)
	_detect_impact(delta)
	if damage_enabled and not engine_dead:
		var ev := DamageModel.live_tick(self, delta, _fail_rng)
		if not ev.is_empty():
			engine_dead = bool(ev.get("fatal", true))
			failed.emit(String(ev["text"]))
	if body != null:
		body.set_brake(brk_in > 0.05 or frozen)


func _auto_reverse_logic(thr_in: float, brk_in: float, delta: float) -> void:
	if gear >= 1 and absf(speed_ms) < 0.6 and brk_in > 0.5 and thr_in < 0.1:
		_reverse_hold += delta
		if _reverse_hold > 0.4:
			_force_gear(-1)
	elif gear == -1 and absf(speed_ms) < 0.6 and thr_in > 0.3:
		_force_gear(1)
	else:
		_reverse_hold = 0.0


func _auto_shift(thr: float) -> void:
	if gear < 1 or _shift_timer > 0.0 or gear != _pending_gear:
		return
	var limit := spec.engine.rev_limit
	var up_rpm := lerpf(limit * 0.55, limit * 0.97, clampf(thr, 0.0, 1.0))
	if engine_rpm > up_rpm and gear < spec.drivetrain.gear_count() and not clutch_slipping:
		_request_shift(gear + 1)
	elif gear > 1:
		var rpm_lower := engine_rpm * spec.drivetrain.overall_ratio(gear - 1) / spec.drivetrain.overall_ratio(gear)
		var down_rpm := lerpf(1600.0, limit * 0.55, thr)
		if engine_rpm < down_rpm and rpm_lower < limit * 0.85:
			_request_shift(gear - 1)


func _request_shift(target: int) -> void:
	target = clampi(target, -1, spec.drivetrain.gear_count())
	if target == gear or _shift_timer > 0.0:
		return
	if target == -1 and speed_ms > 2.0:
		return  # refuse to crunch into reverse while rolling forward
	_pending_gear = target
	_shift_timer = spec.drivetrain.shift_time


func _force_gear(g: int) -> void:
	gear = g
	_pending_gear = g
	_reverse_hold = 0.0
	shifted.emit(gear)


func set_auto(on: bool) -> void:
	auto_transmission = on
	if on and gear == 0:
		_force_gear(1)


func gear_label() -> String:
	var g := gear if _shift_timer <= 0.0 else _pending_gear
	if g == -1:
		return "R"
	if g == 0:
		return "N"
	return str(g)


func reset_upright() -> void:
	var t := global_transform
	var yaw := atan2(t.basis.z.x, t.basis.z.z)
	reset_to(Transform3D(Basis(Vector3.UP, yaw), t.origin + Vector3.UP * 1.0))


## Differential: compares the two driven wheels. If one is spinning faster or is in the air,
## an open diff limits BOTH to what the spinning wheel can hold; an LSD biases torque to the
## gripping wheel.
func _diff_split(total: float) -> Vector2:
	if _driven.size() != 2:
		return Vector2(total * 0.5, total * 0.5)
	var a := _driven[0]
	var b := _driven[1]
	var ra := absf(a.get_rpm())
	var rb := absf(b.get_rpm())
	var ga := 1.0 if a.is_in_contact() else 0.0
	var gb := 1.0 if b.is_in_contact() else 0.0
	var lo := minf(ra, rb) + 30.0
	if ra > lo * 1.15:
		ga = minf(ga, clampf(1.0 - (ra / lo - 1.15) * 2.0, 0.0, 1.0))
	if rb > lo * 1.15:
		gb = minf(gb, clampf(1.0 - (rb / lo - 1.15) * 2.0, 0.0, 1.0))
	return DrivetrainModel.split_force(total, ga, gb, spec.drivetrain.lsd_lock)


func _update_thermal(delta: float) -> void:
	var eng := spec.engine
	var heat_in := power_kw * eng.heat_factor + 2.5
	var airflow := clampf(0.35 + absf(speed_ms) / 25.0, 0.35, 1.3)   # electric fan when stationary
	var thermostat := lerpf(0.06, 1.0, smoothstep(80.0, 92.0, coolant_c))
	var cooling := eng.cooling_kw * airflow * thermostat * (coolant_c - AMBIENT_C) / 70.0
	coolant_c += (heat_in - cooling) / THERMAL_MASS_KJ * delta
	coolant_c = clampf(coolant_c, AMBIENT_C, 135.0)
	overheating = coolant_c > OVERHEAT_C


func _update_stress_log(delta: float) -> void:
	if overheating:
		stress_log["overheat_s"] += delta
	if limiter_active:
		stress_log["limiter_s"] += delta
	if clutch_slipping and throttle > 0.5:
		stress_log["clutch_slip_s"] += delta
	if spec.engine.induction != EngineModel.Induction.NA and throttle > 0.7:
		if spec.engine.knock_index(1.0 + boost_bar) > EngineModel.KNOCK_LIMIT and not spec.engine.ecu_tunable:
			stress_log["knock_s"] += delta
	stress_log["max_rpm"] = maxf(float(stress_log["max_rpm"]), engine_rpm)


func coupled_rpm_for_display(ratio: float) -> float:
	var wheel_rpm := absf(speed_ms) / (TAU * spec.tire_radius) * 60.0
	return wheel_rpm * absf(ratio) if ratio != 0.0 else 0.0


func _track_trip(delta: float) -> void:
	trip["distance_m"] += absf(speed_ms) * delta
	if brake_input > 0.05 and absf(speed_ms) > 1.0:
		# Work done by the brakes ~ brake force x distance.
		trip["brake_kj"] += spec.brake_force_n * brake_input * absf(speed_ms) * delta / 1000.0
	if wheelspin:
		trip["slip_s"] += delta


## Detects collisions from sudden velocity changes (much harder than braking can produce).
func _detect_impact(delta: float) -> void:
	_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	var v := linear_velocity
	var dv := _prev_vel - v
	_prev_vel = v
	dv.y *= 0.3   # landing on suspension isn't a crash
	var decel := dv.length() / maxf(delta, 0.0001)
	if decel > 45.0 and _impact_cooldown <= 0.0 and dv.length() > 1.2:
		var energy := 0.5 * mass * dv.length_squared()
		var local := global_transform.basis.inverse() * dv.normalized()
		_impact_cooldown = 0.25
		impacted.emit(energy, local)


func add_headlights() -> void:
	headlight = SpotLight3D.new()
	headlight.light_color = Color(1.0, 0.95, 0.85)
	headlight.light_energy = 6.0
	headlight.spot_range = 60.0
	headlight.spot_angle = 32.0
	headlight.spot_attenuation = 0.8
	headlight.shadow_enabled = false
	headlight.position = Vector3(0, 0.65, 2.3)
	headlight.rotation = Vector3(-0.08, PI, 0)
	add_child(headlight)
	body.set_headlights(true)


func reset_to(t: Transform3D) -> void:
	global_transform = t
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	_impact_cooldown = 0.5
	if not engine_dead:
		engine_rpm = EngineModel.IDLE_RPM
	_force_gear(1 if spec.drivetrain.gear_count() > 0 else 0)
