class_name FaithMechanic
extends RefCounted
## What people believe, and what the state's law on faith does to those who believe something else.
## Faiths are in data/faiths.json and the law is "faith" in data/laws.json. A pop has one faith, and so has a state.


# --- Who believes what ---

static func usual_of(state: GameState, culture: String, country: String, pick := 0) -> String:
	## What a people believes when nobody has converted it. pick shares out a people with several faiths.
	var key := "%s %s" % [country, culture]
	if not state.known_faiths.has(key):
		state.known_faiths[key] = _shares_of(state, culture, country)
	var shares: Dictionary = state.known_faiths[key]
	var at := fposmod(pick * 0.618034, 1.0)
	for faith: String in shares:
		at -= shares[faith]
		if at < 0.0:
			return faith
	return shares.keys().back()


static func _shares_of(state: GameState, culture: String, country: String) -> Dictionary:
	var followers: Dictionary = state.faith_rules.followers
	var believes: Variant = followers.by_people.get(culture, "")
	if believes is Dictionary:
		return believes
	if believes == "":
		for family: String in Ancestry.families_of(state, culture):
			if followers.by_family.has(family):
				believes = followers.by_family[family]
				break
	if believes == "":
		var ancestry := Ancestry.of_culture(state, culture)
		var most := culture
		for origin: String in ancestry:
			if ancestry[origin] > ancestry.get(most, 0):
				most = origin
		if most != culture:
			return _shares_of(state, most, country)
		believes = followers.otherwise
	return {state.faith_rules.states.get(country, {}).get("instead", {}).get(believes, believes): 1.0}


static func local_faith(state: GameState, province: Province, culture: String) -> String:
	## What most of a people here believe, for children who form a pop of their own.
	var people := followers(province.pops.filter(func(pop: Pop) -> bool: return pop.culture == culture))
	return usual_of(state, culture, province.owner) if people.is_empty() else largest(people)


static func followers(pops: Array[Pop]) -> Dictionary:
	## Faith -> people.
	var people := {}
	for pop in pops:
		people[pop.faith] = people.get(pop.faith, 0.0) + pop.size
	return people


static func in_country(country: Country) -> Dictionary:
	var people := {}
	for province in country.provinces:
		for pop in province.pops:
			people[pop.faith] = people.get(pop.faith, 0.0) + pop.size
	return people


static func has_others(country: Country) -> bool:
	## Whether at least one person in a hundred has another faith than the state.
	var others := 0.0
	var total := 0.0
	for province in country.provinces:
		for pop in province.pops:
			total += pop.size
			others += pop.size if pop.faith != country.faith else 0.0
	return others >= total * 0.01


static func rival(country: Country) -> Dictionary:
	## The largest faith next to the state's own: {faith, share, culture}. culture: the people with most of its followers.
	var people := in_country(country)
	var total := 0.0
	for faith: String in people:
		total += people[faith]
	people.erase(country.faith)
	people.erase("")
	var faith := largest(people)
	if faith == "" or country.faith == "":
		return {}
	var peoples := {}
	for province in country.provinces:
		for pop in province.pops:
			if pop.faith == faith:
				peoples[pop.culture] = peoples.get(pop.culture, 0.0) + pop.size
	return {"faith": faith, "share": people[faith] / maxf(total, 1.0), "culture": largest(peoples)}


static func change_state_faith(state: GameState, country: Country, faith: String) -> void:
	if faith == country.faith:
		return
	country.faith = faith
	RevoltMechanic.spark(state, country, "zealot")
	state.log_abroad(country.id, "%s now follows %s." % [country.name, phrase(state, faith)])


static func largest(people: Dictionary) -> String:
	var best := ""
	for faith: String in people:
		if best == "" or people[faith] > people[best]:
			best = faith
	return best


static func closeness(state: GameState, a: String, b: String) -> float:
	## 1 for the same faith, 0 for strangers.
	if a == b:
		return 1.0
	return state.faith_rules.faiths.get(a, {}).get("related", {}).get(b, 0.0)


static func strangeness(state: GameState, country: Country, faith: String) -> float:
	## How foreign a faith is to the state, 0 to 1. A state without a faith finds none of them foreign.
	return 0.0 if country.faith == "" else 1.0 - closeness(state, faith, country.faith)


static func law_of(state: GameState, country: Country) -> Dictionary:
	return state.laws.faith[country.faith_law]


static func name_of(state: GameState, faith: String) -> String:
	return state.faith_rules.faiths[faith].name if faith != "" else "No faith of its own"


