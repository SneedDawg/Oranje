class_name ClientMechanic
extends RefCounted
## Client states: nations that a country makes out of its own provinces and keeps as subjects.
## The types, prices and origins are in data/clients.json, and the nations of the past in data/former_nations.json.
## Each type is also a kind of agreement (see SubjectMechanic), so tribute, war and Liberty Desire need nothing new here.
##
## A plan is what somebody wants to make: {provinces: [ids], type, origin, former, name}. origin and former may be left
## out, and then the first of identities() counts. name is what the player typed, or empty.
## Country.founding is {origin, former, by, month, type, people, typed, story, government, seats}, and empty for a nation from countries.json.


static func bring_in_types(state: GameState) -> void:
	## Every type becomes a kind of agreement, with what all of them share.
	for type: String in state.client_rules.get("types", {}):
		var kind: Dictionary = {"group": "subjects", "client": true, "subject": true, "led": true, "no_attack": true, "defends": true,
			"from_gives": true, "stronger": 0.0, "notice": 0, "breaks": 0, "needs": 0}
		kind.merge(state.client_rules.types[type], true)
		state.diplomacy_rules.pacts[type] = kind


static func is_client_kind(state: GameState, kind: String) -> bool:
	return state.client_rules.types.has(kind)


static func type_of(state: GameState, country: String) -> Dictionary:
	## The entry of its type in clients.json, or empty where it is no client.
	if state.countries[country].founding.is_empty():   ## Quick for all the others.
		return {}
	var bond := SubjectMechanic.bond(state, country)
	return state.client_rules.types.get(bond.kind, {}) if not bond.is_empty() else {}


static func clients_of(state: GameState, overlord: String) -> Array[Dictionary]:
	return SubjectMechanic.subjects(state, overlord).filter(func(pact: Dictionary) -> bool: return is_client_kind(state, pact.kind))


static func living_nations(state: GameState) -> int:
	return state.countries.values().filter(func(country: Country) -> bool: return not country.provinces.is_empty()).size()


# --- The land of a plan ---

static func places(state: GameState, ids: Array) -> Array[Province]:
	var result: Array[Province] = []
	for id: String in ids:
		result.append(state.provinces[id])
	return result


static func people_in(land: Array[Province]) -> float:
	var people := 0.0
	for province in land:
		people += province.population()
	return people


static func seat_of(land: Array[Province]) -> Province:
	## Its capital: the province with the most people.
	var best: Province = null
	for province in land:
		if best == null or province.population() > best.population():
			best = province
	return best


static func is_joined(state: GameState, land: Array[Province]) -> bool:
	## Whether one can walk through all of it, or sail between coasts on the same sea tile.
	if land.is_empty():
		return false
	var reached := {land[0].id: true}
	var open: Array[Province] = [land[0]]
	while not open.is_empty():
		var here: Province = open.pop_back()
		var port := Seas.port(state, here.id)
		for province in land:
			if not reached.has(province.id) and (here.neighbours.has(province.id) or port != "" and Seas.port(state, province.id) == port):
				reached[province.id] = true
				open.append(province)
	return reached.size() == land.size()


static func price(state: GameState, land: Array[Province]) -> float:
	return people_in(land) / 1000.0 * state.client_rules.rules.price_per_1000


# --- Who it would be ---

static func formers(state: GameState) -> Dictionary:
	## Id -> {name, map_name, people, ended, land: {province: true}, lasting}: nations of the past, and those that have fallen since.
	var result := {}
	for id: String in state.former_nations:
		if state.countries.has(id):
			continue
		var entry: Dictionary = state.former_nations[id]
		var land := {}
		for area: String in entry.areas:
			for province: String in state.area_provinces.get(area, []):
				land[province] = true
		result[id] = {"name": entry.name, "map_name": entry.map_name, "people": entry.people, "ended": int(entry.ended), "land": land, "lasting": entry.get("lasting", false)}
	var fallen := {}
	for country: Country in state.countries.values():
		if country.provinces.is_empty() and country.first_people != "":
			fallen[country.id] = {"name": country.name, "map_name": country.map_name, "people": country.first_people, "ended": 0, "land": {}, "lasting": false}
	if not fallen.is_empty():
		for province: Province in state.provinces.values():
			for id: String in province.lost_by:
				if fallen.has(id):
					fallen[id].land[province.id] = true
					fallen[id].ended = maxi(fallen[id].ended, (int(province.lost_by[id]) - 1) / 12)
	result.merge(fallen)
	return result


