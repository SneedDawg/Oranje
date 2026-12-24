class_name UnrestMechanic
extends RefCounted
## Militancy is how angry a pop is and consciousness is how clearly it sees a cause and a remedy, both 0 to 10.
## Each month a pop moves a little towards the level its life would give it. See "unrest" in rules.json.

const MOST := 10.0


static func begin(state: GameState) -> void:
	## Everyone starts at the level their life gives them.
	for country: Country in state.countries.values():
		var context := PoliticsMechanic.context(state, country.id)
		for province in country.provinces:
			var town := town_share(state, province)
			var news := _free_land_nearby(state, province)
			for pop in province.pops:
				pop.used_to = pop.living_standard
				pop.militancy = total(causes(state, context, pop))
				pop.consciousness = awareness(state, pop, town, news)


static func run(state: GameState) -> void:
	calm_stateless(state)
	for country: String in state.countries:
		run_country(state, country)


static func calm_stateless(state: GameState) -> void:
	var rules: Dictionary = state.rules.unrest
	for province: Province in state.provinces.values():
		if province.owner == "":
			for pop in province.pops:
				pop.militancy = lerpf(pop.militancy, 0.0, rules.calms_monthly)
				pop.consciousness = lerpf(pop.consciousness, 0.0, rules.forgets_monthly)


static func run_country(state: GameState, id: String) -> void:
	var rules: Dictionary = state.rules.unrest
	var settling: bool = _months_played(state) < rules.settling_months
	var country: Country = state.countries[id]
	var context := PoliticsMechanic.context(state, id)
	for province in country.provinces:
		var town := town_share(state, province)
		var news := _free_land_nearby(state, province)
		for pop in province.pops:
			if settling:
				pop.used_to = pop.living_standard
			var level := total(causes(state, context, pop))
			pop.militancy = lerpf(pop.militancy, level, rules.angers_monthly if level > pop.militancy else rules.calms_monthly)
			var aware := awareness(state, pop, town, news)
			pop.consciousness = lerpf(pop.consciousness, aware, rules.learns_monthly if aware > pop.consciousness else rules.forgets_monthly)
			pop.used_to = lerpf(pop.used_to, pop.living_standard, 1.0 / rules.living_memory_months)
		_food_riot(state, country, province)
		_flight(state, province)


static func _months_played(state: GameState) -> int:
	var start: Dictionary = state.rules.start
	return (state.calendar.year - int(start.year)) * 12 + state.calendar.month - int(start.month)


# --- Why pops are angry or aware ---

