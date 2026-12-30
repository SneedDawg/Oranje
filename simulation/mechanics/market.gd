class_name MarketMechanic
extends RefCounted
## Step 3: pops and soldiers shop. Merchants trade between market centers next (see TradeMechanic), and then prices move.

const TIERS := ["food", "everyday", "luxury"]
const NO_DUTY := [0.0, 0.0]


static func shop(state: GameState) -> void:
	FoodMechanic.begin_aid(state)
	for id: String in state.markets:
		shop_at(state, id)
	FoodMechanic.pay_aid(state)


static func shop_at(state: GameState, id: String) -> void:
	## Everyone who buys in one market.
	if state.markets.has(id):
		_shopping(state, state.markets[id])


static func unit_cost_at(state: GameState, market: Market, province: Province, good: String) -> float:
	## What one unit of a good costs here, with carrying from the center.
	var entry: Dictionary = state.goods[good]
	var carry: float = province.haul * entry.bulk / entry.base_price
	if good == "grain":
		carry *= 1.0 - province.bread_grown
	return market.prices[good] * (1.0 + carry)


static func cost_at(state: GameState, province: Province, basket: Dictionary) -> float:
	## What a basket costs here, with carrying from the center. Carters earn less when goods are cheap, so the cost of
	## carrying moves with the price. Grain that grew here is not carried.
	var market := state.market_at(province)
	var total := 0.0
	var goods := state.goods
	var prices := market.prices
	var haul := province.haul
	for good: String in basket:
		var entry: Dictionary = goods[good]
		var carry: float = haul * entry.bulk / entry.base_price
		if good == "grain":
			carry *= 1.0 - province.bread_grown
		total += basket[good] * prices[good] * (1.0 + carry)
	return total


static func shop_cost(state: GameState, province: Province, basket: Dictionary) -> float:
	## The same with the duty on drink and any excise, which only people who shop for themselves pay.
	return cost_at(state, province, basket) + IntoxicantMechanic.duty_on(state, province, basket)


static func duties_at(state: GameState, province: Province) -> Dictionary:
	## Good -> [duty on drink, excise], each the part of its price that the state adds here.
	var result := {}
	var country: Country = state.countries.get(province.owner)
	if country == null:
		return result
	var drink := IntoxicantMechanic.duty(state, province)
	if drink > 0.0:
		for good: String in state.intoxicant_rules.rules.drinks:
			result[good] = [drink, 0.0]
	if not country.trade_rules.is_empty():
		var excises := TradePolicyMechanic.excises(state, country)
		for good: String in excises:
			result.get_or_add(good, [0.0, 0.0])[1] = excises[good] * province.control
	return result


static func basket_of(state: GameState, market: Market, pop_class: String, tier: String, dry := false) -> Dictionary:
	## What one person of a class wants of a tier, in goods. dry: under a Drink law that stops drink.
	return IntoxicantMechanic.in_goods(state, market, pop_class, state.classes[pop_class].needs[tier], dry)


static func price_for_makers(state: GameState, province: Province, good: String) -> float:
	## What people here get for a good after carrying it to the center. Grain that is eaten here is not carried.
	var entry: Dictionary = state.goods[good]
	var carry: float = province.haul * entry.bulk / entry.base_price
	if good == "grain":
		carry *= province.grain_sent
	return state.market_at(province).prices[good] * maxf(0.0, 1.0 - carry)


static func appetite(state: GameState, market: Market, good: String) -> float:
	## How much people want of a good on their list next to its usual price. Bread and salt they always need the same.
	var rules: Dictionary = state.rules.market
	if rules.follows_never.has(good):
		return 1.0
	return clampf(pow(state.goods[good].base_price / market.prices[good], rules.follows_price), rules.follows_least, rules.follows_most)


static func _at_these_prices(market: Market, basket: Dictionary) -> Dictionary:
	var result := {}
	var app := market.appetite
	for good: String in basket:
		result[good] = basket[good] * app[good]
	return result


