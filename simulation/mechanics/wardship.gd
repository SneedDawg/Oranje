class_name WardshipMechanic
extends RefCounted
## Whole peoples made to serve. The law (wardship in laws.json) says whom they serve, the gentry or the state, and
## Country.wards names the peoples. Farmers and labourers of a ward people stay free persons on their own land, but owe
## a share of their working time, may not leave, and may not rise into another class. It ends when the law ends, when
## the government releases them, or when their standing rises. The other numbers are under "wardship" in rules.json.


# --- Who ---

static func law_of(state: GameState, country: Country) -> Dictionary:
	return state.laws.wardship[country.wardship_law]


static func holds(state: GameState, country: String, culture: String) -> bool:
	## Whether a people is a ward in this country.
	return country != "" and state.countries[country].wards.has(culture)


static func is_ward(state: GameState, pop: Pop) -> bool:
	## Whether this pop has to serve. The merchants and craftsmen of a ward people do not.
	return pop.owner == 0 and pop.unit == 0 and not pop.governs and holds(state, state.provinces[pop.province].owner, pop.culture) \
		and pop.pop_class in state.rules.wardship.classes


static func serves_state(state: GameState, pop: Pop) -> bool:
	return is_ward(state, pop) and law_of(state, state.countries[state.provinces[pop.province].owner]).serves == "state"


static func law_for(state: GameState, pop: Pop) -> Dictionary:
	## The law as it touches this pop, or empty.
	return law_of(state, state.countries[state.provinces[pop.province].owner]) if is_ward(state, pop) else {}


static func low_enough(state: GameState, country: Country, culture: String) -> bool:
	## Only peoples of low standing can be wards. Mixed families never are, so the children of mixed marriages go free.
	return StandingMechanic.of(state, country.id, culture) in state.rules.wardship.standings \
		and not AssimilationMechanic.is_mixed(state, culture) and not country.charters.has(culture)


static func problem_with(state: GameState, country: Country, culture: String) -> String:
	## Why a people cannot be made wards now, or "".
	if law_of(state, country).serves == "nobody":
		return "The wardship law is %s. Change it on the Laws page first." % law_of(state, country).name
	if country.wards.has(culture):
		return "They are wards already."
	if not low_enough(state, country, culture):
		return "Only an Outlawed or Disfavoured people without a charter can be made wards."
	var about: Dictionary = StandingMechanic.shares(state, country).get(culture, {})
	if about.is_empty() or not StandingMechanic.can_be_named(state, about, culture):
		return "They are too few to be named. A people needs %s." % StandingMechanic.size_needed(state)
	return ""


static func note_candidates(state: GameState, country: Country) -> void:
	## Keeps the peoples that could be wards. Without any, the law is not shown and nobody asks for it.
	country.could_be_wards.clear()
	var shares := StandingMechanic.shares(state, country)
	for culture: String in shares:
		if low_enough(state, country, culture) and StandingMechanic.can_be_named(state, shares[culture], culture):
			country.could_be_wards.append(culture)


static func people_of(state: GameState, country: Country, culture := "") -> float:
	## How many have to serve: one people, or all wards.
	var people := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if (culture == "" or pop.culture == culture) and is_ward(state, pop):
				people += pop.size
	return people


# --- Changes ---

static func bind(state: GameState, country: Country, culture: String) -> void:
	country.wards[culture] = PoliticsMechanic.months(state)
	_stir(country, culture, state.rules.wardship.bound_angers)
	RevoltMechanic.spark(state, country, "national", culture)
	state.log_event(country.id, "The %s are now %s. Their farmers and labourers owe %d%% of their work." % [state.cultures[culture].name,
		_wards_of(state, country), roundi(law_of(state, country).service * 100.0)], "standing", "", culture)


static func release(state: GameState, country: Country, culture: String, by_law := false) -> void:
	## by_law: the law itself has ended, and the gentry have already said what they think of that.
	if not country.wards.erase(culture):
		return
	_stir(country, culture, -state.rules.wardship.release_calms)
	if not by_law and law_of(state, country).serves == "gentry" and country.estates.has("gentry"):
		EstateMechanic.remember(state, country.estates.gentry, "Lost the %s as wards" % state.cultures[culture].name, state.rules.wardship.release_satisfaction)
	state.log_event(country.id, "The %s are no longer wards. They work for themselves again." % state.cultures[culture].name, "standing", "", culture)


