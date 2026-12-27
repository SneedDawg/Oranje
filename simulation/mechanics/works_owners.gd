class_name WorksOwnerMechanic
extends RefCounted
## Who owns the works. Whoever pays for a level or a better method holds a stake in that trade of that province, as large
## as their part of all the coins paid, and gets that part of the owners' share of its earnings every month.
## A payer is "state", a class, or "abroad verhaven" for the merchants of another nation.
## The record is Province.trades, described in MethodMechanic. The law is "works" in laws.json, the numbers are under
## "owners" in methods.json. A level is 100 places.

const STATE := "state"
const ABROAD := "abroad "


static func rules(state: GameState) -> Dictionary:
	return state.method_rules.owners


static func home_of(payer: String) -> String:
	## The nation of a foreign payer, or "".
	return payer.trim_prefix(ABROAD) if payer.begins_with(ABROAD) else ""


static func has_owners(state: GameState, site: String) -> bool:
	## Whether a building belongs to whoever paid for it, and not to the land.
	return state.jobs[site].building in ["works", "mine"] and not state.jobs[site].has("shares")


static func pays_for(state: GameState, payer: String, site: String) -> bool:
	## What kinds of building this payer puts money into.
	var kinds: Array = rules(state).pays_for.get(payer if home_of(payer) == "" else "merchants", ["works"])
	return site in kinds or state.jobs[site].building in kinds


static func name_of(state: GameState, payer: String) -> String:
	if payer == STATE:
		return "the state"
	var home := home_of(payer)
	return EstateMechanic.name_of(state, payer) if home == "" else "merchants of %s" % state.countries[home].map_name


# --- The record ---

static func trade_of(state: GameState, province: Province, site: String) -> Dictionary:
	## Its record, made if there is none. usual: what owners received a month over about three years.
	return province.trades.get_or_add(site, {"method": MethodMechanic.first_method(state, site), "owned": {}, "idle": 0, "supplied": 1.0, "costs": 0.0, "earned": 0.0, "received": 0.0, "usual": 0.0})


static func fill_in(state: GameState, province: Province) -> void:
	## Gives owners to works that have none: at the start, in older saves, and wherever places appeared by themselves.
	if province.owner == "":
		return
	for site: String in province.slots:
		if not has_owners(state, site) or province.slots[site] <= 0 or province.trades.get(site, {}).has("usual"):
			continue
		var trade := trade_of(state, province, site)
		trade.usual = trade.received
		var level: int = province.slots[site]
		if MineMechanic.is_mine(state, site):   ## They belonged to the land, so its owners share them.
			for owner: String in province.owners:
				note_payment(state, province, site, "farmers" if owner == "kept" else owner, province.owners[owner] * MineMechanic.worth_built(state, province, site))
			continue
		var likely := ["artisans", "merchants"] if level <= rules(state).small_level else ["merchants", "artisans"]
		var payer := STATE
		for pop_class: String in likely:
			if province.people_in(pop_class) > 0.0 and not state.jobs[site].get("state_only", false):
				payer = pop_class
				break
		note_payment(state, province, site, payer, state.rules.building.works_cost * level)


static func note_payment(state: GameState, province: Province, site: String, payer: String, coins: float) -> void:
	## Until it shows what it earns, a works is worth what was paid for it.
	if coins <= 0.0 or not has_owners(state, site):
		return
	var trade := trade_of(state, province, site)
	trade.owned[payer] = trade.owned.get(payer, 0.0) + coins
	trade.usual = trade.get("usual", 0.0) + coins / (rules(state).price_years * 12.0)


static func lose_levels(province: Province, site: String, count: int) -> void:
	## Every owner loses alike.
	var before: int = province.slots[site]
	province.slots[site] = maxi(0, before - count)
	if province.trades.has(site):
		for payer: String in province.trades[site].owned:
			province.trades[site].owned[payer] *= float(province.slots[site]) / before


