class_name MarketMechanic
extends RefCounted
## Step 3: pops and soldiers shop. Merchants trade between market centers next (see TradeMechanic), and then prices move.

const TIERS := ["food", "everyday", "luxury"]


static func shop(state: GameState) -> void:
	FoodMechanic.begin_aid(state)
	for id: String in state.markets:
		shop_at(state, id)
	FoodMechanic.pay_aid(state)


static func shop_at(state: GameState, id: String) -> void:
	## Everyone who buys in one market.
	if state.markets.has(id):
		_shopping(state, state.markets[id])


static func cost_at(state: GameState, province: Province, basket: Dictionary) -> float:
	## What a basket costs here, with carrying from the center. Carters earn less when goods are cheap, so the cost of
	## carrying moves with the price. Grain that grew here is not carried.
	var market := state.market_at(province)
	var total := 0.0
	for good: String in basket:
		total += basket[good] * market.prices[good] * (1.0 + province.haul * state.goods[good].bulk / state.goods[good].base_price * (1.0 - province.bread_grown if good == "grain" else 1.0))
	return total


static func shop_cost(state: GameState, province: Province, basket: Dictionary) -> float:
	## The same with the duty on drink, which only people who shop for themselves pay.
	return cost_at(state, province, basket) + IntoxicantMechanic.duty_on(state, province, basket)


static func basket_of(state: GameState, market: Market, pop_class: String, tier: String, dry := false) -> Dictionary:
	## What one person of a class wants of a tier, in goods. dry: under a Drink law that stops drink.
	return IntoxicantMechanic.in_goods(state, market, pop_class, state.classes[pop_class].needs[tier], dry)


static func price_for_makers(state: GameState, province: Province, good: String) -> float:
	## What people here get for a good after carrying it to the center. Grain that is eaten here is not carried.
	return state.market_at(province).prices[good] * maxf(0.0, 1.0 - province.haul * state.goods[good].bulk / state.goods[good].base_price * (province.grain_sent if good == "grain" else 1.0))


static func appetite(state: GameState, market: Market, good: String) -> float:
	## How much people want of a good on their list next to its usual price. Bread and salt they always need the same.
	var rules: Dictionary = state.rules.market
	if rules.follows_never.has(good):
		return 1.0
	return clampf(pow(state.goods[good].base_price / market.prices[good], rules.follows_price), rules.follows_least, rules.follows_most)


static func _at_these_prices(market: Market, basket: Dictionary) -> Dictionary:
	var result := {}
	for good: String in basket:
		result[good] = basket[good] * market.appetite[good]
	return result


static func needs_at(state: GameState, province: Province, pop_class: String) -> float:
	## What a month of everything one person of this class needs costs here.
	var total := 0.0
	var dry := IntoxicantMechanic.is_dry(state, state.countries.get(province.owner))
	for tier: String in TIERS:
		total += shop_cost(state, province, basket_of(state, state.market_at(province), pop_class, tier, dry))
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
		total += market.cost_of(basket_of(state, market, pop_class, tier))
	return total


# --- Comforts: what people buy once they have everything on their list ---

static func favourite_of(state: GameState, culture: String) -> String:
	## The good a people spends most on when it can. Mixed families keep that of a parent.
	var entry: Dictionary = state.cultures[culture]
	if entry.has("favourite"):
		return entry.favourite
	return favourite_of(state, entry.parents[0]) if not entry.get("parents", []).is_empty() else ""


static func comfort_shares(state: GameState, market: Market, pop_class: String, favourite := "", dry := false) -> Dictionary:
	## Good -> share of the money for comforts. The favourite counts for more than usual, and the rest make room.
	var usual := IntoxicantMechanic.share_among(state, market, pop_class, state.classes[pop_class].get("comforts", {}), dry)
	if favourite == "" or usual.is_empty():
		return usual
	var shares := usual.duplicate()
	shares[favourite] = usual[favourite] * state.rules.market.favourite_counts if usual.has(favourite) else state.rules.market.favourite_new
	var total := 0.0
	for good: String in shares:
		total += shares[good]
	for good: String in shares:
		shares[good] /= total
	return shares