static func is_remembered(state: GameState, former: Dictionary) -> bool:
	return former.lasting or state.calendar.year - former.ended <= int(state.client_rules.rules.years_remembered)


static func leading_people(state: GameState, seat: Province) -> String:
	## The people that is the majority there, or empty.
	var culture := seat.largest_culture()
	return culture if culture != "" and seat.people_by("culture")[culture] > seat.population() * state.client_rules.rules.majority else ""


static func identities(state: GameState, country: String, ids: Array) -> Array[Dictionary]:
	## Everyone this land could belong to, best first: {origin, former, people, name, map_name, why}. The last is always an administrative unit.
	var land := places(state, ids)
	var result: Array[Dictionary] = []
	if land.is_empty():
		return result
	var seat := seat_of(land)
	var people := leading_people(state, seat)
	var past := formers(state)
	var had_a_state := false
	for id: String in past:
		if past[id].people != people or people == "":
			continue
		had_a_state = true
		if past[id].land.has(state.countries[country].capital):   ## The country itself is what became of it.
			continue
		if past[id].land.has(seat.id) and is_remembered(state, past[id]):
			result.append({"origin": "restored", "former": id, "people": people, "name": past[id].name, "map_name": past[id].map_name,
				"why": "It ruled %s until %d." % [seat.name, past[id].ended] if not past[id].lasting else "It ruled %s before it joined others in %d." % [seat.name, past[id].ended]})
	had_a_state = had_a_state or state.countries.values().any(func(other: Country) -> bool: return other.first_people == people)
	if people != "" and not had_a_state:
		result.append({"origin": "new", "former": "", "people": people, "name": "%s Nation" % state.cultures[people].name, "map_name": state.cultures[people].name,
			"why": "The %s are the majority in %s and never had a nation of their own." % [state.cultures[people].name, seat.name]})
	result.append({"origin": "unit", "former": "", "people": state.countries[country].first_people, "name": "", "map_name": place_name(state, land), "why": "A part of your country with a government of its own."})
	return result


static func identity(state: GameState, country: String, plan: Dictionary) -> Dictionary:
	## The one the plan names, or the first, with its full name.
	var known := identities(state, country, plan.provinces)
	var chosen: Dictionary = known[0]
	for one in known:
		if one.origin == plan.get("origin", "") and one.former == plan.get("former", ""):
			chosen = one
	if state.client_rules.types[plan.type].get("own_people", false):   ## Whoever fills the land rules it.
		chosen.people = seat_of(places(state, plan.provinces)).largest_culture()
	if chosen.name == "":
		chosen.name = built_name(state, plan.type, places(state, plan.provinces))
	chosen.typed = plan.get("name", "").strip_edges() != ""
	if chosen.typed:
		chosen.name = plan.name.strip_edges()
		chosen.map_name = chosen.name
	return chosen


static func place_name(state: GameState, land: Array[Province]) -> String:
	var seat := seat_of(land)
	return seat.name if land.size() == 1 else String(state.areas[seat.area].name)


static func built_name(state: GameState, type: String, land: Array[Province]) -> String:
	return String(state.client_rules.types[type].title).replace("{place}", place_name(state, land))


# --- Whether it can be made ---

static func problem(state: GameState, country: String, plan: Dictionary) -> String:
	## Why a country cannot make this client now, or "".
	var rules: Dictionary = state.client_rules.rules
	if not state.client_rules.types.has(plan.get("type", "")):
		return "Choose a type."
	var trouble := problem_with_land(state, country, plan.provinces)
	if trouble != "":
		return trouble
	if not SubjectMechanic.bond(state, country).is_empty():
		return "You are a subject yourself, and a subject cannot have subjects."
	if country == state.hospital_rules.country:
		return "Saint Orlane has sworn to rule nobody else."
	if not WarMechanic.wars_of(state, country).is_empty():
		return "Wait until your war is over."
	if living_nations(state) >= int(rules.most_nations):
		return "There are too many nations already."
	trouble = problem_with_type(state, country, plan.provinces, plan.type)
	if trouble != "":
		return trouble
	return ClientTypeMechanic.problem_with_price(state, country, plan.type, price(state, places(state, plan.provinces)))


