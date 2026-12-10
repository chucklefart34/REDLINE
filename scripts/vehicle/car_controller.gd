class_name CarController
extends VehicleBody3D
## Drivable car. Every physical parameter comes from a VehicleSpec, so every part changes how it drives.
## Front of the car is +Z.
##
## Realism layers on top of Godot's raycast vehicle:
## - Powertrain: engine inertia, slipping/locking clutch, smooth shifts with rev-matching (Powertrain)
## - Tyre temperature: grip depends on being in the compound's window (cold R-comps are slippery)
## - Brake temperature: pads fade above their limit
## - Anti-roll bars: roll stiffness per axle from the sway-bar part
## - Stability assist, ABS and traction control as optional assists

signal shifted(gear: int)
signal impacted(energy_j: float, local_dir: Vector3)
signal failed(text: String)

const ATTACH_Y := 0.35
const STOCK_SAG := 0.10
## Measured: Godot's raycast suspension settles ~1.8x deeper than stiffness*compression*mass predicts.
const STIFF_CAL := 1.8
const THERMAL_MASS_KJ := 30.0
## Air temperature for this session (time of day sets it; see Atmosphere).
var ambient_c := 22.0
const OVERHEAT_C := 112.0
const STEERING_RATIO := 15.0     # wheel degrees per road-wheel degree
const BRAKE_HEAT_KJ_PER_K := 5.0    # rotor/pad friction surfaces heat first

var spec: VehicleSpec
var pt := Powertrain.new()
var auto_transmission := true
var traction_control := true
var abs_enabled := true
var stability_assist := true

var gear := 1
var engine_rpm := EngineModel.IDLE_RPM
var speed_ms := 0.0
var throttle := 0.0
var brake_input := 0.0
var steer := 0.0
var clutch_slipping := false
var limiter_active := false
var wheelspin := false
var boost_frac := 0.0
var boost_bar := 0.0
var coolant_c := 88.0
var overheating := false
var power_kw := 0.0
var tyre_c := Vector2(45.0, 45.0)      # front, rear
var brake_c := 80.0
var brake_fade := 0.0
var stress_log := {"overheat_s": 0.0, "knock_s": 0.0, "limiter_s": 0.0, "clutch_slip_s": 0.0, "max_rpm": 0.0}
var trip := {"distance_m": 0.0, "brake_kj": 0.0, "slip_s": 0.0}

var player_controlled := true
var ai_throttle := 0.0
var ai_brake := 0.0
var ai_steer := 0.0
var ai_handbrake := false
var frozen := false
var engine_dead := false
var damage_enabled := false
var overheat_crit_s := 0.0
var body: CarBody
var headlight: SpotLight3D
var fx: CarFx

