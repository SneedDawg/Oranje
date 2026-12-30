class_name StandingMechanic
extends RefCounted
## How a state treats each people in it: Outlawed, Disfavoured, Tolerated, Accepted or Primary.
## The law of peoples decides by kinship to the primary people (Country.first_people), and Country.exceptions names
## peoples that are treated otherwise. Every number is in data/standing.json.


static func scale(state: GameState) -> Array:
	## Every standing, lowest first.
	return state.standing.standings.keys()


static func entry(state: GameState, country: String, culture: String) -> Dictionary:
	return state.standing.standings[of(state, country, culture)]


static func of(state: GameState, country: String, culture: String) -> String:
	if country == "":
		return "accepted"
	var key := "%s %s" % [country, culture]
	if not state.known_standings.has(key):
		var owner: Country = state.countries[country]
		state.known_standings[key] = under(state, owner, culture, owner.first_people, owner.peoples_law, owner.exceptions)
	return state.known_standings[key]


static func under(state: GameState, country: Country, culture: String, primary: String, law: String, exceptions: Dictionary) -> String:
	## What a people's standing would be with another primary people, law or exceptions.
	if culture == primary:
		return "primary"
	if exceptions.has(culture):
		return exceptions[culture]
	if primary == "":
		return "accepted"
	var parents: Array = state.cultures[culture].get("parents", [])
	if not parents.is_empty():   ## A new people starts with the lower standing of its parents.
		var order := scale(state)
		var lowest := order.find("accepted")
		for parent: String in parents:
			lowest = mini(lowest, order.find(under(state, country, parent, primary, law, exceptions)))
		return order[lowest]
	var settings: Dictionary = state.laws.peoples[law]
	return settings.kin if CasteMechanic.is_kin_of(state, culture, primary) else settings.strangers


static func forget(state: GameState, country: String) -> void:
	## Call it whenever the law, an exception or the primary people changes.
	for known: Dictionary in [state.known_standings, state.known_distances, state.known_kin]:
		for key: String in known.keys():
			if key.begins_with(country + " "):
				known.erase(key)


# --- What it does ---

static func points(state: GameState, country: Country, standing: String, law := "") -> float:
	## Militancy that comes from a standing, and for the primary people from how the law favours it.
	var result: float = state.standing.standings[standing].militancy
	if standing == "primary":
		result += state.laws.peoples[law if law != "" else country.peoples_law].get("primary", 0.0)
	return result