static func problem_with_province(state: GameState, country: String, id: String) -> String:
	var province: Province = state.provinces[id]
	if province.owner == "" and province.freed >= 1.0 and ClaimMechanic.is_near(state, state.countries[country], province):
		return ""   ## A community of runaways can be recognised where it is.
	if province.owner != country:
		return "%s is not yours." % province.name
	if state.countries[country].capital == id:
		return "%s is your capital." % province.name
	if province.occupier != "":
		return "%s is occupied." % province.name
	if state.revolts.has(id):
		return "There is a rising in %s." % province.name
	return ""


static func problem_with_land(state: GameState, country: String, ids: Array) -> String:
	if ids.is_empty():
		return "Mark some of your provinces on the map."
	for id: String in ids:
		var trouble := problem_with_province(state, country, id)
		if trouble != "":
			return trouble
	var land := places(state, ids)
	if people_in(land) < state.client_rules.rules.least_people:
		return "It needs at least %d people." % int(state.client_rules.rules.least_people)
	if not is_joined(state, land):
		return "The provinces must border on each other or share a sea."
	return ""


static func problem_with_type(state: GameState, country: String, ids: Array, type: String) -> String:
	## Why a new client cannot be of this type, or "".
	var step: Dictionary = state.client_rules.types[type].get("grows_from", {})
	if not step.is_empty():
		return "Only %s can become one, after %d years." % [state.client_rules.types[step.type].words, int(step.years)]
	return ClientTypeMechanic.problem(state, country, ids, type)


static func days_from_capital(state: GameState, country: String, seat: Province) -> float:
	## Over land alone, through its own provinces and those of its clients. INF where only the sea leads there.
	var capital: String = state.countries[country].capital
	if not state.provinces.has(capital):
		return INF
	var ours := {country: true}
	for pact in SubjectMechanic.subjects(state, country):
		ours[pact.b] = true
	var days := {capital: 0.0}
	var done := {}
	while true:
		var here := ""
		for id: String in days:
			if not done.has(id) and (here == "" or days[id] < days[here]):
				here = id
		if here == "" or here == seat.id:
			return days.get(seat.id, INF)
		done[here] = true
		for id in state.provinces[here].neighbours:
			if ours.has(state.provinces[id].owner):
				days[id] = minf(days.get(id, INF), days[here] + Travel.step_days(state, here, id))
	return INF


# --- What it would change, for the interface and for computer rulers ---

