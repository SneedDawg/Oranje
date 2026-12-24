class_name RevoltMechanic
extends RefCounted
## Very angry people rise. Their work stops, and each month their strength is weighed against the soldiers,
## gentry and calm people of the province. There are no battles yet. See "revolts" in rules.json.


static func run(state: GameState) -> void:
	for province: Province in state.provinces.values():
		if province.owner == "":
			continue
		if state.revolts.has(province.id):
			_fight(state, province)
		elif PoliticsMechanic.months(state) >= province.quiet_until:
			_maybe_rise(state, province)


static func side_of(state: GameState, pop: Pop) -> String:
	if SlaveryMechanic.is_owned(state, pop):
		return "enslaved"
	return "gentry" if pop.pop_class == "gentry" else "people"


static func rebels_in(state: GameState, province: Province) -> Array[Pop]:
	if not state.revolts.has(province.id):
		return []
	var id: int = state.revolts[province.id].id
	return province.pops.filter(func(pop: Pop) -> bool: return pop.revolt == id)


static func people_in(pops: Array[Pop]) -> float:
	var people := 0.0
	for pop in pops:
		people += pop.size
	return people


# --- Beginning ---

static func _maybe_rise(state: GameState, province: Province) -> void:
	var rules: Dictionary = state.rules.revolts
	var angry := {}   ## side -> people
	var aware := {}   ## side -> people times consciousness
	for pop in province.pops:
		if pop.militancy >= rules.militancy:
			var side := side_of(state, pop)
			angry[side] = angry.get(side, 0.0) + pop.size
			aware[side] = aware.get(side, 0.0) + pop.size * pop.consciousness
	for side: String in angry:
		if angry[side] < rules.min_people:
			continue
		var planning: float = 0.5 + aware[side] / angry[side] / 5.0
		if state.rng.randf() < rules.chance_monthly * planning * state.countries[province.owner].effect("risings") * UnrestMechanic.restraint(state, province, angry[side]):
			begin(state, province, side)
			return


static func begin(state: GameState, province: Province, side: String, demand := {}, classes := []) -> Revolt:
	## A rebellion with a demand of its own brings the classes behind it, however calm they were.
	var rules: Dictionary = state.rules.revolts
	var revolt := Revolt.new()
	revolt.id = state.new_revolt_id()
	revolt.province = province.id
	revolt.side = side
	var joined: Array[Pop] = []
	for pop in province.pops:
		if pop.pop_class in classes or (side_of(state, pop) == side and pop.militancy >= rules.joins_above):
			pop.revolt = revolt.id
			joined.append(pop)
	revolt.demand = _demand_of(state, province, side, joined) if demand.is_empty() else demand
	state.revolts[province.id] = revolt
	UnrestMechanic.spread_news(state, province, side == "enslaved")
	_tell(state, province, "Rising in %s. %d %s have taken up arms. They want %s." % [province.name, roundi(people_in(joined)),
		{"enslaved": "enslaved people", "gentry": "gentry", "people": "people"}[side], demand_text(state, revolt.demand)], "rising")
	return revolt


static func _demand_of(state: GameState, province: Province, side: String, rebels: Array[Pop]) -> Dictionary:
	## Whatever angers them most, if the state could change it.
	if side == "enslaved":
		return {"asks": "freedom"}
	var facts := PoliticsMechanic.context(state, province.owner)
	var country: Country = facts.country
	var best := {"asks": "bread"}
	var most := 0.0
	var by_estate := {}
	for pop in rebels:
		by_estate[pop.pop_class] = by_estate.get(pop.pop_class, 0.0) + pop.size
	for estate: String in by_estate:
		var cut := PoliticsMechanic.tax_cut(state, country, estate)
		var hurts: float = UnrestMechanic.tax_points(state, country.tax_on(estate)) * by_estate[estate] / maxf(people_in(rebels), 1.0)
		if not cut.is_empty() and hurts > most:
			most = hurts
			best = cut
	for kind: String in state.laws.menu:
		if not PoliticsMechanic.matters(state, country, kind):
			continue
		var now := PoliticsMechanic.current(state, country, kind)
		for law: String in PoliticsMechanic.settings(state, kind):
			var gain := 0.0
			for pop in rebels:
				gain += pop.size * (PoliticsMechanic.view(state, facts, kind, pop, law) - PoliticsMechanic.view(state, facts, kind, pop, now))
			gain *= state.rules.unrest.law / maxf(people_in(rebels), 1.0)
			if gain > most:
				most = gain
				best = {"asks": "law", "kind": kind, "law": law}
	return best


static func demand_text(state: GameState, demand: Dictionary) -> String:
	match demand.asks:
		"freedom":
			return "their freedom"
		"bread":
			return "money and food"
		"taxes", "tariff", "granary", "privilege", "end_privilege":
			return EstateDeals.demand_text(state, demand)
		"law":
			return "the %s law to be %s" % [state.laws.menu[demand.kind].name.to_lower(), state.laws[demand.kind][demand.law].name]
	return "change"


# --- Fighting ---

static func strength(state: GameState, province: Province) -> Dictionary:
	## {rebels, defenders}. Shown to the player, so that sending soldiers is an informed choice.
	var rules: Dictionary = state.rules.revolts
	var rebels := 0.0
	var defenders := 0.0
	var id: int = state.revolts[province.id].id if state.revolts.has(province.id) else -1
	for pop in province.pops:
		if pop.revolt == id:
			rebels += pop.size * rules.rebels_fight * (0.5 + pop.consciousness / UnrestMechanic.MOST)
		elif pop.pop_class == "gentry":
			defenders += pop.size * rules.gentry_fight
		elif not SlaveryMechanic.is_owned(state, pop) and pop.militancy < rules.calm_below:
			defenders += pop.size * rules.militia
	for unit in state.units_in(province.id):
		if unit.country == province.owner and not unit.at_sea:
			defenders += unit.pop.size * rules.soldiers_fight * maxf(unit.supply, 0.2)
	return {"rebels": rebels, "defenders": defenders}


