class_name Rivals
extends RefCounted
## Named rivals who recur across runs. Each has a personality (drives the AI), a car that gets
## upgraded as they climb, and a record against you that they remember: who beat whom, how many
## times you've met, and "heat". Enough heat and they'll put their car on the line: a pink-slip
## race. Win and you can take their car; lose and they drive off in yours.

const ROSTER := [
	{"id": "tetsu", "name": "Tetsu Hara", "tag": "Paper Tiger", "crew": "no crew", "style": "nervous", "tier": 0},
	{"id": "kaz", "name": "Kaz Morita", "tag": "Redzone", "crew": "Daikoku Night Club", "style": "dirty", "tier": 0},
	{"id": "emi", "name": "Emi Sato", "tag": "Clockwork", "crew": "Bayshore Runners", "style": "steady", "tier": 1},
	{"id": "rin", "name": "Rin Okada", "tag": "Ghostline", "crew": "Wangan Ghosts", "style": "clean", "tier": 2},
	{"id": "gen", "name": "Gen Kurosawa", "tag": "The Foreman", "crew": "Kurosawa Motors", "style": "steady", "tier": 3, "boss": true},
]
const PINK_HEAT := 3

const INTROS := {
	"nervous": ["Oh. It's you again.", "Just... keep it clean, okay?", "I've been practising. Really."],
	"dirty": ["Hope you've got body filler at home.", "Last one there pays for the paint.", "Don't cry when I lean on you."],
	"steady": ["Same as always: smooth is fast.", "Let's see if you've learned anything.", "No drama. Just driving."],
	"clean": ["Good to see you. Race you clean.", "Give me room and you'll get room.", "The Wangan doesn't care who you are."],
}


static func new_roster(seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array = []
	for r: Dictionary in ROSTER:
		var d := r.duplicate()
		d["their_wins"] = 0
		d["your_wins"] = 0
		d["met"] = 0
		d["heat"] = 0
		d["skill"] = 0.84 + 0.04 * float(r["tier"]) + (0.03 if r["style"] == "steady" else 0.0)
		d["build"] = RaceGen.rival_build(int(r["tier"]), rng).to_dict()
		d["car_from_you"] = false
		out.append(d)
	return out


static func display_name(r: Dictionary) -> String:
	return "%s '%s' %s" % [String(r["name"]).split(" ")[0], r["tag"], String(r["name"]).split(" ")[-1]]


static func record_text(r: Dictionary) -> String:
	if int(r["met"]) == 0:
		return "First meeting"
	return "You %d – %d %s" % [int(r["your_wins"]), int(r["their_wins"]), String(r["name"]).split(" ")[0]]


static func style_label(r: Dictionary) -> String:
	return String(AIDriver.PERSONALITIES[String(r["style"])]["label"])


## Which rival (index into roster) shows up for an event, or -1. The final boss only races in the
## final series.
static func pick_for_event(roster: Array, tier: int, rng: RandomNumberGenerator, boss_ok: bool) -> int:
	var cands: Array = []
	for i in roster.size():
		var r: Dictionary = roster[i]
		if bool(r.get("boss", false)) and not boss_ok:
			continue
		if absi(int(r["tier"]) - tier) <= 1:
			cands.append(i)
	if cands.is_empty():
		return -1
	return int(cands[rng.randi() % cands.size()])


static func intro_line(r: Dictionary, seed_value: int) -> String:
	if int(r["met"]) > 0:
		if int(r["their_wins"]) > int(r["your_wins"]):
			return ["Back for another lesson?", "You know how this ends.", "%d to %d. Want to make it worse?" % [int(r["their_wins"]), int(r["your_wins"])]][seed_value % 3]
		if int(r["your_wins"]) > int(r["their_wins"]):
			return ["Not tonight. Tonight's mine.", "Lucky streak's over.", "I rebuilt half the car for this."][seed_value % 3]
	if bool(r.get("car_from_you", false)):
		return "Recognise this car? Runs better since I got it."
	var lines: Array = INTROS[String(r["style"])]
	return String(lines[seed_value % lines.size()])


static func outro_line(r: Dictionary, you_won: bool) -> String:
	if you_won:
		match String(r["style"]):
			"dirty": return "That was a lucky gap. Next time I close it."
			"nervous": return "I... braked too early. I always brake too early."
			"steady": return "Good drive. I'll find the time somewhere."
			_: return "Fair and square. See you on the next one."
	match String(r["style"]):
		"dirty": return "Told you to bring filler."
		"nervous": return "I won? I won!"
		"steady": return "Smooth is fast."
		_: return "Close one. Respect."


## Updates the record after a race they were in. Heat grows with close racing and wins either way.
static func record_result(r: Dictionary, you_won: bool) -> void:
	r["met"] = int(r["met"]) + 1
	if you_won:
		r["your_wins"] = int(r["your_wins"]) + 1
	else:
		r["their_wins"] = int(r["their_wins"]) + 1
	r["heat"] = int(r["heat"]) + 1


static func wants_pink_slip(r: Dictionary) -> bool:
	return int(r["heat"]) >= PINK_HEAT and not bool(r.get("boss", false))


## Rivals keep up: as your tier rises, theirs does too (once you've raced them).
static func progress(roster: Array, player_tier: int, rng: RandomNumberGenerator) -> void:
	for r: Dictionary in roster:
		if bool(r.get("boss", false)) or bool(r.get("car_from_you", false)):
			continue      # bosses don't move; a rival who won your car keeps racing it
		var want := mini(player_tier, int(r["tier"]) + 1) if int(r["met"]) > 0 else int(r["tier"])
		if want > int(r["tier"]):
			r["tier"] = want
			r["skill"] = minf(0.97, float(r["skill"]) + 0.03)
			r["build"] = RaceGen.rival_build(want, rng).to_dict()
			r["car_from_you"] = false


static func pink_slip_event(r: Dictionary, tier: int, seed_value: int) -> Dictionary:
	return {
		"tier": tier,
		"title": "PINK SLIP — %s" % display_name(r),
		"type": "sprint",
		"laps": 1,
		"length_m": 4200.0,
		"entry": 0,
		"prizes": [0, 0, 0],
		"rep": 60,
		"rivals": 1,
		"skill": float(r["skill"]),
		"seed": seed_value,
		"time": "night",
		"rival_id": String(r["id"]),
		"pink_slip": true,
	}