static func preview(state: GameState, country: String, plan: Dictionary) -> Dictionary:
	## {people, price, control: [now, then], income: [now, then], soldiers, liberty}. Income is coins a month for the overlord, after officials and defences.
	var owner: Country = state.countries[country]
	var type: Dictionary = state.client_rules.types[plan.type]
	var land := places(state, plan.provinces)
	var people := people_in(land)
	var result := {"people": people, "price": price(state, land), "soldiers": 0.0, "control": [0.0, 0.0], "income": [0.0, 0.0]}
	var seat := seat_of(land)
	var days := Travel.days_from(state, seat) if seat.owner != "" else {seat.id: 0.0}
	var our_people := 0.0
	var governed := 0.0
	var trade := 0.0
	var taxes := 0.0
	var minds := [0.0, 0.0]   ## Consciousness and militancy.
	for province in land:
		var soldiers := RevoltMechanic.soldiers_in(state, province)
		var control := maxf(state.public_works.control.lowest, 1.0 - ControlMechanic.loss(state, owner, days.get(province.id, INF)))
		if soldiers >= ArmyMechanic.LEAST_GARRISON:
			control = maxf(control, type.get("garrison_control", 0.0))
		var share := province.population() / maxf(people, 1.0)
		result.soldiers += soldiers
		var ours := province.owner == country
		result.control[0] += province.control * share
		result.control[1] += control * share
		if ours:
			our_people += province.population()
			governed += province.population() * GovernmentMechanic.officials_reach(state, province)
			result.income[0] += province.taxable * province.control * FactorMechanic.passes_on(state, province) - FortMechanic.level(state, province).get("upkeep", 0.0)
		taxes += province.taxable * control
		if type.has("trade_tribute") and state.markets.has(province.market):
			trade += province.people_in("merchants") * TradeMechanic.each_earns(state.market_at(province), province.owner)
		for pop in province.pops:
			minds[0] += pop.consciousness * pop.size
			minds[1] += pop.militancy * pop.size
	if type.has("trade_tribute"):
		result.income[1] = trade * type.trade_tribute
	else:
		result.income[1] = taxes * type.get("fixed_tribute", type.tribute)
	result.income[0] -= governed * GovernmentMechanic.cost_of_one(state, owner) * owner.spends.officials
	result.our_people = our_people
	var rules: Dictionary = state.diplomacy_rules.liberty
	var origin: Dictionary = state.client_rules.origins[identity(state, country, plan).origin]
	var seated: bool = (AssemblyMechanic.exists(owner) or type.has("seats")) and type.get("assembly", true)
	var sum: float = minds[0] / maxf(people, 1.0) * (rules.consciousness_with_assembly if seated else rules.consciousness) + maxf(0.0, minds[1] / maxf(people, 1.0) + origin.militancy) * rules.militancy
	sum += clampf(result.income[1] / maxf(taxes, 1.0), 0.0, 0.5) * 100.0 * rules.tribute + type.get("liberty", 0.0) + origin.liberty + crowd(state, clients_of(state, country).size() + 1)
	sum += rules.strength * clampf(people / maxf(state.population_of(country) - people, 1.0), 0.0, 1.0)
	result.liberty = clampf(sum, 0.0, rules.start_most)
	return result


static func crowd(state: GameState, clients: int) -> float:
	## Liberty Desire that every client gains because there are so many.
	return maxi(0, clients - int(state.client_rules.rules.free)) * float(state.client_rules.rules.each_more)


static func liberty_parts(state: GameState, pact: Dictionary) -> Dictionary:
	## What being a client adds to the reasons in SubjectMechanic.liberty_parts.
	var parts := {}
	var client: Country = state.countries[pact.b]
	if not is_client_kind(state, pact.kind) or client.founding.is_empty():
		return parts
	var rules: Dictionary = state.client_rules.rules
	var origin: Dictionary = state.client_rules.origins[client.founding.origin]
	if state.client_rules.types[pact.kind].has("liberty"):
		parts["It governs itself"] = float(state.client_rules.types[pact.kind].liberty)
	if origin.liberty != 0:
		parts[origin.words] = float(origin.liberty)
	var crowded := crowd(state, clients_of(state, pact.a).size())
	if crowded > 0.0:
		parts["Your many clients"] = crowded
	if state.client_rules.types[pact.kind].get("grows", false):
		var times := state.population_of(client.id) / maxf(client.founding.people, 1.0)
		if times > 1.0:
			parts["Its growth"] = minf(rules.growth_most, rules.growth * log(times) / log(2.0))
	return parts


# --- Making it ---

