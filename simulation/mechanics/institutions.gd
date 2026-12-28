class_name InstitutionMechanic
extends RefCounted
## Institutions: ways of doing things, such as print culture, that pass from area to area by land and by sea. Once enough of
## its people live with one, a nation can pay to embrace it. Every number is in data/institutions.json.
##
## GameState.held is area -> institution -> 0 to 1, the share of the area's people who live with it.
## GameState.lessons is area -> institution -> {yearly, pace, from: [{how, place, points}]}: what it gains in a year, and from where.
## An area works out its lessons once a year, in the month of its turn, and learns a twelfth of them every month.

const AREAS_AT_ONCE := 6   ## In one part of the monthly rule.


static func rules(state: GameState) -> Dictionary:
	return state.institution_rules


static func about(state: GameState, institution: String) -> Dictionary:
	return state.institution_rules.institutions[institution]


# --- The start of a game ---

static func begin(state: GameState) -> void:
	for id: String in state.provinces:
		state.area_provinces.get_or_add(state.provinces[id].area, []).append(id)
		if Routes.is_coast(state, id):
			state.coastal_areas[state.provinces[id].area] = true
	for place: String in rules(state).places:
		state.places_know[place] = {}
		for institution: String in rules(state).places[place].holds:
			state.places_know[place][institution] = true
			state.began[institution] = int(about(state, institution).from)
	for institution: String in rules(state).institutions:
		_start(state, institution)
	for country: Country in state.countries.values():
		country.last_war = PoliticsMechanic.months(state)
		count(state, country)
		country.effects = {}
		CustomMechanic.add_effects(state, country, country.effects)
		LawEffectMechanic.add_effects(state, country, country.effects)
		add_effects(state, country, country.effects)


static func _start(state: GameState, institution: String) -> void:
	## Gives an institution to the nations that have it from the start.
	var entry := about(state, institution)
	for id: String in entry.get("starts_in", []):
		state.began[institution] = int(entry.from)
		if not state.countries.has(id):
			continue
		state.countries[id].embraced[institution] = PoliticsMechanic.months(state)
		for province: Province in state.countries[id].provinces:
			if province.population() > 0.0 and (not is_coastal(state, institution) or Routes.is_coast(state, province.id) and Routes.is_harbour(state, province.id)):
				state.held.get_or_add(province.area, {})[institution] = 1.0


static func add_missing(state: GameState) -> void:
	## A saved game from before an institution was added gets it now, with the techs that go with it.
	for institution: String in rules(state).institutions:
		if state.began.has(institution) or about(state, institution).get("starts_in", []).is_empty():
			continue
		_start(state, institution)
		for place: String in rules(state).places:
			if institution in rules(state).places[place].holds:
				state.places_know.get_or_add(place, {})[institution] = true
		for tech: String in state.research_rules.techs:
			if state.research_rules.techs[tech].get("institution", "") == institution:
				ResearchMechanic.start(state, tech)
	for country: Country in state.countries.values():
		count(state, country)


static func is_coastal(state: GameState, institution: String) -> bool:
	## Whether only coasts can live with it.
	return about(state, institution).get("coastal", false)


static func can_live_in(state: GameState, area: String, institution: String) -> bool:
	return state.coastal_areas.has(area) or not is_coastal(state, institution)


static func people_for(state: GameState, country: Country, institution: String) -> float:
	## Those who count for its share and its price: everyone, or for a coastal one the people of coastal areas.
	var people := 0.0
	for province in country.provinces:
		if can_live_in(state, province.area, institution):
			people += province.population()
	return people


static func begin_lessons(state: GameState) -> void:
	## At the very end of building a new game, when control and clerisy are known.
	var view := {}
	look_around(state, view)
	for area: String in view.areas:
		state.lessons[area] = work_out(state, view, area)


# --- Each month ---

