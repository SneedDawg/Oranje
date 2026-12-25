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
	var yearly: float = rules.births_yearly + rules.births_change_with_living_standard * comfort + FoodMechanic.births_change(state, state.provinces[pop.province])
	return state.classes[pop.pop_class].get("births", 1.0) * yearly * FoodMechanic.births_left(state, pop) * HouseholdMechanic.change(state, pop, "births") / 12.0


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
	var causes := {"Age and illness": rules.deaths_yearly * _held_back(state, pop, "deaths"), "Hunger": rules.hunger_deaths_yearly * (1.0 - pop.food)}
	if pop.job != "" and SlaveryMechanic.is_owned(state, pop):
		causes["Dangerous work"] = state.jobs[pop.job].get("wears_out", 0.0) * SlaveryMechanic.law_at(state, pop).get("deadly_work", 1.0)
	if pop.warmth < 1.0 and pop.unit == 0:
		causes["Cold"] = HeatingMechanic.deaths(state, pop)
	if is_jobless(state, pop):
		causes["No steady work"] = rules.jobless_deaths_yearly * HouseholdMechanic.change(state, pop, "jobless_deaths")
	return causes


static func _held_back(state: GameState, pop: Pop, effect: String) -> float:
	var owner: String = state.provinces[pop.province].owner
	return state.countries[owner].effect(effect) if owner != "" else 1.0


static func birth_causes(state: GameState, pop: Pop) -> Dictionary:
	## Why a pop has more or fewer births than usual: cause -> births in a year, for each person.
	var rules: Dictionary = state.rules.births_and_deaths
	var usual: float = state.classes[pop.pop_class].get("births", 1.0)
	var province: Province = state.provinces[pop.province]
	var store := usual * FoodMechanic.births_change(state, province)
	var all := birth_rate(state, pop) * 12.0
	var at_home := all / maxf(HouseholdMechanic.change(state, pop, "births"), 0.0001)
	var fed := at_home / maxf(FoodMechanic.births_left(state, pop), 0.0001)
	return {"Usual births": usual * rules.births_yearly, "Living standard": fed - usual * rules.births_yearly - store, "Food in store": store, "Hunger": at_home - fed, "Women's paid work": all - at_home}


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
		var chance: float = (rules.chance_yearly + rules.extra_chance_when_crowded * jobless_share(state, province) + HeatingMechanic.outbreak_chance(state, province)) / 12.0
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
		if province.owner != "":
			province.outbreak_severity *= state.countries[province.owner].effect("outbreaks")
		state.log_event(province.owner, "Disease has broken out in %s." % province.name, "trouble", province.id)


static func tidy_pops(state: GameState) -> void:
	## Joins pops of the same kind who do the same work. Never changes the number of people.
	for province: Province in state.provinces.values():
		var owners := {}
		for pop in province.pops:
			if pop.owner != 0:
				owners[pop.owner] = true
		var kept: Array[Pop] = []
		for pop: Pop in province.pops.duplicate():
			if pop.size < 1.0:
				continue
			var joined := false
			for i in kept.size():
				if not _belong_together(state, kept[i], pop, owners):
					continue
				var larger := kept[i] if kept[i].size >= pop.size else pop
				var smaller := pop if larger == kept[i] else kept[i]
				Looks.join(state, larger, smaller, smaller.size)
				larger.absorb(smaller, smaller.size)
				if owners.has(smaller.id):
					SlaveryMechanic.pass_on(state, smaller, larger)
				kept[i] = larger
				joined = true
				break
			if not joined:
				kept.append(pop)
		province.pops.assign(kept)


static func _belong_together(state: GameState, a: Pop, b: Pop, owners: Dictionary) -> bool:
	## owners: ids of the gentry here who own people. They stay apart from gentry who own nobody.
	if a.culture != b.culture or a.job != b.job or not a.matches(b) or owners.has(a.id) != owners.has(b.id):
		return false
	var rules: Dictionary = state.rules.pops
	if (a.months_here < rules.newcomer_months) != (b.months_here < rules.newcomer_months):
		return false   ## New arrivals can be told apart for a while.
	if ContactMechanic.fresh_veteran(state, a) != ContactMechanic.fresh_veteran(state, b):
		return false
	if absf(a.militancy - b.militancy) > rules.militancy_apart:
		return false   ## An angry minority is not averaged away.
	return a.ancestry == b.ancestry or not AssimilationMechanic.is_mixed(state, a.culture)
