class_name Alignment
extends RefCounted
## Wheel alignment: camber, toe and caster, and what each does to the car.
##
## - Camber (degrees, negative = tops of the tyres lean in). Under cornering load the body rolls and
##   the outside tyre leans out; some negative camber keeps it flat on the road, so lateral grip
##   peaks around -2.5 deg. The same lean shrinks the contact patch in a straight line, so braking
##   and traction get worse, and the inside edge wears faster.
## - Toe (mm, total per axle, positive = toe-in). Front toe-out sharpens turn-in but makes the car
##   nervous; rear toe-in keeps the tail planted. Any toe scrubs the tyres: drag, heat and wear.
## - Caster (degrees). More caster gives stronger self-centring and adds negative camber as you
##   steer, so a bit more front grip mid-corner.
##
## Lowering a strut car adds negative camber by itself (about 1 deg per 30 mm). Stock suspension
## only has a small eccentric-bolt range around that; camber plates on coilovers unlock the full
## range, including caster.

const STOCK := {"camber_f": -0.8, "camber_r": -0.5, "toe_f": 0.0, "toe_r": 1.0, "caster": 5.0}
const KEYS := ["camber_f", "camber_r", "toe_f", "toe_r", "caster"]
const LABELS := {"camber_f": "Front camber (deg)", "camber_r": "Rear camber (deg)", "toe_f": "Front toe (mm)",
	"toe_r": "Rear toe (mm)", "caster": "Caster (deg)"}


static func has_plates(b: VehicleBuild) -> bool:
	return b.stat("springs", "adjustable_camber", 0.0) > 0.0


## Camber the car settles into from lowering alone.
static func drop_camber(b: VehicleBuild) -> float:
	return -b.stat("springs", "drop_mm", 0.0) / 30.0


static func stock_value(b: VehicleBuild, key: String) -> float:
	var v := float(b.def.get("alignment", {}).get(key, STOCK[key]))
	if key.begins_with("camber"):
		v += drop_camber(b)
	return v


static func range_of(b: VehicleBuild, key: String) -> Vector2:
	var base := stock_value(b, key)
	if key.begins_with("toe"):
		return Vector2(-4.0, 4.0)
	if has_plates(b):
		return Vector2(-4.5, 1.0) if key.begins_with("camber") else Vector2(3.0, 8.0)
	if key == "caster":
		return Vector2(base, base)
	return Vector2(base - 0.5, base + 0.5)


static func value(b: VehicleBuild, key: String) -> float:
	var r := range_of(b, key)
	return clampf(b.tune_value(key, stock_value(b, key)), r.x, r.y)


static func adjustable(b: VehicleBuild, key: String) -> bool:
	var r := range_of(b, key)
	return r.y > r.x


# --- Effects ----------------------------------------------------------------------------------

## Lateral (cornering) grip multiplier from static camber; peaks near -2.5 deg.
static func lateral_mult(camber_deg: float) -> float:
	var c := -camber_deg
	return 1.0 + 0.03 * c - 0.006 * c * c


## Longitudinal (braking/traction) multiplier: any lean shrinks the patch.
static func long_mult(camber_deg: float) -> float:
	return 1.0 - 0.006 * camber_deg * camber_deg


## Grip multiplier for an axle, blended by how much of the work is cornering (0) vs. braking or
## accelerating (1) right now. steer_frac (0..1) brings in caster's camber gain on the front.
static func axle_grip(b: VehicleBuild, front: bool, cornering: float, steer_frac: float = 0.0) -> float:
	var cam := value(b, "camber_f" if front else "camber_r")
	if front:
		cam -= (value(b, "caster") - 3.0) * 0.25 * steer_frac
	var toe := absf(value(b, "toe_f" if front else "toe_r"))
	var scrub := 1.0 - 0.004 * toe
	return lerpf(long_mult(cam), lateral_mult(cam), clampf(cornering, 0.0, 1.0)) * scrub