static func phrase(state: GameState, faith: String) -> String:
	## The faith's name with "the" where English expects it, e.g. "the Old Church" vs "Shared Fires".
	if faith == "":
		return "no faith of its own"
	var called := name_of(state, faith)
	return "the " + called if faith in ["old_church", "reformed", "kedmar", "open_sky", "quiet_dark", "great_circle", "cave_church", "hall_of_registers", "long_night"] else called


# --- What the law does ---

static func militancy(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## Cause -> points. The first kind is anger of other faiths, the second that of the devout.
	var country: Country = context.country
	if country.faith == "":
		return {}
	var law := law_of(state, country)
	if pop.faith != country.faith:
		if CharterMechanic.keeps_ways(state, country.id, pop.culture):
			return {}
		var points: float = law.get("anger", 0.0) * strangeness(state, country, pop.faith)
		var causes := {"Faith law": points} if points > 0.0 else {}
		var mission := StateWorksMechanic.mission_anger(state, state.provinces[pop.province]) * strangeness(state, country, pop.faith)
		if mission > 0.0:
			causes["Mission of another faith"] = mission
		return causes
	if law.has("devout_anger"):
		if not context.has("other_faiths"):
			var people := in_country(country)
			var all := 0.0
			var others := 0.0
			for faith: String in people:
				all += people[faith]
				others += people[faith] * strangeness(state, country, faith)
			context.other_faiths = others / maxf(all, 1.0)
		var points: float = law.devout_anger * minf(1.0, context.other_faiths / state.faith_rules.rules.rare_below)
		if points > 0.05:
			return {"Other faiths have equal rights": points}
	return {}


static func extra_tax(state: GameState, country: Country, pop: Pop) -> float:
	## Share of its income a pop of another faith pays on top of the tax of its estate.
	return 0.0 if pop.faith == country.faith or CharterMechanic.keeps_ways(state, country.id, pop.culture) else law_of(state, country).get("extra_tax", 0.0) * strangeness(state, country, pop.faith)


static func may_hold_office(state: GameState, country: Country, pop: Pop) -> bool:
	return country.faith == "" or pop.faith == country.faith or not law_of(state, country).get("bars_office", false) or strangeness(state, country, pop.faith) < 1.0


static func push(state: GameState, country: Country, pop: Pop) -> float:
	## How much worse a pop rates its life here because of the law, when it thinks of moving.
	return 0.0 if pop.faith == country.faith or CharterMechanic.keeps_ways(state, country.id, pop.culture) else law_of(state, country).get("push", 0.0) * strangeness(state, country, pop.faith)


static func welcome(state: GameState, country: Country, faith: String) -> float:
	## Multiplies the chance that people of this faith settle here from abroad.
	return lerpf(1.0, law_of(state, country).get("arrivals", 1.0), strangeness(state, country, faith))


static func control_bonus(state: GameState, country: Country, province: Province) -> float:
	var points: float = law_of(state, country).get("control", 0.0)
	if points == 0.0 or country.faith == "":
		return 0.0
	return points if followers(province.pops).get(country.faith, 0.0) > province.population() * 0.5 else 0.0


# --- Conversion ---

static func run(state: GameState, first := 0, last := 1 << 30) -> void:
	## Pops take up a faith that is strong around them. The state's own faith gains from its law.
	var rules: Dictionary = state.faith_rules.rules
	for province: Province in state.provinces.values().slice(first, last):
		if state.revolts.has(province.id):
			continue
		var people := followers(province.pops)
		var country: Country = state.countries.get(province.owner)
		if country != null and country.faith != "" and people.size() > 0 and not people.has(country.faith):
			people[country.faith] = 0.0
		if people.size() < 2:
			continue
		var all := province.population()
		var mission := StateWorksMechanic.converts(state, province)
		for pop: Pop in province.pops.duplicate():
			if CharterMechanic.keeps_ways(state, province.owner, pop.culture):
				continue
			var pulls := {}
			var sum := 0.0
			for faith: String in people:
				if faith == pop.faith:
					continue
				var pull: float = people[faith] / maxf(all, 1.0)
				if country != null and faith == country.faith:
					pull = (pull + rules.ruled_by) * law_of(state, country).conversion * mission
				pull *= state.faith_rules.faiths[faith].converts * (rules.from_related if closeness(state, faith, pop.faith) > 0.0 else 1.0)
				pulls[faith] = pull
				sum += pull
			var going := Portions.how_many(state, pop, sum * rules.yearly / 12.0)
			if going <= 0.0:
				continue
			var pick := state.rng.randf() * sum
			for faith: String in pulls:
				pick -= pulls[faith]
				if pick <= 0.0:
					Portions.take(state, pop, going).faith = faith
					break
