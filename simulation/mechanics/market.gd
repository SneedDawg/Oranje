class_name MarketMechanic
extends RefCounted
## Step 3: pops and soldiers shop. Merchants trade between market centers next (see TradeMechanic), and then prices move.

const TIERS := ["food", "everyday", "luxury"]


static func shop(state: GameState) -> void:
	FoodMechanic.begin_aid(state)
	for id: String in state.markets:
		_shopping(state, state.markets[id])
	FoodMechanic.pay_aid(state)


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
	return total + HeatingMechanic.usual_cost(state, province, pop_class)


static func food_cost(state: GameState, province: Province) -> float:
	## What a month of food costs one person here, with the fish people eat now.
	return cost_at(state, province, {"grain": 1.0}) * (1.0 - province.fish_eaten) + cost_at(state, province, {"fish": 1.0}) * province.fish_eaten


static func dearness(state: GameState, market: Market) -> float:
	## The price of grain at the center next to its usual price.
	return market.prices.grain / state.goods.grain.base_price


static func needs_cost(state: GameState, market: Market, pop_class: String) -> float:
	## The same at the center itself, without fuel, because every province needs its own.
	var total := 0.0
	for tier: String in TIERS:
		total += market.cost_of(state.classes[pop_class].needs[tier])
	return total


static func grain_needed_until_harvest(state: GameState, market: Market) -> float:
	return market.demand.grain * posmod(state.calendar.months_until(int(state.rules.harvest.month)) - 1, 12)


static func _shopping(state: GameState, market: Market) -> void:
	var wanted := {}
	var spent := {}   ## Country id -> value its people want to buy.
	var bread := {}   ## Province -> grain its people pay for.
	var rations := {} ## Unit -> the same.
	var center: Province = state.provinces[market.center]
	market.hearths = 0.0
	market.hearths_now = 0.0
	market.hearths_swing = 0.0
	_serve_fish(state, market)
	for province in market.provinces:
		wanted.erase("grain")
		spent[province.owner] = spent.get(province.owner, 0.0) + _fill_baskets(state, market, province, province.pops, {}, wanted)
		bread[province] = wanted.get("grain", 0.0)
	var soldiers := state.units.values().filter(func(unit: ArmyUnit) -> bool:
		return state.countries.has(unit.country) and SupplyMechanic.market_of(state, unit) == market)   ## Rebels take what they need.
	for unit: ArmyUnit in soldiers:
		wanted.erase("grain")
		spent[unit.country] = spent.get(unit.country, 0.0) + _fill_baskets(state, market, center, [unit.pop] as Array[Pop], {unit.pop: [SupplyMechanic.market_share(unit), unit.line]}, wanted)
		rations[unit] = wanted.get("grain", 0.0)
	var fires: float = market.take(HeatingMechanic.GOOD, wanted.get(HeatingMechanic.GOOD, 0.0)) / maxf(wanted.get(HeatingMechanic.GOOD, 0.0), 0.001)
	if market.hearths_now > 0.001 and fires < 0.999:   ## There was not enough to sell. What they gathered they still have.
		for province in market.provinces:
			for pop in province.pops:
				pop.warmth -= maxf(0.0, pop.warmth - 1.0 + HeatingMechanic.bought(state, province, pop.pop_class)) * (1.0 - fires)
	wanted.erase(HeatingMechanic.GOOD)
	wanted.erase("grain")
	market.usual_fish = wanted.get("fish", 0.0)
	for good: String in wanted:
		market.take(good, wanted[good])
	for country: String in spent:
		market.note_buyer(country, spent[country])
	var got := FoodMechanic.serve(state, market, bread, rations)
	for eater: Object in got:
		if got[eater] >= 1.0:
			continue
		if eater is ArmyUnit:
			eater.pop.food *= got[eater]
			continue
		for pop: Pop in eater.pops:   ## Their fish they still have.
			pop.food *= 1.0 - (1.0 - eater.fish_eaten) * (1.0 - got[eater])


static func _serve_fish(state: GameState, market: Market) -> void:
	## People eat fish in place of part of their grain where it is the cheaper food, as far as there is enough
	## for those who buy it for its own sake.
	var rules: Dictionary = state.food_rules.stores
	var wanted := 0.0
	for province in market.provinces:
		var ratio := cost_at(state, province, {"grain": 1.0}) / maxf(cost_at(state, province, {"fish": 1.0}), 0.001)
		province.fish_eaten = rules.fish_most * clampf((ratio - rules.fish_from) / (rules.fish_all - rules.fish_from), 0.0, 1.0)
		wanted += province.fish_eaten * province.population()
	if wanted <= 0.0:
		return
	var part := minf(1.0, maxf(0.0, market.stock.fish - 1.5 * market.usual_fish) / wanted)
	for province in market.provinces:
		province.fish_eaten *= part
	market.take("fish", wanted * part)