static func needs_at(state: GameState, province: Province, pop_class: String) -> float:
	## What a month of everything one person of this class needs costs here.
	var total := 0.0
	var dry := IntoxicantMechanic.is_dry(state, state.countries.get(province.owner))
	var market := state.market_at(province)
	for tier: String in TIERS:
		total += shop_cost(state, province, basket_of(state, market, pop_class, tier, dry))
	return total + HeatingMechanic.usual_cost(state, province, pop_class)


static func food_cost(state: GameState, province: Province) -> float:
	## What a month of food costs one person here, with the fish people eat now.
	var market := state.market_at(province)
	return unit_cost_at(state, market, province, "grain") * (1.0 - province.fish_eaten) + unit_cost_at(state, market, province, "fish") * province.fish_eaten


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
	## hold back from expensive goods. worth: what those goods cost at the center. duty: what goes to the state,
	## and excise the part of that which is an excise.
	var market := state.market_at(province)
	var stop: float = state.rules.market.comforts_stop_at
	var result := {"goods": {}, "spent": 0.0, "worth": 0.0, "duty": 0.0, "excise": 0.0}
	var shares := comfort_shares(state, market, pop_class, favourite, IntoxicantMechanic.is_dry(state, state.countries.get(province.owner)))
	var country: Country = state.countries.get(province.owner)
	if country != null and not country.boycotts.is_empty():   ## The money goes to other goods.
		shares = shares.duplicate()
		var left := 0.0
		for good: String in shares:
			shares[good] *= TradePolicyMechanic.boycotted(state, country, good)
			left += shares[good]
		for good: String in shares:
			shares[good] /= maxf(left, 0.001)
	var duties := duties_at(state, province)
	var goods_data := state.goods
	var prices := market.prices
	for good: String in shares:
		var base_p: float = goods_data[good].base_price
		var p: float = prices[good]
		var part: float = shares[good] * clampf((stop - p / base_p) / (stop - 1.0), 0.0, 1.0)
		if part <= 0.0:
			continue
		var u_cost := unit_cost_at(state, market, province, good)
		var rates: Array = duties.get(good, NO_DUTY)
		var u_duty: float = u_cost * (rates[0] + rates[1])
		var units := part / maxf(u_cost + u_duty, 0.001)
		result.duty += units * u_duty
		result.excise += units * u_cost * rates[1]
		result.goods[good] = units
		result.spent += part
		result.worth += units * p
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
	var duties := {}  ## Country -> [duty on drink, excise] in what its people want to buy.
	var shopping := {"paid": 0.0, "duty": 0.0, "excise": 0.0, "goods": {}}   ## paid: coins the people of one province spend, with their duty. excise: the part of the duty that is an excise. goods: pop -> coins each spends besides bread and fuel.
	var center: Province = state.provinces[market.center]
	market.appetite = {}
	for good: String in state.goods:
		market.appetite[good] = appetite(state, market, good)
	IntoxicantMechanic.find_mixes(state, market)
	market.hearths = 0.0
	market.hearths_now = 0.0
	market.hearths_swing = 0.0
	_serve_fish(state, market)
	var dear_cache := {}   ## Shared across all provinces in this market.
	for province in market.provinces:
		wanted.erase("grain")
		var worth := _fill_baskets(state, market, province, province.pops, {}, wanted, shopping, dear_cache)
		spent[province.owner] = spent.get(province.owner, 0.0) + worth
		province.carrying += maxf(0.0, shopping.paid - worth - shopping.duty)
		if shopping.duty > 0.0:
			var owed: Array = duties.get_or_add(province.owner, [0.0, 0.0])
			owed[0] += shopping.duty - shopping.excise
			owed[1] += shopping.excise
		bread[province] = wanted.get("grain", 0.0)
	if not state.units.is_empty():
		for unit: ArmyUnit in state.units.values():
			if state.countries.has(unit.country) and SupplyMechanic.market_of(state, unit) == market:
				wanted.erase("grain")
				spent[unit.country] = spent.get(unit.country, 0.0) + _fill_baskets(state, market, center, [unit.pop] as Array[Pop], {unit.pop: [SupplyMechanic.market_share(unit), unit.line]}, wanted, {}, dear_cache)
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
		var refund := missing / asked
		for pop: Pop in shopping.goods:
			pop.savings += shopping.goods[pop] * refund
	for country: String in duties:
		for i in 2:
			if duties[country][i] > 0.0001:
				state.countries[country].note_money(["Duty on drink", "Excise"][i], duties[country][i] * (1.0 - missing / maxf(asked, 0.001)))
	for country: String in spent:
		market.note_buyer(country, spent[country])
	var got := FoodMechanic.serve(state, market, bread, rations)
	for eater: Object in got:
		if got[eater] >= 1.0:
			continue
		if eater is ArmyUnit:
			eater.pop.food *= got[eater]
			continue
		for pop: Pop in eater.pops:   ## Their fish they still have, and their game.
			var found := minf(pop.food, TribeMechanic.own_share(eater)) if pop.pop_class == TribeMechanic.CLASS else 0.0
			pop.food = found + (pop.food - found) * (1.0 - (1.0 - eater.fish_eaten) * (1.0 - got[eater]))


