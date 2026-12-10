extends Node
## GameState (autoload)
## The roguelite layer. A "run" is one car's life: bought from the lot, raced, upgraded, repaired —
## until it's sold or destroyed. Reputation and run history persist forever; money persists between
## runs in Standard (with an insurance payout on loss), and takes a hit in Hardcore/Iron Builder.

signal changed

const START_MONEY := 6000
const REP_PER_TIER := 150

var money := START_MONEY
var reputation := 0
var difficulty := "standard"         # standard / hardcore / iron
var build: VehicleBuild = null
var inventory: Array = []            # [{"id": String, "condition": float}]
var run := {}                        # {"number", "races", "wins", "earned", "best"}
var history: Array = []              # finished runs
var event_offers: Array = []
var lot_offers: Array = []
var last_result: Dictionary = {}
var runs_started := 0
var _offer_counter := 0
var rivals: Array = []
var last_result_rival: Dictionary = {}               # named rivals (see Rivals); persist across runs


func _ready() -> void:
	load_state()


func tier() -> int:
	return clampi(reputation / REP_PER_TIER, 0, RaceGen.TIERS.size() - 1)


func has_car() -> bool:
	return build != null


func can_afford(amount: int) -> bool:
	return money >= amount


func spend(amount: int) -> bool:
	if amount > money:
		return false
	money -= amount
	changed.emit()
	return true


func earn(amount: int) -> void:
	money += amount
	if not run.is_empty():
		run["earned"] = int(run.get("earned", 0)) + amount
	changed.emit()


# --- Career -------------------------------------------------------------------------------

func new_career(diff: String) -> void:
	difficulty = diff
	money = START_MONEY
	build = null
	inventory.clear()
	run = {}
	event_offers.clear()
	rivals = Rivals.new_roster(hash([Time.get_unix_time_from_system(), runs_started]))
	refresh_lot()
	save()


func refresh_lot() -> void:
	_offer_counter += 1
	lot_offers = RaceGen.make_lot(hash([runs_started, _offer_counter, reputation]), money)


func refresh_events() -> void:
	_offer_counter += 1
	var sd := hash([runs_started, int(run.get("races", 0)), _offer_counter])
	event_offers = RaceGen.make_offers(tier(), sd)
	# Named rivals turn up in some events; a rival with enough heat calls you out for pink slips.
	var rng := RandomNumberGenerator.new()
	rng.seed = sd + 5
	for ev: Dictionary in event_offers:
		if rivals.is_empty() or rng.randf() > 0.6:
			continue
		var ri := Rivals.pick_for_event(rivals, int(ev["tier"]), rng, false)
		if ri >= 0:
			ev["rival_id"] = String(rivals[ri]["id"])
	if build != null:
		for r: Dictionary in rivals:
			if Rivals.wants_pink_slip(r):
				event_offers.append(Rivals.pink_slip_event(r, mini(int(r["tier"]), 3), sd + 9))
				break


func rival_by_id(id: String) -> Dictionary:
	for r: Dictionary in rivals:
		if String(r["id"]) == id:
			return r
	return {}


## After winning a pink slip: keep their car (yours is sold) or sell theirs.
func claim_pink_slip(keep_theirs: bool) -> int:
	var pw: Dictionary = last_result.get("pink_win", {})
	if pw.is_empty():
		return 0
	var theirs := VehicleBuild.from_dict(pw["build"])
	var value := 0
	if keep_theirs:
		value = Economy.car_value(build)
		earn(value)
		build = theirs
	else:
		value = Economy.car_value(theirs)
		earn(value)
	last_result.erase("pink_win")
	last_result["pink_claimed"] = true
	save()
	return value


func buy_car(offer: Dictionary) -> bool:
	if not spend(int(offer["price"])):
		return false
	build = VehicleBuild.from_dict(offer["build"])
	runs_started += 1
	run = {"number": runs_started, "races": 0, "wins": 0, "earned": 0, "best": 99, "car": build.display_name()}
	refresh_events()
	save()
	return true