static func look_around(state: GameState, view: Dictionary) -> void:
	## Counts every inhabited area once, for all the steps of this month.
	## view.areas is area -> {people, main, owner, culture, port}. main is its most populous province.
	view.areas = {}
	view.ports = []
	for area: String in state.area_provinces:
		var people := 0.0
		var main: Province = null
		var most := 0.0
		var port := ""
		for id: String in state.area_provinces[area]:
			var province: Province = state.provinces[id]
			var here := province.population()
			people += here
			if here > most:
				most = here
				main = province
			if province.owner != "" and here > 0.0 and Routes.is_coast(state, id) and (Routes.is_harbour(state, id) or state.countries[province.owner].capital == id):
				port = id
		if main == null:
			state.held.erase(area)   ## Nobody is left who could remember.
			state.lessons.erase(area)
			continue
		view.areas[area] = {"people": people, "main": main, "owner": main.owner, "culture": _largest_people(main), "port": port}
		if port != "":
			view.ports.append(area)


static func learn(state: GameState, view: Dictionary, first: int, last: int) -> void:
	## Works out the lessons of the areas whose turn it is. first and last pick a run of areas.
	var areas: Array = view.areas.keys()
	for i in range(first, mini(last, areas.size())):
		if i % 12 == state.calendar.month - 1:
			state.lessons[areas[i]] = work_out(state, view, areas[i])


static func run(state: GameState, _view: Dictionary) -> void:
	## Everyone learns a little, nations count who lives with what, and once a year new institutions may begin.
	for area: String in state.lessons:
		for institution: String in state.lessons[area]:
			var here: Dictionary = state.held.get_or_add(area, {})
			here[institution] = minf(1.0, here.get(institution, 0.0) + state.lessons[area][institution].yearly / 12.0)
	if state.calendar.month == 1:
		_begin_new_ones(state, _view)
	for country: Country in state.countries.values():
		if country.provinces.is_empty():
			continue
		count(state, country)
		_note_years(state, country)
		_tell(state, country)


static func count(state: GameState, country: Country) -> void:
	## Country.lives_with: institution -> share of its people who live with it.
	var sums := {}
	var people := 0.0
	var on_coasts := 0.0
	for province in country.provinces:
		var here := province.population()
		people += here
		if state.coastal_areas.has(province.area):
			on_coasts += here
		var held: Dictionary = state.held.get(province.area, {})
		for institution: String in held:
			sums[institution] = sums.get(institution, 0.0) + held[institution] * here
	for institution: String in sums:
		sums[institution] /= maxf(on_coasts if is_coastal(state, institution) else people, 1.0)
	country.lives_with = sums


static func _note_years(state: GameState, country: Country) -> void:
	## Since when it has kept many under arms, and paid many learned people.
	var month := PoliticsMechanic.months(state)
	var soldiers := 0.0
	for unit in state.units_of(country.id):
		soldiers += unit.pop.size
	if soldiers < rules(state).births.under_arms * state.population_of(country.id):
		country.armed_since = -1
	elif country.armed_since < 0:
		country.armed_since = month
	if country.learning != state.clerisy_rules.learning.keys().back():
		country.schooled_since = -1
	elif country.schooled_since < 0:
		country.schooled_since = month


static func _tell(state: GameState, country: Country) -> void:
	for institution: String in country.lives_with:
		if not country.told_of.has(institution) and problem_with_embracing(state, country, institution, false) == "":
			country.told_of[institution] = true
			state.log_event(country.id, "%s: %d%% of your %s live with it, and the state can embrace it for %d coins. See the Learning tab." % [about(state, institution).name,
				roundi(share(country, institution) * 100.0), people_word(state, institution), ceili(price(state, country, institution))], "institution")


# --- How they spread ---

