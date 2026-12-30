class_name AssimilationMechanic
extends RefCounted
## Part of a pop may adopt the culture that surrounds it. It mostly notices its own class, so
## foreign gentry can live among native farmers for generations without changing.
## Its customs change and its body does not. Pops of distant ancestry are hardly ever taken in.


static func run(state: GameState, first := 0, last := 1 << 30) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	for province: Province in state.provinces.values().slice(first, last):
		for pop in province.pops:
			pop.months_here += 1
		var everyone := state.everyone_in(province)
		var people := count_people(everyone)
		if people.size() < 2:
			continue
		var changes := {}
		var faiths := {}
		var ease := {}   ## [people, faith, the people they would join] -> how easily. See BondsMechanic.joins.
		var noticed := {}   ## Class -> what it notices here. The same for everyone in the class.
		for pop in everyone:
			if not noticed.has(pop.pop_class):
				noticed[pop.pop_class] = pulls_on(state, pop.pop_class, people)
			if noticed[pop.pop_class].pulls[pop.culture] >= noticed[pop.pop_class].most:
				continue   ## Its own people are the strongest here.
			var pull := strongest_pull(state, pop, noticed[pop.pop_class])
			if pull.culture == "":
				continue
			var key := [pop.culture, pop.faith, pull.culture]
			if not ease.has(key):
				if faiths.is_empty():
					faiths = BondsMechanic.faiths_of(everyone)
				ease[key] = BondsMechanic.joins(state, province, pop, pull.culture, people, faiths)
			var going := Portions.how_many(state, pop, monthly_chance(state, pop, pull.lead, pull.closeness) * ease[key])
			if going > 0.0:
				changes[pop] = [pull.culture, going]
		for whole: Pop in changes:
			var pop := Portions.take(state, whole, changes[whole][1])
			pop.culture = changes[whole][0]
			pop.ancestry = Ancestry.of_culture(state, pop.culture).duplicate()
			pop.genes = Genes.with_customs_of(state, pop.genes, state.cultures[pop.culture].genes)


static func count_people(pops: Array[Pop]) -> Dictionary:
	## culture -> class -> people
	var people := {}
	for pop in pops:
		var classes: Dictionary = people.get_or_add(pop.culture, {})
		classes[pop.pop_class] = classes.get(pop.pop_class, 0.0) + pop.size
	return people


static func pulls_on(state: GameState, pop_class: String, people: Dictionary) -> Dictionary:
	## How strongly each culture here draws a class: {pulls, near, total}.
	var pulls := {}
	var near := {}
	var total := 0.0
	for culture: String in people:
		var pull := 0.0
		var close := 0.0
		for other: String in people[culture]:
			var contact := ContactMechanic.between(state, pop_class, other)
			var weight: float = people[culture][other] * contact[0]
			pull += weight
			close += weight * contact[1]
		pulls[culture] = pull
		near[culture] = close / max(pull, 0.001)
		total += pull
	return {"pulls": pulls, "near": near, "total": total, "most": pulls.values().max()}


static func strongest_pull(state: GameState, pop: Pop, noticed: Dictionary) -> Dictionary:
	## Returns {culture, lead, closeness}. Closeness counts class, ancestry and law.
	## The culture is empty when the pop's own is the strongest.
	var pulls: Dictionary = noticed.pulls
	var best := pop.culture
	for culture: String in pulls:
		if pulls[culture] > pulls[best] and not is_mixed(state, culture):
			best = culture
	if best == pop.culture:
		return {"culture": "", "lead": 0.0, "closeness": 0.0}
	return {"culture": best, "lead": (pulls[best] - pulls[pop.culture]) / noticed.total,
		"closeness": noticed.near[best] * CasteMechanic.acceptance(state, state.provinces[pop.province].owner, pop, best)}


static func is_mixed(state: GameState, culture: String) -> bool:
	## Mixed families that are not yet a people of their own. Nobody assimilates into them.
	return state.cultures[culture].get("mixed", false)


static func monthly_chance(state: GameState, pop: Pop, lead: float, closeness: float) -> float:
	var comfort := clampf(pop.living_standard, 0.5, 1.5)
	return state.rules.assimilation.chance_yearly / 12.0 * lead * closeness * comfort \
		* ContactMechanic.pace(state, pop) * roots(state, pop) * HouseholdMechanic.change(state, pop, "customs")


static func roots(state: GameState, pop: Pop) -> float:
	## Recent arrivals change faster than communities that have been here for generations.
	var rules: Dictionary = state.rules.assimilation
	return lerpf(rules.newcomer_effect, rules.rooted_effect, minf(1.0, pop.months_here / (rules.years_to_root * 12.0)))