static func dearness_of_comforts(state: GameState, market: Market, pop_class: String, favourite := "") -> float:
	## Prices of the comforts of a class next to their usual prices. 1 is usual. Each good weighs its share of the money.
	var total := 0.0
	var shares := comfort_shares(state, market, pop_class, favourite)
	for good: String in shares:
		total += shares[good] * log(market.prices[good] / state.goods[good].base_price)
	return exp(total)


static func living(ratio: float, dearness_here: float) -> float:
	## ratio: income divided by the cost of the list. Above 1, what is left counts for the comforts it can buy.
	return ratio if ratio <= 1.0 else 1.0 + (ratio - 1.0) / maxf(dearness_here, 0.01)


static func comforts_for_a_coin(state: GameState, province: Province, pop_class: String, favourite := "") -> Dictionary:
	## goods: what one coin set aside for comforts buys here. spent: the part of the coin that is spent, because people
	## hold back from expensive goods. worth: what those goods cost at the center. duty: what goes to the state.
	var market := state.market_at(province)
	var stop: float = state.rules.market.comforts_stop_at
	var result := {"goods": {}, "spent": 0.0, "worth": 0.0, "duty": 0.0}
	var shares := comfort_shares(state, market, pop_class, favourite, IntoxicantMechanic.is_dry(state, state.countries.get(province.owner)))
	for good: String in shares:
		var part: float = shares[good] * clampf((stop - market.prices[good] / state.goods[good].base_price) / (stop - 1.0), 0.0, 1.0)
		if part <= 0.0:
			continue
		var units := part / maxf(shop_cost(state, province, {good: 1.0}), 0.001)
		result.duty += units * IntoxicantMechanic.duty_on(state, province, {good: 1.0})
		result.goods[good] = units
		result.spent += part
		result.worth += units * market.prices[good]
	return result


static func money_for_comforts(state: GameState, pop: Pop, needed: float, money: float) -> float:
	## needed: what the list costs each month. money: what is left after buying it, with savings.
	var rules: Dictionary = state.rules.market
	if money <= 0.0 or needed <= 0.0 or SlaveryMechanic.is_owned(state, pop):
		return 0.0
	var begun := clampf(float(PoliticsMechanic.months(state) - (int(state.rules.start.year) * 12 + int(state.rules.start.month)) + 1) / maxf(rules.comforts_grow_months, 1.0), 0.0, 1.0)
	var spare := maxf(rules.comforts_share * (pop.usual_income - needed), money - needed * rules.savings_months)
	return clampf(spare * begun, 0.0, money)


static func comforts_of(state: GameState, province: Province, pop: Pop) -> Dictionary:
	## For the interface. goods: what one person of this pop buys as comforts in a month. coins: what that costs.
	if province.owner == "" or SlaveryMechanic.is_owned(state, pop):
		return {"goods": {}, "coins": 0.0}
	var coins := money_for_comforts(state, pop, needs_at(state, province, pop.pop_class), pop.savings)
	var buys := comforts_for_a_coin(state, province, pop.pop_class, favourite_of(state, pop.culture))
	var goods := {}
	for good: String in buys.goods:
		goods[good] = buys.goods[good] * coins
	return {"goods": goods, "coins": buys.spent * coins}


static func grain_needed_until_harvest(state: GameState, market: Market) -> float:
	return market.demand.grain * posmod(state.calendar.months_until(int(state.rules.harvest.month)) - 1, 12)


