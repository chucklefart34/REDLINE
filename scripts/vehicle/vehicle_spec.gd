class_name VehicleSpec
extends RefCounted
## Everything the physics and UI need, derived from a VehicleBuild.
## Recomputed whenever a part changes. Also collects the mechanic's inspection notes.

const DRIVER_MASS := 75.0
const GRIP_SCALE := 1.15  # maps tyre mu to Godot's wheel_friction_slip

var build: VehicleBuild
var engine := EngineModel.new()
var drivetrain := DrivetrainModel.new()

var drivable := true
var blockers: PackedStringArray = []  # reasons the car cannot be driven
var mass_kg := 1000.0
var tire_radius := 0.29
var tire_width_mm := 185.0
var wheel_diameter_in := 14.0
var wheel_width_in := 6.0
var wheel_offset_mm := 35.0
var track_delta_m := 0.0     # extra half-track from offset change, per side
var grip_mu := 0.9
var spring_front_nmm := 24.0
var spring_rear_nmm := 20.0
var zeta_bump := 0.25
var zeta_rebound := 0.4
var drop_m := 0.0
var travel_m := 0.13
var brake_force_n := 9000.0
var brake_bias_front := 0.62
var drag_cda := 0.68
var rubbing := false
var notes: Array[Dictionary] = []


static func from_build(b: VehicleBuild) -> VehicleSpec:
	var s := VehicleSpec.new()
	s.build = b
	s._compute()
	return s


