class_name Economy
extends RefCounted
## Prices for buying, selling and repairing. Kept in one place so the balance is easy to tune.

const SELL_FRACTION := 0.45        # used parts sell for under half of new
const REPAIR_FRACTION := 0.55      # rebuilding a part costs about half of new, scaled by wear
const LABOUR := 30                 # flat fee per repair job
const BODY_REPAIR_FULL := 2800     # cost to fix a body from 0% to 100%
const DESTROYED := 0.05            # parts at or below this condition can't be repaired


static func part_price(id: String) -> int:
	return int(PartsDatabase.get_part(id).get("price", 0))


static func sell_value(id: String, condition: float) -> int:
	return int(part_price(id) * SELL_FRACTION * (0.25 + 0.75 * condition))


static func can_repair(condition: float) -> bool:
	return condition > DESTROYED and condition < 0.97


static func repair_cost(id: String, condition: float) -> int:
	if not can_repair(condition):
		return 0
	return int(part_price(id) * (1.0 - condition) * REPAIR_FRACTION) + LABOUR


static func body_repair_cost(body: float) -> int:
	if body >= 0.98:
		return 0
	return int((1.0 - body) * BODY_REPAIR_FULL) + LABOUR


## What a buyer would pay for the whole car as it stands.
static func car_value(b: VehicleBuild) -> int:
	if b == null:
		return 0
	return int(b.parts_value() * 0.55 + 700.0 * b.body_condition)


static func repair_all_cost(b: VehicleBuild) -> int:
	var total := body_repair_cost(b.body_condition)
	for slot: String in b.installed.keys():
		total += repair_cost(b.part_id(slot), b.condition(slot))
	return total