static func _fill_baskets(state: GameState, market: Market, province: Province, shoppers: Array[Pop], reach: Dictionary, wanted: Dictionary) -> float:
	## Everyone here buys what their money allows, food first. Adds the goods to wanted and returns their worth at the center.
	## The state pays its part of the food of those it helps.
	## reach: a soldier pop -> share of its food, and of everything else, that it can get.
	var tier_costs := {}
	var worth := {}
	var worth_all := 0.0
	var country: Country = state.countries.get(province.owner)
	var fish := province.fish_eaten if reach.is_empty() else 0.0   ## Soldiers eat bread.
	var home := province if reach.is_empty() and country != null else null   ## Soldiers sit by camp fires.
	var usual_heat := 0.0
	var heat := 0.0
	var heat_price := 0.0
	var heat_bought := {}   ## Class -> share of its fuel it buys.
	if home != null:
		HeatingMechanic.find_gathered(state, home)
		usual_heat = HeatingMechanic.usual(state, home)
		heat = HeatingMechanic.now(state, home)
		heat_price = HeatingMechanic.price(state, home)
	var help := {}   ## Class -> part of the price of its food that the state pays.
	for pop in shoppers:
		if not tier_costs.has(pop.pop_class):
			tier_costs[pop.pop_class] = TIERS.map(func(tier: String) -> float:
				return cost_at(state, province, state.classes[pop.pop_class].needs[tier]))
			worth[pop.pop_class] = TIERS.map(func(tier: String) -> float:
				return market.cost_of(state.classes[pop.pop_class].needs[tier]))
			if fish > 0.0:
				tier_costs[pop.pop_class][0] += fish * (cost_at(state, province, {"fish": 1.0}) - cost_at(state, province, {"grain": 1.0}))
				worth[pop.pop_class][0] += fish * (market.prices.fish - market.prices.grain)
			help[pop.pop_class] = FoodMechanic.aid(state, country, province, pop.pop_class) * country.aid_paid if reach.is_empty() and country != null else 0.0
		var helped: float = 0.0 if SlaveryMechanic.is_owned(state, pop) else help[pop.pop_class]
		var money := pop.income + pop.savings
		var needed := 0.0
		for i in TIERS.size():
			var cost: float = tier_costs[pop.pop_class][i] * (1.0 - helped if i == 0 else 1.0)
			needed += cost
			var share: float = 1.0 if cost <= 0.0 else clampf(money / cost, 0.0, 1.0)
			if reach.has(pop):
				share *= reach[pop][0 if i == 0 else 1]
			money -= share * cost
			if i == 0:
				pop.food = share
				if home != null:   ## Fires come right after food.
					if not heat_bought.has(pop.pop_class):
						heat_bought[pop.pop_class] = HeatingMechanic.bought(state, home, pop.pop_class)
					var buys: float = heat_bought[pop.pop_class]
					var fire := heat * buys * heat_price
					var lit := 1.0 if fire <= 0.0 else clampf(money / fire, 0.0, 1.0)
					money -= lit * fire
					needed += usual_heat * buys * heat_price
					pop.warmth = 1.0 - buys * (1.0 - lit)
					worth_all += heat * buys * lit * market.prices[HeatingMechanic.GOOD] * pop.size
					wanted[HeatingMechanic.GOOD] = wanted.get(HeatingMechanic.GOOD, 0.0) + heat * buys * lit * pop.size
					market.hearths_now += heat * buys * lit * pop.size
					market.hearths += usual_heat * buys * lit * pop.size
					market.hearths_swing += usual_heat * buys * lit * pop.size * HeatingMechanic.swing(state, home)
				if helped > 0.0:
					country.food_aid += share * tier_costs[pop.pop_class][0] * helped * pop.size
			worth_all += share * worth[pop.pop_class][i] * pop.size
			var basket: Dictionary = state.classes[pop.pop_class].needs[TIERS[i]]
			for good: String in basket:
				wanted[good] = wanted.get(good, 0.0) + basket[good] * share * pop.size * (1.0 - fish if i == 0 and good == "grain" else 1.0)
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
	if good == HeatingMechanic.GOOD:
		return HeatingMechanic.steady_demand(state, market) * (1.0 + state.rules.market.stock_months_wanted + TradeWorksMechanic.warehouse(state, market).stock_months) + HeatingMechanic.winter_store(state, market)
	return market.demand[good] * (1.0 + state.rules.market.stock_months_wanted + TradeWorksMechanic.warehouse(state, market).stock_months) + state.goods[good].reserve * market.size


static func stock_kept(state: GameState, market: Market, good: String) -> float:
	## What merchants leave at home when they sell abroad.
	if good == "grain":
		return grain_needed_until_harvest(state, market) * 1.2 + market.demand.grain * 2.0
	if good == HeatingMechanic.GOOD:
		return HeatingMechanic.steady_demand(state, market) * (0.5 + state.rules.market.stock_months_wanted + TradeWorksMechanic.warehouse(state, market).stock_months) + HeatingMechanic.winter_store(state, market)
	return market.demand[good] * (0.5 + state.rules.market.stock_months_wanted + TradeWorksMechanic.warehouse(state, market).stock_months) + state.goods[good].reserve * market.size


static func grain_held(market: Market) -> float:
	## At the center and in the stores of its provinces. Prices follow all of it, because everyone can see the barns.
	return market.stock.grain + FoodMechanic.in_stores(market)


static func move_prices(state: GameState) -> void:
	for market: Market in state.markets.values():
		_move_prices(state, market)


static func _move_prices(state: GameState, market: Market) -> void:
	var rules: Dictionary = state.rules.market
	var kept: float = 1.0 - TradeWorksMechanic.warehouse(state, market).spoils
	for good: String in state.goods:
		var entry: Dictionary = state.goods[good]
		var wanted := stock_wanted(state, market, good)
		var available: float = market.stock[good] + market.demand[good] if good != "grain" else grain_held(market)
		if good == HeatingMechanic.GOOD:
			available = market.stock[good] + HeatingMechanic.steady_demand(state, market)
		var ratio: float = wanted / max(available, 1.0)
		var target: float = entry.base_price * clampf(pow(ratio, rules.price_reacts), rules.lowest_price, rules.highest_price)
		market.prices[good] = lerpf(market.prices[good], target, rules.price_speed)
		market.stock[good] *= 1.0 - entry.spoilage * kept
	PrudenceMechanic.note_prices(state, market)
