class_name PopulationMechanic
extends RefCounted
## Births and deaths. Disease is in HealthMechanic. Also keeps pops near their normal size.


const CAUSE_NAMES := {"Age and illness": "Deaths from age and illness", "Hunger": "Deaths from hunger", "Dangerous work": "Deaths from dangerous work",
	"Foul town": "Deaths from dirty towns", "Cold": "Deaths from cold", "No steady work": "Deaths among the jobless", "Outbreaks of disease": "Deaths in outbreaks of disease"}   ## In the list of why a nation grows or shrinks.


static func run(state: GameState) -> void:
	HealthMechanic.run(state)
	live_and_die(state)


static func live_and_die(state: GameState, first := 0, last := 1 << 30) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	for province: Province in state.provinces.values().slice(first, last):
		var born := 0.0
		var died := {}   ## Cause -> people.
		for pop in province.pops:
			var births := birth_rate(state, pop)
			var causes := death_causes(state, pop)
			var deaths := _all_of(causes) / 12.0 + province.outbreak_severity
			if births > 0.0 and SlaveryMechanic.is_owned(state, pop) and SlaveryMechanic.law_at(state, pop).get("children_free", false):
				province.born_free[pop.culture] = province.born_free.get(pop.culture, 0.0) + pop.size * births
				births = 0.0
			RecordsMechanic.count(province, "born", pop.size * births)
			RecordsMechanic.count(province, "died", minf(pop.size, pop.size * deaths))
			born += pop.size * births
			for cause: String in causes:
				died[cause] = died.get(cause, 0.0) + pop.size * causes[cause] / 12.0
			died["Outbreaks of disease"] = died.get("Outbreaks of disease", 0.0) + pop.size * province.outbreak_severity
			pop.size = max(0.0, pop.size * (1.0 + births - deaths))
		RecordsMechanic.note_change(state, province.owner, "Births", born)
		for cause: String in died:
			RecordsMechanic.note_change(state, province.owner, CAUSE_NAMES.get(cause, cause), -died[cause])


static func birth_rate(state: GameState, pop: Pop) -> float:
	## Share of the pop born this month.
	var rules: Dictionary = state.rules.births_and_deaths
	var yearly: float = rules.births_yearly * _left_by_reading(state, pop) - rules.births_lost_to_wealth * maxf(0.0, LivingScale.of_pop(state, pop) - rules.births_wealth_from) \
		+ _from_comfort(state, pop) + _from_expectations(state, pop) + FoodMechanic.births_change(state, state.provinces[pop.province])
	return state.classes[pop.pop_class].get("births", 1.0) * yearly * FoodMechanic.births_left(state, pop) * HouseholdMechanic.change(state, pop, "births") * WardshipMechanic.births(state, pop) / 12.0 \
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
	return _all_of(death_causes(state, pop)) / 12.0


static func _all_of(causes: Dictionary) -> float:
	var sum := 0.0
	for cause: String in causes:
		sum += causes[cause]
	return sum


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
	var free := all / WardshipMechanic.births(state, pop)
	var at_home := free / maxf(HouseholdMechanic.change(state, pop, "births"), 0.0001)
	var fed := at_home / maxf(FoodMechanic.births_left(state, pop), 0.0001)
	var hopes := usual * _from_expectations(state, pop)
	var causes := {"Usual births": usual * rules.births_yearly, "Living standard": fed - usual * rules.births_yearly - store - hopes, "Life next to what they expect": hopes, "Food in store": store, "Hunger": at_home - fed, "Women's paid work": free - at_home}
	if all != free:
		causes["Away in service as wards"] = all - free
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


static func tidy_pops(state: GameState, first := 0, last := 1 << 30) -> void:
	## Joins pops of the same kind who do the same work. Never changes the number of people.
	## first and last pick a run of provinces.
	for province: Province in state.provinces.values().slice(first, last):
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
