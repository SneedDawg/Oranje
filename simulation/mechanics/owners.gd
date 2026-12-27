class_name OwnersMechanic
extends RefCounted
## Who owns the land. Province.owners is class -> share of what the land there earns, so rich ground counts for more
## than poor. Two more names can stand in it: "kept" for land a treaty keeps for native people, which nobody can buy, and
## "state". A little land changes hands all the time and flows to whoever has people, money and privileges.
## Numbers are under "owners" in data/land.json.


static func begin(state: GameState) -> void:
	for country: Country in state.countries.values():
		var start := start_of(state, country)
		for province in country.provinces:
			province.owners = _starting_owners(state, country, province, start.owners)
			province.land.worth = guess_worth(state, province)
		count(state, country)
		for owner: String in state.land_rules.names:
			country.used_to_owning[owner] = country.land_shares.get(owner, 0.0)


static func start_of(state: GameState, country: Country) -> Dictionary:
	return state.land_rules.starts.get(country.id, state.land_rules.starts.default)


static func _starting_owners(state: GameState, country: Country, province: Province, usual: Dictionary) -> Dictionary:
	## Lords hold less where none of them lives. What they do not hold belongs to farmers.
	var result := {}
	var rest := 1.0
	for owner: String in usual:
		if owner == "farmers":
			continue
		var share: float = usual[owner]
		if owner != "state" and province.people_in(owner) <= 0.0:
			share *= state.land_rules.owners.no_lord_here if _people(country, owner) > 0.0 else 0.0
		result[owner] = share
		rest -= share
	result.farmers = rest
	return result


static func _people(country: Country, pop_class: String) -> float:
	var total := 0.0
	for province in country.provinces:
		total += province.people_in(pop_class)
	return total


static func guess_worth(state: GameState, province: Province) -> float:
	## What the land should earn in a month, before there is a month to go by.
	var worth := 0.0
	for pop in province.pops:
		if pop.job != "" and state.jobs[pop.job].building == "land":
			var entry: Dictionary = state.jobs[pop.job]
			worth += pop.size * maxf(0.0, entry.amount * MarketMechanic.price_for_makers(state, province, entry.makes) * (province.fertility if entry.makes == "grain" else 1.0) - MarketMechanic.cost_at(state, province, entry.uses))
	return maxf(worth, province.people_in("farmers"))


# --- Rent ---

static func landlords(province: Province) -> float:
	## Share of the land that belongs to someone other than the people who farm it.
	return clampf(1.0 - province.owners.get("farmers", 1.0) - province.owners.get("kept", 0.0), 0.0, 1.0)


static func rent_share(state: GameState, province: Province) -> float:
	## Share of what free workers earn on the land that goes to its owners.
	return state.land_rules.owners.rent * landlords(province)


static func pay_rents(state: GameState, country: Country, rents: Dictionary) -> void:
	## rents: province -> coins. Owners who live there are paid first, and otherwise those of their class elsewhere.
	var people := {"gentry": _landed(country.provinces, "gentry"), "merchants": _landed(country.provinces, "merchants")}
	var away := {"gentry": 0.0, "merchants": 0.0}
	for province: Province in rents:
		var all := landlords(province)
		if rents[province] <= 0.0 or all <= 0.0:
			continue
		for owner: String in away:
			var money: float = rents[province] * province.owners.get(owner, 0.0) / all
			if money <= 0.0:
				continue
			var here := _landed([province], owner)
			if here > 0.0:
				_pay([province], owner, money / here)
			else:
				away[owner] += money
		province.church_rent += rents[province] * province.owners.get("clerisy", 0.0) / all   ## Paid out by ClerisyMechanic.
		country.note_money("Rent from state land", rents[province] * province.owners.get("state", 0.0) / all)
	for owner: String in away:
		if people[owner] > 0.0:
			_pay(country.provinces, owner, away[owner] / people[owner])
		else:
			country.note_money("Rent from state land", away[owner])


static func pay_class(country: Country, province: Province, pop_class: String, money: float) -> bool:
	## Shares money among the people of a class who live in a province, or in the whole nation if none do. False: there are none.
	for places: Array in [[province], country.provinces]:
		var people := _landed(places, pop_class)
		if people > 0.0:
			_pay(places, pop_class, money / people)
			return true
	return false


static func pay_nation(country: Country, pop_class: String, money: float) -> bool:
	## The same for everyone of that class in a nation.
	var people := _landed(country.provinces, pop_class)
	if people > 0.0:
		_pay(country.provinces, pop_class, money / people)
	return people > 0.0


static func _landed(provinces: Array, pop_class: String) -> float:
	var people := 0.0
	for province: Province in provinces:
		for pop in province.pops:
			if pop.pop_class == pop_class and not pop.governs:   ## Governors live on their salary.
				people += pop.size
	return people


