class_name MarketMechanic
extends RefCounted
## Step 3: pops and soldiers shop. Merchants trade between market centers next (see TradeMechanic), and then prices move.

const TIERS := ["food", "everyday", "luxury"]


static func shop(state: GameState) -> void:
	for id: String in state.markets:
		_shopping(state, state.markets[id])


static func cost_at(state: GameState, province: Province, basket: Dictionary) -> float:
	## What a basket costs here, with carrying from the center. Carters earn less when goods are cheap, so the cost of
	## carrying moves with the price. Grain that grew here is not carried.
	var market := state.market_at(province)
	var total := 0.0
	for good: String in basket:
		total += basket[good] * market.prices[good] * (1.0 + province.haul * state.goods[good].bulk / state.goods[good].base_price * (1.0 - province.bread_grown if good == "grain" else 1.0))
	return total


static func price_for_makers(state: GameState, province: Province, good: String) -> float:
	## What people here get for a good after carrying it to the center. Grain that is eaten here is not carried.
	return state.market_at(province).prices[good] * maxf(0.0, 1.0 - province.haul * state.goods[good].bulk / state.goods[good].base_price * (province.grain_sent if good == "grain" else 1.0))


static func needs_at(state: GameState, province: Province, pop_class: String) -> float:
	## What a month of everything one person of this class needs costs here.
	var total := 0.0
	for tier: String in TIERS:
		total += cost_at(state, province, state.classes[pop_class].needs[tier])
	return total


static func needs_cost(state: GameState, market: Market, pop_class: String) -> float:
	## The same at the center itself.
	var total := 0.0
	for tier: String in TIERS:
		total += market.cost_of(state.classes[pop_class].needs[tier])
	return total


static func grain_needed_until_harvest(state: GameState, market: Market) -> float:
	return market.demand.grain * posmod(state.calendar.months_until(int(state.rules.harvest.month)) - 1, 12)


static func _shopping(state: GameState, market: Market) -> void:
	var wanted := {}
	var spent := {}   ## Country id -> value its people want to buy.
	var center: Province = state.provinces[market.center]
	for province in market.provinces:
		spent[province.owner] = spent.get(province.owner, 0.0) + _fill_baskets(state, market, province, province.pops, {}, wanted)
	var soldiers := state.units.values().filter(func(unit: ArmyUnit) -> bool:
		return state.countries.has(unit.country) and SupplyMechanic.market_of(state, unit) == market)   ## Rebels take what they need.
	for unit: ArmyUnit in soldiers:
		spent[unit.country] = spent.get(unit.country, 0.0) + _fill_baskets(state, market, center, [unit.pop] as Array[Pop], {unit.pop: [SupplyMechanic.market_share(unit), unit.line]}, wanted)

	var bread := 1.0   ## Share of the grain they wanted that there was.
	for good: String in wanted:
		var got := market.take(good, wanted[good])
		if good == "grain" and wanted[good] > 0.0:
			bread = got / wanted[good]
	for country: String in spent:
		market.note_buyer(country, spent[country])
	if bread < 1.0:
		for province in market.provinces:
			for pop in province.pops:
				pop.food *= bread
		for unit: ArmyUnit in soldiers:
			unit.pop.food *= bread


static func _fill_baskets(state: GameState, market: Market, province: Province, shoppers: Array[Pop], reach: Dictionary, wanted: Dictionary) -> float:
	## Everyone here buys what their money allows, food first. Adds the goods to wanted and returns their worth at the center.
	## reach: a soldier pop -> share of its food, and of everything else, that it can get.
	var tier_costs := {}
	var worth := {}
	var worth_all := 0.0
	for pop in shoppers:
		if not tier_costs.has(pop.pop_class):
			tier_costs[pop.pop_class] = TIERS.map(func(tier: String) -> float:
				return cost_at(state, province, state.classes[pop.pop_class].needs[tier]))
			worth[pop.pop_class] = TIERS.map(func(tier: String) -> float:
				return market.cost_of(state.classes[pop.pop_class].needs[tier]))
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
			worth_all += share * worth[pop.pop_class][i] * pop.size
			var basket: Dictionary = state.classes[pop.pop_class].needs[TIERS[i]]
			for good: String in basket:
				wanted[good] = wanted.get(good, 0.0) + basket[good] * share * pop.size
		pop.savings = min(money, needed * state.rules.market.savings_months)
		pop.usual_income = lerpf(pop.usual_income, pop.income, 1.0 / state.rules.market.income_memory_months)
		var measure: String = state.classes[pop.pop_class].get("measured_by", pop.pop_class)
		if measure != pop.pop_class:
			needed = needs_at(state, province, measure)
		pop.living_standard = pop.usual_income / needed
	return worth_all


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
	for market: Market in state.markets.values():
		_move_prices(state, market)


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