static func _shopping(state: GameState, market: Market) -> void:
	var wanted := {}
	var spent := {}   ## Country id -> value its people want to buy.
	var bread := {}   ## Province -> grain its people pay for.
	var rations := {} ## Unit -> the same.
	var duties := {}  ## Country -> duty on the drink its people want to buy.
	var shopping := {"paid": 0.0, "duty": 0.0, "goods": {}}   ## paid: coins the people of one province spend, with their duty. goods: pop -> coins each spends besides bread and fuel.
	var center: Province = state.provinces[market.center]
	market.appetite = {}
	for good: String in state.goods:
		market.appetite[good] = appetite(state, market, good)
	IntoxicantMechanic.find_mixes(state, market)
	market.hearths = 0.0
	market.hearths_now = 0.0
	market.hearths_swing = 0.0
	_serve_fish(state, market)
	for province in market.provinces:
		wanted.erase("grain")
		var worth := _fill_baskets(state, market, province, province.pops, {}, wanted, shopping)
		spent[province.owner] = spent.get(province.owner, 0.0) + worth
		province.carrying += maxf(0.0, shopping.paid - worth - shopping.duty)
		if shopping.duty > 0.0:
			duties[province.owner] = duties.get(province.owner, 0.0) + shopping.duty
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
	var asked := 0.0
	var missing := 0.0
	for good: String in wanted:
		var got_of_it := market.take(good, wanted[good])
		asked += wanted[good] * market.prices[good]
		missing += (wanted[good] - got_of_it) * market.prices[good]
	if missing > 0.0:   ## People keep their money when a good has run out.
		for pop: Pop in shopping.goods:
			pop.savings += shopping.goods[pop] * missing / asked
	for country: String in duties:
		state.countries[country].note_money("Duty on drink", duties[country] * (1.0 - missing / maxf(asked, 0.001)))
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
	var part := 0.0 if wanted <= 0.0 else minf(1.0, maxf(0.0, market.stock.fish - 1.5 * market.usual_fish) / wanted)
	for province in market.provinces:
		## What people here caught for themselves comes on top.
		var own := FishingMechanic.own_share(state, province)
		province.fish_eaten = minf(state.fishing_rules.most_eaten, province.fish_eaten * part * (1.0 - own) + own)
	market.take("fish", wanted * part)


