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
	province.neglected = maxf(0.0, province.neglected + (state.public_works.factor.neglect if province.factor != "" else 1.0 if province.control < state.nation_rules.breakaway.neglect_below else -1.0))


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


static func _who(state: GameState, country: Country, land: Array[Province]) -> Dictionary:
	## Whose nation this land would be: {name, map_name, people, origin, former, land}.
	var who: Dictionary = ClientMechanic.identities(state, country.id, land.map(func(province: Province) -> String: return province.id))[0]
	if who.origin == "unit":
		who.people = ClientMechanic.seat_of(land).largest_culture()
		who.map_name = ClientMechanic.seat_of(land).name
		who.name = "Free State of %s" % who.map_name
	who.land = land
	return who


static func plan(state: GameState, country: Country, party: Dictionary) -> Dictionary:
	## The nation they would found, or empty when they are too few.
	if RebellionMechanic.aim_of(party.lead) != "leave" or ClientMechanic.living_nations(state) >= int(state.client_rules.rules.most_nations):
		return {}
	var community := 0.0
	for id: String in SympathyMechanic.area(state, country, party):
		community += state.provinces[id].population()
	if community < state.nation_rules.breakaway.least_people:
		return {}
	return _who(state, country, land_of(state, country, party))


static func break_away(state: GameState, country: Country, who: Dictionary, asks := true) -> String:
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
	if asks:
		announce(state, nation, text, country.id)
	if asks and country.id == state.player:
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


static func announce(state: GameState, nation: Country, text: String, left := "") -> void:
	## Every nation that forms is news for the player, however it came about. left: the country that lost its land.
	if left != "":
		state.log_event(left, text, "nation_born", nation.capital, nation.first_people, 0, nation.id)
	if left != state.player:
		state.log_event(state.player, text, "nation_abroad", nation.capital, nation.first_people, 0, nation.id)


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
	state.log_event(to, "You now guide %s." % state.countries[to].name, "diplomacy", state.countries[to].capital, state.countries[to].first_people)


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
	## Every month.
	for country: Country in state.countries.values():
		if not country.provinces.is_empty():
			_watch(state, country)
	if state.calendar.month == 1:
		_join_together(state)
	elif state.calendar.month == 7:
		_seek_unions(state)


static func _join_together(state: GameState) -> void:
	## Once a year, for every people that lost land lately.
	var rules: Dictionary = state.nation_rules.confederation
	if ClientMechanic.living_nations(state) >= int(rules.most_nations):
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
	for province in land:
		ClientMechanic._recognise(state, nation, province)
	nation.faith = ClientMechanic._main_faith(land, "")
	_settle_in(state, nation)
	if against != "":
		DiplomacyMechanic.remember(state, nation.id, against, "Took land from its people", rules.standing)
		if rules.truce_years > 0:
			state.truces[WarMechanic.pair(against, nation.id)] = PoliticsMechanic.months(state) + int(rules.truce_years) * 12
	var why := " after %s took land from them" % state.countries[against].name if against != "" else ""
	announce(state, nation, "The %s have formed %s%s. It holds %s and has %d people. Its capital is %s." % [state.cultures[people].name, nation.name, why,
		_provinces(land.size()), roundi(number), state.provinces[nation.capital].name])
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


# --- Union ---

static func union_problem(state: GameState, country: String, other: String) -> String:
	## Why two nations cannot become one now, whatever they think of it, or "".
	var ours: Country = state.countries[country]
	var theirs: Country = state.countries[other]
	if ours.first_people == "" or theirs.first_people == "" or not MigrationMechanic.is_kindred(state, ours, theirs.first_people, state.rules.castes.close_distance):
		return "Only nations of the same people, or of close kin, can become one."
	var years := 0
	for pact in DiplomacyMechanic.pacts_between(state, country, other):
		if pact.kind == "alliance":
			years = (PoliticsMechanic.months(state) - int(pact.since)) / 12
	var needed: int = int(state.nation_rules.union.allied_years)
	if years < needed:
		return "You must be allies for %d years. Now %d." % [needed, years]
	for id: String in [country, other]:
		if not SubjectMechanic.bond(state, id).is_empty():
			return "%s has an overlord." % state.countries[id].name
		if not WarMechanic.wars_of(state, id).is_empty():
			return "%s is at war." % state.countries[id].name
	return ""


static func union_parts(state: GameState, who: String, other: String) -> Dictionary:
	## What a government thinks of joining the other nation: reason -> points.
	var rules: Dictionary = state.nation_rules.union
	var parts := {"Standing": DiplomacyMechanic.standing(state, who, other) * rules.standing}
	if state.countries[who].first_people == state.countries[other].first_people:
		parts["The same people"] = float(rules.same_people)
	if leads_union(state, who, other):
		parts["It would lead"] = float(rules.leads)
	else:
		parts["It would lose its own government"] = float(rules.follows)
	return parts


