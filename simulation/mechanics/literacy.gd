class_name LiteracyMechanic
extends RefCounted
## Who can read. Pop.literacy moves a little every year towards what the clerisy of its nation, its faith and its class
## support. Readers raise research, become conscious sooner, and are the only ones who can join the clerisy.
## Every number is under "literacy" in data/research.json.


static func rules(state: GameState) -> Dictionary:
	return state.research_rules.literacy


# --- The start of a game, and people who are new ---

static func begin(state: GameState) -> void:
	for country: Country in state.countries.values():
		begin_country(state, country)


static func begin_country(state: GameState, country: Country) -> void:
	## Gives everyone what the nation begins with. Also for saves from before anyone could read.
	var starts: Dictionary = rules(state).starts
	country.literacy = starts.get(country.id, starts.other)
	for province in country.provinces:
		for pop in state.everyone_in(province):
			pop.literacy = usual(state, country.id, pop.pop_class)
	count(state, country)


static func usual(state: GameState, country: String, pop_class: String) -> float:
	## What to expect of people of a class nobody knows more about.
	if country == "" or state.classes[pop_class].get("owned", false):
		return 0.0
	return maxf(maxf(state.countries[country].literacy, 0.0), _least(state, state.countries[country], pop_class))


static func _least(state: GameState, country: Country, pop_class: String) -> float:
	return rules(state).always.get(pop_class, 0.0) if ClerisyMechanic.can_exist(state, country) else 0.0


# --- Each month ---

static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	if country.provinces.is_empty():
		return
	if country.literacy < 0.0:
		begin_country(state, country)
	var taught := 0.0
	var parts := support(state, country)
	for part: String in parts:
		taught += parts[part]
	var drift: float = rules(state).drift_yearly / 12.0 * ResearchMechanic.literacy_pace(state, country)
	var schools := StateWorksMechanic.schools(state, country)
	for province in country.provinces:
		var here: float = taught + (schools.get(province.area, 0.0) if province.occupier == "" else 0.0)
		for pop in province.pops:
			pop.literacy = lerpf(pop.literacy, goal(state, country, pop, here), drift)
	count(state, country)


static func count(_state: GameState, country: Country) -> void:
	var readers := 0.0
	var people := 0.0
	for province in country.provinces:
		for pop in province.pops:
			readers += pop.literacy * pop.size
			people += pop.size
	country.literacy = readers / maxf(people, 1.0)


static func support(state: GameState, country: Country) -> Dictionary:
	## Reason -> the share of people who would learn to read because of it.
	var numbers := rules(state)
	var posts := ClerisyMechanic.posts(country)
	var people := maxf(state.population_of(country.id), 1.0)
	var others := 0.0
	for source: String in posts:
		if source != "state":
			others += posts[source]
	var print := ResearchMechanic.has_print(state, country)
	var times: float = 1.0 if print else numbers.no_print
	var teachers: float = HealthMechanic.scholars(state, country) * (1.0 - state.research_rules.work[country.scholars].inquire)
	return {"Church, patrons and fees": others / people * 100.0 * numbers.posts * times,
		"Teachers the state pays": teachers / people * readers_per_teacher(state, country)}


static func readers_per_teacher(state: GameState, country: Country) -> float:
	## People who learn to read because of one teacher the state pays.
	var numbers := rules(state)
	return 100.0 * numbers.state_posts * (numbers.public_schooling if country.embraced.has(state.research_rules.points.schooling) else 1.0) \
		* (1.0 if ResearchMechanic.has_print(state, country) else numbers.no_print)


static func goal(state: GameState, country: Country, pop: Pop, taught: float) -> float:
	## The share of these people who would read in the end. taught: the sum of support().
	if SlaveryMechanic.is_owned(state, pop):
		return 0.0
	var numbers := rules(state)
	return clampf(maxf(taught + numbers.faiths.get(pop.faith, 0.0), _least(state, country, pop.pop_class)), 0.0, 1.0 if pop.pop_class == ClerisyMechanic.CLASS else numbers.most)


# --- What readers do ---

static func awareness(state: GameState, pop: Pop) -> float:
	## Consciousness that reading adds to the level a pop would settle at.
	return pop.literacy * rules(state).consciousness


static func can_join_clerisy(state: GameState, pop: Pop) -> float:
	## 0 to 1: how likely enough of them read to form a group of clerisy.
	return minf(1.0, pop.size * pop.literacy / state.clerisy_rules.joining.group)
