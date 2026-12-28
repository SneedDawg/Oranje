class_name HouseholdMechanic
extends RefCounted
## What a household does: children, home goods and steadiness, or paid work outside it. Pop.paid_work counts the paid
## work of women above that of a traditional household. It moves by itself towards the ceiling the household law sets.
## Also which household each people thinks normal, and how often women lead estates. Numbers are in data/households.json.


# --- Paid work ---

static func begin(state: GameState) -> void:
	## Nations have lived under their law for generations when the game begins.
	for country: Country in state.countries.values():
		for province in country.provinces:
			for pop in state.everyone_in(province):
				pop.paid_work = goal(state, country, pop)


static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	var step: float = state.household_rules.yearly / 12.0
	for province in country.provinces:
		for pop in province.pops:
			pop.paid_work = move_toward(pop.paid_work, goal(state, country, pop), step)


static func goal(state: GameState, country: Country, pop: Pop) -> float:
	## The paid work these people come to in the end under the law of today.
	if pop.owner != 0:
		return 0.0
	return ceiling(state, country.household_law) * draw(state, pop.pop_class, pop.job)


static func ceiling(state: GameState, law: String) -> float:
	return state.laws.household[law].paid_work


static func draw(state: GameState, pop_class: String, job: String) -> float:
	var draws: Dictionary = state.household_rules.draws
	if job == "":
		return draws.get(pop_class, 0.0)
	return draws.land if state.jobs[job].building in ["land", "mine", "shore"] else draws.works


static func change(state: GameState, pop: Pop, what: String) -> float:
	## What to multiply something by because of paid work. The names are under "each" in households.json.
	return times(state, pop.paid_work, what)


static func times(state: GameState, paid_work: float, what: String) -> float:
	return maxf(0.0, 1.0 + paid_work * state.household_rules.each[what])


static func hands(state: GameState, pop: Pop) -> float:
	## Farm families work together already, so paid work adds nobody to the fields, forests and mines.
	return 1.0 if pop.job != "" and state.jobs[pop.job].building in ["land", "mine", "shore"] else change(state, pop, "hands")


# --- Custom ---

static func custom_of(state: GameState, culture: String, faith: String) -> String:
	## The household a people thinks normal.
	var customs: Dictionary = state.household_rules.customs
	if customs.by_people.has(culture):
		return customs.by_people[culture]
	if customs.by_faith.has(faith):
		return customs.by_faith[faith]
	for family: String in Ancestry.families_of(state, culture):
		if customs.by_family.has(family):
			return customs.by_family[family]
	var ancestry := Ancestry.of_culture(state, culture)
	var most := culture
	for origin: String in ancestry:
		if ancestry[origin] > ancestry.get(most, 0):
			most = origin
	return customs.otherwise if most == culture else custom_of(state, most, faith)