static func stakes(province: Province, site: String) -> Dictionary:
	## Payer -> 0 to 1, largest first.
	var owned: Dictionary = province.trades.get(site, {}).get("owned", {})
	var all := 0.0
	for payer: String in owned:
		all += owned[payer]
	var names := owned.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return owned[a] > owned[b])
	var result := {}
	for payer: String in names:
		if owned[payer] > 0.0:
			result[payer] = owned[payer] / all
	return result


static func tidy(state: GameState, province: Province) -> void:
	## Merchants whose nation now rules the province are at home there. What a fallen nation's merchants held goes to the state.
	for site: String in province.trades:
		var owned: Dictionary = province.trades[site].owned
		for payer: String in owned.keys():
			var home := home_of(payer)
			if home != "" and (home == province.owner or not state.countries.has(home) or state.countries[home].provinces.is_empty()):
				var heir := "merchants" if home == province.owner else STATE
				owned[heir] = owned.get(heir, 0.0) + owned[payer]
				owned.erase(payer)


# --- Profit ---

static func pay(state: GameState, country: Country) -> void:
	## Classes are paid where the works stand, or else elsewhere in the nation, or else the state has it.
	for province in country.provinces:
		for site: String in province.trades:
			var trade: Dictionary = province.trades[site]
			trade.received = trade.earned
			trade.earned = 0.0
			trade.usual = lerpf(trade.get("usual", trade.received), trade.received, 1.0 / rules(state).remembers_months)
			if trade.received <= 0.0:
				continue
			var shares := stakes(province, site)
			for payer: String in shares:
				_pay(state, country, province, payer, trade.received * shares[payer])


static func _pay(state: GameState, country: Country, province: Province, payer: String, money: float) -> void:
	var home := home_of(payer)
	if home != "" and state.countries.has(home):
		if WarMechanic.at_war(state, home, country.id):
			country.note_money("Profit of enemy merchants", money)
			return
		if OwnersMechanic.pay_nation(state.countries[home], "merchants", money):
			return
	elif payer != STATE and OwnersMechanic.pay_class(country, province, payer, money):
		return
	country.note_money("State works", money)


# --- Who may pay ---

static func problem(state: GameState, country: Country, payer: String) -> String:
	## Why this payer may not build works or pay for better methods in this country, or "".
	if payer == STATE:
		return ""
	var who: Array = state.laws.works[country.works_law].builders
	if not ("abroad" if home_of(payer) != "" else "own") in who:
		return "The works law does not allow it."
	if months_barred(state, country) > 0:
		return "The state seized works. Nobody else builds for another %d months." % months_barred(state, country)
	var home := home_of(payer)
	if home != "":
		var owner: Country = state.countries[home]
		if not owner.embraced.has(rules(state).abroad_needs):
			return "Merchants need %s to invest abroad." % InstitutionMechanic.about(state, rules(state).abroad_needs).name.to_lower()
		if not TradeMechanic.may_trade(state, owner, country) or WarMechanic.at_war(state, home, country.id):
			return "The two nations do not trade."
	return ""


static func months_barred(state: GameState, country: Country) -> int:
	return maxi(0, country.works_seized + int(rules(state).seized_years) * 12 - PoliticsMechanic.months(state))


static func reach(state: GameState, country: Country, payer: String) -> Array[Province]:
	## Provinces of this country where a payer would put money into works.
	var home := home_of(payer)
	if payer == STATE:
		return country.provinces
	var markets := {}
	if home != "":
		for province in state.countries[home].provinces:
			markets[province.market] = true
		markets.erase("")
	var result: Array[Province] = []
	for province in country.provinces:
		if markets.has(province.market) if home != "" else province.people_in(payer) > 0.0:
			result.append(province)
	return result


static func pays_back(state: GameState, country: Country, province: Province, site: String, job: String, factor := 1.0) -> float:
	## Months until another level returns its price to its owners. job: the material it would use.
	var hundred: float = state.rules.pops.normal_size
	var method := MethodMechanic.method_now(state, province, site)
	var each := WorkMechanic.before_method(state, province, job, factor) * MethodMechanic.output(state, province, job) \
		- state.market_at(province).cost_of(MethodMechanic.upkeep(state, province, method, site))
	return BuildingMechanic.cost(state, site, country, province) / maxf(0.01, each * hundred * MethodMechanic.owner_share(state, province, site))