## Buy a car (dealership or used lot). With trade_in, the current car's value counts toward the
## price and its run ends as "Traded in".
func purchase_car(build_dict: Dictionary, price: int, trade_in: bool) -> bool:
	var credit := Economy.car_value(build) if (trade_in and build != null) else 0
	if money + credit < price:
		return false
	if build != null:
		if trade_in:
			money += credit
			_end_run("Traded in for %s" % UITheme.money(credit))
		else:
			return false
	money -= price
	build = VehicleBuild.from_dict(build_dict)
	runs_started += 1
	run = {"number": runs_started, "races": 0, "wins": 0, "earned": 0, "best": 99, "car": build.display_name()}
	refresh_events()
	refresh_lot()
	save()
	return true


## Cars the dealership sells (clean, nearly new), with whether the player's reputation allows it.
func dealer_stock() -> Array:
	var out: Array = []
	for vid: String in PartsDatabase.vehicles.keys():
		var d := PartsDatabase.get_vehicle(vid)
		var b := VehicleBuild.create_stock(vid)
		for slot: String in b.installed.keys():
			b.installed[slot]["condition"] = 0.96
		b.mileage_km = 18000.0
		var tier_req := int(d.get("tier", 0))
		out.append({"build": b.to_dict(), "price": int(d.get("price", 5000)), "tier": tier_req,
			"unlocked": tier() >= tier_req, "rep_needed": tier_req * REP_PER_TIER})
	out.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return int(a["price"]) < int(c["price"]))
	return out


func sell_car() -> int:
	if build == null:
		return 0
	var value := Economy.car_value(build)
	earn(value)
	_end_run("Sold for $%d" % value)
	return value


## The car is gone. Reputation and history stay; money depends on difficulty.
func lose_car(reason: String, insured: bool = true) -> int:
	var payout := 0
	if difficulty == "standard":
		if insured:
			payout = int(Economy.car_value(build) * 0.3)
			money += payout
	elif difficulty == "hardcore":
		money = int(money * 0.85)
	else:
		money = int(money * 0.7)
	_end_run("LOST: " + reason)
	return payout


func _end_run(outcome: String) -> void:
	if not run.is_empty():
		var r := run.duplicate()
		r["outcome"] = outcome
		history.push_front(r)
		if history.size() > 20:
			history.resize(20)
	build = null
	run = {}
	refresh_lot()
	save()


# --- Parts and repairs ---------------------------------------------------------------------

## Buy a new part and fit it. The old part goes to the inventory.
func buy_and_install(slot: String, id: String) -> bool:
	if build == null or not spend(Economy.part_price(id)):
		return false
	_stash(slot)
	build.install(slot, id, 1.0)
	save()
	return true


func install_from_inventory(index: int) -> bool:
	if build == null or index < 0 or index >= inventory.size():
		return false
	var e: Dictionary = inventory[index]
	var slot := String(PartsDatabase.get_part(String(e["id"])).get("slot", ""))
	inventory.remove_at(index)
	_stash(slot)
	build.install(slot, String(e["id"]), float(e["condition"]))
	save()
	return true


func remove_to_inventory(slot: String) -> void:
	_stash(slot)
	save()


func sell_inventory(index: int) -> int:
	if index < 0 or index >= inventory.size():
		return 0
	var e: Dictionary = inventory[index]
	var v := Economy.sell_value(String(e["id"]), float(e["condition"]))
	inventory.remove_at(index)
	earn(v)
	save()
	return v


func repair_part(slot: String) -> bool:
	var cost := Economy.repair_cost(build.part_id(slot), build.condition(slot))
	if cost <= 0 or not spend(cost):
		return false
	build.installed[slot]["condition"] = 1.0
	save()
	return true


func repair_body() -> bool:
	var cost := Economy.panel_cost(build)
	if cost <= 0 or not spend(cost):
		return false
	build.body_condition = 1.0
	build.clear_dents()
	save()
	return true


func repair_suspension() -> bool:
	var cost := Economy.straighten_cost(build)
	if cost <= 0 or not spend(cost):
		return false
	build.clear_bent()
	save()
	return true


func _stash(slot: String) -> void:
	if build != null and build.has_part(slot):
		var old := build.remove(slot)
		if float(old["condition"]) > Economy.DESTROYED:
			inventory.append(old)


# --- Races ---------------------------------------------------------------------------------

func enter_event(ev: Dictionary) -> bool:
	return spend(int(ev["entry"]))