static func militancy(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## Cause -> points, from a law that breaks with their custom and is still new.
	if not context.has("household_left"):
		context.household_left = _anger_left(state, context.country)
		context.household_points = {}
	if context.household_left <= 0.0:
		return {}
	var key := pop.culture + " " + pop.faith
	if not context.household_points.has(key):
		context.household_points[key] = anger(state, custom_of(state, pop.culture, pop.faith), context.country.household_law) * context.household_left
	var points: float = context.household_points[key]
	return {"Household law against their custom": points} if points > 0.0 else {}


static func anger(state: GameState, custom: String, law: String) -> float:
	return state.household_rules.anger.get(custom, {}).get(law, 0.0)


static func _anger_left(state: GameState, country: Country) -> float:
	## 1 when the law is new, and 0 once a generation has grown up with it.
	return clampf(1.0 - (PoliticsMechanic.months(state) - country.household_since) / (state.household_rules.anger_years * 12.0), 0.0, 1.0)


# --- Women who lead estates ---

static func leads_chance(state: GameState, country: Country, pop_class: String, culture: String, faith: String) -> float:
	## How likely the next leader of an estate is a woman, if one of these people leads it.
	return _chance(state, pop_class, custom_of(state, culture, faith), country.household_law)


static func _chance(state: GameState, pop_class: String, custom: String, law: String) -> float:
	var rules: Dictionary = state.household_rules.leaders
	return minf(rules.most, rules.chance.get(pop_class, 0.0) * (rules.times[custom] + rules.times[law]) / 2.0)


static func reason_for(state: GameState, pop: Pop) -> Dictionary:
	## How a woman came to lead an estate: {reason}, and {until} for a regent.
	var custom := custom_of(state, pop.culture, pop.faith)
	var fitting: Array[String] = []
	for id: String in state.household_rules.reasons:
		var entry: Dictionary = state.household_rules.reasons[id]
		if pop.pop_class in entry.get("classes", [pop.pop_class]) and custom in entry.get("customs", [custom]) and pop.faith in entry.get("faiths", [pop.faith]):
			fitting.append(id)
	if fitting.is_empty():
		return {}
	var result := {"reason": fitting[state.rng.randi() % fitting.size()]}
	if state.household_rules.reasons[result.reason].get("regent", false):
		var years: Array = state.household_rules.leaders.regent_years
		result.until = state.calendar.year + state.rng.randi_range(int(years[0]), int(years[1]))
	return result


static func reason_text(state: GameState, leader: Dictionary) -> String:
	if not state.household_rules.reasons.has(leader.get("reason", "")):
		return ""
	return state.household_rules.reasons[leader.reason].text.format({"year": leader.get("until", 0)})


# --- Words ---

static func law_text(state: GameState, country: Country, law: String) -> String:
	## What a setting comes to in the end, next to the law of today. The law of today is compared with a traditional household.
	var now := country.household_law
	var before := 0.0 if law == now else ceiling(state, now)
	var after := ceiling(state, law)
	var lines := PackedStringArray()
	var each: float = state.household_rules.yearly
	if is_equal_approx(before, after):
		lines.append("Births, home goods and work are those of a traditional household." if after == 0.0 else "Births, home goods and work stay as they are.")
	else:
		lines.append("Women's paid labour in workshops and shops moves %d point%s a year, from %d to %d points above a traditional household. In the end:" % [
			roundi(each * 100.0), "" if roundi(each * 100.0) == 1 else "s", roundi(before * 100.0), roundi(after * 100.0)])
		var land: float = state.household_rules.draws.land
		var rules: Dictionary = state.rules.births_and_deaths
		lines.append(_line(state, "Labour done in workshops and shops", "hands", before, after, 100.0, 0, ""))
		lines.append(_line(state, "Births among people of the towns", "births", before, after, rules.births_yearly * 100.0, 2, "% a year"))
		lines.append(_line(state, "Births among people of the land", "births", before * land, after * land, rules.births_yearly * 100.0, 2, "% a year"))
		lines.append(_line(state, "Goods that farm families make at home", "home_goods", before * land, after * land, 100.0, 0, ""))
		lines.append(_line(state, "Families who set out for new land", "settling", before * land, after * land, 100.0, 0, ""))
		lines.append("What 1,000 townspeople with an average life become in 20 years: %d → %d." % [_grown(state, before), _grown(state, after)])
	if law != now:
		var custom := custom_of(state, country.first_people, country.faith) if country.first_people != "" else String(state.household_rules.customs.otherwise)
		lines.append("Chance that a woman is the next to lead the %s: %d%% → %d%%." % [EstateMechanic.name_of(state, "merchants"),
			roundi(_chance(state, "merchants", custom, now) * 100.0), roundi(_chance(state, "merchants", custom, law) * 100.0)])
		lines.append_array(_custom_lines(state, country, law))
	return "\n" + "\n".join(lines)


static func _line(state: GameState, words: String, what: String, before: float, after: float, base: float, digits: int, unit: String) -> String:
	var old := times(state, before, what)
	var new := times(state, after, what)
	return "%s %+.1f%%. %.*f → %.*f%s." % [words, (new / old - 1.0) * 100.0, digits, old * base, digits, new * base, unit]


static func _grown(state: GameState, paid_work: float) -> int:
	var rules: Dictionary = state.rules.births_and_deaths
	return roundi(1000.0 * pow(1.0 + rules.births_yearly * times(state, paid_work, "births") - rules.deaths_yearly, 20))


static func _custom_lines(state: GameState, country: Country, law: String) -> PackedStringArray:
	## Whose custom the law would break with.
	var people := {}   ## Custom -> people.
	var all := 0.0
	for province in country.provinces:
		for pop in province.pops:
			all += pop.size
			if pop.owner == 0:
				var custom := custom_of(state, pop.culture, pop.faith)
				people[custom] = people.get(custom, 0.0) + pop.size
	var result := PackedStringArray()
	for custom: String in people:
		var points := anger(state, custom, law)
		if points > 0.0 and people[custom] >= all * 0.005:
			result.append("Militancy %+.1f for the %d%% of your people whose custom is %s. It fades over %d years." % [points, maxi(1, roundi(people[custom] / all * 100.0)),
				state.laws.household[custom].name.to_lower(), int(state.household_rules.anger_years)])
	return result