# --- Changing hands ---

static func worth(state: GameState, country: Country, province: Province, site: String) -> float:
	## The price of the whole trade: years of usual profit, but never less than a part of what it costs to build.
	var trade: Dictionary = province.trades[site]
	var built: float = MineMechanic.worth_built(state, province, site) if MineMechanic.is_mine(state, site) else BuildingMechanic.cost(state, site, country, province) * province.slots[site]
	return maxf(trade.usual * rules(state).price_years * 12.0, built * rules(state).least_price)


static func price(state: GameState, country: Country, province: Province, site: String, payer: String) -> float:
	return worth(state, country, province, site) * stakes(province, site).get(payer, 0.0)


static func hand_over(province: Province, site: String, from: String, to: String, share := 1.0) -> void:
	## share: how much of the stake of "from" goes.
	var owned: Dictionary = province.trades[site].owned
	var coins: float = owned[from] * share
	owned[to] = owned.get(to, 0.0) + coins
	owned[from] -= coins
	if share >= 1.0:
		owned.erase(from)


static func purse_of(state: GameState, country: Country, payer: String) -> Dictionary:
	## The estate whose purse pays and is paid for stakes. Empty if that estate has no members.
	var home := home_of(payer)
	return country.estates.get(payer, {}) if home == "" else state.countries[home].estates.get("merchants", {})


static func buyers_share(state: GameState, country: Country, province: Province, site: String) -> float:
	## How much of the state's stake its merchants can pay for now.
	var asked := price(state, country, province, site, STATE)
	return clampf(country.estates.get("merchants", {}).get("purse", 0.0) / maxf(asked, 1.0), 0.0, 1.0)


static func anger(state: GameState, country: Country, province: Province, site: String, payer: String) -> float:
	## Satisfaction the owners' estate would lose if their stake were seized: all of it only if it is all they own.
	var all := 0.0
	for place in country.provinces:
		for other: String in place.trades:
			all += price(state, country, place, other, payer)
	return rules(state).seized_satisfaction * price(state, country, province, site, payer) / maxf(all, 1.0)


static func rule(state: GameState, country: Country) -> void:
	## A computer ruler that cannot pay its lenders sells the stake that brings most.
	if country.credit.missed.is_empty() or country.treasury > RulerMechanic.monthly_costs(country):
		return
	var best := {}
	var most := 0.0
	for province in country.provinces:
		for site: String in province.trades:
			var coins := price(state, country, province, site, STATE) * buyers_share(state, country, province, site)
			if coins > most and Commands.problem_with_selling(state, country.id, province.id, site) == "":
				most = coins
				best = {"province": province.id, "site": site}
	if not best.is_empty():
		Commands.sell_works(state, country.id, best.province, best.site)


# --- For display ---

static func summary(state: GameState, country: Country) -> Dictionary:
	## {profit: payer -> coins last month, abroad: coins that left for other nations, from_abroad: coins its merchants received elsewhere}.
	var result := {"profit": {}, "abroad": 0.0, "from_abroad": 0.0}
	for province in country.provinces:
		for site: String in province.trades:
			var shares := stakes(province, site)
			for payer: String in shares:
				var coins: float = province.trades[site].received * shares[payer]
				result.profit[payer] = result.profit.get(payer, 0.0) + coins
				if home_of(payer) != "" and not WarMechanic.at_war(state, home_of(payer), country.id):
					result.abroad += coins
	var own := ABROAD + country.id
	for other: Country in state.countries.values():
		if other == country or WarMechanic.at_war(state, other.id, country.id):
			continue
		for province in other.provinces:
			for site: String in province.trades:
				if province.trades[site].owned.has(own):
					result.from_abroad += province.trades[site].received * stakes(province, site)[own]
	return result
