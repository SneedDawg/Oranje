class_name NationMechanic
extends RefCounted
## Nations that form on their own. A region whose rebels want to leave founds one when it has held out long enough, and
## peoples without a state form a confederation after a nation took their land. The numbers are in data/nations.json.
## ClientMechanic makes nations on purpose, and both use its steps. A party is described in RebellionMechanic.


# --- A region that leaves ---

static func is_neglected(state: GameState, province: Province) -> bool:
	## Its people have governed themselves for so long that they want to go on doing so.
	return province.neglected >= int(state.nation_rules.breakaway.neglect_years) * 12


static func note_neglect(state: GameState, province: Province) -> void:
	## Every month. Good years count against bad ones.
	province.neglected = maxi(0, province.neglected + (1 if province.control < state.nation_rules.breakaway.neglect_below else -1))


static func accepts(state: GameState, to: String, country: String, land: Array) -> bool:
	## Whether a nation takes in provinces that leave another: it must lie near and not be bound to the state they leave.
	if to == "" or not state.countries.has(to) or state.countries[to].provinces.is_empty():
		return false
	if DiplomacyMechanic.pacts_between(state, to, country).any(func(pact: Dictionary) -> bool: return state.diplomacy_rules.pacts[pact.kind].group in ["safety", "subjects"]):
		return false
	return land.any(func(province: Province) -> bool: return ClaimMechanic.is_near(state, state.countries[to], province))


static func home_of(state: GameState, country: String, party: Dictionary) -> String:
	## The nation they will join, or "".
	var to: String = party.lead.demand.get("to", "")
	return to if accepts(state, to, country, party.provinces) else ""


static func land_of(state: GameState, country: Country, party: Dictionary) -> Array[Province]:
	## What leaves with them: the provinces they hold, and those that border on them where most people back the revolt
	## and no soldiers stand.
	var shares := SympathyMechanic.area(state, country, party)
	var result: Array[Province] = []
	result.assign(party.provinces)
	var at := 0
	while at < result.size():
		for id in result[at].neighbours:
			var next: Province = state.provinces[id]
			if next in result or shares.get(id, 0.0) < state.nation_rules.breakaway.comes_along or id == country.capital or next.occupier != "":
				continue
			if RevoltMechanic.soldiers_in(state, next) >= state.rules.revolts.prevented_by_least or RebellionMechanic.is_held(state, id):
				continue
			result.append(next)
		at += 1
	return result


static func plan(state: GameState, country: Country, party: Dictionary) -> Dictionary:
	## The nation they would found: {name, map_name, people, origin, former, land}, or empty when they are too few.
	if RebellionMechanic.aim_of(party.lead) != "leave" or ClientMechanic.living_nations(state) >= int(state.client_rules.rules.most_nations):
		return {}
	var community := 0.0
	for id: String in SympathyMechanic.area(state, country, party):
		community += state.provinces[id].population()
	if community < state.nation_rules.breakaway.least_people:
		return {}
	var land := land_of(state, country, party)
	var ids := land.map(func(province: Province) -> String: return province.id)
	var who: Dictionary = ClientMechanic.identities(state, country.id, ids)[0]
	if who.origin == "unit":
		who.people = ClientMechanic.seat_of(land).largest_culture()
		who.map_name = ClientMechanic.seat_of(land).name
		who.name = "Free State of %s" % who.map_name
	who.land = land
	return who


static func break_away(state: GameState, country: Country, who: Dictionary) -> String:
	## Founds the nation of a plan() and returns its id. The old state gives up the land, and may win it back in a later war.
	var rules: Dictionary = state.nation_rules.breakaway
	var land: Array[Province] = who.land
	var people := ClientMechanic.people_in(land)
	var before := state.population_of(country.id)
	var nation := ClientMechanic._new_country(state, country, who, land)
	_begin(state, nation, who, land, "breakaway", country.id)
	ClientMechanic._copy_laws(state, country, nation)
	nation.veto = false
	if nation.seats == "":
		nation.seats = rules.seats
		nation.assembly_name = rules.assembly_name
	nation.ruler = _example(state, country, who.people, rules.ruler[nation.style])
	ClientMechanic._share_goods(state, country, nation, people / maxf(before, 1.0))
	nation.treasury = maxf(nation.treasury, people * rules.coins_per_person)
	for province in land:
		PeaceMechanic.hand_over(state, province, nation.id, country.id, true)
		RevoltMechanic._leave_its_land(state, province, country.id)
	if nation.faith != "":
		nation.faith = ClientMechanic._main_faith(land, nation.faith)
	_settle_in(state, nation)
	if not country.provinces.is_empty():
		state.truces[WarMechanic.pair(country.id, nation.id)] = PoliticsMechanic.months(state) + int(rules.truce_years) * 12
		DiplomacyMechanic.remember(state, country.id, nation.id, "Broke away from it", rules.standing)
	var text := "%s has broken away from %s, with %s and %d people. Its capital is %s." % [nation.name, country.name, _provinces(land.size()), roundi(people), state.provinces[nation.capital].name]
	state.log_event(country.id, text, "nation_born", nation.capital, who.people)
	state.log_abroad(country.id, text, nation.capital, who.people)
	if country.id == state.player:
		_ask_the_player(state, country, nation, people / maxf(before, 1.0))
	return nation.id