static func _pay(provinces: Array, pop_class: String, each: float) -> void:
	for province: Province in provinces:
		for pop in province.pops:
			if pop.pop_class == pop_class and not pop.governs:
				pop.income += each


# --- Each month ---

static func run_country(state: GameState, country: Country) -> void:
	## Runs after LandMechanic, which knows who failed to keep up their land.
	if country.provinces.is_empty():
		return
	for province in country.provinces:
		_trade(state, country, province)
	count(state, country)
	for owner: String in state.land_rules.names:
		country.used_to_owning[owner] = lerpf(country.used_to_owning.get(owner, 0.0), country.land_shares.get(owner, 0.0),
			1.0 / (state.land_rules.owners.expects_years * 12.0))
	_watch_the_landless(state, country)


static func _trade(state: GameState, country: Country, province: Province) -> void:
	## Debts, sales and deaths put a little land up for sale, and those with people, money and privileges take it.
	var rules: Dictionary = state.land_rules.owners
	var owners := province.owners
	var sold := 0.0
	for owner: String in owners:
		if owner == "kept" or has(state, country, owner, "keeps_land"):
			continue
		var share: float = owners[owner] * rules.trades_yearly / 12.0
		if owner == "farmers":
			share *= (1.0 + rules.in_need_sells * province.land.neglect) * (1.0 - WaysMechanic.village_land(state, province))
		elif owner == "gentry":
			share *= country.effect("gentry_sells")
		owners[owner] -= share
		sold += share
	_divide(owners, sold, pulls(state, country, province))


static func pulls(state: GameState, country: Country, province: Province, law := {}, national := -1.0) -> Dictionary:
	## Owner -> share of the land on offer that it gets, adding up to 1. law: what the land law adds for new land.
	var holder: String = state.laws.land[country.land_law].get("held_by", "")
	if holder != "":
		return {holder: 1.0}
	var rules: Dictionary = state.land_rules.owners
	var part := province.population() / maxf(state.population_of(country.id), 1.0)
	var spent: float = MarketMechanic.needs_at(state, province, "farmers") * rules.lives_on   ## Land is bought from what is left.
	var result := {}
	var all := 0.0
	for owner: String in ["gentry", "merchants", "farmers"]:
		var money := 0.0
		for pop in province.pops:
			if pop.pop_class == owner:
				money += pop.size * maxf(0.0, pop.usual_income - spent)
		if country.estates.has(owner):
			money += maxf(0.0, country.estates[owner].taxable * (1.0 - country.tax_on(owner)) - country.estates[owner].people * spent) * part * (national if national >= 0.0 else rules.national_money)
			for privilege: String in country.estates[owner].privileges:
				money *= state.estate_rules.estates[owner].privileges[privilege].get("land_pull", 1.0)
		money *= law.get(owner, 1.0)
		result[owner] = money
		all += money
	if all <= 0.0:
		return {"farmers": 1.0}
	for owner: String in result:
		result[owner] /= all
	return result


static func _divide(owners: Dictionary, amount: float, parts: Dictionary) -> void:
	for owner: String in parts:
		if parts[owner] > 0.0:
			owners[owner] = owners.get(owner, 0.0) + amount * parts[owner]


static func new_land_goes_to(state: GameState, country: Country, province: Province) -> Dictionary:
	## Owner -> share of newly cleared land under the land law of today. People from the whole country apply for it.
	return pulls(state, country, province, state.laws.land[country.land_law].get("favours", {}), state.land_rules.owners.national_money_for_new_land)


static func hand_out(state: GameState, country: Country, province: Province, amount: float, new_owner := "") -> void:
	## amount: the new land as a share of all fields. Everyone's share shrinks to make room for it.
	var parts: Dictionary = {new_owner: 1.0} if new_owner != "" else new_land_goes_to(state, country, province)
	for owner: String in province.owners:
		province.owners[owner] *= 1.0 - amount
	_divide(province.owners, amount, parts)


static func who_gets(state: GameState, country: Country, province: Province) -> String:
	## Such as "Gentry get 62% of them, farmers 30% and merchants 8%."
	var parts := new_land_goes_to(state, country, province)
	var ids := parts.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return parts[a] > parts[b])
	var words: Array = ids.filter(func(id: String) -> bool: return parts[id] >= 0.005).map(func(id: String) -> String:
		return "%s %d%%" % [EstateMechanic.name_of(state, id), roundi(parts[id] * 100.0)])
	var text := Chronicle.join_words(words)
	return "Shares of the new land: %s." % text


static func count(state: GameState, country: Country) -> void:
	## Adds up the whole country, by worth.
	var shares := {}
	var worth := 0.0
	for province in country.provinces:
		worth += province.land.worth
		for owner: String in province.owners:
			shares[owner] = shares.get(owner, 0.0) + province.owners[owner] * province.land.worth
	for owner: String in shares:
		shares[owner] /= maxf(worth, 0.001)
	country.land_shares = shares
	country.land_worth = worth


