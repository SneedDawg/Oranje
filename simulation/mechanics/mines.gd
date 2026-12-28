class_name MineMechanic
extends RefCounted
## Mines, salt pans, pits and whaling stations. Whoever pays for places holds a stake, as in works (WorksOwnerMechanic),
## and whoever holds the right to the ground receives a royalty, by the mining law. No deposit has a fixed limit, but
## another 100 places cost more the fuller it is. Without shaft mining, nobody digs past the surface. A few deposits go
## deep, and hold far more people once somebody has paid for deep shafts.
## Province.deep_shafts is job -> true, and Province.royalty what the ground earned last month. Numbers are in data/deposits.json.


static func rules(state: GameState) -> Dictionary:
	return state.deposit_rules.rules


static func is_mine(state: GameState, job: String) -> bool:
	return state.jobs[job].building == "mine"


static func deposit(state: GameState, province: Province, job: String) -> Dictionary:
	## Its kind: {name, surface, size, deep, coins, days}. Only some have surface, and only deep ones the last three.
	var entry: Dictionary = state.deposit_rules.jobs[job]
	return state.deposit_rules.kinds[entry.provinces.get(province.id, entry.usual)]


static func name_of(state: GameState, province: Province, job: String) -> String:
	return state.deposit_rules.jobs[job].get("names", {}).get(province.id, state.jobs[job].name)


# --- How big, and at what price ---

static func size(state: GameState, province: Province, job: String) -> float:
	## Places, in hundreds, that a deposit takes before it gets expensive.
	var kind := deposit(state, province, job)
	return kind.deep if province.deep_shafts.has(job) else kind.size


static func knows_shafts(state: GameState, country: Country, payer: String) -> bool:
	## Merchants from abroad bring their own miners.
	var home := WorksOwnerMechanic.home_of(payer)
	return (country if home == "" else state.countries[home] as Country).techs.has(rules(state).shaft_tech)


static func begun(province: Province, job: String) -> int:
	## Hundreds of places it has, counting those being dug.
	var places: int = province.slots.get(job, 0)
	for project in province.construction:
		if project.job == job and not project.has("shafts"):
			places += int(project.get("levels", 1))
	return places


static func problem(state: GameState, country: Country, province: Province, job: String, payer := "state") -> String:
	## Why a payer cannot add places here, or "". Money is not counted.
	if not province.slots.has(job) and not state.jobs[job].has("needs_way") or state.jobs[job].get("fixed", false):
		return "There is nothing more to dig here."
	if payer != WorksOwnerMechanic.STATE and state.laws.land[country.land_law].get("by_custom", false):
		return "Under %s, only the state opens mines." % String(state.laws.land[country.land_law].name).to_lower()
	var kind := deposit(state, province, job)
	if kind.has("surface") and not knows_shafts(state, country, payer) and begun(province, job) >= kind.surface:
		return "Nobody here knows how to dig deeper than %d people can from the surface. Learn %s." % [
			kind.surface * state.rules.pops.normal_size, String(ResearchMechanic.about(state, rules(state).shaft_tech).name).to_lower()]
	return ""


static func most_levels(state: GameState, country: Country, province: Province, job: String, payer := "state") -> int:
	## How many levels it can still get at once.
	var most := int(state.method_rules.owners.most_levels)
	var kind := deposit(state, province, job)
	return most if not kind.has("surface") or knows_shafts(state, country, payer) else mini(most, int(kind.surface) - begun(province, job))


static func price(state: GameState, country: Country, province: Province, job: String, levels := 1) -> float:
	## Of the next places, 100 for each level.
	var total := 0.0
	var now := begun(province, job)
	for i in levels:
		total += pow(1.0 + rules(state).dearer * (now + i) / size(state, province, job), 2.0)
	return total * state.rules.building.mine_cost * cheaper(state, country)


static func cheaper(state: GameState, country: Country) -> float:
	## What the techs of a nation leave of the price of places.
	var left := 1.0
	for tech: String in rules(state).cheaper:
		if country.techs.has(tech):
			left *= 1.0 - rules(state).cheaper[tech]
	return left


static func worth_built(state: GameState, province: Province, job: String) -> float:
	## What all its places cost to dig, at the prices of a nation without better techs.
	var total := 0.0
	for i: int in province.slots.get(job, 0):
		total += pow(1.0 + rules(state).dearer * i / size(state, province, job), 2.0)
	return total * state.rules.building.mine_cost


# --- Deep shafts ---

static func can_go_deep(state: GameState, province: Province, job: String) -> bool:
	return province.slots.has(job) and deposit(state, province, job).has("deep") and not province.deep_shafts.has(job)


static func shafts_under_way(province: Province, job: String) -> Dictionary:
	for project in province.construction:
		if project.job == job and project.has("shafts"):
			return project
	return {}


static func problem_with_shafts(state: GameState, country: Country, province: Province, job: String) -> String:
	if not is_mine(state, job) or not can_go_deep(state, province, job):
		return "There is nothing deep to dig for here."
	if province.owner != country.id:
		return "You can only dig in your own provinces."
	if RebellionMechanic.is_held(state, province.id):
		return "Rebels hold %s." % province.name
	if not shafts_under_way(province, job).is_empty():
		return "The shafts are being sunk already."
	if not country.techs.has(rules(state).shaft_tech):
		return "Learn %s first." % String(ResearchMechanic.about(state, rules(state).shaft_tech).name).to_lower()
	if state.deposit_rules.jobs[job].get("waits_for_pump", false) and not has_pump(state, country):
		return "Water fills the shafts. Learn the %s first." % MethodMechanic.tech_for(state, rules(state).pump)
	return ""


