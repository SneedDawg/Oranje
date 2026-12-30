class_name ResettleMechanic
extends RefCounted
## A state sends one of its peoples to a province of its own. Invited people get a grant for the journey and the first
## year, and only those go who hope for a better life there. A people treated badly by law can be moved by force.
## Country.resettling is culture -> {province, wanted, moved, forced, due, since, idle}, and Country.removed remembers
## who was moved by force: culture -> {province, month}. The numbers are under resettling in data/standing.json.


static func rules_of(state: GameState) -> Dictionary:
	return state.standing.resettling


# --- Orders ---

static func problem_with(state: GameState, country: Country, culture: String, province: String, wanted: float, forced: bool) -> String:
	var rules := rules_of(state)
	if not state.provinces.has(province) or state.provinces[province].owner != country.id:
		return "The province is not yours."
	if not country.resettling.has(culture) and country.resettling.size() >= int(rules.most_orders):
		return "You are already sending %d peoples. Stop one first." % int(rules.most_orders)
	if wanted < state.rules.pops.normal_size:
		return "Send at least %d people." % int(state.rules.pops.normal_size)
	if forced and not may_force(state, country, culture):
		return "Only an Outlawed or Disfavoured people can be moved by force."
	if elsewhere(state, country, culture, province) < state.rules.pops.normal_size:
		return "No farmers or labourers of theirs live in your other provinces."
	return stopped_by(state, country, culture, province)


static func may_force(state: GameState, country: Country, culture: String) -> bool:
	return StandingMechanic.of(state, country.id, culture) in rules_of(state).forced_standings


static func stopped_by(state: GameState, country: Country, culture: String, province: String) -> String:
	## Why nobody can be sent there at the moment, or "".
	var place: Province = state.provinces[province]
	if state.revolts.has(province) or place.occupier != "":
		return "Nobody can be sent to %s while it is fought over." % place.name
	for bar in CharterMechanic.bars(state, place):
		if bar.culture != culture and bar.land:
			return "%s is protected land of the %s." % [place.name, state.cultures[bar.culture].name]
	if room(state, country, place, culture) < state.rules.pops.normal_size:
		return "%s has no free land or work for them." % place.name
	return ""


static func begin(state: GameState, country: Country, culture: String, province: String, wanted: float, forced: bool) -> void:
	country.resettling[culture] = {"province": province, "wanted": wanted, "moved": 0.0, "forced": forced, "due": 0.0,
		"since": PoliticsMechanic.months(state), "idle": 0}
	if forced:
		country.removed[culture] = {"province": province, "month": PoliticsMechanic.months(state)}
		RevoltMechanic.spark(state, country, "national", culture)
		var text := "%s is moving the %s to %s by force." % [country.name, state.cultures[culture].name, state.provinces[province].name]
		state.log_event(country.id, text, "standing", province, culture)
		state.log_abroad(country.id, text, province, culture)


# --- Who and where ---

static func elsewhere(state: GameState, country: Country, culture: String, province: String) -> float:
	var people := 0.0
	for place in country.provinces:
		if place.id != province:
			for pop in place.pops:
				if pop.culture == culture and SettlingMechanic.kind_of(state, pop) == "families":
					people += pop.size
	return people


static func room(state: GameState, country: Country, place: Province, culture: String) -> float:
	## Farmers and labourers of this people who could find land or work there.
	var free := WorkMechanic.free_here(state, place, WorkMechanic.offers(state, country, state.market_at(place)))
	free = CharterMechanic.open_to(state, CharterMechanic.bars(state, place), culture, TreatyMechanic.open_to_newcomers(state, place, free))
	var sum := maxf(0.0, SettlingMechanic.free_land(state, place)) if place.treaty.is_empty() else 0.0
	for site: String in free:
		if state.jobs.has(site) and state.jobs[site].building != "none" and not state.jobs[site].get("field", false) and state.jobs[site]["class"] == "labourers":
			sum += maxf(0.0, free[site])
	return maxf(0.0, sum - WorkMechanic.jobless(state, place, "labourers"))


static func yearly(state: GameState, country: Country, culture: String, people: float, forced: bool) -> float:
	## People who leave each year, out of so many.
	var rules := rules_of(state)
	var pace: float = rules.forced_yearly if forced else rules.invited_yearly
	return maxf(maxf(people * pace, rules.least_yearly), CharterMechanic.settlers_owed(state, country, culture))


static func price(state: GameState, country: Country, culture: String, forced: bool) -> float:
	## Coins for each person.
	if CharterMechanic.settlers_owed(state, country, culture) > 0.0:
		return 0.0
	return rules_of(state).forced_coins if forced else rules_of(state).invited_coins


static func is_held(state: GameState, pop: Pop) -> bool:
	## Those who were sent stay while the order stands, and those moved by force for some years longer.
	var country: Country = state.countries.get(state.provinces[pop.province].owner)
	if country == null:
		return false
	if country.resettling.has(pop.culture) and country.resettling[pop.culture].province == pop.province:
		return true
	return country.removed.has(pop.culture) and country.removed[pop.culture].province == pop.province \
		and PoliticsMechanic.months(state) - country.removed[pop.culture].month < rules_of(state).held_years * 12


# --- Every month ---

static func run(state: GameState) -> void:
	for country: Country in state.countries.values():
		for culture: String in country.resettling.keys():
			_send(state, country, culture)


