class_name ClassMechanic
extends RefCounted
## People move into another class when it is clearly better off. Labourers without work take up open fields much sooner.


static func run(state: GameState, first := 0, last := 1 << 30, cache := {}) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	var rules: Dictionary = state.rules.class_change
	var offered: Dictionary = cache.get_or_add("offered", {})
	var markets: Dictionary = cache.get_or_add("markets", {})   ## See OpeningsMechanic.note.
	var classes_data := state.classes
	var countries := state.countries
	var normal_size: float = state.rules.pops.normal_size
	var all_provs := state.province_list()
	for pi in range(first, mini(last, all_provs.size())):
		var province := all_provs[pi]
		if province.owner == "" or province.pops.is_empty():
			continue
		OpeningsMechanic.let_go(state, province)
		var offer := WorkMechanic.offer_at(state, offered, province)
		var outlook := MigrationMechanic.prospects(state, province, offer)
		_go_to_the_land(state, province, offer, outlook.farmers)
		_count_the_jobless(state, province, outlook)
		var openings := OpeningsMechanic.note(state, markets, province)
		OpeningsMechanic.leave_crafts(state, province, openings, outlook)
		var open := {}
		for pop_class: String in classes_data:
			open[pop_class] = OpeningsMechanic.is_open(state, province, openings, pop_class)
		var country: Country = countries[province.owner]
		var eff_change := country.effect("change_class")
		var joining: Array[Pop] = []
		for pop: Pop in province.pops.duplicate():
			if pop.revolt != 0 or pop.governs:
				continue   ## Rebels stay together.
			var pclass := pop.pop_class
			var best := ""
			var best_gap: float = rules.must_be_better_by
			for other: String in classes_data[pclass].can_become:
				if not open[other]:
					continue
				var gap: float = outlook[other] - pop.living_standard
				if gap > best_gap and CasteMechanic.may_enter(state, province.owner, pop.culture, pclass, other) and WaysMechanic.may_enter(state, pop, other):
					best_gap = gap
					best = other
			if best == "" or (pclass == "gentry" and not SlaveryMechanic.people_of(state, pop).is_empty()):
				continue   ## Gentry who own people stay gentry.
			var openness: float = country.effect("become_" + best) * eff_change
			if classes_data[best].rank > classes_data[pclass].rank:
				openness *= country.effect("rise_" + pclass)
			var chance: float = openness * min(rules.max_chance_yearly, rules.chance_yearly * best_gap) / 12.0 * ExpectationMechanic.keenness(state, pop)
			if best == ClerisyMechanic.CLASS:
				if state.rng.randf() < chance * pop.size / normal_size * LiteracyMechanic.can_join_clerisy(state, pop):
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


static func _go_to_the_land(state: GameState, province: Province, offer: Dictionary, farm_life: float) -> void:
	## Labourers without work, or on odd jobs, become farmers while fields stand open. Farmers without land come first.
	## farm_life: the living standard they could expect.
	var idle: Array = province.pops.filter(func(pop: Pop) -> bool: return pop.pop_class == "labourers" and pop.revolt == 0 and not pop.governs and PopulationMechanic.is_jobless(state, pop))
	if idle.is_empty():
		return
	var country: Country = state.countries[province.owner]
	var free := WorkMechanic.free_here(state, province, offer)
	var to_strangers := free if province.treaty.is_empty() else TreatyMechanic.open_to_newcomers(state, province, free)
	var barred := CharterMechanic.bars(state, province)
	var taken := WorkMechanic.jobless(state, province, "farmers")
	for pop: Pop in idle:
		if farm_life < pop.living_standard or not CasteMechanic.may_enter(state, province.owner, pop.culture, pop.pop_class, "farmers") or not WaysMechanic.may_enter(state, pop, "farmers"):
			continue
		var open := free if TreatyMechanic.protects(province, pop) else to_strangers
		if not barred.is_empty():
			open = CharterMechanic.open_to(state, barred, pop.culture, open)
		var room := WorkMechanic.room_at(open, offer.fields, "grain_farm") - taken
		if room < state.rules.pops.fewest_move:
			continue
		var chance: float = state.rules.class_change.back_to_land_monthly * country.effect("become_farmers") * country.effect("change_class")
		var people := minf(Portions.how_many(state, pop, chance), room)
		if people > 0.0:
			var part := Portions.take(state, pop, people)
			ExpectationMechanic.change_class(state, part, "farmers")
			part.job = ""
			taken += people


static func _count_the_jobless(state: GameState, province: Province, outlook: Dictionary) -> void:
	## Where many of a class lack work, whoever joins it can expect to live like them, and not like those with a job.
	var people := {}
	var living := {}
	for pop in province.pops:
		if PopulationMechanic.is_jobless(state, pop):
			people[pop.pop_class] = people.get(pop.pop_class, 0.0) + pop.size
			living[pop.pop_class] = living.get(pop.pop_class, 0.0) + pop.living_standard * pop.size
	for pop_class: String in people:
		if people[pop_class] >= state.rules.pops.normal_size:
			outlook[pop_class] = minf(outlook[pop_class], living[pop_class] / people[pop_class])
