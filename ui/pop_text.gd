class_name PopText
extends RefCounted
## Sentences about one pop, for the panels that describe pops.


static func title(state: GameState, pop: Pop) -> String:
	return "%d %s %s" % [roundi(pop.size), state.cultures[pop.culture].name, state.classes[pop.pop_class].name.to_lower()]


static func look(state: GameState, pop: Pop) -> String:
	return Genes.drawn(state.gene_slots, pop.genes) + " · " + Genes.described(state.gene_slots, pop.genes)


static func way(state: GameState, pop: Pop) -> String:
	return "%s. %s" % [state.ways.ways[pop.way].name, state.ways.ways[pop.way].description] if WaysMechanic.lives_by_it(state, pop) else ""


static func job(state: GameState, pop: Pop) -> String:
	if pop.governs:
		return "Governor's household"
	if pop.pop_class == ClergyMechanic.CLASS and state.provinces[pop.province].owner != "":
		var held := roundi(ClergyMechanic.filled(state.provinces[pop.province]) * 100.0)
		return "Learned posts" if held >= 95 else "Learned posts for %d%%" % held
	if pop.job != "":
		return state.jobs[pop.job].name + (" (%d%% on roads)" % roundi(pop.crew_share * 100.0) if pop.crew_share >= 0.005 else "")
	if pop.crew_share >= 0.005:
		return "Public works"
	if state.provinces[pop.province].owner == "":
		return "Settling" if pop.settles != "" else "Lives off the land"
	return "Odd jobs" if PopulationMechanic.is_jobless(state, pop) else ""


static func ownership(state: GameState, pop: Pop) -> String:
	if pop.owner == SlaveryMechanic.STATE:
		return "Owned by the state"
	if WardshipMechanic.is_ward(state, pop):
		var owed := WardshipMechanic.owed(state, state.provinces[pop.province], pop)
		return "Ward of the %s, who gives up %d%% of its work" % ["state" if WardshipMechanic.serves_state(state, pop) else "gentry", roundi(owed * 100.0)]
	for other: Pop in state.provinces[pop.province].pops:
		if other.id == pop.owner:
			return "Owned by the %s gentry here" % state.cultures[other.culture].name
	var people := 0.0
	for other in SlaveryMechanic.people_of(state, pop):
		people += other.size
	var text := "Owns %s enslaved people" % Style.number(people) if people > 0.0 else ""
	if pop.debt > 0.0:
		text += ("\n" if text != "" else "") + "Owes %s coins for people it bought" % Style.number(pop.debt * pop.size)
	if pop.months_behind > 0:
		text += ", and is %d months behind" % pop.months_behind
	return text


static func mood(state: GameState, pop: Pop) -> String:
	## Why the pop is as angry as it is, the strongest cause first.
	var owner: String = state.provinces[pop.province].owner
	if owner == "":
		return ""
	var causes := UnrestMechanic.causes(state, PoliticsMechanic.context(state, owner), pop)
	var names := causes.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return absf(causes[a]) > absf(causes[b]))
	var parts: Array[String] = []
	for cause: String in names:
		if absf(causes[cause]) >= 0.05:
			parts.append("%s %+.1f" % [cause, causes[cause]])
	var text := "Militancy %.1f, heading for %.1f: %s" % [pop.militancy, UnrestMechanic.total(causes), ", ".join(parts)]
	if pop.revolt != 0:
		return text + "\nIn revolt"
	var effort := UnrestMechanic.effort(state, pop)
	if effort < 0.995:
		text += "\nThey hold back %d%% of their %s" % [roundi((1.0 - effort) * 100.0), "work" if state.class_works(pop.pop_class) or SlaveryMechanic.is_owned(state, pop) else "taxes"]
	if pop.freedom_fund > 0.0:
		text += "\nSaved %d of the %d coins it costs to free one person" % [roundi(pop.freedom_fund * pop.size), roundi(state.rules.slavery.price_of_freedom)]
	return text
