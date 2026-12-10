class_name FreeRoamActivities
extends Node
## Things to do in free roam:
## - Time trial on the Wangan loop: cross the start gantry to start a flying lap; medal times
##   pay out once each (bronze/silver/gold), and your best lap is kept.
## - Cruisers: a few cars lapping the loop at a cruise. Pull up behind or alongside one and press
##   Interact to challenge: first to 3 km down the road takes the wager.
## - Deliveries: pick up a job at Port Freight, carry the cargo (it's heavy) to the drop-off before
##   the clock runs out. Every knock costs you a cut of the fee.

const MEDALS := {"gold": 31.0, "silver": 27.0, "bronze": 23.0}     # average speed m/s for the target
const MEDAL_PAY := {"gold": 2400, "silver": 1200, "bronze": 600}
const CRUISERS := 4
const CHALLENGE_M := 3000.0
const WAGER := 400
const CARGO_KG := 140.0

var session: FreeRoamSession
var loop: ExpresswayBuilder
var cruisers: Array = []        # [{car, ai, name}]
# time trial
var tt_running := false
var tt_time := 0.0
var tt_index := 0
var tt_last := 0.0
var _tt_armed := true
# challenge
var challenge: Dictionary = {}  # {cruiser, start_p, start_c, t}
# delivery
var delivery: Dictionary = {}   # {dest, name, time_left, pay, knocks}
var _rng := RandomNumberGenerator.new()


func setup(s: FreeRoamSession, road: ExpresswayBuilder) -> void:
	session = s
	loop = road
	_rng.seed = hash([GameState.reputation, Time.get_ticks_msec()])
	_spawn_cruisers()


func targets() -> Dictionary:
	var out := {}
	for m: String in MEDALS.keys():
		out[m] = loop.total_length / float(MEDALS[m])
	return out


# --- Cruisers -------------------------------------------------------------------------------

func _spawn_cruisers() -> void:
	var tier := clampi(GameState.tier(), 0, 3)
	var n := loop.point_count()
	for k in CRUISERS:
		var b := RaceGen.rival_build(clampi(tier + (k % 2), 0, 4), _rng)
		var c := CarController.new()
		c.name = "Cruiser%d" % k
		c.setup(VehicleSpec.from_build(b))
		session.add_child(c)
		var idx := int(float(k) / float(CRUISERS) * n + 30) % n
		c.global_transform = loop.frame_at(idx, _rng.randf_range(-2.5, 2.5), 0.7)
		var ai := AIDriver.new()
		session.add_child(ai)
		ai.setup(c, loop.points, true, loop.lefts)
		ai.index = idx
		ai.skill = 0.86 + 0.03 * tier
		ai.set_personality(["clean", "steady", "dirty", "nervous"][k % 4])
		ai.set_lane(_rng.randf_range(-2.5, 2.5))
		ai.max_speed = _rng.randf_range(22.0, 28.0)
		ai.name_tag = RaceGen.DRIVERS[_rng.randi() % RaceGen.DRIVERS.size()]
		cruisers.append({"car": c, "ai": ai, "name": ai.name_tag})
	for cr: Dictionary in cruisers:
		var others: Array = []
		for o: Dictionary in cruisers:
			others.append(o["car"])
		(cr["ai"] as AIDriver).others = others


func set_player(car: CarController) -> void:
	for cr: Dictionary in cruisers:
		var ai: AIDriver = cr["ai"]
		if not ai.others.has(car):
			ai.others.append(car)


## Cruiser near enough to challenge, or {}.
func challengeable() -> Dictionary:
	var car := session.car
	if car == null or not challenge.is_empty() or not on_loop(car.global_position):
		return {}
	for cr: Dictionary in cruisers:
		var c: CarController = cr["car"]
		if c.global_position.distance_to(car.global_position) < 16.0:
			return cr
	return {}