static func _serve_fish(state: GameState, market: Market) -> void:
	## People eat fish in place of part of their grain where it is the cheaper food, as far as there is enough
	## for those who buy it for its own sake.
	var rules: Dictionary = state.food_rules.stores
	var wanted := 0.0
	for province in market.provinces:
		var ratio := unit_cost_at(state, market, province, "grain") / maxf(unit_cost_at(state, market, province, "fish"), 0.001)
		province.fish_eaten = rules.fish_most * clampf((ratio - rules.fish_from) / (rules.fish_all - rules.fish_from), 0.0, 1.0)
		wanted += province.fish_eaten * province.population()
	var part := 0.0 if wanted <= 0.0 else minf(1.0, maxf(0.0, market.stock.fish - 1.5 * market.usual_fish) / wanted)
	for province in market.provinces:
		## What people here caught for themselves comes on top.
		var own := FishingMechanic.own_share(state, province)
		province.fish_eaten = minf(state.fishing_rules.most_eaten, province.fish_eaten * part * (1.0 - own) + own)
	market.take("fish", wanted * part)


static func _fill_baskets(state: GameState, market: Market, province: Province, shoppers: Array[Pop], reach: Dictionary, wanted: Dictionary, shopping := {}, dear := {}) -> float:
	## Everyone here buys what their money allows, food first. Adds the goods to wanted and returns their worth at the center.
	## The state pays its part of the food of those it helps.
	## reach: a soldier pop -> share of its food, and of everything else, that it can get.
	## shopping: see _shopping.
	var has_shopping := not shopping.is_empty()
	if has_shopping:
		shopping.paid = 0.0
		shopping.duty = 0.0
		shopping.excise = 0.0
	var tier_costs := {}
	var duty := {}     ## Class -> duty in what it wants of each tier. Soldiers buy free of it.
	var excise := {}   ## The part of that which is an excise.
	var is_civilian := reach.is_empty()
	var country: Country = state.countries.get(province.owner)
	var dry := is_civilian and IntoxicantMechanic.is_dry(state, country)
	var baskets := {}   ## Class -> what it wants of each tier at these prices.
	var held_back := {} ## Class -> what its whole list costs more than that.
	var worth := {}
	var worth_all := 0.0
	var fish := province.fish_eaten if is_civilian else 0.0   ## Soldiers eat bread.
	var home := province if is_civilian and country != null else null   ## Soldiers sit by camp fires.
	var usual_heat := 0.0
	var heat := 0.0
	var heat_price := 0.0
	var heat_swing := 0.0
	var heat_bought := {}   ## Class -> share of its fuel it buys.
	var fuel_price_center: float = market.prices[HeatingMechanic.GOOD]
	if home != null:
		HeatingMechanic.find_gathered(state, home)
		usual_heat = HeatingMechanic.usual(state, home)
		heat = HeatingMechanic.now(state, home)
		heat_price = unit_cost_at(state, market, home, HeatingMechanic.GOOD)
		heat_swing = HeatingMechanic.swing(state, home)
	var comforts := {}   ## "class\tfavourite" -> what a coin for comforts buys here.
	var help := {}   ## Class -> part of the price of its food that the state pays.
	var fish_diff_cost := 0.0
	var fish_diff_worth := 0.0
	if fish > 0.0:
		fish_diff_cost = fish * (unit_cost_at(state, market, province, "fish") - unit_cost_at(state, market, province, "grain"))
		fish_diff_worth = fish * (market.prices.fish - market.prices.grain)
	var wild := TribeMechanic.own_share(province) if is_civilian and country != null else 0.0   ## Share of their food that Tribesmen find themselves.
	var savings_months: float = state.rules.market.savings_months
	var inv_mem: float = 1.0 / state.rules.market.income_memory_months
	var classes_data := state.classes
	var app := market.appetite
	var prices := market.prices
	var duties: Dictionary = duties_at(state, province) if is_civilian else {}
	var shunned: Dictionary = country.boycotts if is_civilian and country != null else {}
	for pop in shoppers:
		var pclass := pop.pop_class
		if not tier_costs.has(pclass):
			var c_baskets: Array = []
			var c_duty: Array[float] = []
			var c_excise: Array[float] = []
			var c_costs: Array[float] = []
			var c_worth: Array[float] = []
			var c_held := 0.0
			for i in 3:
				var raw := basket_of(state, market, pclass, TIERS[i], dry)
				var adj := {}
				var t_cost := 0.0
				var t_duty := 0.0
				var t_excise := 0.0
				var t_worth := 0.0
				var raw_cost := 0.0
				for good: String in raw:
					var base_qty: float = raw[good]
					var qty: float = base_qty * app[good]
					if shunned.has(good):
						qty *= TradePolicyMechanic.boycotted(state, country, good)
					adj[good] = qty
					var uc := unit_cost_at(state, market, province, good)
					var ud := 0.0
					if duties.has(good):
						ud = uc * (duties[good][0] + duties[good][1])
						t_excise += qty * uc * duties[good][1]
					var c_unit := uc + ud
					t_cost += qty * c_unit
					t_duty += qty * ud
					t_worth += qty * prices[good]
					raw_cost += base_qty * c_unit
				c_baskets.append(adj)
				c_duty.append(t_duty)
				c_excise.append(t_excise)
				c_costs.append(t_cost)
				c_worth.append(t_worth)
				c_held += raw_cost - t_cost
			if fish > 0.0:
				c_costs[0] += fish_diff_cost
				c_worth[0] += fish_diff_worth
			baskets[pclass] = c_baskets
			duty[pclass] = c_duty
			excise[pclass] = c_excise
			tier_costs[pclass] = c_costs
			worth[pclass] = c_worth
			held_back[pclass] = c_held
			help[pclass] = FoodMechanic.aid(state, country, province, pclass) * country.aid_paid if is_civilian and country != null else 0.0
		var helped: float = 0.0 if SlaveryMechanic.is_owned(state, pop) else help[pclass]
		var money := pop.income + pop.savings
		var needed := 0.0
		var on_goods := 0.0
		var p_costs: Array = tier_costs[pclass]
		var p_duty: Array = duty[pclass]
		var p_excise: Array = excise[pclass]
		var p_worth: Array = worth[pclass]
		var p_baskets: Array = baskets[pclass]
		var psize := pop.size
		var pop_reach: Variant = null if is_civilian else reach.get(pop)
		var hunts := is_civilian and pclass == TribeMechanic.CLASS
		var found := wild if hunts else 0.0
		for i in 3:
			var cost: float = p_costs[i] * ((1.0 - helped) * (1.0 - found) if i == 0 else 1.0)
			needed += cost
			var share: float = 1.0 if cost <= 0.0 else clampf(money / cost, 0.0, 1.0)
			if pop_reach != null:
				share *= pop_reach[0 if i == 0 else 1]
			money -= share * cost
			if i > 0:
				on_goods += share * cost
				if has_shopping:
					shopping.duty += share * p_duty[i] * psize
					shopping.excise += share * p_excise[i] * psize
			else:
				pop.food = found + (1.0 - found) * share
				if home != null:   ## Fires come right after food.
					if not heat_bought.has(pclass):
						heat_bought[pclass] = HeatingMechanic.bought(state, home, pclass)
					var buys: float = heat_bought[pclass]
					var fire := heat * buys * heat_price
					var lit := 1.0 if fire <= 0.0 else clampf(money / fire, 0.0, 1.0)
					money -= lit * fire
					needed += usual_heat * buys * heat_price
					pop.warmth = 1.0 - buys * (1.0 - lit)
					var burned := heat * buys * lit * psize
					var usual_burned := usual_heat * buys * lit * psize
					worth_all += burned * fuel_price_center
					wanted[HeatingMechanic.GOOD] = wanted.get(HeatingMechanic.GOOD, 0.0) + burned
					market.hearths_now += burned
					market.hearths += usual_burned
					market.hearths_swing += usual_burned * heat_swing
				if helped > 0.0:
					country.food_aid += share * p_costs[0] * (1.0 - found) * helped * psize
			worth_all += share * p_worth[i] * psize * (1.0 - found if i == 0 else 1.0)
			var basket: Dictionary = p_baskets[i]
			var scale := share * psize * (1.0 - found if i == 0 else 1.0)
			for good: String in basket:
				wanted[good] = wanted.get(good, 0.0) + basket[good] * scale * (1.0 - fish if i == 0 and good == "grain" else 1.0)
		var favourite := favourite_of(state, pop.culture)
		if is_civilian:
			var coins := money_for_comforts(state, pop, needed, money)
			if coins > 0.0:
				var kind := pclass + "\t" + favourite
				if not comforts.has(kind):
					comforts[kind] = comforts_for_a_coin(state, province, pclass, favourite)
				var buys: Dictionary = comforts[kind]
				var cp := coins * psize
				for good: String in buys.goods:
					wanted[good] = wanted.get(good, 0.0) + buys.goods[good] * cp
				worth_all += buys.worth * cp
				money -= buys.spent * coins
				if has_shopping:
					shopping.duty += buys.duty * cp
					shopping.excise += buys.excise * cp
				on_goods += buys.spent * coins
		if has_shopping:
			shopping.goods[pop] = on_goods
			shopping.paid += maxf(0.0, pop.income + pop.savings - money) * psize
		pop.savings = min(money, needed * savings_months)
		pop.usual_income = lerpf(pop.usual_income, pop.income, inv_mem)
		if hunts:   ## Most of what they live on is never bought.
			pop.living_standard = TribeMechanic.living(state, province, pop, needed + p_costs[0] * (1.0 - helped) * found)
			continue
		needed += held_back[pclass]   ## A life is measured by the whole list, however much of it people go without.
		var measure: String = classes_data[pclass].get("measured_by", pclass)
		if measure != pclass:   ## Compared at normal prices, or their life would seem to change whenever bread does.
			needed *= ExpectationMechanic.list_cost(state, measure) / ExpectationMechanic.list_cost(state, pclass)
		var taste := measure + "\t" + favourite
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