static func wants_union(state: GameState, who: String, other: String) -> bool:
	return DiplomacyMechanic.total(union_parts(state, who, other)) >= state.nation_rules.union.needs


static func leads_union(state: GameState, country: String, other: String) -> bool:
	## The nation with more people keeps its name, laws and capital.
	return state.population_of(country) >= state.population_of(other)


static func unite(state: GameState, a: String, b: String) -> void:
	## Makes two nations one. The player goes on with it, whichever side they came from.
	var first: Country = state.countries[a if leads_union(state, a, b) else b]
	var second: Country = state.countries[b if first.id == a else a]
	for pact in DiplomacyMechanic.pacts_between(state, a, b):
		DiplomacyMechanic.end_pact(state, pact)
	for pact in SubjectMechanic.subjects(state, second.id):
		pact.a = first.id
		DiplomacyMechanic.pacts_changed(state)
	var text := "%s and %s have become one nation. It is called %s, and its capital is %s." % [state.countries[a].name, state.countries[b].name, first.name, state.provinces[first.capital].name]
	ClientMechanic.join(state, first, second)
	for province in first.provinces:
		province.lost_by.erase(second.id)
	StandingMechanic.forget(state, first.id)
	if second.id == state.player:
		guide(state, first.id)
	announce(state, first, text)


static func union_line(state: GameState, a: String, b: String) -> String:
	var first: Country = state.countries[a if leads_union(state, a, b) else b]
	return "Together: %d people in %s, under the name, laws and capital of %s." % [roundi(state.population_of(a) + state.population_of(b)),
		_provinces(state.countries[a].provinces.size() + state.countries[b].provinces.size()), first.name]


static func _seek_unions(state: GameState) -> void:
	## Once a year, for every alliance that is old enough. The player is asked, and is never made to join.
	for pact: Dictionary in state.pacts.values():
		if pact.kind != "alliance" or not state.pacts.has(pact.id) or state.rng.randf() >= state.nation_rules.union.yearly or union_problem(state, pact.a, pact.b) != "":
			continue
		if state.player in [pact.a, pact.b]:
			var other := DiplomacyMechanic.partner(pact, state.player)
			var ours: Country = state.countries[state.player]
			if wants_union(state, other, state.player) and not ours.last_events.has("union_offered %s" % state.countries[other].first_people):
				EventMechanic.fire(state, ours, "union_offered", state.countries[other].first_people, state.countries[other].capital, {"nation": other})
		elif wants_union(state, pact.a, pact.b) and wants_union(state, pact.b, pact.a):
			unite(state, pact.a, pact.b)


# --- One nation for one people ---

static func share_ruled(state: GameState, country: Country, people: String) -> float:
	## Share of everyone of this people in the world who lives in the country.
	var today := state.calendar.text()
	if state.known_spread.get("day", "") != today:
		state.known_spread = {"day": today, "all": {}, "ruled": {}}
		var all: Dictionary = state.known_spread.all
		for province: Province in state.provinces.values():
			var ruled: Dictionary = state.known_spread.ruled.get_or_add(province.owner, {})
			for pop in province.pops:
				all[pop.culture] = all.get(pop.culture, 0.0) + pop.size
				ruled[pop.culture] = ruled.get(pop.culture, 0.0) + pop.size
	return state.known_spread.ruled.get(country.id, {}).get(people, 0.0) / maxf(state.known_spread.all.get(people, 0.0), 1.0)


static func share_won(state: GameState, country: Country, people: String) -> float:
	## Of those it rules now, the share it did not rule at first.
	var now := share_ruled(state, country, people)
	return maxf(0.0, now - country.held_at_first.get(people, now)) / maxf(now, 0.001)


static func proclaimed_name(state: GameState, people: String) -> String:
	return "Nation of the %s" % state.cultures[people].name


static func proclaim(state: GameState, country: Country, people: String) -> void:
	## It takes the name of its people. Others who rule some of them take it as a threat.
	var rules: Dictionary = state.nation_rules.proclaim
	country.proclaimed = people
	var before := country.name
	country.name = ClientMechanic._free_name(state, country, proclaimed_name(state, people))
	country.map_name = state.cultures[people].name
	announce(state, country, "%s has proclaimed itself the nation of the %s. It is called %s now." % [before, state.cultures[people].name, country.name])
	for province in country.provinces:
		for pop in province.pops:
			if pop.culture == people:
				UnrestMechanic.stir(pop, rules.militancy)
	for other: Country in state.countries.values():
		if other != country and other.provinces.any(func(province: Province) -> bool: return province.largest_culture() == people):
			DiplomacyMechanic.remember(state, other.id, country.id, "Claims to speak for our people", rules.standing)


# --- Collapse ---