func start_challenge(cr: Dictionary) -> bool:
	if cr.is_empty() or not GameState.spend(WAGER):
		return false
	var ai: AIDriver = cr["ai"]
	ai.max_speed = 999.0
	ai.skill = minf(0.97, ai.skill + 0.06)
	challenge = {"cruiser": cr, "start_p": _dist_on_loop(session.car.global_position), "start_c": _dist_on_loop((cr["car"] as CarController).global_position),
		"p": 0.0, "c": 0.0, "lp": _dist_on_loop(session.car.global_position), "lc": _dist_on_loop((cr["car"] as CarController).global_position)}
	UIToast.pop(session.hud, "%s takes the bet. First to %.0f km wins %s." % [String(cr["name"]), CHALLENGE_M / 1000.0, UITheme.money(WAGER * 2)], 4.0)
	return true


func _update_challenge() -> void:
	if challenge.is_empty():
		return
	var cr: Dictionary = challenge["cruiser"]
	var cc: CarController = cr["car"]
	var pp := _dist_on_loop(session.car.global_position)
	var cp := _dist_on_loop(cc.global_position)
	challenge["p"] = float(challenge["p"]) + _wrap_delta(pp - float(challenge["lp"]))
	challenge["c"] = float(challenge["c"]) + _wrap_delta(cp - float(challenge["lc"]))
	challenge["lp"] = pp
	challenge["lc"] = cp
	var mine := float(challenge["p"])
	var theirs := float(challenge["c"])
	if mine >= CHALLENGE_M or theirs >= CHALLENGE_M or theirs - mine > 400.0:
		var won := mine >= CHALLENGE_M and mine >= theirs
		if won:
			GameState.earn(WAGER * 2)
			GameState.reputation += 5
			GameState.save()
		UIToast.pop(session.hud, ("You beat %s by %.0f m: +%s" if won else "%s got away (%.0f m). Wager lost.") % [String(cr["name"]), absf(mine - theirs), UITheme.money(WAGER * 2)] if won else "%s got away (%.0f m). Wager lost." % [String(cr["name"]), absf(mine - theirs)], 4.0)
		(cr["ai"] as AIDriver).max_speed = 26.0
		challenge = {}


func challenge_text() -> String:
	if challenge.is_empty():
		return ""
	var gap := float(challenge["p"]) - float(challenge["c"])
	return "CHALLENGE vs %s: %.1f / %.1f km · %s %.0f m" % [String(challenge["cruiser"]["name"]), float(challenge["p"]) / 1000.0, CHALLENGE_M / 1000.0, "ahead" if gap >= 0.0 else "behind", absf(gap)]


# --- Time trial -----------------------------------------------------------------------------

func on_loop(p: Vector3) -> bool:
	if p.y < WanganLoop.DECK_Y - 2.5:
		return false
	var i := nearest(p, tt_index)
	tt_index = i
	return Vector2(p.x - loop.points[i].x, p.z - loop.points[i].z).length() < loop.half_deck + 1.0


## Nearest loop point: a cheap local search from the hint, or a full scan if that's not close.
func nearest(p: Vector3, hint: int) -> int:
	var i := AIDriver.nearest_index(p, hint, loop.points, true)
	if Vector2(p.x - loop.points[i].x, p.z - loop.points[i].z).length() < 15.0:
		return i
	var best := 0
	var bd := INF
	for k in loop.point_count():
		var d := Vector2(p.x - loop.points[k].x, p.z - loop.points[k].z).length_squared()
		if d < bd:
			bd = d
			best = k
	return best


func _dist_on_loop(p: Vector3) -> float:
	return loop.dists[nearest(p, tt_index)]


func _wrap_delta(d: float) -> float:
	var L := loop.total_length
	if d > L * 0.5:
		d -= L
	elif d < -L * 0.5:
		d += L
	return d


func _update_trial(delta: float) -> void:
	var car := session.car
	if car == null or not on_loop(car.global_position):
		tt_running = false
		return
	var n := loop.point_count()
	var i := tt_index
	# The start gantry is at index 0: crossing it from the end of the lap.
	var near_start := i < 6
	if near_start and _tt_armed:
		if tt_running:
			_finish_lap(tt_time)
		tt_running = true
		tt_time = 0.0
		_tt_armed = false
	elif i > n / 2:
		_tt_armed = true
	if tt_running:
		tt_time += delta