static func _fight(state: GameState, province: Province) -> void:
	var rules: Dictionary = state.rules.revolts
	var revolt: Revolt = state.revolts[province.id]
	var rebels := rebels_in(state, province)
	if _is_met(state, province, revolt, rebels):
		_tell(state, province, "The rising in %s has ended, because its demand is met." % province.name)
		_end(state, province)
		return
	if people_in(rebels) < 10.0:
		_end(state, province)
		return
	var both := strength(state, province)
	revolt.rebels = both.rebels
	revolt.defenders = both.defenders
	revolt.months += 1
	var share: float = both.rebels / maxf(both.rebels + both.defenders, 0.001)
	revolt.progress += (share - 0.5) * rules.pace + state.rng.randf_range(-rules.luck, rules.luck)
	for pop in rebels:
		pop.size *= 1.0 - rules.deaths_monthly * (1.0 - share)
	for pop in province.pops:
		if pop.revolt == 0 and pop.pop_class == "gentry":
			pop.size *= 1.0 - rules.deaths_monthly * share
	for unit in state.units_in(province.id):
		if unit.country == province.owner and not unit.at_sea:
			unit.pop.size *= 1.0 - rules.deaths_monthly * share
	if revolt.progress <= -rules.ends_at:
		_crush(state, province, rebels)
	elif revolt.progress >= rules.ends_at:
		_win(state, province, rebels)


static func _is_met(state: GameState, province: Province, revolt: Revolt, rebels: Array[Pop]) -> bool:
	match revolt.demand.asks:
		"freedom":
			return not rebels.any(func(pop: Pop) -> bool: return SlaveryMechanic.is_owned(state, pop))
		"law":
			return PoliticsMechanic.current(state, state.countries[province.owner], revolt.demand.kind) == revolt.demand.law
		"taxes", "tariff", "granary", "privilege", "end_privilege":
			return revolt.demand.has("by") and AssemblyMechanic.is_settled(state, state.countries[province.owner], revolt.demand)
	return false


static func _crush(state: GameState, province: Province, rebels: Array[Pop]) -> void:
	var rules: Dictionary = state.rules.revolts
	for pop in rebels:
		pop.size *= 1.0 - rules.deaths_in_defeat
		pop.militancy = minf(pop.militancy, rules.militancy_after_defeat)
		UnrestMechanic.stir(pop, 0.0, 1.0)
	_tell(state, province, "The rising in %s has been crushed." % province.name)
	_end(state, province)


static func _win(state: GameState, province: Province, rebels: Array[Pop]) -> void:
	## Enslaved people who win are free. They leave for land without a state if any is near, and otherwise hold
	## their ground. Anyone else forces their demand on the state and empties part of its chest.
	var revolt: Revolt = state.revolts[province.id]
	var country: Country = state.countries[province.owner]
	if revolt.demand.asks == "freedom":
		var people := roundi(people_in(rebels))
		_end(state, province)
		var refuge := UnrestMechanic.find_refuge(state, province)
		for pop in rebels:
			pop.militancy = 3.0
			if refuge != null:
				MigrationMechanic.move(state, pop, province, refuge)
			else:
				SlaveryMechanic.set_free(state, pop)
		_tell(state, province, "The rising in %s has won. %d people are free%s." % [province.name, people,
			" and have founded a community in %s" % refuge.name if refuge != null else " and keep the land they hold"])
		return
	country.note_money("Lost to rebels", -minf(maxf(country.treasury, 0.0), people_in(rebels) * state.rules.revolts.coins_per_rebel))
	_tell(state, province, "The rising in %s has won. The rebels have forced the state to give way." % province.name)
	settle(state, province)


static func terms_cost(state: GameState, province: Province) -> float:
	## Coins the state pays when it gives in. Only people who ask for money and food are paid.
	if state.revolts[province.id].demand.asks != "bread":
		return 0.0
	return people_in(rebels_in(state, province)) * state.rules.revolts.coins_per_rebel


static func settle(state: GameState, province: Province) -> void:
	## Gives the rebels what they asked for and ends the rising.
	var revolt: Revolt = state.revolts[province.id]
	var rebels := rebels_in(state, province)
	_end(state, province)
	if revolt.demand.asks == "freedom":
		for pop in province.pops:
			if pop.pop_class == "gentry":
				UnrestMechanic.stir(pop, state.rules.revolts.owners_anger_at_terms)
		for pop in rebels:
			SlaveryMechanic.set_free(state, pop)
	elif revolt.demand.asks != "bread":
		PoliticsMechanic.grant(state, state.countries[province.owner], revolt.demand, true)
	for pop in rebels:
		UnrestMechanic.stir(pop, -state.rules.revolts.terms_calm)


static func _end(state: GameState, province: Province) -> void:
	for pop in rebels_in(state, province):
		pop.revolt = 0
	state.revolts.erase(province.id)
	province.quiet_until = PoliticsMechanic.months(state) + int(state.rules.revolts.years_of_quiet * 12)


static func _tell(state: GameState, province: Province, text: String, kind := "rising_over") -> void:
	state.log_event(province.owner, text, kind, province.id)
	state.log_abroad(province.owner, text, province.id)
