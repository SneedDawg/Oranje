class_name PopulationMechanic
extends RefCounted
## Births, deaths and disease. Also keeps pops near their normal size.


static func run(state: GameState) -> void:
	spread_disease(state)
	live_and_die(state)


static func live_and_die(state: GameState, first := 0, last := 1 << 30) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	for province: Province in state.provinces.values().slice(first, last):
		for pop in province.pops:
			var births := birth_rate(state, pop)
			var deaths := death_rate(state, pop) + province.outbreak_severity
			if births > 0.0 and SlaveryMechanic.is_owned(state, pop) and SlaveryMechanic.law_at(state, pop).get("children_free", false):
				province.born_free[pop.culture] = province.born_free.get(pop.culture, 0.0) + pop.size * births
				births = 0.0
			RecordsMechanic.count(province, "born", pop.size * births)
			RecordsMechanic.count(province, "died", minf(pop.size, pop.size * deaths))
			pop.size = max(0.0, pop.size * (1.0 + births - deaths))


static func birth_rate(state: GameState, pop: Pop) -> float:
	## Share of the pop born this month.
	var rules: Dictionary = state.rules.births_and_deaths
	var living := pop.living_standard
	if state.provinces[pop.province].owner == "":
		living += 1.0 - state.rules.stateless.living_standard   ## People off the market are used to their own way of life.
	var comfort := clampf(living, 0.5, 1.5) - 1.0
	return state.classes[pop.pop_class].get("births", 1.0) * (rules.births_yearly + rules.births_change_with_living_standard * comfort) / 12.0


static func death_rate(state: GameState, pop: Pop) -> float:
	## Share of the pop that dies this month, before any outbreak.
	var yearly := 0.0
	var causes := death_causes(state, pop)
	for cause: String in causes:
		yearly += causes[cause]
	return yearly / 12.0


static func death_causes(state: GameState, pop: Pop) -> Dictionary:
	## Cause -> share of the pop it kills in a year, before any outbreak.
	var rules: Dictionary = state.rules.births_and_deaths
	var causes := {"Age and illness": rules.deaths_yearly, "Hunger": rules.hunger_deaths_yearly * (1.0 - pop.food)}
	if pop.job != "" and SlaveryMechanic.is_owned(state, pop):
		causes["Dangerous work"] = state.jobs[pop.job].get("wears_out", 0.0) * SlaveryMechanic.law_at(state, pop).get("deadly_work", 1.0)
	if is_jobless(state, pop):
		causes["No steady work"] = rules.jobless_deaths_yearly
	return causes


static func outlook(state: GameState, pop: Pop) -> Dictionary:
	## {born, died}: people expected over the next twelve months if life stays as it is now. died is by cause.
	var province: Province = state.provinces[pop.province]
	var births := birth_rate(state, pop) * 12.0
	if births > 0.0 and SlaveryMechanic.is_owned(state, pop) and SlaveryMechanic.law_at(state, pop).get("children_free", false):
		births = 0.0   ## Their children are free, and join another pop.
	var died := {}
	var causes := death_causes(state, pop)
	for cause: String in causes:
		died[cause] = causes[cause] * pop.size
	if province.sick_months > 0:
		died["Outbreak of disease"] = province.outbreak_severity * mini(province.sick_months, 12) * pop.size
	return {"born": births * pop.size, "died": died}


static func is_jobless(state: GameState, pop: Pop) -> bool:
	return pop.job == "" and pop.unit == 0 and state.class_works(pop.pop_class) and state.provinces[pop.province].owner != ""


static func jobless_share(state: GameState, province: Province) -> float:
	var jobless := 0.0
	for pop in province.pops:
		if is_jobless(state, pop):
			jobless += pop.size
	return jobless / max(province.population(), 1.0)


static func spread_disease(state: GameState) -> void:
	var rules: Dictionary = state.rules.disease
	var newly_sick: Array[Province] = []
	for province: Province in state.provinces.values():
		if province.sick_months > 0 or province.immune_months > 0:
			continue
		var chance: float = (rules.chance_yearly + rules.extra_chance_when_crowded * jobless_share(state, province)) / 12.0
		for neighbour in province.neighbours:
			if state.provinces[neighbour].sick_months > 0:
				chance += rules.spread_chance_monthly
		if state.rng.randf() < chance:
			newly_sick.append(province)
	for province: Province in state.provinces.values():
		province.immune_months = max(0, province.immune_months - 1)
		if province.sick_months > 0:
			province.sick_months -= 1
			if province.sick_months == 0:
				province.outbreak_severity = 0.0
				province.immune_months = int(rules.immunity_months)
				state.log_event(province.owner, "The sickness in %s has passed." % province.name)
	for province in newly_sick:
		province.sick_months = int(rules.months)
		province.outbreak_severity = state.rng.randf_range(rules.kills_min, rules.kills_max) / rules.months
		state.log_event(province.owner, "Disease has broken out in %s." % province.name, "trouble", province.id)


static func tidy_pops(state: GameState) -> void:
	## Splits large pops and merges small ones with a matching pop. Never changes the number of people.
	var rules: Dictionary = state.rules.pops
	for province: Province in state.provinces.values():
		for pop: Pop in province.pops.duplicate():
			if pop.size > rules.split_above:
				var twin := state.add_pop(pop.culture, pop.genes, pop.pop_class, province.id, 0.0)
				pop.split_off(pop.size / 2.0, twin)
				SlaveryMechanic.divide(state, pop, twin)
			elif pop.size < rules.merge_below:
				for other in province.pops:
					if other != pop and other.matches(pop):
						other.absorb(pop, pop.size)
						SlaveryMechanic.pass_on(state, pop, other)
						province.pops.erase(pop)
						break
		for pop: Pop in province.pops.duplicate():
			if pop.size < 1.0:
				province.pops.erase(pop)