static func check(state: GameState, country: Country) -> void:
	## Releases everyone who may no longer be held, as when their standing rises.
	for culture: String in country.wards.keys():
		if not low_enough(state, country, culture):
			release(state, country, culture)


static func _stir(country: Country, culture: String, points: float) -> void:
	for province in country.provinces:
		for pop in province.pops:
			if pop.culture == culture and pop.owner == 0:
				UnrestMechanic.stir(pop, points)


static func _wards_of(state: GameState, country: Country) -> String:
	return String(law_of(state, country).name).to_lower()


# --- Their service ---

static func owed(state: GameState, province: Province, pop: Pop) -> float:
	## Share of its working time a pop gives this month. Where control is weak, fewer turn up.
	if pop.revolt != 0 or province.occupier != "" or state.revolts.has(province.id):
		return 0.0
	return law_for(state, pop).get("service", 0.0) * province.control


static func send_crews(state: GameState, country: Country, sites: Array[Province]) -> void:
	## Wards of the state build public works in their own province and next door, without wages.
	if country.wards.is_empty() or law_of(state, country).serves != "state":
		return
	for site in sites:
		var project := site.public_work
		if project.kind == "land" or site.occupier != "" or state.revolts.has(site.id):   ## Land is paid for in one sum when it began.
			continue
		var places: Array[Province] = [site]
		for id in site.neighbours:
			if state.provinces[id].owner == country.id:
				places.append(state.provinces[id])
		for from in places:
			for pop in from.pops:
				var people := minf(pop.size * (owed(state, from, pop) - pop.crew_share), PublicWorksMechanic.places_left(state, project))
				if people <= 0.0:
					continue
				pop.crew_share += people / pop.size
				project.gangs = project.get("gangs", 0.0) + people
				project.gang_labour = project.get("gang_labour", 0.0) + people * UnrestMechanic.effort(state, pop)


static func settle(state: GameState, country: Country) -> void:
	## What wards earn in the time they owe goes to the gentry who live there, or else to those of the whole country, or to the state.
	country.ward_service = 0.0
	if country.wards.is_empty():
		return
	var by_state: bool = law_of(state, country).serves == "state"
	for province in country.provinces:
		var here := 0.0
		for pop in province.pops:
			var share := owed(state, province, pop)
			if share <= 0.0 or pop.income <= 0.0:
				continue
			if by_state:   ## Time spent on public works is served already, and earned nothing.
				share = maxf(0.0, share - pop.crew_share) / maxf(1.0 - pop.crew_share, 0.01)
			here += pop.income * share * pop.size
			pop.income *= 1.0 - share
		if here <= 0.0:
			continue
		country.ward_service += here
		if by_state or not OwnersMechanic.pay_class(country, province, "gentry", here):
			country.note_money("Service of wards", here)


# --- What it does to them ---

static func militancy(state: GameState, country: Country, pop: Pop) -> Dictionary:
	if country.wards.is_empty() or not is_ward(state, pop):
		return {}
	return {"Forced to serve as wards": state.rules.wardship.anger + pop.consciousness * state.rules.wardship.aware}


static func births(state: GameState, pop: Pop) -> float:
	## Next to normal. Men are away from home for part of the year.
	return state.rules.wardship.births if is_ward(state, pop) else 1.0


static func awareness(state: GameState, pop: Pop) -> float:
	## Villages that serve together talk to each other.
	return state.rules.wardship.awareness if is_ward(state, pop) else 0.0


# --- Each month ---

static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	if country.provinces.is_empty():
		return
	note_candidates(state, country)
	check(state, country)
	if id != state.player and country.wards.is_empty() and law_of(state, country).serves != "nobody":
		_ruler_binds(state, country)
	if not country.wards.is_empty():
		for province in country.provinces:
			_flight(state, country, province)