var _wheels: Array[VehicleWheel3D] = []
var _driven: Array[VehicleWheel3D] = []
var _rear: Array[VehicleWheel3D] = []
var _front: Array[VehicleWheel3D] = []
var _rest_len: Array[float] = []
var _base_slip := PackedFloat32Array()
var _reverse_hold := 0.0
var _max_steer := 0.6
var _prev_vel := Vector3.ZERO
var _impact_cooldown := 0.0
var _fail_rng := RandomNumberGenerator.new()
var _arb := Vector2(16000.0, 8000.0)   # N/m per axle
var _grind_t := 0.0
# Alignment, cached at setup (see Alignment for what each does)
var _cam := Vector2(-0.8, -0.5)
var _caster := 5.0
var _toe := Vector2(0.0, 1.0)
var _turn_in := 1.0
var _centring := 1.0
var _scrub_n := 0.0
var _pull := Vector2.ZERO
var _fx_t := 0.0
var _tyre_opt := 70.0
var _tyre_wet := 0.0
var wet := 0.0                  # road wetness this frame (0 dry .. 1 soaked)
var _wheel_vis: Array[Node3D] = []
var _calipers: Array[Node3D] = []
var _wheel_vis_y: Array[float] = []
var _wheel_angles: Array[Vector2] = []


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
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.05
	can_sleep = false
	ambient_c = Atmosphere.ambient_for(Atmosphere.current)
	tyre_c = Vector2(ambient_c + 20.0, ambient_c + 20.0)   # warmed a little on the way to the grid
	_arb = Vector2(s.build.stat("sway_bars", "front", 16.0), s.build.stat("sway_bars", "rear", 8.0)) * 1000.0
	var b := s.build
	_cam = Vector2(Alignment.value(b, "camber_f"), Alignment.value(b, "camber_r"))
	_caster = Alignment.value(b, "caster")
	_toe = Vector2(Alignment.value(b, "toe_f"), Alignment.value(b, "toe_r"))
	_turn_in = Alignment.turn_in(b)
	_centring = Alignment.centring(b)
	_scrub_n = Alignment.scrub_drag(b, s.mass_kg) + b.total_bent() * 0.004 * s.mass_kg * 9.81
	_pull = Alignment.bent_pull(b)
	if b.dents.get("front", 0.0) > 0.55:
		s.drag_cda *= 1.04       # popped hood and crumpled nose catch air
	_tyre_opt = b.stat("tires", "temp_opt", 70.0)
	_tyre_wet = b.stat("tires", "wet", 0.0)
	pt.setup(s.engine, s.drivetrain)
	gear = pt.gear

	var bp: Dictionary = d.get("body", {})
	var half_l := float(bp.get("L", 2.22))
	var half_w := float(bp.get("W", 0.845))
	var lower := CollisionShape3D.new()
	var lb := BoxShape3D.new()
	lb.size = Vector3(half_w * 1.92, 0.5, half_l * 1.87)
	lower.shape = lb
	lower.position = Vector3(0, 0.42, 0)
	add_child(lower)
	var cabin := CollisionShape3D.new()
	var cb := BoxShape3D.new()
	cb.size = Vector3(half_w * 1.6, 0.45, 2.0)
	cabin.shape = cb
	cabin.position = Vector3(0, 0.9, -0.25)
	add_child(cabin)

	body = CarVisual.build(s)
	add_child(body)
	body.apply_damage(s.build.dents)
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
		var rate := (s.spring_front_nmm if front else s.spring_rear_nmm) * 1000.0
		var stiff := rate / s.mass_kg * STIFF_CAL
		w.suspension_stiffness = stiff
		w.damping_compression = s.zeta_bump * sqrt(stiff)
		w.damping_relaxation = s.zeta_rebound * sqrt(stiff)
		var sag := 9.81 / (4.0 * stiff)
		w.wheel_rest_length = maxf(0.05, sag * 2.0 + (STOCK_SAG * 0.6) - s.drop_m)
		w.suspension_travel = s.travel_m
		w.suspension_max_force = s.mass_kg * 9.81 * 1.6
		w.wheel_friction_slip = s.grip_mu * VehicleSpec.GRIP_SCALE
		w.wheel_roll_influence = 0.25
		var wv := CarVisual.build_wheel(s, i % 2 == 0)
		wv.position.y = 0.012 + 0.45 * sag
		w.add_child(wv)
		var cal := CarVisual.split_caliper(wv)
		w.add_child(cal)
		_calipers.append(cal)
		_wheel_vis.append(wv)
		_wheel_vis_y.append(wv.position.y)
		_wheel_angles.append(Alignment.wheel_angles(b, front, i % 2 == 0, s.wheel_diameter_in))
		add_child(w)
		_wheels.append(w)
		_rest_len.append(w.wheel_rest_length)
		_base_slip.append(w.wheel_friction_slip)
		if w.use_as_traction:
			_driven.append(w)
		if front:
			_front.append(w)
		else:
			_rear.append(w)
	fx = CarFx.attach(self, _wheels)


# --- Input ----------------------------------------------------------------------------------

func _read_inputs() -> Dictionary:
	if not player_controlled:
		return {"thr": ai_throttle, "brk": ai_brake, "steer": ai_steer, "hb": ai_handbrake, "clutch": -1.0, "wheel": false}
	return {"thr": GameInput.throttle(), "brk": GameInput.brake(), "steer": GameInput.steer_digital(),
		"hb": GameInput.handbrake(), "clutch": GameInput.clutch(), "wheel": GameInput.wheel_steering()}