static func _example(state: GameState, country: Country, people: String, otherwise: String) -> String:
	## The way a living nation of the same people is run.
	for other: Country in state.countries.values():
		if other != country and other.first_people == people and not other.provinces.is_empty() and other.founding.is_empty():
			return other.ruler
	return otherwise


static func _provinces(count: int) -> String:
	return "1 province" if count == 1 else "%d provinces" % count


# --- Which side the player guides ---

static func _ask_the_player(state: GameState, country: Country, nation: Country, share: float) -> void:
	if country.provinces.is_empty():
		guide(state, nation.id)
	elif share >= state.nation_rules.breakaway.choose_from:
		EventMechanic.fire(state, country, "nation_splits", nation.first_people, nation.capital, {"nation": nation.id, "left": roundi(share * 100.0)})


static func guide(state: GameState, to: String) -> void:
	## The player goes on as another nation. The computer takes over the old one.
	state.player = to
	state.offers.clear()
	state.calls.clear()
	state.notices.clear()
	state.log_event(to, "You now guide %s." % state.countries[to].name, "nation_born", state.countries[to].capital, state.countries[to].first_people)


static func side_line(state: GameState, country: Country) -> String:
	## What guiding a side means, for the card.
	var soldiers := 0.0
	for unit in state.units_of(country.id):
		if ArmyMechanic.kind(state, unit).category == "soldiers":
			soldiers += unit.pop.size
	return "%s: %s people in %s, %s coins, %s soldiers. The computer runs the other side." % [country.name, _number(state.population_of(country.id)), _provinces(country.provinces.size()),
		_number(country.treasury), _number(soldiers)]


static func _number(value: float) -> String:
	return String.num_int64(roundi(value))


# --- Peoples without a state ---

static func run(state: GameState) -> void:
	## Once a year, for every people that lost land lately.
	var rules: Dictionary = state.nation_rules.confederation
	if state.calendar.month != 1 or ClientMechanic.living_nations(state) >= int(rules.most_nations):
		return
	var wronged := grievances(state)
	for people: String in wronged:
		if state.rng.randf() < rules.yearly:
			var land := confederates(state, people)
			if not land.is_empty():
				confederate(state, people, land, wronged[people])


static func grievances(state: GameState) -> Dictionary:
	## People -> the nation that last took land from it, within the years that this moves them.
	var result := {}
	var latest := {}
	var since: int = PoliticsMechanic.months(state) - int(state.nation_rules.confederation.within_years) * 12
	for province: Province in state.provinces.values():
		if province.owner == "" or province.lost_land.is_empty() or province.lost_land.since < since:
			continue
		for people: String in province.lost_land.people:
			if province.lost_land.since > latest.get(people, -100000) and state.countries[province.owner].first_people != people:
				latest[people] = province.lost_land.since
				result[people] = province.owner
	return result


static func confederates(state: GameState, people: String) -> Array[Province]:
	## The connected land without a state where this people is the largest, around its greatest town and in a few areas at
	## most. Empty when they are too few.
	var rules: Dictionary = state.nation_rules.confederation
	var open := {}
	for province: Province in state.provinces.values():
		if province.owner == "" and province.largest_culture() == people:
			open[province.id] = true
	var best: Array[Province] = []
	while not open.is_empty():
		var group := _connected(state, open, state.provinces[open.keys()[0]], 0)
		for province in group:
			open.erase(province.id)
		if ClientMechanic.people_in(group) > ClientMechanic.people_in(best):
			best = group
	if ClientMechanic.people_in(best) < rules.least_people:
		return []
	var ids := {}
	for province in best:
		ids[province.id] = true
	best = _connected(state, ids, ClientMechanic.seat_of(best), int(rules.most_areas))
	if ClientMechanic.people_in(best) < rules.least_people:
		best.clear()
	return best