static func found(state: GameState, country: String, plan: Dictionary, overlord := "") -> String:
	## Makes the client and returns its id. The plan must have no problem(). overlord: who it answers to when a peace
	## treaty takes the land from country, and then it costs nothing.
	var owner: Country = state.countries[country]
	var forced := overlord != ""
	if not forced:
		overlord = country
	var land := places(state, plan.provinces)
	var who := identity(state, country, plan)
	var people := people_in(land)
	var due: float = preview(state, country, plan).income[1]
	if not forced:
		var payer := ClientTypeMechanic.payer(state, country, plan.type)
		if payer != "":
			owner.estates[payer].purse -= price(state, land)
		else:
			owner.note_money("Clients", -price(state, land))
	var ours: Array[Province] = land.filter(func(province: Province) -> bool: return province.owner == country)
	var share := people_in(ours) / maxf(state.population_of(country), 1.0)
	var client := _new_country(state, owner, who, land)
	client.founding = {"origin": who.origin, "former": who.former, "by": overlord, "month": PoliticsMechanic.months(state), "type": plan.type, "people": people,
		"typed": who.typed, "seats": owner.seats, "story": state.former_nations.get(who.former, {}).get("story", ""),
		"government": state.former_nations.get(who.former, {}).get("government", "")}
	client.first_people = who.people
	client.capital = seat_of(land).id
	_copy_laws(state, owner, client)
	_share_goods(state, owner, client, share)
	_govern(state, client, plan.type)
	state.trust[client.id] = float(state.diplomacy_rules.trust.start)
	StandingMechanic.forget(state, client.id)
	for unit in state.units_of(country):   ## Soldiers and porters who stand there stay there.
		if not unit.at_sea and not NavyMechanic.is_ship(state, unit) and unit.province() in plan.provinces:
			RecordsMechanic.note_change(state, country, "Soldiers who joined another nation", -unit.pop.size)
			RecordsMechanic.note_change(state, client.id, "Soldiers from another nation", unit.pop.size)
			unit.country = client.id
			unit.route.clear()
			unit.days_left = 0
	for province in land:
		if province.owner == "":
			_recognise(state, client, province)
			continue
		var control := province.control
		PeaceMechanic.hand_over(state, province, client.id, country, true)
		if not forced:
			province.lost_by.erase(country)   ## Given away, so it is no loss.
		province.control = control
	ClientTypeMechanic.began(state, state.countries[overlord], client, land, plan.type)
	if client.faith != "":
		client.faith = _main_faith(land, client.faith)
	var origin: Dictionary = state.client_rules.origins[who.origin]
	if origin.militancy != 0:
		for province in land:
			for pop in province.pops:
				if pop.culture == who.people:
					UnrestMechanic.stir(pop, origin.militancy)
	settle_in(state, client)
	DiplomacyMechanic.sign_pact(state, plan.type, overlord, client.id)
	SubjectMechanic.bond(state, client.id).sum = due
	var text := "%s has been founded as %s of %s, with %d people. Its capital is %s." % [client.name, state.client_rules.types[plan.type].words,
		state.countries[overlord].name, roundi(people_in(land)), state.provinces[client.capital].name]
	NationMechanic.announce(state, client, text, country if forced and not ours.is_empty() else "")
	return client.id


static func found_before_the_game(state: GameState, entry: Dictionary) -> void:
	## A client that stands when the game begins, from "clients" in data/countries.json: {by, type, provinces, years, name}.
	## It costs nothing and is no news. years: how long ago it was made.
	var owner: Country = state.countries[entry.by]
	var money := owner.treasury
	var budget := owner.budget.duplicate(true)
	var told := {}
	for id: String in state.countries:
		told[id] = state.countries[id].events.size()
	var notices := state.notices.size()
	var id := found(state, entry.by, {"provinces": entry.provinces, "type": entry.type, "origin": "unit", "name": entry.get("name", "")})
	owner.treasury = money - state.countries[id].treasury
	owner.budget = budget
	for one: String in state.countries:
		state.countries[one].events.resize(told.get(one, 0))
	state.notices.resize(notices)
	var since: int = PoliticsMechanic.months(state) - int(entry.get("years", 0)) * 12
	state.countries[id].founding.month = since
	SubjectMechanic.bond(state, id).since = since


static func settle_in(state: GameState, country: Country) -> void:
	## What a nation made during play still needs once it has its land.
	state.presence[country.id] = {}
	state.presence[country.id] = PresenceMechanic.targets_of(state, country.id, PresenceMechanic.strengths_of_all(state))
	state.sea_days.clear()
	InstitutionMechanic.count(state, country)
	EstateMechanic.run_country(state, country.id)
	country.effects = EstateDeals.effects_of(state, country)


static func _recognise(state: GameState, client: Country, province: Province) -> void:
	## Land without a state joins the new nation, as when a claim succeeds.
	SettlingMechanic.forget(province)
	state.give_province(province, client.id)
	ClaimMechanic.bring_food(state, client, province)
	OwnersMechanic.join_nation(state, client, province)
	LandMechanic.join_nation(state, province)
	for id: String in state.claims.keys():
		if state.claims[id].province == province.id:
			state.log_event(id, "Your claim to %s has failed. It belongs to %s now." % [province.name, client.name], "claim", province.id)
			ClaimMechanic.stop(state, state.countries[id])