static func work_out(state: GameState, view: Dictionary, area: String) -> Dictionary:
	## Institution -> what an area gains of it in a year, and from where.
	var result := {}
	var here: Dictionary = view.areas[area]
	var spread: Dictionary = rules(state).spread
	var held: Dictionary = state.held.get(area, {})
	var near: Array = []   ## Worked out only if there is anything left to learn.
	var looked := false
	var country: Country = state.countries.get(here.owner)
	var usual := _pace(state, country, area)
	for institution: String in state.began:
		if held.get(institution, 0.0) >= 1.0 or not can_live_in(state, area, institution):
			continue
		if about(state, institution).get("after", []).any(func(first: String) -> bool: return held.get(first, 0.0) < spread.passes_on_from):
			continue
		if not looked:
			looked = true
			near = areas_near(state, view, area)
		var from: Array[Dictionary] = []
		for other: Dictionary in near:
			if state.held.get(other.area, {}).get(institution, 0.0) < spread.passes_on_from:
				continue
			var points: float = spread.land * pow(0.5, other.days / spread.land_halves_days)
			if _are_kin(state, here.culture, view.areas[other.area].culture):
				points *= 1.0 + rules(state).pace.kin
			from.append({"how": "land", "place": other.area, "points": points})
			if from.size() == int(spread.nearest):
				break
		var by_sea := _by_sea(state, view, area, institution)
		if not by_sea.is_empty():
			from.append(by_sea)
		if country != null and country.embraced.has(institution):
			from.append({"how": "state", "place": country.id, "points": spread.embraced * here.main.control})
		if from.is_empty():
			continue
		var pace := usual * _own_pace(state, country, area, institution)
		var yearly := 0.0
		for source in from:
			source.points *= pace
			yearly += source.points
		result[institution] = {"yearly": yearly, "pace": pace, "from": from}
	return result


static func _by_sea(state: GameState, view: Dictionary, area: String, institution: String) -> Dictionary:
	## The best port or place off the map that ships from here call at, or empty.
	var spread: Dictionary = rules(state).spread
	var here: Dictionary = view.areas[area]
	if here.port == "":
		return {}
	var country: Country = state.countries[state.provinces[here.port].owner]
	var best := {}
	for place: String in state.places_know:
		var entry: Dictionary = rules(state).places.get(place, {})
		if entry.is_empty() or not state.places_know[place].has(institution) or entry.ports == "homelands" and not country.homeland:
			continue
		var points: float = spread.sea * pow(0.5, days_to_place(state, place, here.port) / spread.sea_halves_days) * (spread.homeland if entry.ports == "homelands" else 1.0)
		if points > best.get("points", 0.0):
			best = {"how": "sea", "place": place, "points": points}
	for other: String in view.ports:
		if other == area or state.held.get(other, {}).get(institution, 0.0) < spread.passes_on_from:
			continue
		var there: Dictionary = view.areas[other]
		var partner: Country = state.countries[state.provinces[there.port].owner]
		if partner != country and (not TradeMechanic.may_trade(state, country, partner) or WarMechanic.at_war(state, country.id, partner.id)):
			continue
		var points: float = spread.sea * pow(0.5, Routes.at_sea(state, here.port, there.port) / state.rules.travel.sea_units_a_day / spread.sea_halves_days)
		if points > best.get("points", 0.0):
			best = {"how": "sea", "place": other, "points": points}
	return best


static func days_to_place(state: GameState, place: String, port: String) -> float:
	## Days of sailing between a port and a land that is not on the map.
	var entry: Dictionary = rules(state).places[place]
	var units: float = entry.beyond
	if entry.has("spot"):
		units += (state.provinces[port] as Province).center.distance_to(Vector2(entry.spot[0], entry.spot[1]))
	else:
		units += state.to_west_edge.get(port, INF)
	return units / state.rules.travel.sea_units_a_day