func _physics_process(delta: float) -> void:
	if spec == null:
		return
	var fwd := global_transform.basis.z
	speed_ms = linear_velocity.dot(fwd)
	var inp := _read_inputs()
	var thr_in: float = inp["thr"]
	var brk_in: float = inp["brk"]
	var handbrake: bool = inp["hb"]
	pt.clutch_pedal = float(inp["clutch"]) if player_controlled else -1.0

	if not spec.drivable or engine_dead:
		thr_in = 0.0
	if frozen:
		thr_in = minf(thr_in, 1.0)   # you may rev on the line, but the brakes are held
		brk_in = 1.0

	# --- Gears ---
	var h := GameInput.h_gear() if player_controlled and not auto_transmission else -99
	if h != -99:
		if not pt.select_gear(h):
			_grind_t = 0.4
			GameInput.rumble(0.6, 0.2, 0.15)
			if player_controlled:
				Quality.haptic(0.6)
	elif auto_transmission:
		if not frozen:      # held on the line: stay in first, don't drop into reverse
			_auto_reverse_logic(thr_in, brk_in, delta)
		if pt.gear == -1:
			var t := thr_in
			thr_in = brk_in
			brk_in = t
		_auto_shift(thr_in)
	elif player_controlled:
		if Input.is_action_just_pressed("shift_up"):
			pt.request_shift(pt.gear + 1)
		if Input.is_action_just_pressed("shift_down"):
			if not (pt.gear - 1 == -1 and speed_ms > 2.0):
				pt.request_shift(pt.gear - 1)
	_grind_t = maxf(0.0, _grind_t - delta)

	# --- Steering ---
	var speed_factor := clampf(absf(speed_ms) / 40.0, 0.0, 1.0)
	if bool(inp["wheel"]):
		# Real wheel: absolute angle through the steering rack, no smoothing or speed limiting.
		steer = clampf(deg_to_rad(GameInput.wheel_angle_deg() / STEERING_RATIO) + _pull.x * _max_steer * 0.3 * clampf(absf(speed_ms) / 15.0, 0.0, 1.0), -_max_steer, _max_steer)
	else:
		var max_angle := lerpf(_max_steer, _max_steer * 0.3, speed_factor)
		var target := (float(inp["steer"]) + _pull.x * clampf(absf(speed_ms) / 15.0, 0.0, 1.0)) * max_angle * _turn_in
		# Countersteer help for pads/keys: when the rear steps out, bias the wheels into the slide.
		if stability_assist and absf(speed_ms) > 8.0:
			var vel_local := global_transform.basis.inverse() * linear_velocity
			var slip_angle := atan2(vel_local.x, absf(vel_local.z))
			target += clampf(slip_angle * 0.6, -0.25, 0.25)
		var rate := 2.4 + 2.6 * (1.0 - speed_factor)
		if absf(target) < absf(steer):
			rate *= _centring      # caster pulls the wheel back to centre
		steer = move_toward(steer, clampf(target, -_max_steer, _max_steer), delta * rate)
	steering = steer

	# --- Engine & driveline ---
	var eng := spec.engine
	var wheel_rpm := 0.0
	for w in _driven:
		wheel_rpm += absf(w.get_rpm())
	wheel_rpm /= maxf(1.0, float(_driven.size()))
	var body_wheel_rpm := absf(speed_ms) / (TAU * spec.tire_radius) * 60.0
	wheelspin = wheel_rpm > body_wheel_rpm * 1.18 + 40.0
	throttle = thr_in
	if traction_control and wheelspin and absf(speed_ms) > 1.0:
		throttle *= 0.35
	if stability_assist and absf(speed_ms) > 10.0:
		var vl := global_transform.basis.inverse() * linear_velocity
		if absf(atan2(vl.x, absf(vl.z))) > 0.2:
			throttle *= 0.6

	if eng.induction != EngineModel.Induction.NA:
		var target_b := throttle if not pt.limiter else 0.3
		if eng.induction == EngineModel.Induction.TURBO:
			target_b *= clampf((pt.rpm - eng.spool_start * 0.6) / (eng.spool_full - eng.spool_start * 0.6), 0.0, 1.0)
		var tau := maxf(0.02, eng.boost_lag * (1.0 if target_b > boost_frac else 0.4))
		boost_frac += (target_b - boost_frac) * (1.0 - exp(-delta / tau))
		boost_bar = eng.boost_at(pt.rpm) * boost_frac
	var derate := 1.0
	if coolant_c > OVERHEAT_C:
		derate = lerpf(1.0, 0.6, clampf((coolant_c - OVERHEAT_C) / 13.0, 0.0, 1.0))

	var t_in := pt.step(delta, throttle, wheel_rpm, boost_frac, derate, engine_dead)
	if pt.gear != gear:
		gear = pt.gear
		shifted.emit(gear)
	engine_rpm = pt.rpm
	limiter_active = pt.limiter
	clutch_slipping = pt.slipping and throttle > 0.1
	var ratio := spec.drivetrain.overall_ratio(pt.gear)
	var wheel_force := t_in * ratio * spec.drivetrain.efficiency / spec.tire_radius
	power_kw = maxf(0.0, t_in) * pt.rpm / 9549.0
	brake_input = brk_in
	_update_thermal(delta)
	_update_tyres(delta)
	_update_brakes(delta)
	_update_stress_log(delta)

	# --- Brakes & wheel forces ---
	var fade_mu := 1.0 - brake_fade
	var brake_total := spec.brake_force_n * brk_in * fade_mu
	# On a wet road the tyres, not the brakes, set the limit: cap total braking at what the
	# wet contact patch can take (the ABS/lock-up model then works within that).
	if Atmosphere.current_wet() > 0.0:
		brake_total = minf(brake_total, spec.mass_kg * 9.81 * spec.grip_mu * 1.05 * wet_grip_factor())
	var split := _diff_split(wheel_force)
	var grip_f := _tyre_grip(tyre_c.x)
	var grip_r := _tyre_grip(tyre_c.y)
	# Alignment: blend camber's cornering gain against its braking/traction loss by what the
	# tyres are doing right now (lateral g from yaw rate vs. pedal demand).
	var lat_g := absf(angular_velocity.y * speed_ms) / 9.81
	var lon_d := maxf(brk_in, throttle * 0.6)
	var cornering := clampf(lat_g / (lat_g + lon_d + 0.05), 0.0, 1.0) if lat_g + lon_d > 0.05 else 0.5
	var steer_frac := absf(steer) / maxf(0.01, _max_steer)
	grip_f *= _align_grip(_cam.x - (_caster - 3.0) * 0.25 * steer_frac, _toe.x, cornering)
	grip_r *= _align_grip(_cam.y, _toe.y, cornering)
	wet = Atmosphere.current_wet()
	if wet > 0.0:
		var wg := wet_grip_factor()
		grip_f *= wg
		grip_r *= wg
		# Spray and standing water pull heat out of the tyres and brakes.
		tyre_c = tyre_c.move_toward(Vector2(ambient_c, ambient_c), delta * 0.9 * wet)
		brake_c = move_toward(brake_c, ambient_c, delta * 2.0 * wet)
	body.wipers_on = wet > 0.0
	for i in _wheels.size():
		var w := _wheels[i]
		var share := spec.brake_bias_front if w.use_as_steering else (1.0 - spec.brake_bias_front)
		var b_force := brake_total * share / 2.0
		# ABS per wheel: release pressure on a wheel that's locking.
		if abs_enabled and b_force > 0.0 and absf(speed_ms) > 3.0 and absf(w.get_rpm()) < body_wheel_rpm * 0.3:
			b_force *= 0.45
		if handbrake and _rear.has(w):
			b_force += spec.mass_kg * 9.81 * 0.6
		w.brake = b_force * delta
		var e_force := 0.0
		if _driven.has(w) and b_force <= 0.0:
			e_force = split[_driven.find(w)] if _driven.size() == 2 else wheel_force / float(_driven.size())
		w.engine_force = e_force
		var g := grip_f if _front.has(w) else grip_r
		w.wheel_friction_slip = _base_slip[i] * g * (0.5 if handbrake and _rear.has(w) else 1.0)

	_apply_anti_roll()
	# A bent rear arm steers the back of the car.
	if absf(_pull.y) > 0.0 and absf(speed_ms) > 3.0:
		apply_torque(global_transform.basis.y * -_pull.y * spec.mass_kg * absf(speed_ms) * 0.6)
	# Rear toe relative to stock (1 mm in): more toe-in damps yaw, toe-out lets the tail wander.
	if absf(speed_ms) > 5.0:
		apply_torque(-global_transform.basis.y * angular_velocity.dot(global_transform.basis.y) * spec.mass_kg * 0.4 * (_toe.y - 1.0))
	var v := linear_velocity
	var drag := 0.5 * 1.225 * spec.drag_cda * v.length_squared() + (0.013 * spec.mass_kg * 9.81 + _scrub_n) * clampf(v.length(), 0.0, 1.0)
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
	if player_controlled:
		_feedback()