static func _fill_baskets(state: GameState, market: Market, province: Province, shoppers: Array[Pop], reach: Dictionary, wanted: Dictionary, shopping := {}) -> float:
	## Everyone here buys what their money allows, food first. Adds the goods to wanted and returns their worth at the center.
	## The state pays its part of the food of those it helps.
	## reach: a soldier pop -> share of its food, and of everything else, that it can get.
	## shopping: see _shopping.
	if not shopping.is_empty():
		shopping.paid = 0.0
		shopping.duty = 0.0
	var tier_costs := {}
	var duty := {}     ## Class -> duty in what it wants of each tier. Soldiers drink free of it.
	var dry := reach.is_empty() and IntoxicantMechanic.is_dry(state, state.countries.get(province.owner))
	var baskets := {}   ## Class -> what it wants of each tier at these prices.
	var held_back := {} ## Class -> what its whole list costs more than that.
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
	var comforts := {}   ## Class and favourite good -> what a coin for comforts buys here.
	var dear := {}       ## The same -> how expensive those comforts are.
	var help := {}   ## Class -> part of the price of its food that the state pays.
	for pop in shoppers:
		if not tier_costs.has(pop.pop_class):
			baskets[pop.pop_class] = TIERS.map(func(tier: String) -> Dictionary: return _at_these_prices(market, basket_of(state, market, pop.pop_class, tier, dry)))
			duty[pop.pop_class] = baskets[pop.pop_class].map(func(basket: Dictionary) -> float: return IntoxicantMechanic.duty_on(state, province, basket) if reach.is_empty() else 0.0)
			tier_costs[pop.pop_class] = baskets[pop.pop_class].map(func(basket: Dictionary) -> float: return cost_at(state, province, basket))
			for i in TIERS.size():
				tier_costs[pop.pop_class][i] += duty[pop.pop_class][i]
			worth[pop.pop_class] = baskets[pop.pop_class].map(func(basket: Dictionary) -> float: return market.cost_of(basket))
			held_back[pop.pop_class] = 0.0
			for i in TIERS.size():
				held_back[pop.pop_class] += shop_cost(state, province, basket_of(state, market, pop.pop_class, TIERS[i], dry)) - tier_costs[pop.pop_class][i]
			if fish > 0.0:
				tier_costs[pop.pop_class][0] += fish * (cost_at(state, province, {"fish": 1.0}) - cost_at(state, province, {"grain": 1.0}))
				worth[pop.pop_class][0] += fish * (market.prices.fish - market.prices.grain)
			help[pop.pop_class] = FoodMechanic.aid(state, country, province, pop.pop_class) * country.aid_paid if reach.is_empty() and country != null else 0.0
		var helped: float = 0.0 if SlaveryMechanic.is_owned(state, pop) else help[pop.pop_class]
		var money := pop.income + pop.savings
		var needed := 0.0
		var on_goods := 0.0
		for i in TIERS.size():
			var cost: float = tier_costs[pop.pop_class][i] * (1.0 - helped if i == 0 else 1.0)
			needed += cost
			var share: float = 1.0 if cost <= 0.0 else clampf(money / cost, 0.0, 1.0)
			if reach.has(pop):
				share *= reach[pop][0 if i == 0 else 1]
			money -= share * cost
			if i > 0:
				on_goods += share * cost
				if not shopping.is_empty():
					shopping.duty += share * duty[pop.pop_class][i] * pop.size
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
			var basket: Dictionary = baskets[pop.pop_class][i]
			for good: String in basket:
				wanted[good] = wanted.get(good, 0.0) + basket[good] * share * pop.size * (1.0 - fish if i == 0 and good == "grain" else 1.0)
		var favourite := favourite_of(state, pop.culture)
		if reach.is_empty():
			var coins := money_for_comforts(state, pop, needed, money)
			if coins > 0.0:
				var kind := [pop.pop_class, favourite]
				if not comforts.has(kind):
					comforts[kind] = comforts_for_a_coin(state, province, pop.pop_class, favourite)
				var buys: Dictionary = comforts[kind]
				for good: String in buys.goods:
					wanted[good] = wanted.get(good, 0.0) + buys.goods[good] * coins * pop.size
				worth_all += buys.worth * coins * pop.size
				money -= buys.spent * coins
				if not shopping.is_empty():
					shopping.duty += buys.duty * coins * pop.size
				on_goods += buys.spent * coins
		if not shopping.is_empty():
			shopping.goods[pop] = on_goods
			shopping.paid += maxf(0.0, pop.income + pop.savings - money) * pop.size
		pop.savings = min(money, needed * state.rules.market.savings_months)
		pop.usual_income = lerpf(pop.usual_income, pop.income, 1.0 / state.rules.market.income_memory_months)
		needed += held_back[pop.pop_class]   ## A life is measured by the whole list, however much of it people go without.
		var measure: String = state.classes[pop.pop_class].get("measured_by", pop.pop_class)
		if measure != pop.pop_class:   ## Compared at normal prices, or their life would seem to change whenever bread does.
			needed *= ExpectationMechanic.list_cost(state, measure) / ExpectationMechanic.list_cost(state, pop.pop_class)
		var taste := [measure, favourite]
		if not dear.has(taste):
			dear[taste] = dearness_of_comforts(state, market, measure, favourite)
		pop.living_standard = living((pop.usual_income + pop.from_animals) / needed, dear[taste])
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
	OrdersMechanic.make_for_ships(state)
	for market: Market in state.markets.values():
		_move_prices(state, market)


static func _move_prices(state: GameState, market: Market) -> void:
	var rules: Dictionary = state.rules.market
	var kept: float = 1.0 - TradeWorksMechanic.warehouse(state, market).spoils
	var owner: Country = state.countries.get(state.provinces[market.center].owner)
	var factories: bool = owner != null and owner.embraced.has(rules.made_cheaper_with)
	for good: String in state.goods:
		var entry: Dictionary = state.goods[good]
		var wanted := stock_wanted(state, market, good)
		var available: float = market.stock[good] + market.demand[good] if good != "grain" else grain_held(market)
		if good == HeatingMechanic.GOOD:
			available = market.stock[good] + HeatingMechanic.steady_demand(state, market)
		var ratio: float = wanted / max(available, 1.0)
		var lowest: float = rules.lowest_price
		if factories and not entry.type in ["Agricultural", "Mineral"] and good != HeatingMechanic.GOOD:
			lowest = rules.lowest_price_made
		var target: float = OrdersMechanic.usual_price(state, market, good) * clampf(pow(ratio, rules.price_reacts), lowest, rules.highest_price)
		market.prices[good] = lerpf(market.prices[good], target, rules.price_speed)
		market.stock[good] *= 1.0 - entry.spoilage * kept
	PrudenceMechanic.note_prices(state, market)