static func _connected(state: GameState, among: Dictionary, from: Province, most_areas: int) -> Array[Province]:
	## Everything among these ids that connects to a province, nearest first. most_areas: 0 for no limit.
	var result: Array[Province] = [from]
	var areas := {from.area: true}
	var at := 0
	while at < result.size():
		for id in result[at].neighbours:
			var next: Province = state.provinces[id]
			if not among.has(id) or next in result or most_areas > 0 and not areas.has(next.area) and areas.size() >= most_areas:
				continue
			areas[next.area] = true
			result.append(next)
		at += 1
	return result


static func confederate(state: GameState, people: String, land: Array[Province], against := "") -> String:
	## Founds the confederation and returns its id. against: the nation that took their land.
	var rules: Dictionary = state.nation_rules.confederation
	var number := ClientMechanic.people_in(land)
	var who := _confederacy(state, people, land)
	var nation := ClientMechanic._new_country(state, null, who, land)
	_begin(state, nation, who, land, "confederation", against)
	for kind: String in rules.laws:
		nation.set(state.laws.menu[kind].field, rules.laws[kind])
	nation.society = rules.society
	nation.seats = rules.seats
	nation.assembly_name = rules.assembly_name
	nation.ruler = rules.ruler
	nation.law_changed = state.calendar.year
	nation.usual_marriage_law = nation.marriage_law
	nation.usual_caste_law = nation.caste_law
	nation.usual_immigration_law = nation.immigration_law
	for estate: String in state.estate_rules.estates:
		nation.taxes[estate] = float(rules.tax)
	nation.treasury = number * rules.coins_per_person
	nation.market.setup(state.goods)
	nation.market.size = number / state.rules.start.stocks_are_for_people
	for good: String in state.goods:
		nation.market.stock[good] *= nation.market.size
	for province in land:
		ClientMechanic._recognise(state, nation, province)
	nation.faith = ClientMechanic._main_faith(land, "")
	_settle_in(state, nation)
	if against != "":
		DiplomacyMechanic.remember(state, nation.id, against, "Took land from its people", rules.standing)
		if rules.truce_years > 0:
			state.truces[WarMechanic.pair(against, nation.id)] = PoliticsMechanic.months(state) + int(rules.truce_years) * 12
	var why := " after %s took land from them" % state.countries[against].name if against != "" else ""
	state.log_event(state.player, "The %s have formed %s%s. It holds %s and has %d people. Its capital is %s." % [state.cultures[people].name, nation.name, why,
		_provinces(land.size()), roundi(number), state.provinces[nation.capital].name], "nation_abroad", nation.capital, people)
	return nation.id


static func _confederacy(state: GameState, people: String, land: Array[Province]) -> Dictionary:
	## A nation of the past comes back. Otherwise the name of the people, or of the place where that is taken.
	var seat := ClientMechanic.seat_of(land)
	var past := ClientMechanic.formers(state)
	for id: String in past:
		if past[id].people == people and past[id].land.has(seat.id) and ClientMechanic.is_remembered(state, past[id]):
			return {"origin": "restored", "former": id, "people": people, "name": past[id].name, "map_name": past[id].map_name}
	var name: String = state.cultures[people].name
	if state.countries.values().any(func(other: Country) -> bool: return other.first_people == people):
		name = state.areas[seat.area].name
	return {"origin": "new", "former": "", "people": people, "name": "%s Confederacy" % name, "map_name": name}


static func _begin(state: GameState, nation: Country, who: Dictionary, land: Array[Province], origin: String, by: String) -> void:
	var past: Dictionary = state.former_nations.get(who.former, {})
	var story := "%s was founded in %d." % [nation.name, state.calendar.year]
	if origin == "breakaway":
		story = "%s broke away from %s in %d." % [nation.name, state.countries[by].name, state.calendar.year]
	elif by != "":
		story = "The %s joined together in %d, after %s took land from their people." % [state.cultures[who.people].name, state.calendar.year, state.countries[by].name]
	nation.founding = {"origin": origin, "former": who.former, "by": by, "month": PoliticsMechanic.months(state), "type": "", "people": ClientMechanic.people_in(land),
		"typed": false, "seats": "", "story": " ".join([past.get("story", ""), story]).strip_edges(), "government": past.get("government", "")}
	nation.first_people = who.people
	nation.capital = ClientMechanic.seat_of(land).id
	state.trust[nation.id] = float(state.diplomacy_rules.trust.start)
	StandingMechanic.forget(state, nation.id)


static func _settle_in(state: GameState, nation: Country) -> void:
	## They governed themselves before anyone recognised it, so control is at its proper level from the first day.
	ClientMechanic.settle_in(state, nation)
	var targets := ControlMechanic.targets_of(state, nation)
	for province in nation.provinces:
		province.control_target = targets[province.id]
		province.control = targets[province.id]