static func _new_country(state: GameState, owner: Country, who: Dictionary, land: Array[Province]) -> Country:
	## A fresh country, or the one that fell and comes back with its colour, its news and its memories.
	## owner: whose land it was, or null.
	var client: Country = state.countries.get(who.former)
	if client == null:
		client = Country.new()
		client.id = who.former if who.former != "" else "client_%d" % state.next_client
		state.next_client += 1
		var past: Dictionary = state.former_nations.get(who.former, {})
		client.style = past.get("style", owner.style if owner != null and (who.origin == "unit" or state.cultures[who.people].has("parents")) else "native")
		client.color = Color(past.color) if past.has("color") else free_color(state)
		state.countries[client.id] = client
	client.name = _free_name(state, client, who.name)
	client.map_name = who.map_name
	client.assembly = {}
	client.estates.clear()
	client.claims_reset()
	client.last_war = PoliticsMechanic.months(state)
	return client


static func _free_name(state: GameState, client: Country, name: String) -> String:
	var tried := name
	var count := 2
	while state.countries.values().any(func(other: Country) -> bool: return other != client and other.name == tried):
		tried = "%s %d" % [name, count]
		count += 1
	return tried


static func free_color(state: GameState) -> Color:
	## The colour that differs most from those of all living nations.
	var taken: Array[Color] = []
	for country: Country in state.countries.values():
		if not country.provinces.is_empty():
			taken.append(country.color)
	var best := Color.GRAY
	var most := -1.0
	for hue in 24:
		for look: Vector2 in [Vector2(0.7, 0.75), Vector2(0.45, 0.85), Vector2(0.75, 0.45)]:
			var color := Color.from_hsv(hue / 24.0, look.x, look.y)
			var nearest := INF
			for other in taken:
				nearest = minf(nearest, Vector3(color.r - other.r, color.g - other.g, color.b - other.b).length())
			if nearest > most:
				most = nearest
				best = color
	return best


static func _copy_laws(state: GameState, owner: Country, client: Country) -> void:
	for kind: String in state.laws.menu:
		var field: String = state.laws.menu[kind].field
		client.set(field, owner.get(field))
	for field: String in ["tariff", "learning", "war_pay", "society", "faith", "assembly_name", "seats", "veto", "trust", "officials_paid"]:
		client.set(field, owner.get(field))
	for field: String in ["spending", "spends", "taxes", "beliefs", "embraced", "told_of", "techs", "research"]:
		client.set(field, owner.get(field).duplicate(true))
	client.customs.assign(owner.customs)
	client.usual_marriage_law = client.marriage_law
	client.usual_caste_law = client.caste_law
	client.usual_immigration_law = client.immigration_law
	client.usual_tariff = client.tariff
	client.law_changed = state.calendar.year
	client.starting_privileges = {}
	for estate: String in owner.estates:
		client.starting_privileges[estate] = owner.estates[estate].privileges.keys()


static func _share_goods(state: GameState, owner: Country, client: Country, share: float) -> void:
	## The treasury is divided by the number of people. Grain stays in the provinces where it lies.
	var coins := maxf(0.0, owner.treasury) * share
	owner.note_money("Clients", -coins)
	client.treasury = maxf(0.0, client.treasury) + coins
	client.granary_open = owner.granary_open
	DebtMechanic.share_out(owner, client, share)


static func _main_faith(land: Array[Province], otherwise: String) -> String:
	var everyone: Array[Pop] = []
	for province in land:
		everyone.append_array(province.pops)
	var faith := FaithMechanic.largest(FaithMechanic.followers(everyone))
	return faith if faith != "" else otherwise


static func _govern(state: GameState, client: Country, type: String) -> void:
	## Puts the government of a type in place.
	var entry: Dictionary = state.client_rules.types[type]
	client.ruler = entry.ruler
	var laws: Dictionary = entry.get("laws", {})
	for kind: String in laws:
		if PoliticsMechanic.problem_with_law(state, client, kind, laws[kind]) == "":
			client.set(state.laws.menu[kind].field, laws[kind])
	ClientTypeMechanic.govern(state, client, type)
	client.assembly = {}


# --- Later life ---

