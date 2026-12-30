class_name FoodMechanic
extends RefCounted
## Every province has its own store of grain, and people eat from that first. The harvest fills it. What is missing comes from
## other stores in the same area, and then from the market center. People go hungry when the store is empty and too little
## can reach them or be paid for. The state can keep grain in one granary for each area, and pay part of the price of food.
##
## Nobody pays for grain when it goes into a store. Whoever eats it pays: the farmers of the province for what grew there
## (Province.store_own), and all who sold grain to the market for the rest.


# --- What there is ---

static func eats(state: GameState, province: Province) -> float:
	## Grain its people need in a month, after the fish they eat and what Tribesmen hunt.
	return maxf(0.0, province.population() - province.wild_fed) * (1.0 - province.fish_eaten)


static func months_stored(state: GameState, province: Province) -> float:
	var needed := eats(state, province)
	return province.store / needed + months_in_granary(state, province) if needed > 0.0 else 0.0


static func lowest(state: GameState, province: Province) -> float:
	## The fewest months of food its store held in the past year. A place that has just joined a nation counts as usual.
	var least: float = INF
	for months in province.stored_lately:
		least = minf(least, months)
	return least if province.stored_lately.size() > 0 else float(state.food_rules.growth.usual_months)


static func keeps_for(state: GameState, province: Province) -> float:
	## Months a barn holds beyond the next harvest. When grain is expensive farmers sell what they can.
	var dear := MarketMechanic.dearness(state, state.market_at(province))
	return state.food_rules.stores.barn_months * clampf(2.0 - dear, 0.0, 1.0)


static func state_grain_of(country: Country) -> float:
	var total := 0.0
	for province in country.provinces:
		total += province.state_grain
	return total


static func in_stores(market: Market) -> float:
	var total := 0.0
	for province in market.provinces:
		total += province.store
	return total


static func is_cut_off(state: GameState, province: Province) -> bool:
	## Whether nothing can be brought in: the enemy is here, or a blockade shuts the coast its goods come through.
	if province.siege_by != "" or province.occupier != "":
		return true
	if state.blockades.is_empty() or not state.markets.has(province.market):
		return false
	var landed: String = state.markets[province.market].landed[province.number]
	return landed != "" and NavyMechanic.is_blockaded(state, province.owner, Seas.port(state, landed))


static func months_to_harvest(state: GameState) -> int:
	## Months people still have to eat from this harvest, after the present one.
	return posmod(state.calendar.months_until(int(state.rules.harvest.month)) - 1, 12)


# --- Filling and emptying ---

static func take(state: GameState, province: Province, amount: float, paid := true) -> float:
	## Takes grain out of the store of a province and pays the people who brought it there. Returns what there was.
	var got := minf(amount, province.store)
	if got <= 0.0:
		return 0.0
	var own := got * province.store_own / province.store
	province.store -= got
	province.store_own = maxf(0.0, province.store_own - own)
	if paid:
		var market := state.market_at(province)
		province.bread_sales += own * market.prices.grain
		market.grain_revenue += (got - own) * market.prices.grain
	return got


static func put(province: Province, amount: float, own := false) -> void:
	province.store += amount
	if own:
		province.store_own += amount


static func bring_in(state: GameState, market: Market, amounts: Dictionary) -> void:
	## Shares out the harvest: first the barns of each province, then the other provinces of its area, then the market.
	## amounts: province -> grain.
	var rules: Dictionary = state.food_rules.stores
	var sold := {}      ## Province -> grain that leaves it.
	var room := {}      ## Province -> what its barns could still hold.
	var by_area := {}   ## Area -> [spare grain, room].
	var total := 0.0
	for province in market.provinces:
		var amount: float = amounts[province]
		var months: float = 12.0 + rules.barn_months
		var full: float = eats(state, province) * months * (1.0 + 0.5 * months * rules.lost_monthly)   ## Some of it spoils on the way.
		var kept := clampf(full - province.store, 0.0, amount)
		put(province, kept, true)
		sold[province] = amount - kept
		room[province] = maxf(0.0, full - province.store)
		province.bread_grown = kept
		var area: Array = by_area.get_or_add(province.area, [0.0, 0.0])
		area[0] += sold[province]
		area[1] += room[province]
		total += amount
	var all_sold := 0.0
	for province in market.provinces:
		var area: Array = by_area[province.area]
		var given: float = room[province] * minf(1.0, area[0] / maxf(area[1], 0.001))
		put(province, given)
		market.stock.grain += sold[province] * (1.0 - minf(1.0, area[1] / maxf(area[0], 0.001)))
		province.bread_grown = clampf((province.bread_grown + given) / maxf(eats(state, province) * 12.0, 1.0), 0.0, 1.0)
		province.grain_sent = sold[province] / maxf(amounts[province], 1.0)
		all_sold += sold[province]
	for province in market.provinces:   ## If nobody sold any, grain that merchants bring later still has to belong to someone.
		province.harvest_share = sold[province] / all_sold if all_sold > 1.0 else amounts[province] / maxf(total, 1.0)
	market.made.grain += total