static func _ruler_binds(state: GameState, country: Country) -> void:
	## The computer takes the largest people that it can still hold down.
	var shares := StandingMechanic.shares(state, country)
	var best := ""
	for culture in country.could_be_wards:
		if shares[culture].share <= state.rules.wardship.rulers_bind_below and (best == "" or shares[culture].people > shares[best].people):
			best = culture
	if best != "":
		bind(state, country, best)


static func _flight(state: GameState, country: Country, province: Province) -> void:
	## Angry wards slip away across the border, as enslaved people do.
	var rules: Dictionary = state.rules.unrest
	for pop: Pop in province.pops.duplicate():
		if pop.militancy <= rules.flight_above or pop.revolt != 0 or not is_ward(state, pop):
			continue
		var yearly: float = rules.flight_yearly * country.effect("flight") * (pop.militancy - rules.flight_above) / (UnrestMechanic.MOST - rules.flight_above)
		var group := minf(rules.flight_group, pop.size)
		if state.rng.randf() >= pop.size / group * yearly / 12.0 * UnrestMechanic.restraint(state, province, province.population()):
			continue
		var refuge := _refuge(state, province, pop.culture)
		if refuge == null:
			return
		var name: String = state.cultures[pop.culture].name
		MigrationMechanic.move(state, Portions.take(state, pop, group, true), province, refuge)
		state.log_event(country.id, "%d %s wards fled from %s to %s." % [roundi(group), name, province.name, refuge.name], "routine", province.id)


static func _refuge(state: GameState, from: Province, culture: String) -> Province:
	## Only the next province over, if it lies outside the country and does not hold them as wards.
	var found: Array[Province] = []
	for id in from.neighbours:
		var place: Province = state.provinces[id]
		if place.owner != from.owner and not holds(state, place.owner, culture) \
				and (place.owner == "" or StandingMechanic.entry(state, place.owner, culture).enters):
			found.append(place)
	return null if found.is_empty() else found[state.rng.randi() % found.size()]


# --- Words ---

static func law_text(state: GameState, country: Country, setting: String) -> String:
	## For the Laws tab. setting: the one the player looks at.
	var law: Dictionary = state.laws.wardship[setting]
	var lines := PackedStringArray()
	if law.serves != "nobody":
		lines.append_array(effect_lines(state, law))
	if not country.wards.is_empty():
		lines.append("Wards now: %s, %s people who serve. Last month their service was worth %s coins." % [
			Chronicle.join_words(country.wards.keys().map(func(id: String) -> String: return state.cultures[id].name)),
			_number(people_of(state, country)), _number(country.ward_service)])
		if law.serves == "nobody":
			lines.append("They would all be released.")
	elif law.serves != "nobody":
		var could: Array = country.could_be_wards.map(func(id: String) -> String: return state.cultures[id].name)
		lines.append("The law binds nobody until you name a people on the Peoples page. You could name: %s." % Chronicle.join_words(could) if not could.is_empty()
			else "No people here could be named. They must be Outlawed or Disfavoured, and have %s." % StandingMechanic.size_needed(state))
	return "" if lines.is_empty() else "\n" + "\n".join(lines)


static func effect_lines(state: GameState, law: Dictionary) -> PackedStringArray:
	var rules: Dictionary = state.rules.wardship
	var lines := PackedStringArray()
	lines.append("Farmers and labourers of a ward people give %d%% of their work, less where control is weak, to %s." % [roundi(law.service * 100.0),
		"the state. They build public works without wages first, and what they earn in the rest of that time goes to the treasury" if law.serves == "state" else "the gentry of their province"])
	lines.append("They cannot leave their province by choice or rise into another class.")
	lines.append("Their militancy %+.1f, and %+.1f more for each 10 points of consciousness. Their consciousness %+.1f. Their births %+d%%." % [
		rules.anger, rules.aware * 10.0, rules.awareness, roundi((rules.births - 1.0) * 100.0)])
	lines.append("They take up the faith of the state %d%% faster. Marriages with other peoples %+d%%, and children of mixed families are not wards." % [
		roundi((law.converts - 1.0) * 100.0), roundi((law.marries - 1.0) * 100.0)])
	return lines


static func _number(value: float) -> String:
	return String.num(value, 0)