# --- Physics helpers ------------------------------------------------------------------------

## Anti-roll bars: resist the difference in compression between left and right on each axle.
func _apply_anti_roll() -> void:
	for axle in 2:
		var l := _wheels[axle * 2]
		var r := _wheels[axle * 2 + 1]
		if not l.is_in_contact() and not r.is_in_contact():
			continue
		var comp_l := _rest_len[axle * 2] - (ATTACH_Y - l.position.y)
		var comp_r := _rest_len[axle * 2 + 1] - (ATTACH_Y - r.position.y)
		var k := _arb.x if axle == 0 else _arb.y
		var f := (comp_l - comp_r) * k
		var up := global_transform.basis.y
		apply_force(up * f, global_transform.basis * l.position)
		apply_force(-up * f, global_transform.basis * r.position)


## How much of its dry grip the car has on this surface right now (rain, tread, speed).
func wet_grip_factor() -> float:
	var tread := spec.build.condition("tires") if spec.build.has_part("tires") else 1.0
	return Atmosphere.wet_grip(_tyre_opt, _tyre_wet, tread, absf(speed_ms), wet)


func _align_grip(camber: float, toe: float, cornering: float) -> float:
	return lerpf(Alignment.long_mult(camber), Alignment.lateral_mult(camber), cornering) * (1.0 - 0.004 * absf(toe))