static func serve(state: GameState, market: Market, wanted: Dictionary, soldiers: Dictionary) -> Dictionary:
	## People and soldiers eat. wanted: province -> grain its people pay for. soldiers: unit -> the same.
	## Returns province or unit -> the share of it they got.
	var got := {}
	var missing := {}
	var short := 0.0
	var all := 0.0
	for province: Province in wanted:
		got[province] = take(state, province, wanted[province])
		all += wanted[province]
	for province: Province in wanted:   ## Only after everyone has eaten of their own.
		if wanted[province] - got[province] > 0.01:
			got[province] += _from_area(state, province, wanted[province] - got[province])
			if wanted[province] - got[province] > 0.01 and opens(state, province):
				got[province] += _from_granary(state, province, wanted[province] - got[province], true)
			if wanted[province] - got[province] > 0.01:
				missing[province] = 0.0 if is_cut_off(state, province) else wanted[province] - got[province]
				short += missing[province]
	for unit: ArmyUnit in soldiers:
		all += soldiers[unit]
		short += soldiers[unit]
	var part := minf(1.0, market.stock.grain / maxf(short, 0.001))
	for province: Province in missing:
		got[province] += missing[province] * part
		province.arrived += missing[province] * part
		if wanted[province] - got[province] > 0.01:   ## The market has no more.
			got[province] += _from_granary(state, province, wanted[province] - got[province], true)
	var eaten_here := short * part
	market.stock.grain -= eaten_here
	market.grain_revenue += eaten_here * market.prices.grain
	for unit: ArmyUnit in soldiers:
		got[unit] = soldiers[unit] * part
		var place: Province = state.provinces[unit.province()]
		if part < 1.0 and place.owner == unit.country and not unit.at_sea:   ## The people where they stand share with them.
			got[unit] += take(state, place, soldiers[unit] - got[unit])
			if soldiers[unit] - got[unit] > 0.01:
				got[unit] += _from_granary(state, place, soldiers[unit] - got[unit], true)
	market.demand.grain += all
	for eater: Object in got:
		market.sold.grain += got[eater]
		var asked: float = wanted[eater] if eater is Province else soldiers[eater]
		got[eater] = clampf(got[eater] / asked, 0.0, 1.0) if asked > 0.0 else 1.0
	return got


static func _from_area(state: GameState, province: Province, amount: float) -> float:
	## Neighbours in the same area and nation sell what they will not need before the harvest.
	if province.area == "" or province.siege_by != "" or province.occupier != "":
		return 0.0
	var left := months_to_harvest(state)
	var got := 0.0
	for id: String in state.area_provinces[province.area]:
		var other: Province = state.provinces[id]
		if other == province or other.owner != province.owner or other.siege_by != "" or other.occupier != "":
			continue
		got += take(state, other, minf(amount - got, maxf(0.0, other.store - eats(state, other) * left)))
		if amount - got <= 0.01:
			break
	return got


static func run(state: GameState) -> void:
	## At the end of the month: stores spoil, barns sell what they can spare, and towns buy.
	for market: Market in state.markets.values():
		_restock(state, market)
	for country: Country in state.countries.values():
		_feed_the_hungry(state, country)
		_keep_granaries(state, country)
	for province: Province in state.provinces.values():
		if province.owner == "":
			if not province.stored_lately.is_empty():
				province.stored_lately = PackedFloat32Array()
			continue
		province.stored_lately.append(months_stored(state, province))
		if province.stored_lately.size() > 12:
			province.stored_lately.remove_at(0)
	_warn(state)
	for province: Province in state.provinces.values():
		province.arrived = 0.0
		province.grain_given = 0.0