static func militancy(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	var country: Country = context.country
	if not context.has("standing"):
		context.standing = {}
	if not context.standing.has(pop.culture):
		var standing := of(state, country.id, pop.culture)
		var result := {}
		var here := points(state, country, standing)
		if here != 0.0:
			result["Standing: %s" % state.standing.standings[standing].name] = here
		result.merge(BondsMechanic.militancy(state, country, pop.culture))
		context.standing[pop.culture] = result
	var causes: Dictionary = context.standing[pop.culture]
	var rules: Dictionary = state.standing.rules
	if country.raised >= 0 and pop.culture == country.first_people and pop.pop_class in rules.raised_classes:
		var left: float = 1.0 - (PoliticsMechanic.months(state) - country.raised) / (rules.raised_years * 12.0)
		if left > 0.0:
			causes = causes.duplicate()
			causes["Strangers have the same rights"] = rules.raised * left
	return causes


static func tax_share(state: GameState, country: Country, pop: Pop) -> float:
	## What this pop pays next to others of its estate. An estate that pays nothing stays free of tax.
	var rate := country.tax_on(pop.pop_class)
	if rate <= 0.0:
		return 1.0
	return (rate + entry(state, country.id, pop.culture).tax) / rate * (state.rules.unrest.headmen_tax if led_by_own(state, country, pop) else 1.0)


static func find_headmen(state: GameState) -> void:
	## Which people has headmen of its own in each province: one that fills most of it and is not the state's first people.
	for province: Province in state.provinces.values():
		province.headmen = ""
		if province.owner == "" or state.countries[province.owner].first_people == "":
			continue
		var free := {}
		var all := 0.0
		for pop in province.pops:
			all += pop.size
			if pop.owner == 0:
				free[pop.culture] = free.get(pop.culture, 0.0) + pop.size
		for culture: String in free:
			if free[culture] > all * state.rules.unrest.headmen_share and culture != state.countries[province.owner].first_people \
					and of(state, province.owner, culture) in ["disfavoured", "tolerated"] and not province.lost_land.get("people", {}).has(culture):
				province.headmen = culture


static func led_by_own(state: GameState, country: Country, pop: Pop) -> bool:
	return pop.owner == 0 and pop.culture == state.provinces[pop.province].headmen and not (country.faith != "" and pop.faith != country.faith and FaithMechanic.law_of(state, country).has("push")) \
		and country.tax_on(pop.pop_class) <= state.rules.unrest.headmen_tax_most \
		and not country.charters.has(pop.culture)   ## A charter takes its place.


static func may_enter_class(state: GameState, country: String, culture: String, pop_class: String) -> bool:
	return country == "" or not pop_class in entry(state, country, culture).barred


static func voice(state: GameState, country: String, culture: String) -> float:
	return entry(state, country, culture).voice


static func run(state: GameState) -> void:
	## Outlawed peoples leave, and what they own goes to the state.
	find_headmen(state)
	for country: Country in state.countries.values():
		var seized := 0.0
		for province in country.provinces:
			for pop: Pop in province.pops.duplicate():
				if pop.owner != 0 or pop.governs or pop.revolt != 0:
					continue
				var here := entry(state, country.id, pop.culture)
				if not here.has("leave_yearly"):
					continue
				var people := Portions.how_many(state, pop, here.leave_yearly / 12.0)
				if people <= 0.0:
					continue
				if EffectMechanic.send_away(state, country, Portions.take(state, pop, people, true), true):
					seized += people * here.seized
		if seized > 0.0:
			country.note_money("Seized property", seized)


# --- Who can be named ---

static func shares(state: GameState, country: Country) -> Dictionary:
	## Culture -> {people, share, most, majority}. most: the province with most of them. majority: a province they fill by half.
	var result := {}
	var all := 0.0
	for province in country.provinces:
		var here := province.people_by("culture")
		var total := province.population()
		all += total
		for culture: String in here:
			var about: Dictionary = result.get_or_add(culture, {"people": 0.0, "share": 0.0, "most": "", "in_most": 0.0, "majority": "", "in_majority": 0.0})
			about.people += here[culture]
			if here[culture] > about.in_most:
				about.in_most = here[culture]
				about.most = province.id
			if here[culture] > total * 0.5 and here[culture] > about.in_majority:
				about.in_majority = here[culture]
				about.majority = province.id
	for culture: String in result:
		result[culture].share = result[culture].people / maxf(all, 1.0)
	return result


static func can_be_named(state: GameState, about: Dictionary, culture: String) -> bool:
	## Large enough to stand on its own in the law. Mixed families are not a people.
	return not AssimilationMechanic.is_mixed(state, culture) and about.people >= state.standing.rules.named_people \
		and (about.share >= state.standing.rules.named_from or about.majority != "")


static func size_needed(state: GameState) -> String:
	return "at least %d members, and either %d%% of the country or half of a province" % [int(state.standing.rules.named_people), roundi(state.standing.rules.named_from * 100.0)]


# --- Changes ---

static func set_law(state: GameState, country: Country, law: String) -> void:
	_change(state, country, country.first_people, law, country.exceptions)


static func set_exception(state: GameState, country: Country, culture: String, standing: String) -> void:
	var exceptions := country.exceptions.duplicate()
	exceptions.erase(culture)
	if under(state, country, culture, country.first_people, country.peoples_law, exceptions) != standing:
		exceptions[culture] = standing
	_change(state, country, country.first_people, country.peoples_law, exceptions)


static func make_primary(state: GameState, country: Country, culture: String, old_people := "") -> void:
	## The state becomes another people's own. old_people: a standing for those who had it before, or the law decides.
	var old := country.first_people
	if old == culture:
		return
	var exceptions := country.exceptions.duplicate()
	exceptions.erase(culture)
	if old_people != "" and old != "":
		exceptions[old] = old_people
	_change(state, country, culture, country.peoples_law, exceptions)
	country.primary_since = PoliticsMechanic.months(state)
	country.charters.erase(culture)   ## It is their own state now.
	for key: String in country.answers.keys():   ## Nor do they hold an old refusal against it.
		if country.answers[key].get("who", {}).get("culture", "") == culture:
			country.answers.erase(key)
	var text := "The %s are now the primary people of %s%s." % [state.cultures[culture].name, country.name,
		", in place of the %s" % state.cultures[old].name if old != "" else ""]
	state.log_event(country.id, text, "standing", "", culture)
	state.log_abroad(country.id, text, "", culture)


static func _change(state: GameState, country: Country, primary: String, law: String, exceptions: Dictionary) -> void:
	## Every people feels the steps it goes up or down at once.
	var rules: Dictionary = state.standing.rules
	var order := scale(state)
	var before := {}
	for province in country.provinces:
		for pop in province.pops:
			before[pop.culture] = of(state, country.id, pop.culture)
	if country.first_people != primary:
		country.first_people = primary
		for province in country.provinces:
			PlaceNames.give(state, province)
	country.peoples_law = law
	country.exceptions = exceptions
	forget(state, country.id)
	for culture: String in before:
		if before[culture] != "accepted" and of(state, country.id, culture) == "accepted" and before[culture] != "primary" and not CasteMechanic.is_kin_of(state, culture, primary):
			country.raised = PoliticsMechanic.months(state)
	for province in country.provinces:
		for pop in province.pops:
			var steps := order.find(of(state, country.id, pop.culture)) - order.find(before[pop.culture])
			if steps != 0 and pop.owner == 0:
				UnrestMechanic.stir(pop, steps * rules.step_up if steps > 0 else -steps * rules.step_down)
	for culture: String in country.charters.keys():   ## To take away the standing of a people with a charter is to break it.
		if culture != primary and not of(state, country.id, culture) in ["tolerated", "accepted"]:
			CharterMechanic.break_it(state, country, culture)
	CharterMechanic.check(state, country)
	WardshipMechanic.check(state, country)


static func opinion_of(state: GameState, country: Country, issue: Dictionary, pop: Pop) -> float:
	## What a pop thinks when the assembly votes on a people.
	var vote: Dictionary = state.standing.vote
	var steps := 1.0
	if issue.asks == "standing":
		steps = scale(state).find(issue.standing) - scale(state).find(of(state, country.id, issue.culture))
	if pop.culture == issue.culture:
		return vote.themselves * steps
	if pop.culture == country.first_people:
		return vote.old_primary if issue.asks == "primary" else vote.primary * steps
	return vote.others * signf(steps)
