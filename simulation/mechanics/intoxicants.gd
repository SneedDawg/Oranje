class_name IntoxicantMechanic
extends RefCounted
## People need intoxicants and do not mind much which: beer, wine, spirits or tobacco. Habits and prices decide the mix.
## In classes.json the need is one entry, counted in coins at usual prices. baskets() turns it into goods for a market.
## Also the Drink law, its duty, and stopping the stills in a famine. Habits and numbers are in data/intoxicants.json.

const NEED := "intoxicants"


static func rules(state: GameState) -> Dictionary:
	return state.intoxicant_rules.rules


# --- Habits ---

static func about(state: GameState, culture: String) -> Dictionary:
	## The entry of a people. Mixed families take after a parent.
	var peoples: Dictionary = state.intoxicant_rules.peoples
	if peoples.has(culture):
		return peoples[culture]
	var parents: Array = state.cultures[culture].get("parents", [])
	return about(state, parents[0]) if not parents.is_empty() else {}


static func habits(state: GameState, culture: String, pop_class: String) -> Dictionary:
	## Good -> share of the money that goes to it by habit.
	var own := {}
	var entry := about(state, culture)
	for good: String in rules(state).goods:
		own[good] = float(entry.get(good, 0.0)) if not entry.is_empty() else 1.0 / rules(state).goods.size()
	if not pop_class in rules(state).upper:
		return own
	var result := {}
	for good: String in own:
		result[good] = own[good] * rules(state).upper_habits.own + rules(state).upper_habits.get(good, 0.0)
	return result


static func name_for(state: GameState, culture: String, good: String) -> String:
	## What a people calls it.
	return about(state, culture).get("names", {}).get(good, state.goods[good].name.to_lower())


static func home_beer(state: GameState, pop: Pop) -> float:
	## How much a farm family brews, next to what classes.json says.
	return about(state, pop.culture).get("beer", 0.0) / rules(state).home_beer


# --- The mix ---

static func mix(state: GameState, market: Market, usual: Dictionary, dry: bool) -> Dictionary:
	## Good -> share of the money. Most goes by habit, the rest to whatever is cheap next to its usual price.
	var cheap := {}
	var all := 0.0
	for good: String in usual:
		cheap[good] = pow(state.goods[good].base_price / market.prices[good], rules(state).cheapness)
		all += cheap[good]
	var result := {}
	var sum := 0.0
	for good: String in usual:
		result[good] = lerpf(cheap[good] / all, usual[good], rules(state).habits)
		if dry and good in rules(state).drinks:
			result[good] *= rules(state).smuggled_and_brewed
		sum += result[good]
	for good: String in result:
		result[good] /= sum
	return result


static func find_mixes(state: GameState, market: Market) -> void:
	## What each class in this market drinks and smokes at the prices of this month. Everyone there counts by numbers.
	var people := {}   ## [class, dry] -> culture -> people
	for province: Province in market.provinces:
		var dry := is_dry(state, state.countries.get(province.owner))
		for pop in province.pops:
			var those: Dictionary = people.get_or_add([pop.pop_class, dry], {})
			those[pop.culture] = those.get(pop.culture, 0.0) + pop.size
	market.mixes = {}
	for pop_class: String in state.classes:
		for dry: bool in [false, true]:
			var those: Dictionary = people.get([pop_class, dry], {})
			var usual := {}
			var all := 0.0
			for culture: String in those:
				var theirs := habits(state, culture, pop_class)
				all += those[culture]
				for good: String in theirs:
					usual[good] = usual.get(good, 0.0) + theirs[good] * those[culture]
			for good: String in rules(state).goods:
				usual[good] = usual[good] / all if all > 0.0 else 1.0 / rules(state).goods.size()
			market.mixes[mix_key(pop_class, dry)] = mix(state, market, usual, dry)


static func mix_key(pop_class: String, dry: bool) -> String:
	return pop_class + (" dry" if dry else "")


static func mix_of(state: GameState, market: Market, pop_class: String, dry: bool) -> Dictionary:
	if market.mixes.is_empty():
		find_mixes(state, market)
	return market.mixes[mix_key(pop_class, dry)]


static func in_goods(state: GameState, market: Market, pop_class: String, basket: Dictionary, dry := false) -> Dictionary:
	## A basket of classes.json with goods in place of the need.
	if not basket.has(NEED):
		return basket
	var result := basket.duplicate()
	result.erase(NEED)
	var shares := mix_of(state, market, pop_class, dry)
	for good: String in shares:
		result[good] = result.get(good, 0.0) + basket[NEED] * shares[good] / state.goods[good].base_price
	return result


static func share_among(state: GameState, market: Market, pop_class: String, comforts: Dictionary, dry := false) -> Dictionary:
	## The same for shares of money, such as those of the comforts.
	if not comforts.has(NEED):
		return comforts
	var result := comforts.duplicate()
	result.erase(NEED)
	var shares := mix_of(state, market, pop_class, dry)
	for good: String in shares:
		result[good] = result.get(good, 0.0) + comforts[NEED] * shares[good]
	return result