static func _send(state: GameState, country: Country, culture: String) -> void:
	var order: Dictionary = country.resettling[culture]
	var rules := rules_of(state)
	var to: Province = state.provinces[order.province]
	if to.owner != country.id or order.forced and not may_force(state, country, culture):
		country.resettling.erase(culture)
		return
	var people := elsewhere(state, country, culture, order.province)
	var normal: float = state.rules.pops.normal_size
	order.due = minf(order.due + yearly(state, country, culture, people, order.forced) / 12.0, normal * 3.0)
	order.idle += 1
	if order.idle > int(rules.gives_up_months):
		_finish(state, country, culture, "Nobody else can go.")
		return
	if order.due < normal * 0.5 or stopped_by(state, country, culture, order.province) != "":
		return
	var pop := _next(state, country, culture, order)
	if pop == null:
		return
	if pop.size > normal * 1.5:
		pop = SettlingMechanic._part_of(state, pop, normal)
	var cost := pop.size * price(state, country, culture, order.forced)
	if country.treasury < cost:
		return
	if cost > 0.0:
		country.note_money("Sending peoples", -cost)
	order.due -= pop.size
	order.moved += pop.size
	order.idle = 0
	var from: Province = state.provinces[pop.province]
	if order.forced:
		RecordsMechanic.count(from, "died", pop.size * rules.forced_deaths)
		RecordsMechanic.note_change(state, from.owner, "Deaths in forced moves", -pop.size * rules.forced_deaths)
		pop.size *= 1.0 - rules.forced_deaths
		pop.savings *= rules.forced_savings
	SettlingMechanic.go(state, country, pop, from, to)
	if CharterMechanic.settlers_owed(state, country, culture) > 0.0:
		country.charters[culture].done = PoliticsMechanic.months(state)
	if order.moved >= order.wanted - normal * 0.5:
		_finish(state, country, culture, "")


static func _next(state: GameState, country: Country, culture: String, order: Dictionary) -> Pop:
	## Those who gain most go first. Invited people stay at home if they would lose by it.
	var to: Province = state.provinces[order.province]
	var must: bool = order.forced or CharterMechanic.settlers_owed(state, country, culture) > 0.0
	var best: Pop = null
	var most := -INF if must else 0.0
	for place in country.provinces:
		if place.id == order.province or state.revolts.has(place.id) or place.occupier != "":
			continue
		for pop in place.pops:
			if pop.culture != culture or SettlingMechanic.kind_of(state, pop) != "families":
				continue
			var gain := SettlingMechanic.life_there(state, country, to, pop) - SettlingMechanic.life_at_home(state, place, pop) + float(rules_of(state).grant_draws)
			if gain > most:
				most = gain
				best = pop
	return best


static func _finish(state: GameState, country: Country, culture: String, why: String) -> void:
	var order: Dictionary = country.resettling[culture]
	country.resettling.erase(culture)
	state.log_event(country.id, ("%d %s have gone to %s. %s" % [roundi(order.moved), state.cultures[culture].name, state.provinces[order.province].name, why]).strip_edges(),
		"settling", order.province, culture)


# --- What force leaves behind ---

static func militancy(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	var country: Country = context.country
	if not country.removed.has(pop.culture):
		return {}
	var rules := rules_of(state)
	var memory: Dictionary = country.removed[pop.culture]
	var left: float = 1.0 - (PoliticsMechanic.months(state) - memory.month) / (rules.forced_years * 12.0)
	if left <= 0.0:
		return {}
	return {"Moved by force": (rules.forced_angers if pop.province == memory.province else rules.forced_angers_kin) * left}


# --- Words ---

static func lines(state: GameState, country: Country, culture: String, province: String, wanted: float, forced: bool) -> PackedStringArray:
	## What an order would do, with numbers.
	var rules := rules_of(state)
	var result := PackedStringArray()
	var place: Province = state.provinces[province]
	var people := elsewhere(state, country, culture, province)
	var going := minf(wanted, people)
	result.append("%s has room for %d of them. %d could go." % [place.name, roundi(room(state, country, place, culture)), roundi(people)])
	var cost := price(state, country, culture, forced)
	result.append("%s Up to %d a year." % ["Cost %d coins for %d people." % [roundi(going * cost), roundi(going)] if cost > 0.0 else "Their charter obliges them to go, so it costs nothing.",
		roundi(yearly(state, country, culture, people, forced))])
	if forced:
		result.append("%d%% die on the way, and they lose half of what they have saved." % roundi(rules.forced_deaths * 100.0))
		result.append("Militancy of those moved %+.1f, and of all other %s in the country %+.1f. It fades over %d years." % [rules.forced_angers, state.cultures[culture].name, rules.forced_angers_kin, int(rules.forced_years)])
	elif cost > 0.0:
		result.append("Only those who expect a better life in %s will go." % place.name)
	return result


static func status(state: GameState, country: Country, culture: String) -> String:
	var order: Dictionary = country.resettling[culture]
	var text := "Being sent to %s%s: %d of %d have gone." % [state.provinces[order.province].name, " by force" if order.forced else "", roundi(order.moved), roundi(order.wanted)]
	var problem := stopped_by(state, country, culture, order.province)
	if problem == "" and country.treasury < state.rules.pops.normal_size * price(state, country, culture, order.forced):
		problem = "The treasury cannot pay for the journey."
	elif problem == "" and order.idle > 6:
		problem = "Nobody has wanted to go for %d months." % order.idle
	return "%s %s" % [text, problem] if problem != "" else text