static func _watch(state: GameState, country: Country) -> void:
	## Counts what leads to collapse, and what the nation ruled at first.
	if country.first_people != "" and not country.held_at_first.has(country.first_people):
		country.held_at_first[country.first_people] = share_ruled(state, country, country.first_people)
	var rules: Dictionary = state.nation_rules.collapse
	country.unpaid_months = country.unpaid_months + 1 if country.officials_paid < rules.paid_below else 0
	if country.unpaid_months < int(rules.warned_months) or average_control(country) >= rules.control_below:
		return
	if country.unpaid_months == int(rules.warned_months):
		state.log_event(country.id, "The state is close to collapse. Its officials have gone unpaid for %d months, and it controls %d%% of its land. If this lasts for %d months and the capital is lost, the provinces go their own way. Pay the officials to stop it." % [
			country.unpaid_months, roundi(average_control(country) * 100.0), int(rules.months)], "collapse_warning", country.capital)
	if country.unpaid_months >= int(rules.months) and capital_is_lost(state, country) and SubjectMechanic.bond(state, country.id).is_empty():
		collapse(state, country)


static func average_control(country: Country) -> float:
	## By people.
	var sum := 0.0
	var people := 0.0
	for province in country.provinces:
		sum += province.control * province.population()
		people += province.population()
	return sum / maxf(people, 1.0)


static func capital_is_lost(state: GameState, country: Country) -> bool:
	## Held by an enemy or by rebels, or taken not long ago.
	var capital: Province = state.provinces[country.capital]
	return capital.occupier != "" or RebellionMechanic.is_held(state, capital.id) or PoliticsMechanic.months(state) - country.capital_lost < int(state.nation_rules.collapse.months)


static func parts_of(state: GameState, country: Country) -> Array:
	## The lands a failing state falls apart into, without the part around its capital. It begins with its areas, and
	## the smallest joins a neighbour, one of its own people if it can, until each can stand alone.
	var rules: Dictionary = state.nation_rules.collapse
	var groups := {}   ## Area of its first province -> Array[Province].
	var home: String = state.provinces[country.capital].area
	for province in country.provinces:
		var land: Array[Province] = groups.get_or_add(home if province.occupier != "" else province.area, [] as Array[Province])
		land.append(province)
	while groups.size() > 1:
		var smallest := ""
		for id: String in groups:
			if id != home and (smallest == "" or ClientMechanic.people_in(groups[id]) < ClientMechanic.people_in(groups[smallest])):
				smallest = id
		if ClientMechanic.people_in(groups[smallest]) >= state.nation_rules.breakaway.least_people and groups.size() - 1 <= int(rules.most_parts):
			break
		var into := home   ## Land with no neighbour stays with the old state.
		var best := INF
		for id: String in groups:
			if id == smallest or not _touch(groups[id], groups[smallest]):
				continue
			var size := ClientMechanic.people_in(groups[id])
			if ClientMechanic.seat_of(groups[id]).largest_culture() != ClientMechanic.seat_of(groups[smallest]).largest_culture():
				size += 1000000.0
			if size < best:
				best = size
				into = id
		groups[into].append_array(groups[smallest])
		groups.erase(smallest)
	groups.erase(home)
	return groups.values()


static func _touch(a: Array[Province], b: Array[Province]) -> bool:
	var ids := {}
	for province in b:
		ids[province.id] = true
	return a.any(func(province: Province) -> bool: return province.neighbours.any(func(id: String) -> bool: return ids.has(id)))


static func collapse(state: GameState, country: Country) -> void:
	## Every part founds a nation. The old state goes on around its capital, with its debts to its officials forgotten.
	var parts := parts_of(state, country)
	country.unpaid_months = 0
	if parts.is_empty():
		return
	var before := state.population_of(country.id)
	var largest: Country = null
	var names: Array[String] = []
	for pact in SubjectMechanic.subjects(state, country.id):
		SubjectMechanic.set_free(state, pact)
	for land: Array[Province] in parts:
		for province in land:
			if state.revolts.has(province.id):
				RevoltMechanic.drop(state, province)
		var nation: Country = state.countries[break_away(state, country, _who(state, country, land), false)]
		names.append(nation.name)
		if largest == null or state.population_of(nation.id) > state.population_of(largest.id):
			largest = nation
	country.officials_paid = 1.0
	var text := "%s has collapsed. New nations in its land: %s." % [country.name, ", ".join(names)]
	if names.size() == 1:
		announce(state, largest, text, country.id)
	else:   ## One card for all of them.
		state.log_event(country.id, text, "nation_born", country.capital)
		if country.id != state.player:
			state.log_event(state.player, text, "nation_abroad", country.capital)
	if country.id == state.player:
		_ask_the_player(state, country, largest, state.population_of(largest.id) / maxf(before, 1.0))