static func _restock(state: GameState, market: Market) -> void:
	var town: float = state.food_rules.stores.town_months
	var left := months_to_harvest(state)
	var wanted := {}
	var all := 0.0
	for province in market.provinces:
		var keep: float = 1.0 - state.food_rules.stores.lost_monthly
		province.store *= keep
		province.store_own *= keep
		province.state_grain *= 1.0 - state.public_works.granaries[province.granary].lost_monthly
		if is_cut_off(state, province):
			continue
		var each := eats(state, province)
		var least: float = each * town
		var most := maxf(least, each * (left + keeps_for(state, province)) * (1.0 + 0.5 * left * (1.0 - keep)))
		if province.store > most * 1.02 + 1.0:
			_sell(market, province, province.store - most)
		elif province.store < least:
			wanted[province] = least - province.store
			all += wanted[province]
	var part := minf(1.0, market.stock.grain / maxf(all, 0.001))
	for province: Province in wanted:
		put(province, wanted[province] * part)
		province.arrived += wanted[province] * part
	market.stock.grain -= all * part


static func _sell(market: Market, province: Province, amount: float) -> void:
	## Takes grain from a barn to the center.
	var own := amount * province.store_own / province.store
	province.store -= amount
	province.store_own = maxf(0.0, province.store_own - own)
	market.stock.grain += amount
	MarketAreaMechanic.add_harvest(market, province, own)


# --- The granaries of the state ---

static func granaries_for(state: GameState, province: Province) -> Array[Province]:
	## Where the state keeps grain for this province, its own first. A besieged place is alone with what it holds.
	var result: Array[Province] = []
	if province.owner == "" or province.occupier != "":
		return result
	if province.granary > 0:
		result.append(province)
	if province.siege_by != "":
		return result
	for id: String in state.area_provinces.get(province.area, []):
		var other: Province = state.provinces[id]
		if other != province and other.owner == province.owner and other.granary > 0 and other.siege_by == "" and other.occupier == "":
			result.append(other)
	return result


static func fed_by(state: GameState, place: Province) -> float:
	## Grain that everyone who eats from this granary needs in a month.
	if place.siege_by != "" or place.occupier != "":
		return eats(state, place)
	var total := 0.0
	for id: String in state.area_provinces.get(place.area, []):
		var other: Province = state.provinces[id]
		if other.owner == place.owner and other.siege_by == "" and other.occupier == "":
			total += eats(state, other)
	return total


static func months_in_granary(state: GameState, province: Province) -> float:
	## Months for which the state's grain would feed the province and all others that share it.
	var months := 0.0
	for place in granaries_for(state, province):
		var needed := fed_by(state, place)
		if needed > 0.0:
			months += place.state_grain / needed
	return months


static func holds(state: GameState, place: Province, level := -1) -> float:
	## Grain in it when it is full.
	return fed_by(state, place) * state.public_works.granaries[place.granary if level < 0 else level].months


static func problem_with_granary(state: GameState, country: Country, province: Province) -> String:
	if province.granary + 1 >= state.public_works.granaries.size():
		return "The granary of %s cannot get any larger." % province.name
	return StateWorksMechanic.problem_with_area(state, country, province, "granary")


static func _from_granary(state: GameState, province: Province, amount: float, sold: bool) -> float:
	## Hands out grain of the state. Sold, the treasury is paid the price at the market.
	var got := 0.0
	for place in granaries_for(state, province):
		var part := minf(amount - got, place.state_grain)
		if part <= 0.0:
			continue
		place.state_grain -= part
		place.grain_given += part
		got += part
	if sold and got > 0.0:
		var coins: float = got * state.market_at(province).prices.grain
		state.countries[province.owner].note_money("Granary sales", coins)
	return got


static func opens(state: GameState, province: Province) -> bool:
	## Whether grain is expensive enough for the granaries to sell before the market does.
	return MarketMechanic.dearness(state, state.market_at(province)) >= state.food_rules.stores.state_sells_above


static func _keep_granaries(state: GameState, country: Country) -> void:
	## They tell of what they gave, and buy again while grain is cheap: a small part each month, of what the market can spare.
	var rules: Dictionary = state.food_rules.stores
	var spare := {}   ## Market center -> grain.
	var spare_coins := maxf(0.0, country.treasury - rules.state_keeps_months * GovernmentMechanic.administration(state, country))
	for place in country.provinces:
		if place.granary == 0:
			if place.state_grain > 0.0:   ## A ruined granary, or a save from when the state kept grain everywhere.
				put(place, place.state_grain)
				place.state_grain = 0.0
			continue
		_tell(state, country, place)
		if place.grain_given > 0.0 or not state.markets.has(place.market) or is_cut_off(state, place):
			continue
		var market: Market = state.markets[place.market]
		if MarketMechanic.dearness(state, market) > rules.state_buys_below:
			continue
		if not spare.has(place.market):
			spare[place.market] = maxf(0.0, minf(market.stock.grain, market.stock.grain + in_stores(market) - MarketMechanic.grain_needed_until_harvest(state, market)))
		var full := holds(state, place)
		var price := MarketMechanic.cost_at(state, place, {"grain": 1.0})
		var amount := minf(minf(full - place.state_grain, full / rules.state_fills_months), minf(spare[place.market], spare_coins / price))
		if amount <= 0.0:
			continue
		spare[place.market] -= amount
		spare_coins -= amount * price
		market.stock.grain -= amount
		market.grain_revenue += amount * market.prices.grain
		market.note_buyer(country.id, amount * market.prices.grain)
		place.state_grain += amount
		country.note_money("Granary", -amount * price)