static func has(state: GameState, country: Country, owner: String, what: String) -> bool:
	## Whether one of its privileges says this about its land.
	if not country.estates.has(owner):
		return false
	for privilege: String in country.estates[owner].privileges:
		if state.estate_rules.estates[owner].privileges[privilege].get(what, false):
			return true
	return false


# --- What people think of it ---

static func too_much(state: GameState, country: Country) -> Dictionary:
	## Owner -> points of the country's land it holds above what people there put up with.
	var result := {}
	var tolerates: Dictionary = start_of(state, country).tolerates
	for owner: String in tolerates:
		var over: float = (country.land_shares.get(owner, 0.0) - tolerates[owner]) * 100.0
		if over > 0.5:
			result[owner] = over
	return result


static func causes(state: GameState, country: Country, id: String) -> Dictionary:
	## Cause -> points of satisfaction for one estate.
	var rules: Dictionary = state.land_rules.owners
	var result := {}
	var held: float = country.land_shares.get(id, 0.0)
	var gap: float = (held - country.used_to_owning.get(id, held)) * 100.0
	if rules.less_than_expected.has(id) and absf(gap) >= 0.5:
		result["Owns %d%% of the land, is used to %d%%" % [roundi(held * 100.0), roundi(country.used_to_owning[id] * 100.0)]] = \
			gap * (rules.less_than_expected[id] if gap < 0.0 else rules.more_than_expected)
	var over := too_much(state, country)
	for owner: String in over:
		if owner != id:
			result["%s own%s %d%% of the land" % [_the(state, owner), "s" if owner == "state" else "", roundi(country.land_shares[owner] * 100.0)]] = -over[owner] * rules.too_much_points
	return result


static func militancy(state: GameState, country: Country, pop: Pop, over: Dictionary) -> Dictionary:
	## Cause -> points for people who live by the land but own too little of it. over is from too_much().
	var rules: Dictionary = state.land_rules.owners
	var result := {}
	if pop.pop_class not in ["farmers", "labourers"]:
		return result
	for owner: String in over:
		result["%s own%s too much land" % [_the(state, owner), "s" if owner == "state" else ""]] = over[owner] * rules.too_much_militancy
	if pop.job == "" and pop.crew_share < 0.5:
		result["No land and no work"] = rules.no_land_no_work * (rules.crisis_times if country.landless_months >= rules.crisis_months else 1.0)
	return result


static func _the(state: GameState, owner: String) -> String:
	return "The state" if owner == "state" else "The %s" % EstateMechanic.name_of(state, owner)


static func _watch_the_landless(state: GameState, country: Country) -> void:
	## Many people without land or work, year after year, are a crisis.
	var rules: Dictionary = state.land_rules.owners
	var idle := 0.0
	var people := 0.0
	for province in country.provinces:
		for pop in province.pops:
			people += pop.size
			if pop.job == "" and pop.pop_class in ["farmers", "labourers"] and pop.crew_share < 0.5:
				idle += pop.size
	country.landless = idle / maxf(people, 1.0)
	country.landless_months = country.landless_months + 1 if country.landless > rules.crisis_above else 0
	if country.landless_months == int(rules.crisis_months):
		RevoltMechanic.spark(state, country, "land")
		state.log_event(country.id, "%d%% of your people have had neither land nor work for a year. They grow desperate." % roundi(country.landless * 100.0), "trouble", country.capital)


# --- Treaties and conquest ---

static func join_nation(state: GameState, country: Country, province: Province, bought := false) -> void:
	## Province.owners is empty until now. Without a treaty, the land goes the way the land law sends it.
	province.owners = {"kept": 1.0}
	keep_only(state, country, province, state.claims_rules.treaty.land_kept if not province.treaty.is_empty() else 0.0)
	if not bought and province.treaty.is_empty() and province.lost_land.is_empty():   ## They joined without losing anything.
		province.owners = {"farmers": 1.0}


static func keep_only(state: GameState, country: Country, province: Province, share: float) -> void:
	## Cuts the land kept for native people down to this share and hands out the rest.
	var kept: float = province.owners.get("kept", 0.0)
	if kept <= share:
		return
	province.owners.erase("kept")
	if share > 0.0:
		province.owners.kept = share
	_divide(province.owners, kept - share, new_land_goes_to(state, country, province))


static func leave_nation(province: Province) -> void:
	## A treaty ends with the nation that signed it. Those who live on the land keep it as farmers.
	if province.owners.has("kept"):
		province.owners.farmers = province.owners.get("farmers", 0.0) + province.owners.kept
		province.owners.erase("kept")