## Wheel visuals sit on the spinning VehicleWheel3D, so camber/toe (and the ride-height offset)
## are applied in the un-spun frame each frame: child = R^-1 * (tilt, offset) * R.
func _process(delta: float) -> void:
	_fx_t += delta
	body.hood_flutter(absf(speed_ms), _fx_t)
	for i in _wheel_vis.size():
		var w := _wheels[i]
		var r := Basis(Vector3.UP, w.steering).inverse() * w.transform.basis.orthonormalized()
		var a := _wheel_angles[i]
		var tilt := Basis(Vector3.UP, a.y) * Basis(Vector3.BACK, a.x)
		var ri := r.inverse()
		var off := ri * Vector3(0, _wheel_vis_y[i], 0)
		_wheel_vis[i].transform = Transform3D(ri * tilt * r, off)
		_calipers[i].transform = Transform3D(ri * tilt, off)      # caliper doesn't spin


## Grip multiplier from tyre temperature relative to the compound's working window.
func _tyre_grip(temp: float) -> float:
	var opt := spec.build.stat("tires", "temp_opt", 70.0)
	var cold := clampf((opt - temp) / 45.0, 0.0, 1.0)
	var hot := clampf((temp - (opt + 30.0)) / 40.0, 0.0, 1.0)
	return 1.0 - 0.18 * cold - 0.25 * hot


func _update_tyres(delta: float) -> void:
	var sp := absf(speed_ms)
	var slide_f := 0.0
	var slide_r := 0.0
	for w in _front:
		slide_f += (1.0 - w.get_skidinfo()) * 0.5
	for w in _rear:
		slide_r += (1.0 - w.get_skidinfo()) * 0.5
	var spin := 1.0 if wheelspin else 0.0
	var cool := (1.0 + sp / 15.0) * 0.012
	var heat_f := sp * 0.03 + slide_f * 8.0 + brake_input * sp * 0.04
	var heat_r := sp * 0.03 + slide_r * 8.0 + spin * 6.0
	tyre_c.x += (heat_f - (tyre_c.x - ambient_c) * cool) * delta
	tyre_c.y += (heat_r - (tyre_c.y - ambient_c) * cool) * delta


func _update_brakes(delta: float) -> void:
	var power := spec.brake_force_n * brake_input * absf(speed_ms) / 1000.0   # kW
	brake_c += (power / BRAKE_HEAT_KJ_PER_K - (brake_c - ambient_c) * 0.03 * (0.3 + absf(speed_ms) / 30.0)) * delta
	var fade_c := spec.build.stat("brake_pads", "fade_c", 380.0)
	brake_fade = 0.45 * clampf((brake_c - fade_c) / 250.0, 0.0, 1.0)


func _feedback() -> void:
	if wheelspin and absf(speed_ms) > 2.0:
		GameInput.rumble(0.25, 0.0, 0.05)
	if pt.limiter:
		GameInput.rumble(0.15, 0.1, 0.05)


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
	var airflow := clampf(0.35 + absf(speed_ms) / 25.0, 0.35, 1.3)
	var thermostat := lerpf(0.06, 1.0, smoothstep(80.0, 92.0, coolant_c))
	var cooling := eng.cooling_kw * airflow * thermostat * (coolant_c - ambient_c) / 70.0
	coolant_c += (heat_in - cooling) / THERMAL_MASS_KJ * delta
	coolant_c = clampf(coolant_c, ambient_c, 135.0)
	overheating = coolant_c > OVERHEAT_C