static func causes(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## Cause -> points of militancy. Points below 0 calm people. The interface shows the same list.
	var rules: Dictionary = state.rules.unrest
	var country: Country = context.country
	var result := {"Everyday complaints": rules.everyday}
	if pop.living_standard < rules.poor_below:
		result["Poverty"] = (rules.poor_below - pop.living_standard) * rules.poverty
	elif pop.living_standard > 1.0:
		result["Good living"] = -minf((pop.living_standard - 1.0) * rules.good_living, rules.good_living_most)
	if pop.food < 0.99:
		result["Hunger"] = (1.0 - pop.food) * rules.hunger
	var fall := 1.0 - pop.living_standard / maxf(pop.used_to, 0.01)
	if fall > 0.05:
		result["Life is getting worse"] = fall * rules.falling
	if SlaveryMechanic.is_owned(state, pop):
		var law: Dictionary = state.laws.slavery[country.slavery_law]
		result["Held as property"] = law.get("anger", 0.0) + pop.consciousness * rules.aware_of_bondage
		var deadly: float = state.jobs[pop.job].get("wears_out", 0.0) * law.get("deadly_work", 1.0) if pop.job != "" else 0.0
		if deadly > 0.0:
			result["Deadly work"] = deadly * rules.deadly_work
		return result
	if not context.has("war"):
		context.war = {} if state.wars.is_empty() else WarMechanic.anger(state, country.id)
	result.merge(context.war)
	var taxes: float = tax_points(state, country.tax_on(pop.pop_class))
	if taxes > 0.0:
		taxes *= state.provinces[pop.province].control   ## Where control is weak, less is collected.
	result["Taxes"] = taxes
	var lost := TreatyMechanic.grievance(state, state.provinces[pop.province], pop)
	if lost > 0.0:
		result["Lost land"] = lost
	var gap: int = CasteMechanic.TOP_RANK - context.rank[pop.culture]
	if gap > 0:
		result["Ranked lower by law"] = gap * rules.rank_gap
	result.merge(_law_points(state, context, pop))
	if not context.has("land"):
		context.land = OwnersMechanic.too_much(state, country)
	result.merge(OwnersMechanic.militancy(state, country, pop, context.land))
	if not country.answers.is_empty():
		result.merge(MomentMechanic.militancy(state, context, pop))
	return result


static func tax_points(state: GameState, rate: float) -> float:
	## Militancy from a tax on one's own estate.
	var rules: Dictionary = state.rules.unrest
	var over: float = (rate - state.estate_rules.rules.tax_neutral) * 100.0
	return maxf(-rules.tax_calms_most, rules.tax + over * (rules.tax_above if over > 0.0 else rules.tax_below))


static func _law_points(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## Pops in the same groups see the laws alike, so this is worked out once for each combination.
	var key := PoliticsMechanic.kind_of(context, pop)
	if not context.law_points.has(key):
		var points := {}
		for kind: String in state.laws.menu:
			if state.laws.menu[kind].get("calm", false) or not PoliticsMechanic.matters(state, context.country, kind):
				continue
			var view := PoliticsMechanic.view(state, context, kind, pop, PoliticsMechanic.current(state, context.country, kind))
			if absf(view) > 0.05:
				points["%s law" % state.laws.menu[kind].name] = -view * state.rules.unrest.law
		context.law_points[key] = points
	return context.law_points[key]


static func total(points: Dictionary) -> float:
	var sum := 0.0
	for cause: String in points:
		sum += points[cause]
	return clampf(sum, 0.0, MOST)


static func awareness(state: GameState, pop: Pop, town: float, free_land_nearby: bool) -> float:
	## The consciousness a pop would settle at.
	var rules: Dictionary = state.rules.unrest
	var level: float = state.classes[pop.pop_class].get("awareness", 1.0) + town * rules.town_awareness
	if pop.veteran:
		level += rules.veteran_awareness
	if free_land_nearby and SlaveryMechanic.is_owned(state, pop):
		level += rules.free_land_awareness
	return clampf(level, 0.0, MOST)


static func town_share(state: GameState, province: Province) -> float:
	## Share of a province in trade, crafts and workshops.
	var town := 0.0
	var people := 0.0
	for pop in province.pops:
		people += pop.size
		if pop.pop_class in ["artisans", "merchants"] or (pop.job != "" and state.jobs[pop.job].building == "works"):
			town += pop.size
	return town / maxf(people, 1.0)


static func _free_land_nearby(state: GameState, province: Province) -> bool:
	for neighbour in province.neighbours:
		var owner: String = state.provinces[neighbour].owner
		if owner != "" and owner != province.owner and not SlaveryMechanic.is_allowed(state, owner):
			return true
	return false


static func stir(pop: Pop, militancy: float, consciousness := 0.0) -> void:
	## A single event that angers, calms or wakes a pop.
	pop.militancy = clampf(pop.militancy + militancy, 0.0, MOST)
	pop.consciousness = clampf(pop.consciousness + consciousness, 0.0, MOST)


static func spread_news(state: GameState, province: Province, enslaved: bool) -> void:
	## Word of a rising makes others in the same position think, here and next door.
	var rules: Dictionary = state.rules.unrest
	var places: Array[Province] = [province]
	for neighbour in province.neighbours:
		places.append(state.provinces[neighbour])
	for place in places:
		for pop in place.pops:
			if SlaveryMechanic.is_owned(state, pop) == enslaved:
				stir(pop, 0.0, rules.news_here if place == province else rules.news_next_door)


# --- What angry pops do ---

static func effort(state: GameState, pop: Pop) -> float:
	## Share of its normal work an angry pop still does, and of its taxes that angry gentry and merchants still pay.
	if pop.revolt != 0:
		return 0.0
	var rules: Dictionary = state.rules.unrest
	var owner: String = state.provinces[pop.province].owner
	var estate_effect: float = state.countries[owner].effect("work_" + pop.pop_class) if owner != "" else 1.0
	if pop.militancy <= rules.slow_work_above:
		return estate_effect
	return estate_effect * (1.0 - rules.slow_work_most * (pop.militancy - rules.slow_work_above) / (MOST - rules.slow_work_above))


static func restraint(state: GameState, province: Province, people: float) -> float:
	## Soldiers make open action less likely: 1 with none, falling towards 0 as they outnumber the people.
	var soldiers := 0.0
	for unit in state.units_in(province.id):
		if not unit.at_sea and unit.country == province.owner:
			soldiers += unit.pop.size
	return 1.0 / (1.0 + state.rules.unrest.soldiers_deter * soldiers / maxf(people, 1.0))


static func _food_riot(state: GameState, country: Country, province: Province) -> void:
	## Hungry, angry people take food from the stores without paying.
	var rules: Dictionary = state.rules.unrest
	var rioters: Array[Pop] = []
	var people := 0.0
	var missing := 0.0
	for pop in province.pops:
		if pop.food < rules.riot_when_food_below and pop.militancy > rules.riot_above and pop.revolt == 0 and not SlaveryMechanic.is_owned(state, pop):
			rioters.append(pop)
			people += pop.size
			missing += (1.0 - pop.food) * pop.size
	if rioters.is_empty() or state.rng.randf() > rules.riot_chance_monthly * restraint(state, province, people):
		return
	var share := country.market.take("grain", missing) / missing
	for pop in rioters:
		pop.food += (1.0 - pop.food) * share
		stir(pop, -rules.riot_relief)
	state.log_event(country.id, "Food riot in %s. %d hungry people broke open the grain stores." % [province.name, roundi(people)], "trouble", province.id)


static func _flight(state: GameState, province: Province) -> void:
	## Enslaved people slip away in small groups to land where nobody can own them.
	var rules: Dictionary = state.rules.unrest
	var refuge: Province = null
	var looked := false
	var fled := 0.0
	for pop: Pop in province.pops.duplicate():
		if pop.militancy <= rules.flight_above or pop.revolt != 0 or not SlaveryMechanic.is_owned(state, pop):
			continue
		var yearly: float = rules.flight_yearly * (state.countries[province.owner].effect("flight") if province.owner != "" else 1.0) * (pop.militancy - rules.flight_above) / (MOST - rules.flight_above)
		var group := minf(rules.flight_group, pop.size)
		if state.rng.randf() >= pop.size / group * yearly / 12.0 * restraint(state, province, province.population()):
			continue
		if not looked:
			looked = true
			refuge = find_refuge(state, province)
		if refuge == null:
			return
		escape(state, pop, group, province, refuge)
		fled += group
	if fled > 0.0:
		state.log_event(province.owner, "%d enslaved people escaped from %s to %s." % [roundi(fled), province.name, refuge.name], "trouble", province.id)


static func escape(state: GameState, pop: Pop, people: float, from: Province, to: Province) -> void:
	if people < pop.size:
		var group := state.add_pop(pop.culture, pop.genes, pop.pop_class, from.id, 0.0)
		pop.split_off(people, group)
		pop = group
	MigrationMechanic.move(state, pop, from, to)   ## Reaching free ground makes them free.


static func find_refuge(state: GameState, from: Province) -> Province:
	## The nearest land without a state or in a country that forbids slavery, a few provinces away at most.
	var seen := {from.id: true}
	var edge: Array[String] = [from.id]
	for step in int(state.rules.unrest.flight_reach):
		var next: Array[String] = []
		var found: Array[Province] = []
		for here in edge:
			for neighbour in state.provinces[here].neighbours:
				if seen.has(neighbour):
					continue
				seen[neighbour] = true
				next.append(neighbour)
				if not SlaveryMechanic.is_allowed(state, state.provinces[neighbour].owner):
					found.append(state.provinces[neighbour])
		if not found.is_empty():
			return found[state.rng.randi() % found.size()]
		edge = next
	return null