static func _tell(state: GameState, country: Country, place: Province) -> void:
	## News on the first month it gives a good part of what its people eat, and when it runs empty.
	var needed := fed_by(state, place)
	if place.grain_given < needed * 0.02:
		place.granary_quiet += 1
		return
	if place.granary_quiet >= 12:
		state.log_event(country.id, "The granary of %s has opened. It fed %d people this month, and holds food for the whole area for %.1f more months." % [
			place.name, roundi(place.grain_given), place.state_grain / maxf(needed, 1.0)], "food", place.id)
	elif place.state_grain < needed * 0.05 and place.granary_quiet >= 0:
		state.log_event(country.id, "The granary of %s is empty." % place.name, "food", place.id)
		place.granary_quiet = -12
		return
	place.granary_quiet = mini(place.granary_quiet, 0)


static func _feed_the_hungry(state: GameState, country: Country) -> void:
	## Free bread for those who could not pay, if the state granaries are open to them.
	if not country.granary_open:
		return
	for province in country.provinces:
		var missing := 0.0
		for pop in province.pops:
			missing += (1.0 - pop.food) * pop.size
		if missing <= 0.01:
			continue
		var share := _from_granary(state, province, missing, false) / missing
		for pop in province.pops:
			pop.food += (1.0 - pop.food) * share


# --- Paying for food ---

static func bread_price(state: GameState, province: Province) -> float:
	## What grain costs here next to its usual price.
	return MarketMechanic.cost_at(state, province, {"grain": 1.0}) / state.goods.grain.base_price


static func aid(state: GameState, country: Country, province: Province, pop_class: String, level := "") -> float:
	## The part of the price of food the state means to pay for this class here. level: another than the present one.
	var entry: Dictionary = state.food_rules.subsidies[country.food_subsidy if level == "" else level]
	if entry.share <= 0.0 or not pop_class in entry.classes or bread_price(state, province) < entry.above:
		return 0.0
	return entry.share


static func subsidy_cost(state: GameState, country: Country, level: String) -> float:
	## Coins a month at today's prices, if everyone who can have it eats well.
	var total := 0.0
	if state.food_rules.subsidies[level].share <= 0.0:
		return total
	for province in country.provinces:
		var price := MarketMechanic.food_cost(state, province)
		var shares := {}
		for pop in province.pops:
			if SlaveryMechanic.is_owned(state, pop):
				continue
			if not shares.has(pop.pop_class):
				shares[pop.pop_class] = aid(state, country, province, pop.pop_class, level)
			total += shares[pop.pop_class] * pop.size * price
	return total


static func begin_aid(state: GameState) -> void:
	## Before the market opens: how much of its promise each state can keep this month.
	for country: Country in state.countries.values():
		country.food_aid = 0.0
		var cost := subsidy_cost(state, country, country.food_subsidy)
		country.aid_paid = 1.0 if cost <= 0.0 else clampf(country.treasury / cost, 0.0, 1.0)


static func pay_aid(state: GameState) -> void:
	for country: Country in state.countries.values():
		if country.food_aid > 0.0:
			country.note_money("Food subsidy", -country.food_aid)


static func change_subsidy(state: GameState, country: Country, level: String) -> void:
	var before: Dictionary = state.food_rules.subsidies[country.food_subsidy]
	var after: Dictionary = state.food_rules.subsidies[level]
	country.food_subsidy = level
	var losses := {}   ## Class -> part of the price it lost.
	for pop_class: String in before.classes:
		var lost_share: float = _worth(before) - (_worth(after) if pop_class in after.classes else 0.0)
		if lost_share > 0.0:
			losses[pop_class] = lost_share
	if not losses.is_empty():
		country.aid_cut = {"month": PoliticsMechanic.months(state), "losses": losses}
	elif country.aid_cut.has("losses"):   ## Those who have it back forgive.
		for pop_class: String in after.classes:
			country.aid_cut.losses.erase(pop_class)


