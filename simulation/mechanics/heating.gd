class_name HeatingMechanic
extends RefCounted
## Fuel for homes: what people burn, who gathers it, and what cold does to those who have too little.
## What is cut, dug and gathered also thins the woods and drains the bogs. Every number is in data/fuel.json.
## Workshops buy fuel like any other good: see jobs.json.

const GOOD := "fuel"


static func measure(state: GameState, province: Province) -> void:
	## How cold it is here, once and for all.
	var rules: Dictionary = state.fuel_rules.homes
	var north: float = rules.top_latitude - province.center.y * rules.degrees_each_unit + rules.ground.get(province.ground, 0.0)
	province.heating = rules.always + rules.each_degree * maxf(0.0, north - rules.warm_until)


# --- What people need ---

static func wave(month: int) -> float:
	## 1 in January, -1 in July.
	return cos(TAU * (month - 1) / 12.0)


static func swing(state: GameState, province: Province) -> float:
	## How far January stands above the average month. Where fires are only for cooking there is no winter.
	var rules: Dictionary = state.fuel_rules.homes
	return rules.winter * clampf(province.heating / rules.full_winter_above, 0.0, 1.0)


static func usual(state: GameState, province: Province) -> float:
	## Fuel one person needs in an average month.
	return province.heating * (state.countries[province.owner].effect("home_fuel") if province.owner != "" else 1.0)


static func now(state: GameState, province: Province) -> float:
	## Fuel one person needs this month.
	return usual(state, province) * (1.0 + swing(state, province) * wave(state.calendar.month))


static func gathers(state: GameState, pop_class: String) -> bool:
	return pop_class in state.fuel_rules.gather.classes


static func grows(state: GameState, province: Province) -> float:
	## Timber that grows back here in a month.
	return state.fuel_rules.woods.grows_monthly * province.land.trees * province.land.size


static func find_gathered(state: GameState, province: Province) -> void:
	## The share of their fuel that country people find for themselves. The woods give no more than what grows back.
	var people := 0.0
	for pop in province.pops:
		if gathers(state, pop.pop_class):
			people += pop.size
	province.gathered = clampf(grows(state, province) * state.fuel_rules.gather.from_timber / maxf(people * usual(state, province), 0.001), 0.0, 1.0)


static func bought(state: GameState, province: Province, pop_class: String) -> float:
	## Share of its fuel that a class has to buy here.
	return 1.0 - province.gathered if gathers(state, pop_class) else 1.0


static func price(state: GameState, province: Province) -> float:
	return MarketMechanic.cost_at(state, province, {GOOD: 1.0})


static func usual_cost(state: GameState, province: Province, pop_class: String) -> float:
	## Coins for one person in an average month. Living standards count this, so that they do not swing with the seasons.
	return usual(state, province) * bought(state, province, pop_class) * price(state, province)


# --- The market ---

static func steady_demand(state: GameState, market: Market) -> float:
	## What is wanted in an average month.
	return maxf(0.0, market.demand[GOOD] - market.hearths_now) + market.hearths


static func winter_store(state: GameState, market: Market) -> float:
	## What must be in stock now, besides the usual reserve, to last until spring if as much is made every month.
	## It is fullest in October and empty in April.
	return market.hearths_swing * 12.0 / TAU * (1.0 - sin(TAU * (state.calendar.month - 0.5) / 12.0))


# --- Cold ---

static func deaths(state: GameState, pop: Pop) -> float:
	## Share of a pop that cold kills in a year, if this month went on.
	if pop.warmth >= 1.0:
		return 0.0
	var rules: Dictionary = state.fuel_rules.cold
	return rules.deaths_yearly * (1.0 - pop.warmth) * minf(rules.worst_need, now(state, state.provinces[pop.province]) / rules.usual_need)


static func outbreak_chance(state: GameState, province: Province) -> float:
	## Added to the chance of disease in a year.
	var cold := 0.0
	var people := 0.0
	for pop in province.pops:
		cold += (1.0 - pop.warmth) * pop.size
		people += pop.size
	return state.fuel_rules.cold.outbreaks_yearly * cold / maxf(people, 1.0)


# --- Woods and bogs ---

static func run(state: GameState, first := 0, last := 1 << 30) -> void:
	## Once a month, after the work and the shopping. first and last pick a run of provinces.
	var woods: Dictionary = state.fuel_rules.woods
	for province: Province in state.provinces.values().slice(first, last):
		if province.owner == "":
			province.cut = {}
			continue
		var land := province.land
		var gathered := 0.0
		for pop in province.pops:
			if gathers(state, pop.pop_class):
				gathered += pop.size
		gathered *= usual(state, province) * province.gathered / state.fuel_rules.gather.from_timber
		var lost: float = maxf(0.0, province.cut.get("timber", 0.0) + gathered - grows(state, province)) / (woods.stands * land.size)
		lost = minf(lost, land.trees)
		land.trees -= lost
		land.scrub += lost   ## Which turns back into woods over decades, if it is left alone.
		land.wet -= minf(land.wet, province.cut.get(GOOD, 0.0) / (woods.peat * land.size))
		province.cut = {}


static func bog_left(state: GameState, province: Province) -> float:
	## Share of the places in the peat bogs that still have peat.
	return clampf(province.land.wet / state.fuel_rules.woods.peat_ends_below, 0.0, 1.0)


static func coal_places(state: GameState, province: Province) -> int:
	## Places of 100 people near the surface, built or not.
	return int(state.fuel_rules.coal_fields.get(province.id, 0))


# --- Words ---

static func text(state: GameState, province: Province) -> String:
	## One line for the Province tab.
	var line := "Heating: %.2f fuel a month for each person, %.2f in January." % [usual(state, province), usual(state, province) * (1.0 + swing(state, province))]
	if province.gathered >= 0.995:
		line += " Farmers gather all of theirs in the woods."
	else:
		line += " Farmers gather %d%% of theirs and buy the rest." % roundi(province.gathered * 100.0)
	var cold := 0.0
	var people := 0.0
	for pop in province.pops:
		people += pop.size
		cold += pop.size * (1.0 - pop.warmth)
	if cold > 0.01 * people:
		line += " Last month people here had %d%% of the fuel they need." % floori(100.0 * (1.0 - cold / people))
	return line


static func field_text(state: GameState, province: Province) -> String:
	var room := coal_places(state, province)
	return "" if room == 0 else "\nCoal: room for %d workers near the surface. Deep shafts would add %d, once a nation knows the steam pump." % [
		room * int(state.rules.pops.normal_size), room * int(state.rules.pops.normal_size) * int(state.jobs.deep_coal_mine.times)]
