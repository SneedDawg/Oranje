class_name PopulationMechanic
extends RefCounted
## Births and deaths. Disease is in HealthMechanic. Also keeps pops near their normal size.


static func run(state: GameState) -> void:
	HealthMechanic.run(state)
	live_and_die(state)


static func live_and_die(state: GameState, first := 0, last := 1 << 30) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	var rules: Dictionary = state.rules.births_and_deaths
	var births_yearly: float = rules.births_yearly
	var births_lost_wealth: float = rules.births_lost_to_wealth
	var births_wealth_from: float = rules.births_wealth_from
	var births_lost_read: float = rules.births_lost_to_reading
	var births_read_from: float = rules.births_reading_from
	var births_living: float = rules.births_change_with_living_standard
	var births_follow: float = rules.births_follow_expectations
	var births_exp_most: float = rules.births_lost_to_expectations_most
	var deaths_yearly: float = rules.deaths_yearly
	var hunger_deaths: float = rules.hunger_deaths_yearly
	var jobless_deaths: float = rules.jobless_deaths_yearly
	var stateless_living: float = state.rules.stateless.living_standard
	var classes_data := state.classes
	var countries := state.countries
	var jobs_data := state.jobs
	var slavery_laws: Dictionary = state.laws.slavery
	var all_provs := state.province_list()
	for pi in range(first, mini(last, all_provs.size())):
		var province := all_provs[pi]
		if province.pops.is_empty():
			continue
		var owner := province.owner
		var has_owner := owner != ""
		var country: Country = countries[owner] if has_owner else null
		var left_by_reading := 1.0 if not has_owner else (1.0 - births_lost_read * maxf(0.0, country.literacy - births_read_from))
		var base_births := births_yearly * left_by_reading + FoodMechanic.births_change(state, province)
		var base_deaths := deaths_yearly * (country.effect("deaths") if has_owner else 1.0)
		var outbreak := province.outbreak_severity
		var foul := province.foul
		var wed := province.wedding_births
		var slaw: Dictionary = slavery_laws[country.slavery_law] if has_owner else {}
		var children_free: bool = slaw.get("children_free", false)
		var deadly_mult: float = slaw.get("deadly_work", 1.0)
		var born_total := 0.0
		var died_total := 0.0
		var cold_mult := -1.0
		for pop in province.pops:
			var pclass := pop.pop_class
			var owned: bool = classes_data[pclass].get("owned", false)
			var living := pop.living_standard
			var comfort: float
			var from_exp := 0.0
			if has_owner:
				comfort = births_living * (1.0 - births_follow) * (clampf(living, 0.5, 1.5) - 1.0)
				var gap := minf(ExpectationMechanic.gap(living, pop.expected), 0.5)
				from_exp = maxf(-births_exp_most, births_living * births_follow * gap)
			else:
				comfort = births_living * (clampf(living + 1.0 - stateless_living, 0.5, 1.5) - 1.0)
			var yearly_b: float = base_births - births_lost_wealth * maxf(0.0, LivingScale.points(state, pclass, living) - births_wealth_from) + comfort + from_exp
			var births: float = classes_data[pclass].get("births", 1.0) * yearly_b * FoodMechanic.births_left(state, pop) * HouseholdMechanic.change(state, pop, "births") / 12.0 + (0.0 if owned else wed / 12.0)
			var yearly_d: float = base_deaths + hunger_deaths * (1.0 - pop.food) + foul
			if owned and pop.job != "":
				yearly_d += jobs_data[pop.job].get("wears_out", 0.0) * deadly_mult
			if pop.warmth < 1.0 and pop.unit == 0:
				if cold_mult < 0.0:
					var cr: Dictionary = state.fuel_rules.cold
					cold_mult = cr.deaths_yearly * minf(cr.worst_need, HeatingMechanic.now(state, province) / cr.usual_need)
				yearly_d += cold_mult * (1.0 - pop.warmth)
			if has_owner and pop.job == "" and pop.unit == 0 and state.class_works(pclass):
				yearly_d += jobless_deaths * HouseholdMechanic.change(state, pop, "jobless_deaths")
			var deaths := yearly_d / 12.0 + outbreak
			if births > 0.0 and owned and children_free:
				province.born_free[pop.culture] = province.born_free.get(pop.culture, 0.0) + pop.size * births
				births = 0.0
			born_total += pop.size * births
			died_total += minf(pop.size, pop.size * deaths)
			pop.size = max(0.0, pop.size * (1.0 + births - deaths))
		if born_total != 0.0:
			province.counts["born"] = province.counts.get("born", 0.0) + born_total
		if died_total != 0.0:
			province.counts["died"] = province.counts.get("died", 0.0) + died_total


static func birth_rate(state: GameState, pop: Pop) -> float:
	## Share of the pop born this month.
	var rules: Dictionary = state.rules.births_and_deaths
	var yearly: float = rules.births_yearly * _left_by_reading(state, pop) - rules.births_lost_to_wealth * maxf(0.0, LivingScale.of_pop(state, pop) - rules.births_wealth_from) \
		+ _from_comfort(state, pop) + _from_expectations(state, pop) + FoodMechanic.births_change(state, state.provinces[pop.province])
	return state.classes[pop.pop_class].get("births", 1.0) * yearly * FoodMechanic.births_left(state, pop) * HouseholdMechanic.change(state, pop, "births") / 12.0 \
		+ weddings(state, pop) / 12.0