func _update_stress_log(delta: float) -> void:
	if overheating:
		stress_log["overheat_s"] += delta
	if limiter_active:
		stress_log["limiter_s"] += delta
	if clutch_slipping and throttle > 0.5:
		stress_log["clutch_slip_s"] += delta
	if spec.engine.induction != EngineModel.Induction.NA and throttle > 0.7:
		if spec.engine.knock_index(1.0 + boost_bar) > EngineModel.KNOCK_LIMIT and not spec.engine.ecu_boost_aware:
			stress_log["knock_s"] += delta
	stress_log["max_rpm"] = maxf(float(stress_log["max_rpm"]), engine_rpm)


func _track_trip(delta: float) -> void:
	trip["distance_m"] += absf(speed_ms) * delta
	if brake_input > 0.05 and absf(speed_ms) > 1.0:
		trip["brake_kj"] += spec.brake_force_n * brake_input * absf(speed_ms) * delta / 1000.0
	if wheelspin:
		trip["slip_s"] += delta


func _detect_impact(delta: float) -> void:
	_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	var v := linear_velocity
	var dv := _prev_vel - v
	_prev_vel = v
	dv.y *= 0.3
	var decel := dv.length() / maxf(delta, 0.0001)
	if decel > 45.0 and _impact_cooldown <= 0.0 and dv.length() > 1.2:
		var energy := 0.5 * mass * dv.length_squared()
		var local := global_transform.basis.inverse() * dv.normalized()
		_impact_cooldown = 0.25
		impacted.emit(energy, local)
		if player_controlled:
			GameInput.rumble(0.6, clampf(energy / 60000.0, 0.2, 1.0), 0.3)


# --- Gearbox logic --------------------------------------------------------------------------

func _auto_reverse_logic(thr_in: float, brk_in: float, delta: float) -> void:
	if pt.gear >= 1 and absf(speed_ms) < 0.6 and brk_in > 0.5 and thr_in < 0.1:
		_reverse_hold += delta
		if _reverse_hold > 0.4:
			_force_gear(-1)
	elif pt.gear == -1 and absf(speed_ms) < 0.6 and thr_in > 0.3:
		_force_gear(1)
	else:
		_reverse_hold = 0.0


func _auto_shift(thr: float) -> void:
	if pt.gear < 1 or pt.shifting():
		return
	var limit := spec.engine.rev_limit
	var up_rpm := lerpf(limit * 0.55, limit * 0.97, clampf(thr, 0.0, 1.0))
	if pt.rpm > up_rpm and pt.gear < spec.drivetrain.gear_count() and pt.locked:
		pt.request_shift(pt.gear + 1)
	elif pt.gear > 1:
		var rpm_lower := pt.input_rpm * spec.drivetrain.overall_ratio(pt.gear - 1) / spec.drivetrain.overall_ratio(pt.gear)
		var down_rpm := lerpf(1600.0, limit * 0.55, thr)
		if pt.input_rpm < down_rpm and rpm_lower < limit * 0.85:
			pt.request_shift(pt.gear - 1)


func _force_gear(g: int) -> void:
	pt.gear = g
	pt.target_gear = g
	pt.shift_left = 0.0
	gear = g
	_reverse_hold = 0.0
	shifted.emit(gear)


func set_auto(on: bool) -> void:
	auto_transmission = on
	if on and pt.gear == 0:
		_force_gear(1)


func gear_label() -> String:
	var g := pt.target_gear if pt.shifting() else pt.gear
	if g == -1:
		return "R"
	if g == 0:
		return "N"
	return str(g)


func grinding() -> bool:
	return _grind_t > 0.0


func coupled_rpm_for_display(ratio: float) -> float:
	var wheel_rpm := absf(speed_ms) / (TAU * spec.tire_radius) * 60.0
	return wheel_rpm * absf(ratio) if ratio != 0.0 else 0.0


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
	update_headlight()


## Broken lamps throw less light.
func update_headlight() -> void:
	if headlight != null:
		headlight.light_energy = 3.0 * float(body.headlights_working())


func reset_to(t: Transform3D) -> void:
	global_transform = t
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	_impact_cooldown = 0.5
	if not engine_dead:
		pt.rpm = EngineModel.IDLE_RPM
		pt.running = true
	_force_gear(1 if spec.drivetrain.gear_count() > 0 else 0)


func reset_upright() -> void:
	var t := global_transform
	var yaw := atan2(t.basis.z.x, t.basis.z.z)
	reset_to(Transform3D(Basis(Vector3.UP, yaw), t.origin + Vector3.UP * 1.0))