static func areas_near(state: GameState, view: Dictionary, area: String) -> Array:
	## Inhabited areas within reach over land, or in a small boat: [{area, days}], the nearest first.
	var most: float = rules(state).spread.land_reach_days
	var start: String = view.areas[area].main.id
	var days := {start: 0.0}
	var done := {}
	var found: Array = []
	var provinces := state.provinces
	var view_areas: Dictionary = view.areas
	var heap_d: Array[float] = [0.0]
	var heap_id: Array[String] = [start]
	while not heap_id.is_empty():
		var here: String = heap_id[0]
		var least: float = heap_d[0]
		var last_idx := heap_id.size() - 1
		if last_idx > 0:
			heap_id[0] = heap_id[last_idx]
			heap_d[0] = heap_d[last_idx]
		heap_id.resize(last_idx)
		heap_d.resize(last_idx)
		if last_idx > 0:
			var idx := 0
			while true:
				var left := idx * 2 + 1
				if left >= last_idx:
					break
				var smallest := left
				var right := left + 1
				if right < last_idx and heap_d[right] < heap_d[left]:
					smallest = right
				if heap_d[idx] <= heap_d[smallest]:
					break
				var tmp_d := heap_d[idx]
				var tmp_id := heap_id[idx]
				heap_d[idx] = heap_d[smallest]
				heap_id[idx] = heap_id[smallest]
				heap_d[smallest] = tmp_d
				heap_id[smallest] = tmp_id
				idx = smallest
		if done.has(here):
			continue
		done[here] = true
		var here_prov: Province = provinces[here]
		var there := here_prov.area
		if there != area and view_areas.has(there) and view_areas[there].main.id == here:
			found.append({"area": there, "days": least})
		for neighbour: String in here_prov.neighbours:
			if done.has(neighbour):
				continue
			var when := least + Travel.step_days(state, here, neighbour)
			if when <= most and when < days.get(neighbour, INF):
				days[neighbour] = when
				var pidx := heap_id.size()
				heap_d.append(when)
				heap_id.append(neighbour)
				while pidx > 0:
					var parent := (pidx - 1) >> 1
					if heap_d[parent] <= when:
						break
					heap_d[pidx] = heap_d[parent]
					heap_id[pidx] = heap_id[parent]
					pidx = parent
				heap_d[pidx] = when
				heap_id[pidx] = neighbour
		var boats := _boats_from(state, here)
		for coast: String in boats:
			if done.has(coast):
				continue
			var when: float = least + boats[coast]
			if when <= most and when < days.get(coast, INF):
				days[coast] = when
				var pidx := heap_id.size()
				heap_d.append(when)
				heap_id.append(coast)
				while pidx > 0:
					var parent := (pidx - 1) >> 1
					if heap_d[parent] <= when:
						break
					heap_d[pidx] = heap_d[parent]
					heap_id[pidx] = heap_id[parent]
					pidx = parent
				heap_d[pidx] = when
				heap_id[pidx] = coast
	return found


static func _reach(days: Dictionary, open: Dictionary, province: String, when: float, most: float) -> void:
	if when <= most and when < days.get(province, INF):
		days[province] = when
		open[province] = when


static func _boats_from(state: GameState, province: String) -> Dictionary:
	## Coast -> days in a small boat, for coasts in other areas. The sea never changes, so it is worked out once.
	if not state.boats.has(province):
		var spread: Dictionary = rules(state).spread
		var result := {}
		var ways: Dictionary = state.sea.get(province, {})
		for coast: String in ways:
			if ways[coast] <= spread.boat_reach and state.provinces[coast].area != state.provinces[province].area:
				result[coast] = spread.boat_days + ways[coast] / state.rules.travel.sea_units_a_day
		state.boats[province] = result
	return state.boats[province]


# --- What speeds them up or slows them down ---

static func _pace(state: GameState, country: Country, area: String) -> float:
	## The same for every institution.
	var pace: Dictionary = rules(state).pace
	if country == null:
		return 1.0 + pace.tribal
	var result := LawEffectMechanic.spread(state, country) * country.effect("institutions")
	if country.society == "tribal":
		result *= 1.0 + pace.tribal
	return result * (1.0 + pace.clerisy * (2.0 * minf(1.0, measure(state, area, "posts") / pace.clerisy_full) - 1.0))


static func _own_pace(state: GameState, country: Country, area: String, institution: String) -> float:
	var pace: Dictionary = rules(state).pace
	var entry := about(state, institution)
	var plenty := clampf(inverse_lerp(entry.feeds.little, entry.feeds.much, measure(state, area, entry.feeds.what)), 0.0, 1.0)
	var result: float = (1.0 + pace.feeds * (2.0 * plenty - 1.0)) * entry.get("pace", 1.0)
	if country != null and objection(state, country, institution) >= pace.objects_from:
		result *= 1.0 + pace.objects
	return result


static func objection(state: GameState, country: Country, institution: String) -> float:
	## The power of the estate that dislikes it.
	return country.estates.get(about(state, institution).get("objects", ""), {}).get("power", 0.0)