static func run(state: GameState, pact: Dictionary) -> void:
	## Every month, for each client.
	var type: Dictionary = state.client_rules.types[pact.kind]
	var client: Country = state.countries[pact.b]
	var now := PoliticsMechanic.months(state)
	if type.get("copies_laws", false) and state.calendar.month == 1:
		_follow_laws(state, pact)
	if type.has("ends_after"):
		var left: int = pact.get("type_since", pact.since) + int(type.ends_after) * 12 - now
		if left <= 0:
			set_type(state, pact, type.becomes)
		elif left == int(state.client_rules.rules.warned_months):
			state.log_event(pact.a, "%s will stop being %s in %d months. It becomes %s unless you choose another type in the Nations tab." % [client.name, type.words, left, state.client_rules.types[type.becomes].words], "diplomacy", client.capital)
	ClientTypeMechanic.run(state, pact)   ## Last, because a bankrupt company ends here.


static func _follow_laws(state: GameState, pact: Dictionary) -> void:
	var owner: Country = state.countries[pact.a]
	var client: Country = state.countries[pact.b]
	var changed: Array[String] = []
	for kind: String in state.laws.menu:
		var law := PoliticsMechanic.current(state, owner, kind)
		if PoliticsMechanic.current(state, client, kind) != law and Commands.decree_law(state, client.id, kind, law) == "":
			changed.append("%s law: %s" % [state.laws.menu[kind].name, state.laws[kind][law].name])
	if not changed.is_empty():
		for id: String in [pact.a, pact.b]:
			state.log_event(id, "%s has taken over laws of %s. %s." % [client.name, owner.name, ". ".join(changed)], "routine", client.capital)


static func problem_with_change(state: GameState, pact: Dictionary, type: String) -> String:
	## Why a client cannot become another type now, or "".
	if pact.kind == type:
		return "It is %s already." % state.client_rules.types[type].words
	var step := ClientTypeMechanic.problem_with_step(state, pact, type)
	if step != "":
		return step
	var since: int = PoliticsMechanic.months(state) - int(pact.get("type_since", pact.since))
	var wait: int = int(state.client_rules.rules.change_years) * 12
	var ending: bool = state.client_rules.types[pact.kind].has("ends_after")   ## Those that end can be changed in their last year.
	if since < wait - (int(state.client_rules.rules.warned_months) if ending else 0):
		return "A client keeps its type for %d years. Years left: %d." % [int(state.client_rules.rules.change_years), ceili((wait - since) / 12.0)]
	if not WarMechanic.wars_of(state, pact.b).is_empty():
		return "Wait until its war is over."
	return ClientTypeMechanic.problem(state, pact.a, state.countries[pact.b].provinces.map(func(province: Province) -> String: return province.id), type)


static func set_type(state: GameState, pact: Dictionary, type: String) -> void:
	var client: Country = state.countries[pact.b]
	var before := client.name
	pact.kind = type
	DiplomacyMechanic.pacts_changed(state)
	pact.sum = client.budget.get("Taxes", 0.0) * state.client_rules.types[type].get("fixed_tribute", 0.0)
	pact.type_since = PoliticsMechanic.months(state)
	client.founding.type = type
	if client.founding.origin == "unit" and not client.founding.typed:
		client.name = _free_name(state, client, built_name(state, type, client.provinces))
	_govern(state, client, type)
	client.effects = EstateDeals.effects_of(state, client)
	SubjectMechanic.tell(state, pact, "%s is now %s of %s%s." % [before, state.client_rules.types[type].words, state.countries[pact.a].name, "" if client.name == before else " and is called %s" % client.name])


static func problem_with_taking_back(state: GameState, pact: Dictionary) -> String:
	## Why its land cannot be taken back in peace now, or "".
	var rules: Dictionary = state.client_rules.rules
	if state.client_rules.types[pact.kind].get("final", false):
		return "%s governs itself for good." % state.countries[pact.b].name
	var years := (PoliticsMechanic.months(state) - int(pact.since)) / 12
	if years < int(rules.take_back_years):
		return "It has been a client for %d years. Taking it back in peace needs %d." % [years, int(rules.take_back_years)]
	if pact.liberty >= rules.take_back_below:
		return "Its Liberty Desire is %d. Taking it back in peace needs less than %d." % [roundi(pact.liberty), int(rules.take_back_below)]
	if not WarMechanic.wars_of(state, pact.b).is_empty():
		return "Wait until its war is over."
	if state.countries[pact.b].provinces.any(func(province: Province) -> bool: return state.revolts.has(province.id)):
		return "Wait until the rising there is over."
	return ""


