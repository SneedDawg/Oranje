class_name ContactMechanic
extends RefCounted
## How closely pops deal with each other. Assimilation and blending both use this.


static func closeness(state: GameState, a: String, b: String) -> float:
	## 1 within a class. Lower the further apart two classes are in rank.
	if a == b:
		return 1.0
	var steps: Array = state.rules.contact.between_ranks
	var gap := absi(int(state.classes[a].rank) - int(state.classes[b].rank))
	return steps[mini(gap, steps.size() - 1)]


static func attention(state: GameState, a: String, b: String) -> float:
	## How much class a notices the people of class b. The middle classes look up to the top one.
	var weight := closeness(state, a, b)
	var top := top_rank(state)
	var rank := int(state.classes[a].rank)
	if rank > 0 and rank < top and int(state.classes[b].rank) == top:
		weight *= state.rules.contact.status_weight
	return weight


static func between(state: GameState, a: String, b: String) -> Array:
	## [attention, closeness]. These depend only on the data files.
	var known: Dictionary = state.known_contact.get_or_add(a, {})
	if not known.has(b):
		known[b] = [attention(state, a, b), closeness(state, a, b)]
	return known[b]


static func top_rank(state: GameState) -> int:
	var top := 0
	for pop_class: String in state.classes:
		top = maxi(top, int(state.classes[pop_class].rank))
	return top


static func fresh_veteran(state: GameState, pop: Pop) -> bool:
	return pop.veteran and pop.months_here < state.rules.contact.veteran_years * 12


static func pace(state: GameState, pop: Pop) -> float:
	## How much a pop's daily life mixes it with strangers.
	var rules: Dictionary = state.rules.contact
	if pop.unit != 0:
		return rules.garrison
	var result := 1.0
	if pop.job != "":
		if not state.jobs[pop.job].building in ["land", "mine", "shore"]:
			result = rules.works_and_crafts
		elif state.classes[pop.pop_class].rank <= 0 and state.jobs[pop.job]["class"] == "farmers":
			result = rules.farm_work
	if fresh_veteran(state, pop):
		result = max(result, rules.garrison)
	return result