## Applies a finished race to the run. `result` comes from RaceManager.
func apply_race_result(ev: Dictionary, result: Dictionary) -> void:
	var pos := int(result.get("position", 99))
	var dnf := bool(result.get("dnf", false))
	var prizes: Array = ev.get("prizes", [])
	var prize := 0
	if not dnf and pos >= 1 and pos <= prizes.size():
		prize = int(prizes[pos - 1])
	var rep := 0
	if not dnf:
		rep = int(float(ev.get("rep", 10)) * (1.0 if pos == 1 else (0.5 if pos == 2 else (0.25 if pos == 3 else 0.1))))
	earn(prize)
	reputation += rep
	run["races"] = int(run.get("races", 0)) + 1
	if pos == 1 and not dnf:
		run["wins"] = int(run.get("wins", 0)) + 1
	if not dnf:
		run["best"] = mini(int(run.get("best", 99)), pos)
	var lost := ""
	# Named rival: update the record, hear what they think, settle any pink slip.
	var rival := rival_by_id(String(ev.get("rival_id", "")))
	if not rival.is_empty():
		var you_won := not dnf and pos < int(result.get("rival_pos", 99))
		Rivals.record_result(rival, you_won)
		last_result_rival = {"name": Rivals.display_name(rival), "line": Rivals.outro_line(rival, you_won),
			"record": Rivals.record_text(rival), "you_won": you_won}
		if bool(ev.get("pink_slip", false)):
			rival["heat"] = 0
			if you_won:
				last_result_rival["pink_win"] = {"build": rival["build"], "name": Rivals.display_name(rival)}
				var rng := RandomNumberGenerator.new()
				rng.seed = hash([rival["id"], runs_started, reputation])
				rival["build"] = RaceGen.rival_build(int(rival["tier"]), rng).to_dict()
				rival["car_from_you"] = false
			else:
				rival["build"] = build.to_dict()
				rival["car_from_you"] = true
				lost = "Lost the pink slip to %s" % Rivals.display_name(rival)
	else:
		last_result_rival = {}
	var prng := RandomNumberGenerator.new()
	prng.seed = hash([reputation, run.get("races", 0)])
	Rivals.progress(rivals, tier(), prng)
	if lost != "":
		pass
	elif DamageModel.is_totaled(build):
		lost = "Totaled in a crash"
	elif DamageModel.engine_destroyed(build) and difficulty != "standard":
		lost = "Engine destroyed"
	last_result = result.duplicate(true)
	last_result["prize"] = prize
	last_result["rep"] = rep
	last_result["event"] = ev
	last_result["lost"] = lost
	if not last_result_rival.is_empty():
		last_result["rival"] = last_result_rival.duplicate()
		if last_result_rival.has("pink_win"):
			last_result["pink_win"] = last_result_rival["pink_win"]
	if lost != "":
		last_result["payout"] = lose_car(lost, not bool(ev.get("pink_slip", false)))
	else:
		refresh_events()
		save()


# --- Persistence ---------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"money": money, "reputation": reputation, "difficulty": difficulty,
		"build": build.to_dict() if build != null else {}, "inventory": inventory, "run": run,
		"history": history, "events": event_offers, "lot": lot_offers, "runs_started": runs_started,
		"offer_counter": _offer_counter, "rivals": rivals}


func save() -> void:
	SaveManager.data["game"] = to_dict()
	SaveManager.save_game()
	changed.emit()


func load_state() -> void:
	var g: Dictionary = SaveManager.data.get("game", {})
	if g.is_empty():
		new_career("standard")
		return
	money = int(g.get("money", START_MONEY))
	reputation = int(g.get("reputation", 0))
	difficulty = String(g.get("difficulty", "standard"))
	var bd: Dictionary = g.get("build", {})
	build = VehicleBuild.from_dict(bd) if not bd.is_empty() else null
	inventory = g.get("inventory", [])
	run = g.get("run", {})
	history = g.get("history", [])
	event_offers = g.get("events", [])
	lot_offers = g.get("lot", [])
	runs_started = int(g.get("runs_started", 0))
	_offer_counter = int(g.get("offer_counter", 0))
	rivals = g.get("rivals", [])
	if rivals.is_empty():
		rivals = Rivals.new_roster(hash([runs_started, reputation]))
	if build == null and lot_offers.is_empty():
		refresh_lot()
	if build != null and event_offers.is_empty():
		refresh_events()