static func measure(state: GameState, area: String, what: String) -> float:
	## The share of an area's people that something counts, or their consciousness, or the level of its best harbour works.
	var people := 0.0
	var sum := 0.0
	var classes := what.split("+")
	if what == "harbours":
		return state.area_provinces[area].reduce(func(best: int, id: String) -> int: return maxi(best, state.provinces[id].harbour), 0)
	for id: String in state.area_provinces[area]:
		var province: Province = state.provinces[id]
		people += province.population()
		match what:
			"posts":
				sum += province.learned.get("people", 0.0) * province.learned.get("filled", 0.0)
			"state_posts":
				if not province.learned.is_empty():
					sum += province.learned.people * province.learned.filled * province.learned.paid.get("state", 0.0) / maxf(_sum(province.learned.paid), 0.001)
			"garrisons":
				for pop in state.soldiers_in(id):
					sum += pop.size
			"works":
				sum += _in_works(state, province)
			"consciousness":
				for pop in province.pops:
					sum += pop.consciousness * pop.size
			_:
				for pop_class in classes:
					sum += province.people_in(pop_class)
	return sum / maxf(people, 1.0)


static func _in_works(state: GameState, province: Province) -> float:
	var people := 0.0
	for pop in province.pops:
		if pop.job != "" and state.jobs[pop.job].building == "works":
			people += pop.size
	return people


static func _sum(numbers: Dictionary) -> float:
	var total := 0.0
	for key: String in numbers:
		total += numbers[key]
	return total


static func _largest_people(province: Province) -> String:
	var people := province.people_by("culture")
	var best := ""
	for culture: String in people:
		if best == "" or people[culture] > people[best]:
			best = culture
	return best


static func _are_kin(state: GameState, a: String, b: String) -> bool:
	return a == b or Ancestry.distance(state, Ancestry.of_culture(state, a), Ancestry.of_culture(state, b)) <= rules(state).pace.kin_within


# --- Settlers ---

static func bring(state: GameState, people: float, to: Province, knows: Dictionary) -> void:
	## Newcomers bring what they live with. Call it once they have arrived.
	if people <= 0.0 or state.area_provinces.is_empty():
		return
	var all := 0.0
	for id: String in state.area_provinces[to.area]:
		all += state.provinces[id].population()
	var here: Dictionary = state.held.get_or_add(to.area, {})
	for institution: String in knows:
		if not can_live_in(state, to.area, institution):
			continue
		var before: float = here.get(institution, 0.0)
		if knows[institution] > before:
			here[institution] = lerpf(before, knows[institution], clampf(people / maxf(all, 1.0), 0.0, 1.0))


static func from_ships(state: GameState) -> Dictionary:
	## What people who come over the western edge of the map live with.
	var result := {}
	for place: String in state.places_know:
		if rules(state).places.get(place, {}).get("edge", "") == "west":
			for institution: String in state.places_know[place]:
				result[institution] = 1.0
	return result


# --- How they begin ---

static func _begin_new_ones(state: GameState, view: Dictionary) -> void:
	var births: Dictionary = rules(state).births
	for institution: String in rules(state).institutions:
		var entry := about(state, institution)
		if state.calendar.year >= entry.get("elsewhere_from", 100000):
			_begin_elsewhere(state, institution)
		if state.began.has(institution) or state.calendar.year < entry.from:
			continue
		var anywhere := false
		for country: Country in state.countries.values():
			var area := birthplace(state, view, country, institution)
			if area == "":
				continue
			anywhere = true
			if state.rng.randf() < births.chance_yearly:
				start_in(state, country, institution, area)
				break
		if anywhere:
			state.possible_until[institution] = state.calendar.year
		elif not state.began.has(institution) and state.calendar.year - state.possible_until.get(institution, int(entry.from)) >= births.fallback_years:
			_begin_elsewhere(state, institution)


static func _begin_elsewhere(state: GameState, institution: String) -> void:
	for place: String in rules(state).places:
		if rules(state).places[place].get("fallback", false) and not state.places_know[place].has(institution):
			state.places_know[place][institution] = true
			if not state.began.has(institution):
				state.began[institution] = state.calendar.year
				state.log_event(state.player, "%s has begun in %s." % [about(state, institution).name, rules(state).places[place].name], "institution_news")