static func _left_by_reading(state: GameState, pop: Pop) -> float:
	## Share of the usual births left as a nation learns to read.
	var owner: String = state.provinces[pop.province].owner
	var rules: Dictionary = state.rules.births_and_deaths
	return 1.0 if owner == "" else 1.0 - rules.births_lost_to_reading * maxf(0.0, state.countries[owner].literacy - rules.births_reading_from)


static func weddings(state: GameState, pop: Pop) -> float:
	## Births a year, for each person, from brides brought over the sea. See DocksMechanic.
	return 0.0 if SlaveryMechanic.is_owned(state, pop) else state.provinces[pop.province].wedding_births


static func _from_comfort(state: GameState, pop: Pop) -> float:
	## Births a year, for each person, that the living standard adds or takes away.
	var rules: Dictionary = state.rules.births_and_deaths
	var living := pop.living_standard
	var part := 1.0
	if state.provinces[pop.province].owner == "":
		living += 1.0 - state.rules.stateless.living_standard   ## People off the market are used to their own way of life.
	else:
		part -= rules.births_follow_expectations
	return rules.births_change_with_living_standard * part * (clampf(living, 0.5, 1.5) - 1.0)


static func _from_expectations(state: GameState, pop: Pop) -> float:
	## The same for how life compares with what they expect. People marry later when they cannot live as they expect.
	## It can never cost much, so that wealthy nations still grow fastest.
	if state.provinces[pop.province].owner == "":
		return 0.0
	var rules: Dictionary = state.rules.births_and_deaths
	var gap := minf(ExpectationMechanic.gap(pop.living_standard, pop.expected), 0.5)
	return maxf(-rules.births_lost_to_expectations_most, rules.births_change_with_living_standard * rules.births_follow_expectations * gap)


static func death_rate(state: GameState, pop: Pop) -> float:
	## Share of the pop that dies this month, before any outbreak.
	var rules: Dictionary = state.rules.births_and_deaths
	var province: Province = state.provinces[pop.province]
	var yearly: float = rules.deaths_yearly * _held_back(state, pop, "deaths") + rules.hunger_deaths_yearly * (1.0 - pop.food)
	if pop.job != "" and SlaveryMechanic.is_owned(state, pop):
		yearly += state.jobs[pop.job].get("wears_out", 0.0) * SlaveryMechanic.law_at(state, pop).get("deadly_work", 1.0)
	if province.foul > 0.0:
		yearly += province.foul
	if pop.warmth < 1.0 and pop.unit == 0:
		yearly += HeatingMechanic.deaths(state, pop)
	if is_jobless(state, pop):
		yearly += rules.jobless_deaths_yearly * HouseholdMechanic.change(state, pop, "jobless_deaths")
	return yearly / 12.0


static func death_causes(state: GameState, pop: Pop) -> Dictionary:
	## Cause -> share of the pop it kills in a year, before any outbreak.
	var rules: Dictionary = state.rules.births_and_deaths
	var causes := {"Age and illness": rules.deaths_yearly * _held_back(state, pop, "deaths"), "Hunger": rules.hunger_deaths_yearly * (1.0 - pop.food)}
	if pop.job != "" and SlaveryMechanic.is_owned(state, pop):
		causes["Dangerous work"] = state.jobs[pop.job].get("wears_out", 0.0) * SlaveryMechanic.law_at(state, pop).get("deadly_work", 1.0)
	if state.provinces[pop.province].foul > 0.0:
		causes["Foul town"] = state.provinces[pop.province].foul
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
	var brides := weddings(state, pop)
	var all := birth_rate(state, pop) * 12.0 - brides
	var at_home := all / maxf(HouseholdMechanic.change(state, pop, "births"), 0.0001)
	var fed := at_home / maxf(FoodMechanic.births_left(state, pop), 0.0001)
	var hopes := usual * _from_expectations(state, pop)
	var causes := {"Usual births": usual * rules.births_yearly, "Living standard": fed - usual * rules.births_yearly - store - hopes, "Life next to what they expect": hopes, "Food in store": store, "Hunger": at_home - fed, "Women's paid work": all - at_home}
	if brides > 0.0:
		causes["Brides from the homeland"] = brides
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


static func tidy_pops(state: GameState) -> void:
	## Joins pops of the same kind who do the same work. Never changes the number of people.
	for province in state.province_list():
		if province.pops.size() <= 1:
			if province.pops.size() == 1 and province.pops[0].size < 1.0:
				province.pops.clear()
			continue
		var owners := {}
		for pop in province.pops:
			if pop.owner != 0:
				owners[pop.owner] = true
		var kept: Array[Pop] = []
		var buckets := {}   ## "culture\tclass\tjob" -> Array[int] indices into kept
		for pop in province.pops:
			if pop.size < 1.0:
				continue
			var key := pop.culture + "\t" + pop.pop_class + "\t" + pop.job
			var joined := false
			if buckets.has(key):
				var list: Array = buckets[key]
				for idx: int in list:
					var existing := kept[idx]
					if not _belong_together(state, existing, pop, owners):
						continue
					var larger := existing if existing.size >= pop.size else pop
					var smaller := pop if larger == existing else existing
					Looks.join(state, larger, smaller, smaller.size)
					larger.absorb(smaller, smaller.size)
					if owners.has(smaller.id):
						SlaveryMechanic.pass_on(state, smaller, larger)
					kept[idx] = larger
					joined = true
					break
			if not joined:
				var new_idx := kept.size()
				kept.append(pop)
				buckets.get_or_add(key, []).append(new_idx)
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