func _compute() -> void:
	var b := build
	var d := b.def
	notes.clear()
	blockers.clear()

	engine.configure(b)
	drivetrain.configure(b, engine)
	mass_kg = b.total_mass() + DRIVER_MASS
	drag_cda = float(d.get("drag_cd", 0.35)) * float(d.get("frontal_area", 1.9))

	if not engine.complete:
		blockers.append("Engine incomplete: missing " + ", ".join(_names(engine.missing)))
	if not drivetrain.complete:
		blockers.append("Drivetrain incomplete: missing " + ", ".join(_names(drivetrain.missing)))
	for s: String in ["tires", "wheels", "springs", "dampers", "brake_pads", "rotors"]:
		if not b.has_part(s):
			blockers.append("Missing " + PartsDatabase.slot_name(s).to_lower())

	# --- Wheels & tyres -------------------------------------------------------
	tire_width_mm = b.stat("tires", "width_mm", 185.0)
	var aspect := b.stat("tires", "aspect", 60.0)
	var rim_in := b.stat("tires", "rim_in", 14.0)
	wheel_diameter_in = b.stat("wheels", "diameter_in", 14.0)
	wheel_width_in = b.stat("wheels", "width_in", 6.0)
	wheel_offset_mm = b.stat("wheels", "offset_mm", 35.0)
	tire_radius = (rim_in * 25.4 / 2.0 + tire_width_mm * aspect / 100.0) / 1000.0
	if b.has_part("tires") and b.has_part("wheels") and not is_equal_approx(rim_in, wheel_diameter_in):
		blockers.append("Tyres are for %d\" rims but the wheels are %d\". They physically can't be mounted." % [int(rim_in), int(wheel_diameter_in)])
	# Tyre grip: compound, wear (hardened, thin tread) and how well the tyre suits the rim width.
	var ideal_rim_in := tire_width_mm / 25.4 * 0.85
	var stretch := wheel_width_in - ideal_rim_in   # >0 stretched, <0 bulged
	var fit_factor := 1.0 - clampf(absf(stretch) - 0.75, 0.0, 3.0) * 0.06
	grip_mu = b.stat("tires", "grip", 0.9) * (0.75 + 0.25 * b.condition("tires")) * fit_factor
	if stretch > 1.0:
		notes.append(_n(1, "tires", "Tyres are stretched %.1f\" on the rim. It looks aggressive, but the sidewall can't support the tread properly: less grip, and a risk of the bead unseating." % stretch))
	elif stretch < -1.0:
		notes.append(_n(1, "tires", "Wheels are too narrow for these tyres: the sidewall bulges and squirms, making steering vague."))
	if b.condition("tires") < 0.6:
		notes.append(_n(1, "tires", "Tyres are worn and hardened (%d%%). Less grip, especially in the wet." % int(b.condition("tires") * 100.0)))
	var stock_offset := float(d.get("stock_offset_mm", 35.0))
	var outer_poke_mm := (wheel_width_in * 25.4 / 2.0 - wheel_offset_mm) - (5.5 * 25.4 / 2.0 - stock_offset)
	track_delta_m = (stock_offset - wheel_offset_mm) / 1000.0

	# --- Suspension -------------------------------------------------------------
	spring_front_nmm = b.stat("springs", "rate_front", 24.0)
	spring_rear_nmm = b.stat("springs", "rate_rear", 20.0)
	drop_m = b.stat("springs", "drop_mm", 0.0) / 1000.0
	var damper_wear := 0.4 + 0.6 * b.condition("dampers")
	zeta_bump = b.stat("dampers", "zeta_bump", 0.25) * damper_wear
	zeta_rebound = b.stat("dampers", "zeta_rebound", 0.4) * damper_wear
	# Lowering eats into bump travel: the car hits the bump stops sooner.
	travel_m = maxf(0.04, b.stat("springs", "travel_mm", 130.0) / 1000.0 - drop_m * 0.8)
	if b.condition("dampers") < 0.5:
		notes.append(_n(1, "dampers", "Dampers are worn out (%d%%). The car will float and bounce after bumps and the tyres lose contact." % int(b.condition("dampers") * 100.0)))
	var ride_freq := sqrt(spring_front_nmm * 1000.0 / (mass_kg * float(d.get("front_weight_fraction", 0.5)) / 2.0)) / TAU
	if ride_freq > 2.3 and zeta_bump < 0.28:
		notes.append(_n(1, "dampers", "Stiff springs (%.1f Hz ride) with soft dampers: the springs overpower the dampers and the car will pogo." % ride_freq))
	# Rubbing check: tyre growth + drop + poke versus fender clearance.
	var stock_radius := 0.289
	var clearance := float(d.get("fender_clearance_mm", 40.0)) / 1000.0
	var intrusion := drop_m * 0.6 + (tire_radius - stock_radius) + maxf(0.0, outer_poke_mm / 1000.0) * 0.5 + (tire_width_mm - 185.0) / 1000.0 * 0.3
	rubbing = intrusion > clearance
	if rubbing:
		notes.append(_n(1, "wheels", "Tyre will rub the fender under compression (%d mm short of clearance). Roll the fenders, run less drop, or choose a higher offset." % int((intrusion - clearance) * 1000.0)))
	elif outer_poke_mm > 10.0:
		notes.append(_n(0, "wheels", "Wheels poke %d mm further out than stock: wider track, more stability, and the stance you're after." % int(outer_poke_mm)))

	# --- Brakes --------------------------------------------------------------
	var pad_mu := b.stat("brake_pads", "mu", 0.36) * (0.6 + 0.4 * b.condition("brake_pads"))
	var rotor_mm := b.stat("rotors", "diameter_mm", 242.0)
	brake_force_n = mass_kg * 9.81 * 1.25 * (pad_mu / 0.36) * (rotor_mm / 242.0)
	if wheel_diameter_in < b.stat("rotors", "min_wheel_in", 0.0):
		blockers.append("The %d mm brake kit needs at least %d\" wheels to clear the calipers." % [int(rotor_mm), int(b.stat("rotors", "min_wheel_in"))])
	if b.condition("brake_pads") < 0.5:
		notes.append(_n(1, "brake_pads", "Brake pads are thin and glazed (%d%%). Stopping distances are longer." % int(b.condition("brake_pads") * 100.0)))

	drivable = blockers.is_empty()
	for blk in blockers:
		notes.push_front(_n(2, "", String(blk)))
	notes.append_array(engine.notes)
	notes.append_array(drivetrain.notes)
	notes.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return int(a["severity"]) > int(c["severity"]))


func power_to_weight() -> float:
	return engine.peak_hp() / (mass_kg / 1000.0)


func _n(sev: int, slot: String, text: String) -> Dictionary:
	return {"severity": sev, "slot": slot, "text": text}


func _names(slots: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for s in slots:
		out.append(PartsDatabase.slot_name(s).to_lower())
	return out