static func has_pump(state: GameState, country: Country) -> bool:
	return ResearchMechanic.opened(state, country, rules(state).pump)


static func shaft_price(state: GameState, country: Country, province: Province, job: String) -> float:
	var coins: float = deposit(state, province, job).coins
	return coins * (1.0 - rules(state).pump_saves) if has_pump(state, country) and not state.deposit_rules.jobs[job].get("waits_for_pump", false) else coins


static func sink(state: GameState, country: Country, province: Province, job: String, payer: String) -> void:
	## Whoever calls this has already paid.
	province.construction.append({"job": job, "shafts": true, "days_left": int(deposit(state, province, job).days), "payer": payer, "coins": shaft_price(state, country, province, job)})


static func finish(state: GameState, province: Province, project: Dictionary) -> void:
	province.deep_shafts[project.job] = true
	WorksOwnerMechanic.note_payment(state, province, project.job, project.payer, project.coins)
	state.log_event(province.owner, "Deep shafts are open in %s. The %s has room for %s people before places get expensive." % [
		province.name, name_of(state, province, project.job).to_lower(), int(size(state, province, project.job) * state.rules.pops.normal_size)], "project", province.id)


# --- Who earns ---

static func royalty(state: GameState, province: Province, job: String) -> float:
	## Share of the earnings that goes to whoever holds the right to the ground. Land kept by treaty pays none.
	if state.deposit_rules.jobs[job].get("no_royalty", false) or province.owner == "" or state.laws.land[state.countries[province.owner].land_law].get("by_custom", false):
		return 0.0
	return rules(state).royalty * (1.0 - province.owners.get("kept", 0.0))


static func workers_keep(state: GameState, province: Province, job: String) -> float:
	## The share left to those who dig. The state's share of silver and gold takes the place of the royalty.
	var fifth := MintMechanic.fifth(state, province, job)
	return 1.0 - MethodMechanic.usual_share(state, MethodMechanic.HAND) - (fifth if fifth > 0.0 else royalty(state, province, job))


static func take_shares(state: GameState, province: Province, job: String, money: float) -> float:
	## Takes the shares of the owners and of the ground out of what a mine earned. Returns what is left for the miners.
	WorksOwnerMechanic.trade_of(state, province, job).earned += money * MethodMechanic.usual_share(state, MethodMechanic.HAND)
	if MintMechanic.fifth(state, province, job) <= 0.0:   ## The state's fifth is metal, which MintMechanic.dig puts aside.
		province.royalty += money * royalty(state, province, job)
	return money * workers_keep(state, province, job)


static func pay_royalties(state: GameState, country: Country) -> void:
	## Before rents are paid. Province.royalty then stays for display until the next month.
	for province in country.provinces:
		if province.royalty <= 0.0:
			continue
		var lords := OwnersMechanic.landlords(province) / maxf(1.0 - province.owners.get("kept", 0.0), 0.001)
		if state.laws.mining[country.mining_law].royalty_to == "state":
			country.note_money("Mining royalty", province.royalty)
			continue
		province.rent_due += province.royalty * lords
		if not OwnersMechanic.pay_class(country, province, "farmers", province.royalty * (1.0 - lords)):
			country.note_money("Mining royalty", province.royalty * (1.0 - lords))


static func rule(state: GameState, country: Country, spare: float) -> bool:
	## A computer ruler sinks deep shafts where a mine is full and it can easily pay.
	for province in country.provinces:
		for job: String in province.slots:
			if is_mine(state, job) and can_go_deep(state, province, job) and province.workers_in(job) >= deposit(state, province, job).size * 0.6 * state.rules.pops.normal_size \
					and problem_with_shafts(state, country, province, job) == "" and shaft_price(state, country, province, job) <= spare * 0.7:
				return Commands.sink_shafts(state, country.id, province.id, job) == ""
	return false


# --- Older saves ---

static func from_old_save(state: GameState, province: Province) -> void:
	## Saves from when mines were part of the land. Steam had added places of its own to them.
	for pop in province.pops:
		if pop.job.begins_with("deep_"):
			pop.job = pop.job.trim_prefix("deep_")
	var country: Country = state.countries.get(province.owner)
	for job: String in province.slots:
		if is_mine(state, job) and deposit(state, province, job).has("surface") and (country == null or not country.techs.has(rules(state).shaft_tech)):
			province.slots[job] = mini(province.slots[job], int(deposit(state, province, job).surface))


# --- Words ---

static func text(state: GameState, province: Province) -> String:
	## A line for each deposit, for the Province tab.
	var result := ""
	var hundred: float = state.rules.pops.normal_size
	for job: String in province.slots:
		if not is_mine(state, job) or not deposit(state, province, job).has("surface") or state.jobs[job].get("fixed", false):
			continue
		var kind := deposit(state, province, job)
		result += "\n%s: %s, size %d people." % [name_of(state, province, job), String(kind.name).to_lower(), int(size(state, province, job) * hundred)]
		if province.deep_shafts.has(job):
			result += " Deep shafts are open."
		elif kind.has("deep"):
			result += " Deep shafts would raise that to %d." % int(kind.deep * hundred)
	return result