static func start_in(state: GameState, country: Country, institution: String, area: String) -> void:
	state.began[institution] = state.calendar.year
	state.held.get_or_add(area, {})[institution] = rules(state).births.first_share
	var text := "%s has begun in %s, in %s. %s" % [about(state, institution).name, state.areas[area].name, country.name, about(state, institution).about]
	if country.id == state.player:
		state.log_event(country.id, text, "institution")
	else:
		state.log_event(state.player, text, "institution_news")


static func birthplace(state: GameState, view: Dictionary, country: Country, institution: String) -> String:
	## The most populous area of a nation where it could begin today, or "".
	var needs: Dictionary = about(state, institution).get("needs", {})
	if needs.is_empty() or country.provinces.is_empty() or not _nation_meets(state, country, needs):
		return ""
	var best := ""
	for province in country.provinces:
		if not view.areas.has(province.area) or view.areas[province.area].owner != country.id or province.area == best:
			continue
		if needs.get("capital", false) and province.id != country.capital or needs.get("port", false) and view.areas[province.area].port == "":
			continue
		var held: Dictionary = state.held.get(province.area, {})
		if not needs.get("holds", []).all(func(other: String) -> bool: return held.get(other, 0.0) >= rules(state).spread.passes_on_from):
			continue
		if best == "" or view.areas[province.area].people > view.areas[best].people:
			best = province.area
	return best


static func _nation_meets(state: GameState, country: Country, needs: Dictionary) -> bool:
	var month := PoliticsMechanic.months(state)
	if needs.has("people") and state.population_of(country.id) < needs.people:
		return false
	if needs.has("posts") and _sum(ClerisyMechanic.posts(country)) < needs.posts:
		return false
	if needs.has("leaning") and country.leaning < needs.leaning:
		return false
	if needs.has("armed_years") and (country.armed_since < 0 or month - country.armed_since < needs.armed_years * 12):
		return false
	if needs.has("schooled_years") and (country.schooled_since < 0 or month - country.schooled_since < needs.schooled_years * 12):
		return false
	if needs.has("works") or needs.has("consciousness"):
		var workers := 0.0
		var aware := 0.0
		var people := 0.0
		for province in country.provinces:
			workers += _in_works(state, province)
			for pop in province.pops:
				aware += pop.consciousness * pop.size
				people += pop.size
		if workers < needs.get("works", 0.0) or aware / maxf(people, 1.0) < needs.get("consciousness", 0.0):
			return false
	return true


# --- Embracing ---

static func share(country: Country, institution: String) -> float:
	return country.lives_with.get(institution, 0.0)


static func price(state: GameState, country: Country, institution: String) -> float:
	return rules(state).embracing.price * people_for(state, country, institution) * (1.0 - share(country, institution))


static func problem_with_embracing(state: GameState, country: Country, institution: String, with_money := true) -> String:
	if country.embraced.has(institution):
		return "You have embraced this already."
	if about(state, institution).has("waits_for"):
		return "This needs %s, which is not in the game yet." % about(state, institution).waits_for
	if share(country, institution) < rules(state).embracing.from:
		if is_coastal(state, institution) and people_for(state, country, institution) <= 0.0:
			return "You have no coast."
		return "%d%% of your %s must live with it. %d%% do now." % [roundi(rules(state).embracing.from * 100.0), people_word(state, institution), floori(share(country, institution) * 100.0)]
	if with_money and country.treasury < price(state, country, institution):
		return "You need %d coins." % ceili(price(state, country, institution))
	return ""


static func embrace(state: GameState, country: Country, institution: String) -> void:
	var entry := about(state, institution)
	country.note_money("Institutions", -price(state, country, institution))
	country.embraced[institution] = PoliticsMechanic.months(state)
	country.told_of[institution] = true
	country.effects = EstateDeals.effects_of(state, country)
	if entry.has("objects") and country.estates.has(entry.objects):
		EstateMechanic.remember(state, country.estates[entry.objects], "You embraced: %s" % entry.name, rules(state).embracing.objection)
	state.log_event(country.id, "%s has embraced an institution: %s." % [country.name, entry.name], "institution_news")
	state.log_abroad(country.id, "%s has embraced an institution: %s." % [country.name, entry.name])