static func take_back(state: GameState, pact: Dictionary) -> void:
	## Its land, people, soldiers and coins become the overlord's again.
	var owner: Country = state.countries[pact.a]
	var client: Country = state.countries[pact.b]
	DiplomacyMechanic.end_pact(state, pact)
	ClientTypeMechanic.ended(state, owner, client, pact.kind)
	join(state, owner, client)
	SubjectMechanic.tell(state, pact, "%s is part of %s again." % [client.name, owner.name])


static func join(state: GameState, owner: Country, client: Country) -> void:
	## One nation goes up in another, with its land, people, soldiers and coins.
	for other in DiplomacyMechanic.pacts_of(state, client.id):
		DiplomacyMechanic.end_pact(state, other)
	for unit in state.units_of(client.id):
		RecordsMechanic.note_change(state, client.id, "Soldiers who joined another nation", -unit.pop.size)
		RecordsMechanic.note_change(state, owner.id, "Soldiers from another nation", unit.pop.size)
		unit.country = owner.id
	var coins := maxf(0.0, client.treasury)
	client.note_money("Clients", -coins)
	owner.note_money("Clients", coins)
	DebtMechanic.join(client, owner)
	for province: Province in client.provinces.duplicate():
		var control := province.control
		PeaceMechanic.hand_over(state, province, owner.id, client.id, true)
		province.control = control


static func garrison_wanted(state: GameState, country: Country) -> int:
	## Companies a client of its type tries to keep.
	var type := type_of(state, country.id)
	if not type.has("garrison_people"):
		return 0
	return ceili(people_in(country.provinces) / type.garrison_people / state.rules.pops.normal_size)


# --- How computer nations use them ---

static func rule(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Once a year: a nation gives land it has long failed to hold a government of its own.
	var rules: Dictionary = state.client_rules.rulers
	for province in country.provinces:
		province.weak_years = province.weak_years + 1 if maxf(province.control, province.control_target) < rules.weak_below else 0
	if country.founding.is_empty():
		for pact in clients_of(state, country.id):   ## A grown colony that wants more freedom gets some before it asks for all.
			if pact.liberty >= rules.frees_at:
				for type: String in state.client_rules.types:
					if state.client_rules.types[type].has("grows_from") and problem_with_change(state, pact, type) == "":
						set_type(state, pact, type)
						return
	if not ruler.has("client") or clients_of(state, country.id).size() >= int(rules.most) or living_nations(state) >= int(rules.most_nations) \
			or PoliticsMechanic.months(state) - country.last_client < int(rules.rest_years) * 12 or not SubjectMechanic.bond(state, country.id).is_empty():
		return
	var best: Array = []
	var most := 0.0
	var seen := {}
	for province in country.provinces:
		if seen.has(province.id) or not _is_weak(state, country, province):
			continue
		var land: Array = [province.id]
		seen[province.id] = true
		var at := 0
		while at < land.size() and land.size() < int(rules.most_provinces):
			for id in state.provinces[land[at]].neighbours:
				if not seen.has(id) and state.provinces[id].owner == country.id and _is_weak(state, country, state.provinces[id]) and land.size() < int(rules.most_provinces):
					seen[id] = true
					land.append(id)
			at += 1
		var people := people_in(places(state, land))
		if people > most:
			most = people
			best = land
	if most < rules.least_people or country.treasury < price(state, places(state, best)) + rules.treasury_left * RulerMechanic.monthly_costs(country):
		return
	var types: Array = ruler.client.duplicate()
	types.append_array(rules.otherwise.filter(func(type: String) -> bool: return not types.has(type)))
	for type: String in types:
		if Commands.create_client(state, country.id, {"provinces": best, "type": type}) == "":
			country.last_client = PoliticsMechanic.months(state)
			return


static func _is_weak(state: GameState, country: Country, province: Province) -> bool:
	return province.weak_years >= int(state.client_rules.rulers.weak_years) and problem_with_province(state, country.id, province.id) == ""