## Front toe-out (negative) quickens turn-in; toe-in dulls it.
static func turn_in(b: VehicleBuild) -> float:
	return clampf(1.0 - value(b, "toe_f") * 0.035, 0.85, 1.15)


## Rear toe-in calms the tail (yaw damping); toe-out makes it loose.
static func rear_stability(b: VehicleBuild) -> float:
	return value(b, "toe_r")


## Rolling drag from tyre scrub, Newtons.
static func scrub_drag(b: VehicleBuild, mass_kg: float) -> float:
	return (absf(value(b, "toe_f")) + absf(value(b, "toe_r"))) * 0.0009 * mass_kg * 9.81


## Self-centring speed multiplier for pads and keys (caster).
static func centring(b: VehicleBuild) -> float:
	return clampf(value(b, "caster") / 5.0, 0.6, 1.6)


## Tyre wear multiplier: camber past -2 deg and any toe eat tyres.
static func tyre_wear_mult(b: VehicleBuild) -> float:
	var m := 1.0 + b.total_bent() * 0.3
	for k in ["camber_f", "camber_r"]:
		m += maxf(0.0, -value(b, k) - 2.0) * 0.25
	m += (absf(value(b, "toe_f")) + absf(maxf(0.0, value(b, "toe_r") - 1.0))) * 0.1
	return m


## Plain-language notes for the mechanic and the tune screen.
static func notes(b: VehicleBuild) -> PackedStringArray:
	var out: PackedStringArray = []
	var names := {"fl": "Front-left", "fr": "Front-right", "rl": "Rear-left", "rr": "Rear-right"}
	for k: String in names.keys():
		if float(b.bent[k]) > 0.3:
			out.append("%s suspension is bent %.1f° out of line: the car pulls, and that tyre wears fast. Adjusting won't fix it; the arm needs straightening." % [names[k], float(b.bent[k])])
	var cf := value(b, "camber_f")
	if drop_camber(b) < -0.9 and not has_plates(b):
		out.append("Lowering has pulled %.1f deg of camber in and the stock bolts can't take it all out. Camber plates (coilovers) fix that." % drop_camber(b))
	if cf < -3.0:
		out.append("Front camber %.1f deg: sharp in corners, but the inner edges will go bald fast and it'll brake longer." % cf)
	elif cf > -0.5:
		out.append("Front camber %.1f deg: the outside tyre rolls onto its shoulder in corners. A bit more negative helps." % cf)
	if value(b, "toe_f") < -1.0:
		out.append("Front toe-out: quick turn-in, darty on the straights.")
	if value(b, "toe_r") < 0.0:
		out.append("Rear toe-out makes the tail light and twitchy. Most cars want a little rear toe-in.")
	if tyre_wear_mult(b) > 1.4:
		out.append("This alignment is wearing tyres about %d%% faster than stock." % int((tyre_wear_mult(b) - 1.0) * 100.0))
	return out


## Per-wheel visual angles in radians: x = camber tilt, y = toe.
static func wheel_angles(b: VehicleBuild, front: bool, left: bool, rim_diameter_in: float) -> Vector2:
	var side := 1.0 if left else -1.0
	var cam := deg_to_rad(value(b, "camber_f" if front else "camber_r"))
	var toe_mm := value(b, "toe_f" if front else "toe_r")
	var toe := atan((toe_mm * 0.5) / maxf(200.0, rim_diameter_in * 25.4))
	# A bent arm: the wheel toes out and leans out at the top.
	var bend := deg_to_rad(float(b.bent[("f" if front else "r") + ("l" if left else "r")]))
	return Vector2(-cam * side - bend * 0.5 * side, -toe * side + bend * side)


## Steady pull from bent arms, as a steering bias (-1..1, + = pulls left) and a yaw tendency.
## A toed-out front wheel drags its side back, so the car pulls toward the bent side.
static func bent_pull(b: VehicleBuild) -> Vector2:
	var front := (float(b.bent["fl"]) - float(b.bent["fr"])) * 0.025
	var rear := (float(b.bent["rl"]) - float(b.bent["rr"])) * 0.02
	return Vector2(front, rear)
