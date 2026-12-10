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
	refresh_lot()
	save()


func refresh_lot() -> void:
	_offer_counter += 1
	lot_offers = RaceGen.make_lot(hash([runs_started, _offer_counter, reputation]), money)


func refresh_events() -> void:
	_offer_counter += 1
	event_offers = RaceGen.make_offers(tier(), hash([runs_started, int(run.get("races", 0)), _offer_counter]))


func buy_car(offer: Dictionary) -> bool:
	if not spend(int(offer["price"])):
		return false
	build = VehicleBuild.from_dict(offer["build"])
	runs_started += 1
	run = {"number": runs_started, "races": 0, "wins": 0, "earned": 0, "best": 99, "car": build.display_name()}
	refresh_events()
	save()
	return true


func sell_car() -> int:
	if build == null:
		return 0
	var value := Economy.car_value(build)
	earn(value)
	_end_run("Sold for $%d" % value)
	return value


## The car is gone. Reputation and history stay; money depends on difficulty.
func lose_car(reason: String) -> int:
	var payout := 0
	if difficulty == "standard":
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
	var cost := Economy.body_repair_cost(build.body_condition)
	if cost <= 0 or not spend(cost):
		return false
	build.body_condition = 1.0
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
	if DamageModel.is_totaled(build):
		lost = "Totaled in a crash"
	elif DamageModel.engine_destroyed(build) and difficulty != "standard":
		lost = "Engine destroyed"
	last_result = result.duplicate(true)
	last_result["prize"] = prize
	last_result["rep"] = rep
	last_result["event"] = ev
	last_result["lost"] = lost
	if lost != "":
		last_result["payout"] = lose_car(lost)
	else:
		refresh_events()
		save()


# --- Persistence ---------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"money": money, "reputation": reputation, "difficulty": difficulty,
		"build": build.to_dict() if build != null else {}, "inventory": inventory, "run": run,
		"history": history, "events": event_offers, "lot": lot_offers, "runs_started": runs_started,
		"offer_counter": _offer_counter}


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
	if build == null and lot_offers.is_empty():
		refresh_lot()
	if build != null and event_offers.is_empty():
		refresh_events()
