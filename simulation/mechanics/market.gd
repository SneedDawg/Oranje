class_name MarketMechanic
extends RefCounted
## Step 3: pops and soldiers shop. Merchants trade between markets next (see TradeMechanic), and then prices move.

const TIERS := ["food", "everyday", "luxury"]


static func shop(state: GameState) -> void:
	for country: Country in state.countries.values():
		_shopping(state, country)


static func needs_cost(state: GameState, market: Market, pop_class: String) -> float:
	var total := 0.0
	for tier: String in TIERS:
		total += market.cost_of(state.classes[pop_class].needs[tier])
	return total


static func grain_needed_until_harvest(state: GameState, market: Market) -> float:
	return market.demand.grain * posmod(state.calendar.months_until(int(state.rules.harvest.month)) - 1, 12)


static func _shopping(state: GameState, country: Country) -> void:
	var market := country.market
	var shoppers: Array[Pop] = []
	for province in state.provinces_of(country.id):
		shoppers.append_array(province.pops)
	var reach := {}   ## A soldier pop -> share of its food, and of everything else, that it can get here.
	for unit in state.units_of(country.id):
		shoppers.append(unit.pop)
		reach[unit.pop] = [SupplyMechanic.market_share(unit), unit.line]

	var tier_costs := {}
	for pop_class: String in state.classes:
		tier_costs[pop_class] = TIERS.map(func(tier: String) -> float:
			return market.cost_of(state.classes[pop_class].needs[tier]))

	var wanted := {}
	for pop in shoppers:
		var money := pop.income + pop.savings
		var needed := 0.0
		for i in TIERS.size():
			var cost: float = tier_costs[pop.pop_class][i]
			needed += cost
			var share: float = 1.0 if cost <= 0.0 else clampf(money / cost, 0.0, 1.0)
			if reach.has(pop):
				share *= reach[pop][0 if i == 0 else 1]
			money -= share * cost
			if i == 0:
				pop.food = share
			var basket: Dictionary = state.classes[pop.pop_class].needs[TIERS[i]]
			for good: String in basket:
				wanted[good] = wanted.get(good, 0.0) + basket[good] * share * pop.size
		pop.savings = min(money, needed * state.rules.market.savings_months)
		pop.usual_income = lerpf(pop.usual_income, pop.income, 1.0 / state.rules.market.income_memory_months)
		var measure: String = state.classes[pop.pop_class].get("measured_by", pop.pop_class)
		if measure != pop.pop_class:
			needed = needs_cost(state, market, measure)
		pop.living_standard = pop.usual_income / needed

	var grain_filled := 1.0
	for good: String in wanted:
		var got := market.take(good, wanted[good])
		if good == "grain" and wanted[good] > 0.0:
			grain_filled = got / wanted[good]
	for pop in shoppers:
		pop.food *= grain_filled


static func stock_wanted(state: GameState, market: Market, good: String) -> float:
	## The stock at which a good sells for its base price.
	if good == "grain":
		return grain_needed_until_harvest(state, market) + market.demand.grain * 2.0
	return market.demand[good] * (1.0 + state.rules.market.stock_months_wanted) + state.goods[good].reserve * market.size


static func stock_kept(state: GameState, market: Market, good: String) -> float:
	## What merchants leave at home when they sell abroad.
	if good == "grain":
		return grain_needed_until_harvest(state, market) * 1.2 + market.demand.grain * 2.0
	return market.demand[good] * (0.5 + state.rules.market.stock_months_wanted) + state.goods[good].reserve * market.size


static func move_prices(state: GameState) -> void:
	for country: Country in state.countries.values():
		_move_prices(state, country.market)


static func _move_prices(state: GameState, market: Market) -> void:
	var rules: Dictionary = state.rules.market
	for good: String in state.goods:
		var entry: Dictionary = state.goods[good]
		var wanted := stock_wanted(state, market, good)
		var available: float = market.stock[good] + (market.demand[good] if good != "grain" else 0.0)
		var ratio: float = wanted / max(available, 1.0)
		var target: float = entry.base_price * clampf(pow(ratio, rules.price_reacts), rules.lowest_price, rules.highest_price)
		market.prices[good] = lerpf(market.prices[good], target, rules.price_speed)
		market.stock[good] *= 1.0 - entry.spoilage
