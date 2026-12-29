class_name ExpectationMechanic
extends RefCounted
## What living standard people have come to expect. It follows the best life they know, quickly up and slowly down.
## Life below it angers them and makes them look for something better. Life above it calms them.
## The numbers are under "expectations" in rules.json.


static func run_pop(state: GameState, country: Country, pop: Pop) -> void:
	## One month nearer to what its life leads it to expect.
	var rules: Dictionary = state.rules.expectations
	var aim := target(state, country, pop)
	pop.expected = lerpf(pop.expected, aim, 1.0 / (rules.up_months if aim > pop.expected else rules.down_months))


static func target(state: GameState, country: Country, pop: Pop) -> float:
	## What it would expect in the end if everything stayed as it is.
	## The more conscious it is, the more it looks at how others of its class live in the nation.
	var rules: Dictionary = state.rules.expectations
	var fellows: String = state.classes[pop.pop_class].get("measured_by", pop.pop_class)
	var known := pop.living_standard
	if country != null and country.estates.has(fellows):
		known = maxf(known, lerpf(pop.living_standard, country.estates[fellows].living, clampf(pop.consciousness / UnrestMechanic.MOST, 0.0, 1.0)))
	return maxf(from_living(state, known), least(state, fellows))


static func from_living(state: GameState, living: float) -> float:
	## What people come to expect from a life like this. Above plain_life they get used to only a part of it.
	var rules: Dictionary = state.rules.expectations
	var expects: float = living * rules.share_of_best
	return expects if expects <= rules.plain_life else rules.plain_life + (expects - rules.plain_life) * rules.used_to_wealth


static func least(state: GameState, pop_class: String) -> float:
	## Nobody gets used to less than a plain farmer's life.
	return state.classes[pop_class].get("plain_life", state.rules.expectations.plain_life) * minf(1.0, list_cost(state, "farmers") / list_cost(state, pop_class))


static func list_cost(state: GameState, pop_class: String) -> float:
	## The basic list of a class at base prices, without fuel. Living standards of two classes compare by it.
	if not state.known_lists.has(pop_class):
		var total := 0.0
		for tier: String in MarketMechanic.TIERS:
			total += IntoxicantMechanic.usual_cost(state, state.classes[pop_class].needs[tier])
		state.known_lists[pop_class] = total
	return state.known_lists[pop_class]


static func change_class(state: GameState, pop: Pop, pop_class: String) -> void:
	## People who change class still expect the life they had, so it is measured against their new list.
	pop.expected *= list_cost(state, pop.pop_class) / list_cost(state, pop_class)
	pop.pop_class = pop_class


static func gap(living: float, expected: float) -> float:
	## 0.1: life is 10% better than expected. -0.1: 10% worse.
	return living / maxf(expected, 0.01) - 1.0


static func militancy(state: GameState, pop: Pop) -> float:
	## Points of militancy. Below 0 it calms.
	var rules: Dictionary = state.rules.expectations
	var by := gap(pop.living_standard, pop.expected)
	return -by * rules.short_angers if by < 0.0 else -minf(by * rules.beyond_calms, rules.beyond_calms_most)


static func keenness(state: GameState, pop: Pop) -> float:
	## How many times likelier a pop is to take a better life elsewhere or in another class. 1 when it has what it expects.
	return 1.0 + maxf(0.0, -gap(pop.living_standard, pop.expected)) * state.rules.expectations.short_moves
