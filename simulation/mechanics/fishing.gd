class_name FishingMechanic
extends RefCounted
## Two ways to live from the sea. Farmers on a coast or a fishing river can fish for themselves: they eat most of the
## catch, pay no rent and take little to market. Fisheries are works at a harbour, with owners, and cure their catch
## with whatever pays best. The harbour works limit how many places they have.
## Province.own_fish is what people there caught last month for their own table. Numbers are in data/fishing.json.

const SHORE := "shore_fishing"
const FISHERY := "fishery"


static func rules(state: GameState) -> Dictionary:
	return state.fishing_rules


static func is_rich(province: Province) -> bool:
	return province.known_for.has("fish")


# --- Room ---

static func shore_room(state: GameState, province: Province) -> float:
	## People who can fish for themselves here.
	if not province.slots.has(SHORE) and not Routes.is_coast(state, province.id):
		return 0.0
	return rules(state).room.shore[int(is_rich(province))] * state.rules.pops.normal_size


static func harbour_room(state: GameState, province: Province) -> int:
	## Places for fisheries, in hundreds, that the harbour here allows.
	return int(rules(state).room.harbours[int(is_rich(province))][province.harbour])


static func problem(state: GameState, province: Province) -> String:
	## Why a fishery cannot have more places here, or "".
	if not Routes.is_coast(state, province.id):
		return "A fishery needs a coast."
	if province.harbour == 0:
		return "A fishery needs a harbour. Build a wharf first."
	if MineMechanic.begun(province, FISHERY) >= harbour_room(state, province):
		return "The harbour has room for no more than %d fishermen. Enlarge it first." % (harbour_room(state, province) * int(state.rules.pops.normal_size)) if province.harbour < state.public_works.harbours.size() - 1 \
			else "The harbour is full."
	return ""


# --- Fishing for themselves ---

static func to_market(state: GameState, province: Province) -> float:
	## What each sells of a month's catch. Where fish is more expensive than grain they sell more of it and eat bread.
	var entry: Dictionary = state.jobs[SHORE]
	var numbers: Dictionary = rules(state).selling
	var dear := MarketMechanic.price_for_makers(state, province, entry.makes) / maxf(MarketMechanic.cost_at(state, province, {"grain": 1.0}), 0.001)
	return lerpf(entry.amount - entry.eats, entry.amount * numbers.most, clampf((dear - 1.0) / (numbers.at - 1.0), 0.0, 1.0))


static func shore_pay(state: GameState, province: Province, price_factor := 1.0) -> float:
	## What a month of it is worth: the bread it saves, and what the rest of the catch brings.
	var entry: Dictionary = state.jobs[SHORE]
	var sold := to_market(state, province)
	return (entry.amount - sold) * MarketMechanic.cost_at(state, province, {"grain": 1.0}) + sold * MarketMechanic.price_for_makers(state, province, entry.makes) * price_factor


static func pull(state: GameState, province: Province, pop: Pop) -> float:
	## How much better than its pay fishing looks to these farmers.
	var numbers: Dictionary = rules(state).taking_up
	var result: float = 1.0 + numbers.hunger * clampf(1.0 - pop.food, 0.0, 1.0)
	if lives_by_the_sea(state, pop):
		result += numbers.custom
	return result


static func lives_by_the_sea(state: GameState, pop: Pop) -> bool:
	return state.cultures[pop.culture].get("favourite", "") == "fish" or state.ways.ways.get(pop.way, {}).get("coast_only", false)


static func bring_in(state: GameState, market: Market, province: Province, workers: float) -> float:
	## The catch of a month. Returns what it is worth to them.
	var entry: Dictionary = state.jobs[SHORE]
	var catch: float = workers * WaterMechanic.output(state, province, SHORE)
	var sold: float = catch * to_market(state, province)
	province.own_fish = catch * entry.amount - sold
	market.made[entry.makes] += sold
	market.stock[entry.makes] += sold
	market.note_seller(province.owner, sold * market.prices[entry.makes])
	return catch * shore_pay(state, province, OrdersMechanic.paid(market, entry.makes))


static func own_share(state: GameState, province: Province) -> float:
	## Share of the food eaten here that people caught themselves.
	return clampf(province.own_fish / maxf(province.population(), 1.0), 0.0, rules(state).most_eaten)


# --- Older saves ---

static func from_old_save(state: GameState, province: Province) -> void:
	## Saves from when every coast had fisheries. Those without a harbour are left to people who fish for themselves.
	if province.slots.has(FISHERY):
		province.slots[FISHERY] = mini(province.slots[FISHERY], harbour_room(state, province) if Routes.is_coast(state, province.id) else 0)