func _finish_lap(t: float) -> void:
	tt_last = t
	var best := float(SaveManager.setting("tt_best", 0.0))
	var msg := "Lap %s" % RaceSession._fmt_time(t)
	if best <= 0.0 or t < best:
		SaveManager.set_setting("tt_best", t)
		msg += " · new best"
	var got: Array = SaveManager.setting("tt_medals", [])
	var tg := targets()
	for m: String in ["bronze", "silver", "gold"]:
		if t <= float(tg[m]) and not got.has(m):
			got.append(m)
			GameState.earn(int(MEDAL_PAY[m]))
			GameState.reputation += 10
			msg += " · %s medal +%s" % [m.to_upper(), UITheme.money(int(MEDAL_PAY[m]))]
	SaveManager.set_setting("tt_medals", got)
	GameState.save()
	UIToast.pop(session.hud, msg, 4.0)


func trial_text() -> String:
	if not tt_running:
		return ""
	var tg := targets()
	var best := float(SaveManager.setting("tt_best", 0.0))
	return "TIME TRIAL %s · best %s · gold %s" % [RaceSession._fmt_time(tt_time), RaceSession._fmt_time(best) if best > 0.0 else "—", RaceSession._fmt_time(float(tg["gold"]))]


# --- Deliveries -----------------------------------------------------------------------------

## Drop-off points (port locations plus the far side of the loop).
func destinations() -> Array:
	var out: Array = []
	var m := session.map
	out.append({"name": "Bayside Motors", "pos": PortMap.DEALER_POS})
	out.append({"name": "Honest Kenji's", "pos": PortMap.LOT_POS})
	out.append({"name": "Parking structure", "pos": Vector3(260, 0, -150)})
	out.append({"name": "Quay crane 4", "pos": Vector3(-300, 0, -330)})
	out.append({"name": "Wangan parking bay (north)", "pos": loop.frame_at(loop.point_count() / 2, 0.0, 0.0).origin})
	return out


func start_delivery() -> bool:
	if not delivery.is_empty() or session.car == null:
		return false
	var d: Dictionary = destinations()[_rng.randi() % destinations().size()]
	var dist := session.car.global_position.distance_to(d["pos"])
	var time := maxf(60.0, dist / 13.0 + 25.0)
	var pay := int(220 + dist * 0.9)
	delivery = {"name": d["name"], "pos": d["pos"], "time_left": time, "pay": pay, "knocks": 0}
	session.car.mass += CARGO_KG
	UIToast.pop(session.hud, "Crate for %s: %s if it arrives in %d s and in one piece. It's heavy." % [String(d["name"]), UITheme.money(pay), int(time)], 5.0)
	return true


func knock() -> void:
	if not delivery.is_empty():
		delivery["knocks"] = int(delivery["knocks"]) + 1


func _update_delivery(delta: float) -> void:
	if delivery.is_empty() or session.car == null:
		return
	delivery["time_left"] = float(delivery["time_left"]) - delta
	var car := session.car
	var arrived := car.global_position.distance_to(delivery["pos"]) < 10.0 and absf(car.speed_ms) < 3.0
	if arrived:
		var pay := int(float(delivery["pay"]) * maxf(0.0, 1.0 - 0.15 * float(delivery["knocks"])))
		GameState.earn(pay)
		GameState.reputation += 3
		GameState.save()
		UIToast.pop(session.hud, "Delivered to %s: %s%s" % [String(delivery["name"]), UITheme.money(pay), (" (%d knocks cost you)" % int(delivery["knocks"])) if int(delivery["knocks"]) > 0 else ""], 4.0)
		_end_delivery()
	elif float(delivery["time_left"]) <= 0.0:
		UIToast.pop(session.hud, "Too late. The client found another driver.", 4.0)
		_end_delivery()


func _end_delivery() -> void:
	if session.car != null:
		session.car.mass -= CARGO_KG
	delivery = {}


func delivery_text() -> String:
	if delivery.is_empty():
		return ""
	return "DELIVERY to %s · %d m · %d s left%s" % [String(delivery["name"]), int(session.car.global_position.distance_to(delivery["pos"])), int(float(delivery["time_left"])), (" · %d knocks" % int(delivery["knocks"])) if int(delivery["knocks"]) > 0 else ""]


func _physics_process(delta: float) -> void:
	if session == null or session.car == null or not is_instance_valid(session.car):
		return
	_update_trial(delta)
	_update_challenge()
	_update_delivery(delta)