static func rule(state: GameState, country: Country) -> void:
	## A computer-run nation embraces what it can pay for without emptying its treasury.
	for institution: String in country.lives_with:
		var spare: float = country.treasury - RulerMechanic.monthly_costs(country) * rules(state).embracing.saves_months
		if spare >= price(state, country, institution) and Commands.embrace(state, country.id, institution) == "":
			return


static func knows(state: GameState, country: Country, institution: String) -> bool:
	## Whether laws that go with an institution mean anything here.
	return country.embraced.has(institution) or share(country, institution) >= rules(state).embracing.from


# --- What the embraced ones do ---

static func add_effects(state: GameState, country: Country, sum: Dictionary) -> void:
	## See EstateDeals.effects_of.
	for institution: String in country.embraced:
		var effects: Dictionary = about(state, institution).effects
		for effect: String in effects:
			sum[effect] = sum.get(effect, 0.0) + effects[effect]


static func militancy(state: GameState, country: Country, pop: Pop) -> Dictionary:
	## Cause -> points.
	var result := {}
	for institution: String in country.embraced:
		var points: Dictionary = about(state, institution).get("militancy", {})
		if not points.is_empty():
			result[about(state, institution).name] = points["with_vote" if AssemblyMechanic.has_seat(state, country, pop.pop_class) else "without_vote"]
	return result


static func consciousness(state: GameState, country: Country) -> float:
	var points := 0.0
	for institution: String in country.embraced:
		points += about(state, institution).get("consciousness", 0.0)
	return points


# --- Words ---

static func people_word(state: GameState, institution: String) -> String:
	return "coastal people" if is_coastal(state, institution) else "people"


static func routes(state: GameState, country: Country, institution: String) -> Array[Dictionary]:
	## Where a nation learns it from, the strongest first: {how, place, points}. points is what the nation as a whole gains in a year.
	var sums := {}
	var people := 0.0
	var seen := {}
	for province in country.provinces:
		if not can_live_in(state, province.area, institution):
			continue
		var here := province.population()
		people += here
		seen[province.area] = seen.get(province.area, 0.0) + here
	for area: String in seen:
		for source: Dictionary in state.lessons.get(area, {}).get(institution, {}).get("from", []):
			var place: String = source.place
			if source.how != "state" and state.areas.has(place):   ## Name the nation that teaches it, or the land if it has none.
				place = _owner_of(state, place)
			var key: String = source.how + " " + place
			var sum: Dictionary = sums.get_or_add(key, {"how": source.how, "place": place, "points": 0.0})
			sum.points += source.points * seen[area] / maxf(people, 1.0)
	var result: Array[Dictionary] = []
	result.assign(sums.values())
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.points > b.points)
	return result


static func _owner_of(state: GameState, area: String) -> String:
	for id: String in state.area_provinces[area]:
		if state.provinces[id].owner != "":
			return state.provinces[id].owner
	return ""


static func place_name(state: GameState, place: String) -> String:
	if state.countries.has(place):
		return state.countries[place].name
	return rules(state).places[place].name if rules(state).places.has(place) else "lands without a state"


static func effect_text(state: GameState, country: Country, institution: String) -> String:
	## What embracing it changes. For one that is embraced, what it adds.
	var entry := about(state, institution)
	var lines := PackedStringArray()
	if country.embraced.has(institution):
		for effect: String in entry.effects:
			lines.append("%s %+d%%." % [state.estate_rules.effect_words[effect], roundi(entry.effects[effect] * 100.0)])
	else:
		lines = LawEffectMechanic.effect_lines(state, country, entry.effects)
	if entry.has("consciousness"):
		lines.append("Consciousness of everyone %+.1f." % entry.consciousness)
	if entry.has("militancy"):
		lines.append("Militancy of classes with seats in the assembly %+.1f, and of everyone else %+.1f." % [entry.militancy.with_vote, entry.militancy.without_vote])
	if entry.has("changes"):
		lines.append(entry.changes)
	var techs := PackedStringArray()
	for tech: String in state.research_rules.techs:
		if state.research_rules.techs[tech].get("institution", "") == institution and not state.research_rules.techs[tech].has("waits_for"):
			techs.append(state.research_rules.techs[tech].name)
	if not techs.is_empty():
		lines.append("Opens research: %s." % ", ".join(techs).to_lower())
	return "\n".join(lines)
