class_name ClassMechanic
extends RefCounted
## People move into another class when it is clearly better off.


static func run(state: GameState, first := 0, last := 1 << 30) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	var rules: Dictionary = state.rules.class_change
	var offered := {}
	for province: Province in state.provinces.values().slice(first, last):
		if province.owner == "":
			continue
		var outlook := MigrationMechanic.prospects(state, province, WorkMechanic.offer_at(state, offered, province))
		var joining: Array[Pop] = []
		for pop: Pop in province.pops.duplicate():
			if pop.revolt != 0 or pop.governs:
				continue   ## Rebels stay together.
			var best := ""
			var best_gap: float = rules.must_be_better_by
			for other: String in state.classes[pop.pop_class].can_become:
				var gap: float = outlook[other] - pop.living_standard
				if gap > best_gap and CasteMechanic.may_enter(state, province.owner, pop.culture, pop.pop_class, other) and WaysMechanic.may_enter(state, pop, other):
					best_gap = gap
					best = other
			if best == "" or not SlaveryMechanic.people_of(state, pop).is_empty():
				continue   ## Gentry who own people stay gentry.
			var openness: float = state.countries[province.owner].effect("become_" + best) * state.countries[province.owner].effect("change_class")
			if state.classes[best].rank > state.classes[pop.pop_class].rank:
				openness *= state.countries[province.owner].effect("rise_" + pop.pop_class)
			var chance: float = openness * min(rules.max_chance_yearly, rules.chance_yearly * best_gap) / 12.0 * ExpectationMechanic.keenness(state, pop)
			if best == ClerisyMechanic.CLASS:
				if state.rng.randf() < chance * pop.size / state.rules.pops.normal_size * LiteracyMechanic.can_join_clerisy(state, pop):
					joining.append(pop)
					outlook[best] = 0.0   ## One group a month.
				continue
			var people := Portions.how_many(state, pop, chance)
			if people > 0.0:
				var part := Portions.take(state, pop, people)
				ExpectationMechanic.change_class(state, part, best)
				part.job = ""
		for pop in joining:
			ClerisyMechanic.join(state, pop)
