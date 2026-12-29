class_name SympathyMechanic
extends RefCounted
## Who is on the side of a revolt without having joined it. A people or a faith backs its own, an estate backs its own
## rebellion, and for everything else those back it who feel the same grievance. Revolts spread to the places where many
## do, and the people there do not stand in the way of a rebel army. The numbers are under "sympathy" in revolts.json.


static func backs(state: GameState, context: Dictionary, revolt: Revolt, pop: Pop) -> bool:
	## However calm they are. context: PoliticsMechanic.context of the state they rise against.
	if SlaveryMechanic.is_owned(state, pop) != (revolt.kind == "slave"):
		return false
	if revolt.kind == "slave":
		return true
	if revolt.demand.get("asks", "") == "primary":
		return pop.culture == revolt.demand.culture
	if revolt.demand.get("asks", "") == "leave" and revolt.kind != "national":   ## Everyone the state has forgotten.
		return NationMechanic.is_neglected(state, state.provinces[pop.province])
	if not revolt.classes.is_empty():
		return pop.pop_class in revolt.classes
	match revolt.kind:
		"national":
			return pop.culture == revolt.culture
		"religious":
			return pop.faith == revolt.faith
		"land":
			if not pop.pop_class in ["farmers", "labourers", "tribesmen"]:
				return false
	var parts := UnrestMechanic.by_kind(state, context, UnrestMechanic.causes(state, context, pop))
	return parts.get(revolt.kind, 0.0) >= state.revolt_rules.sympathy.grievance


static func share_of(state: GameState, context: Dictionary, revolt: Revolt, province: Province) -> float:
	## Share of the free people there who back it.
	var backers := 0.0
	var people := 0.0
	for pop in province.pops:
		if not SlaveryMechanic.is_owned(state, pop):
			people += pop.size
			backers += pop.size if backs(state, context, revolt, pop) else 0.0
	return backers / maxf(people, 1.0)


static func area(state: GameState, country: Country, party: Dictionary) -> Dictionary:
	## The provinces that support this revolt and connect to it, with those it holds: province -> share who back it.
	var context := PoliticsMechanic.context(state, country.id)
	var result := {}
	var open: Array[Province] = []
	for province: Province in party.provinces:
		result[province.id] = share_of(state, context, party.lead, province)
		open.append(province)
	while not open.is_empty():
		for id in open.pop_back().neighbours:
			var next: Province = state.provinces[id]
			if result.has(id) or next.owner != country.id or next.population() <= 0.0:
				continue
			var share := share_of(state, context, party.lead, next)
			if share >= state.revolt_rules.sympathy.least:
				result[id] = share
				open.append(next)
	return result


static func share_of_area(state: GameState, country: Country, party: Dictionary) -> float:
	## Share of the people of that area who live in the provinces they hold.
	var held := 0.0
	var all := 0.0
	for id: String in area(state, country, party):
		var people: float = state.provinces[id].population()
		all += people
		held += people if state.provinces[id] in party.provinces else 0.0
	return held / maxf(all, 1.0)


static func calling(state: GameState, context: Dictionary, province: Province) -> Dictionary:
	## The revolt next door that the people here back most, if enough of them are angry enough to join: {revolt, share}, or empty.
	var best := {}
	for id in province.neighbours:
		if not RebellionMechanic.is_held(state, id) or state.revolts[id].country != province.owner:
			continue
		var revolt: Revolt = state.revolts[id]
		var share := share_of(state, context, revolt, province)
		if share >= maxf(state.revolt_rules.sympathy.least, best.get("share", 0.0) + 0.001) and RevoltMechanic.people_in(RevoltMechanic._would_join(state, province, revolt)) >= state.rules.revolts.min_people:
			best = {"revolt": revolt, "share": share}
	return best


static func text(state: GameState, country: Country, party: Dictionary) -> String:
	## Where else the revolt has support, the strongest first.
	var shares := area(state, country, party)
	for province: Province in party.provinces:
		shares.erase(province.id)
	if shares.is_empty():
		return "No connected province supports them."
	var places := shares.keys()
	places.sort_custom(func(a: String, b: String) -> bool: return shares[a] > shares[b] if shares[a] != shares[b] else a < b)
	var names := places.slice(0, 4).map(func(id: String) -> String: return "%s %d%%" % [state.provinces[id].name, roundi(shares[id] * 100.0)])
	return "Support in connected provinces: %s%s." % [", ".join(names), " and %d more" % (places.size() - 4) if places.size() > 4 else ""]