static func _worth(entry: Dictionary) -> float:
	## Help that comes only in bad times is missed less.
	return entry.share * (0.5 if entry.above > 0.0 else 1.0)


static func militancy(state: GameState, country: Country, pop: Pop) -> Dictionary:
	var rules: Dictionary = state.food_rules.cut
	var result := {}
	if country.aid_cut.has("losses"):
		var left: float = 1.0 - float(PoliticsMechanic.months(state) - int(country.aid_cut.month)) / rules.months
		var points: float = country.aid_cut.losses.get(pop.pop_class, 0.0) * rules.anger * left
		if points > 0.0:
			result["Food subsidy was cut"] = points
	if country.aid_paid < 0.99:
		var promised := aid(state, country, state.provinces[pop.province], pop.pop_class)
		if promised > 0.0:
			result["Food subsidy is not paid"] = promised * (1.0 - country.aid_paid) * rules.anger
	return result


static func aid_is_wanted(state: GameState, country: Country) -> bool:
	## Whether people would ask for relief: there is no subsidy, and grain is expensive or somebody goes hungry.
	if country.food_subsidy != "none" or country.provinces.is_empty():
		return false
	var relief: Dictionary = state.food_rules.subsidies.relief
	return MarketMechanic.dearness(state, state.home_market(country)) >= relief.above


# --- What it does to people ---

static func births_change(state: GameState, province: Province) -> float:
	## Added to the births of a year because of what the store held at its lowest.
	var rules: Dictionary = state.food_rules.growth
	return rules.births_change * clampf((lowest(state, province) - rules.usual_months) / (rules.full_months - rules.usual_months), -1.0, 1.0)


static func births_left(state: GameState, pop: Pop) -> float:
	## The share of births that hunger leaves.
	return maxf(0.0, 1.0 - state.food_rules.growth.births_lost_to_hunger * (1.0 - pop.food))


static func draws(state: GameState, province: Province) -> float:
	## The share of the usual newcomers who dare to come.
	var rules: Dictionary = state.food_rules.growth
	return rules.newcomers_when_short if province.stored_lately.size() > 0 and province.stored_lately[-1] < rules.short_months else 1.0


static func text(state: GameState, province: Province) -> String:
	var fish := ""
	if province.fish_eaten >= 0.005:
		fish = " Fish is %d%% of what people eat." % roundi(province.fish_eaten * 100.0)
	var own := province.store / maxf(eats(state, province), 1.0)
	var line := "Food: it grows %d%% of its grain. Store: %.1f months" % [roundi(province.bread_grown * 100.0), own]
	var granary := months_in_granary(state, province)
	if granary >= 0.05:
		line += ", and %.1f months in the state granary of the area" % granary
	line += ". Grain costs %d%% of its usual price.%s" % [roundi(bread_price(state, province) * 100.0), fish]
	if is_cut_off(state, province):
		line += "\nNo food can be brought in while %s." % ("the enemy is here" if province.siege_by != "" or province.occupier != "" else "its coast is blockaded")
	return line


# --- Warnings ---

static func _warn(state: GameState) -> void:
	## Tells the player when an area that lives on brought grain is running out.
	if state.player == "" or not state.countries.has(state.player):
		return
	var rules: Dictionary = state.food_rules.warning
	var country: Country = state.countries[state.player]
	var areas := {}   ## Area -> [stored, needed in a month, arrived, missing from its own harvest].
	for province in country.provinces:
		var sums: Array = areas.get_or_add(province.area, [0.0, 0.0, 0.0, 0.0])
		var needed := eats(state, province)
		sums[0] += province.store + province.state_grain
		sums[1] += needed
		sums[2] += province.arrived
		sums[3] += needed * (1.0 - province.bread_grown)
	var now := PoliticsMechanic.months(state)
	country.food_short = {}
	for area: String in areas:
		var sums: Array = areas[area]
		if sums[1] <= 0.0 or sums[3] < 0.05 * sums[1] or sums[0] >= sums[1] * rules.months * 0.95 or sums[2] >= sums[3] * rules.arrives:
			continue
		var place := ""
		for province in country.provinces:
			if province.area == area and (place == "" or province.population() > state.provinces[place].population()):
				place = province.id
		country.food_short[area] = {"months": sums[0] / sums[1], "province": place}
		if now < country.food_warnings.get(area, -100000) + rules.again_after_months:
			continue
		country.food_warnings[area] = now
		state.log_event(country.id, "%s cannot feed itself, and little grain arrives. Its stores will last %.1f months." % [state.areas[area].name, sums[0] / sums[1]], "food", place)