static func usual_cost(state: GameState, basket: Dictionary) -> float:
	## A basket of classes.json at usual prices.
	var total := 0.0
	for what: String in basket:
		total += basket[what] * (1.0 if what == NEED else state.goods[what].base_price)
	return total


# --- The Drink law ---

static func is_dry(state: GameState, country: Country) -> bool:
	return country != null and state.laws.drink[country.drink_law].get("dry", false)


static func duty(state: GameState, province: Province) -> float:
	## Part of the price of drink that the state adds here. Where its control is weak, less is collected.
	var country: Country = state.countries.get(province.owner)
	return 0.0 if country == null else state.laws.drink[country.drink_law].duty * province.control


static func duty_on(state: GameState, province: Province, basket: Dictionary) -> float:
	## What the drink duty and any excise add to the cost of a basket.
	var rates := MarketMechanic.duties_at(state, province)
	var total := 0.0
	for good: String in rates:
		if basket.has(good):
			total += (rates[good][0] + rates[good][1]) * MarketMechanic.cost_at(state, province, {good: basket[good]})
	return total


static func law_lines(state: GameState, country: Country, setting: String) -> PackedStringArray:
	## What a setting would change, for the Laws tab.
	var law: Dictionary = state.laws.drink[setting]
	var lines := PackedStringArray()
	if law.duty > 0.0:
		lines.append("Price of drink +%d%% where your control is full." % roundi(law.duty * 100.0))
		if country.drink_law == setting:
			lines.append("The duty brought in %s coins last month." % String.num(maxf(country.books().get("Duty on drink", 0.0), 0.0), 0))
	if law.get("dry", false):
		var at_work := 0.0
		for province in country.provinces:
			for pop in province.pops:
				if pop.job != "" and is_drink_works(state, state.jobs[pop.job]):
					at_work += pop.size
		lines.append("Drink that people buy %d%%." % roundi((rules(state).smuggled_and_brewed - 1.0) * 100.0))
		if at_work > 0.0:
			lines.append("%d people in breweries and distilleries lose their work." % roundi(at_work))
	return lines


# --- Stopping the works ---

static func is_drink_works(state: GameState, entry: Dictionary) -> bool:
	return entry.building == "works" and entry.makes in rules(state).drinks


static func stills_stopped(state: GameState, country: Country) -> bool:
	return PoliticsMechanic.months(state) < country.stills_until


static func is_shut(state: GameState, country: Country, entry: Dictionary) -> bool:
	## Whether the law or an order of the state keeps these works from running.
	if entry.get("building", "") != "works" or not entry.makes in rules(state).drinks:
		return false
	return is_dry(state, country) or entry.makes == "spirits" and entry.uses.has("grain") and stills_stopped(state, country)


static func stop_stills(state: GameState, country: Country) -> void:
	country.stills_until = PoliticsMechanic.months(state) + months_to_harvest(state)


static func months_to_harvest(state: GameState) -> int:
	return maxi(1, state.calendar.months_until(int(state.rules.harvest.month)))


static func grain_distillers(state: GameState, country: Country) -> float:
	var people := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if pop.job != "" and state.jobs[pop.job].makes == "spirits" and state.jobs[pop.job].uses.has("grain"):
				people += pop.size
	return people


static func worst_hunger(state: GameState, country: Country) -> float:
	## Part of their food that people lack in the hungriest area of a nation.
	var lacks := {}
	var people := {}
	for province in country.provinces:
		for pop in province.pops:
			lacks[province.area] = lacks.get(province.area, 0.0) + (1.0 - pop.food) * pop.size
			people[province.area] = people.get(province.area, 0.0) + pop.size
	var worst := 0.0
	for area: String in lacks:
		worst = maxf(worst, lacks[area] / maxf(people[area], 1.0))
	return worst


static func militancy(state: GameState, country: Country, pop: Pop) -> Dictionary:
	## Cause -> points.
	if not stills_stopped(state, country):
		return {}
	var points: float = rules(state).stills_anger.get(pop.pop_class, 0.0)
	return {"The stills are stopped": points} if points > 0.0 else {}


static func stop_lines(state: GameState, country: Country) -> PackedStringArray:
	var people := grain_distillers(state, country)
	var lines := PackedStringArray(["%d distillers lose their work for %d months." % [roundi(people), months_to_harvest(state)]])
	lines.append("About %d more grain a month for bread." % roundi(people * state.jobs.grain_distillery.uses.grain))
	for pop_class: String in rules(state).stills_anger:
		lines.append("Militancy of %s %+.1f until then." % [state.classes[pop_class].name.to_lower(), rules(state).stills_anger[pop_class]])
	return lines
