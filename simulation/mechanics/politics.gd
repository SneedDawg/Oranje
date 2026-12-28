class_name PoliticsMechanic
extends RefCounted
## What each group thinks of the laws, how it takes a change, and petitions.
## Where there is an assembly, laws change by its vote and petitions are not needed. See AssemblyMechanic.


static func context(state: GameState, country: String) -> Dictionary:
	## Facts about a country that views depend on, gathered once so that each pop is quick to ask.
	var enslaved := {}
	var owners := {}
	var first := {}
	var rank := {}
	for province in state.provinces_of(country):
		for pop in province.pops:
			if pop.owner != 0:
				enslaved[pop.culture] = true
				owners[pop.owner] = true
			if not first.has(pop.culture):
				first[pop.culture] = CasteMechanic.is_first_or_kin(state, country, pop.culture)
				rank[pop.culture] = CasteMechanic.rank(state, country, pop.culture)
	return {"state": state, "country": state.countries[country], "enslaved": enslaved, "owners": owners, "first": first, "rank": rank, "law_points": {}, "kinds": {}}


static func current(state: GameState, country: Country, kind: String) -> String:
	return country.get(state.laws.menu[kind].field)


static func settings(state: GameState, kind: String) -> Array:
	## Every setting of a law, in the order of the file, from one end of the scale to the other.
	return state.laws[kind].keys()


static func kept_law(state: GameState, country: Country, kind: String) -> String:
	## The setting its society holds to by custom, or empty where this law can change.
	return state.laws.societies.get(country.society, {}).get("keeps", {}).get(kind, "")


static func problem_with_law(state: GameState, country: Country, kind: String, law: String) -> String:
	## Why this country cannot have this setting, however it is changed.
	var kept := kept_law(state, country, kind)
	if kept != "" and law != kept:
		return state.laws.societies[country.society].why
	if kept == "" and state.laws[kind][law].get("by_custom", false):
		return "Only a society that lives by custom has this law."
	if kind == "slave_owners" and law == "gentry" and country.slave_owners_law != law and StateSlaveryMechanic.months_barred(state, country) > 0:
		return "The state took people without paying. It cannot sell them back for another %d months." % StateSlaveryMechanic.months_barred(state, country)
	var institution: String = state.laws[kind][law].get("needs_institution", "")
	if institution != "" and not country.embraced.has(institution) and current(state, country, kind) != law:
		return "Your state must first embrace %s. See the Learning tab." % InstitutionMechanic.about(state, institution).name.to_lower()
	return ""


static func is_by_order(state: GameState, kind: String) -> bool:
	## A law the government changes by itself, without the assembly, petitions or demands.
	return state.laws.menu[kind].get("by_order", false)


static func choices(state: GameState, country: Country, kind: String) -> Array:
	## The settings this country could have, with the law now, in the order of the file.
	var now := current(state, country, kind)
	return settings(state, kind).filter(func(law: String) -> bool: return law == now or problem_with_law(state, country, kind, law) == "")


static func hold_to_custom(state: GameState, country: Country) -> void:
	## Quietly gives a country the laws its society keeps, as for games saved before there were any.
	for kind: String in state.laws.menu:
		var kept := kept_law(state, country, kind)
		if kept == "" or current(state, country, kind) == kept:
			continue
		country.set(state.laws.menu[kind].field, kept)
		for id: String in country.estates:
			for privilege: String in country.estates[id].privileges.keys():
				if kind == "land" and state.estate_rules.estates[id].privileges[privilege].has("law"):
					country.estates[id].privileges.erase(privilege)


static func next_settings(state: GameState, country: Country, kind: String) -> Array:
	## The settings one step away from the law now, for those who ask for a change.
	if is_by_order(state, kind):
		return []
	var scale := choices(state, country, kind)
	var now := current(state, country, kind)
	if state.laws.menu[kind].get("no_scale", false):
		return scale.filter(func(law: String) -> bool: return law != now)
	var at := scale.find(now)
	return scale.filter(func(law: String) -> bool: return absi(scale.find(law) - at) == 1)


static func matters(state: GameState, country: Country, kind: String) -> bool:
	## A law on bringing people in means nothing where nobody may be held, nor one on meetings without an assembly.
	## With free worship and hardly anyone of another faith, there is nothing for a law on faith to do.
	if kind == "faith" and country.faith_law == "free" and not FaithMechanic.has_others(country):
		return false
	if state.laws.menu[kind].get("needs_assembly", false) and not AssemblyMechanic.exists(country):
		return false
	if state.laws.menu[kind].has("needs_institution") and not InstitutionMechanic.knows(state, country, state.laws.menu[kind].needs_institution):
		return false
	return not state.laws.menu[kind].get("needs_slavery", false) or SlaveryMechanic.is_allowed(state, country.id)


# --- Views ---

static func groups_of(context: Dictionary, pop: Pop) -> Array[String]:
	## The groups in the "views" of laws.json that this pop belongs to.
	if pop.owner != 0:
		return ["enslaved"]
	var groups: Array[String] = ["owners" if context.owners.has(pop.id) else pop.pop_class]
	if pop.pop_class == ClerisyMechanic.CLASS:
		var side: String = context.get("clerisy_side", "")
		if not context.has("clerisy_side"):
			side = ClerisyMechanic.side(context.state, context.country)
			context.clerisy_side = side
		if side != "":
			groups.append(side)
	groups.append("first_people" if context.first.get(pop.culture, true) else "others")
	groups.append("state_faith" if pop.faith == context.country.faith else "other_faith")
	if context.enslaved.has(pop.culture):
		groups.append("kin_of_enslaved")
	if pop.way != "" and WaysMechanic.lives_by_it(context.state, pop):
		groups.append(pop.way)
	return groups


static func kind_of(context: Dictionary, pop: Pop) -> String:
	## groups_of in one word. Pops of one kind see every law alike.
	var kinds: Dictionary = context.kinds
	var cached: Variant = kinds.get(pop.id)
	if cached != null:
		return cached
	if pop.owner != 0:
		kinds[pop.id] = "enslaved"
		return "enslaved"
	var key: String = "owners" if context.owners.has(pop.id) else pop.pop_class
	if pop.pop_class == ClerisyMechanic.CLASS:
		var side: String = context.get("clerisy_side", "")
		if not context.has("clerisy_side"):
			side = ClerisyMechanic.side(context.state, context.country)
			context.clerisy_side = side
		if side != "":
			key += "+" + side
	key += "+first_people" if context.first.get(pop.culture, true) else "+others"
	key += "+state_faith" if pop.faith == context.country.faith else "+other_faith"
	if context.enslaved.has(pop.culture):
		key += "+kin_of_enslaved"
	if pop.way != "" and WaysMechanic.lives_by_it(context.state, pop):
		key += "+" + pop.way
	kinds[pop.id] = key
	return key


static func view(state: GameState, context: Dictionary, kind: String, pop: Pop, law: String) -> float:
	## From -1, hates this setting, to 1, wants it.
	var views: Dictionary = state.laws.views.get(kind, {})
	var sum := 0.0
	for group in groups_of(context, pop):
		sum += views.get(group, {}).get(law, 0.0)
	if pop.owner == 0 and context.country.beliefs.get(kind, "") == law:
		sum += state.rules.laws.belief
	return clampf(sum, -1.0, 1.0)


static func weight(pop: Pop) -> float:
	## How much a pop counts: its numbers, wealth and consciousness.
	return pop.size * maxf(pop.usual_income, 0.1) * (1.0 + pop.consciousness) / 10.0


static func sides(state: GameState, country: String, kind: String, law: String) -> Dictionary:
	## Who gains and who loses from changing to this setting: {for, against} as shares of all weight,
	## and {supporters, opponents}: group name -> weight.
	var facts := context(state, country)
	var now := current(state, facts.country, kind)
	var result := {"for": 0.0, "against": 0.0, "supporters": {}, "opponents": {}}
	var all := 0.0
	for province in state.provinces_of(country):
		for pop in province.pops:
			var counts := weight(pop)
			all += counts
			var change := view(state, facts, kind, pop, law) - view(state, facts, kind, pop, now)
			if absf(change) < state.rules.laws.indifferent_below:
				continue
			var side := "supporters" if change > 0.0 else "opponents"
			var total := "for" if change > 0.0 else "against"
			var group := group_name(state, facts, pop)
			result[side][group] = result[side].get(group, 0.0) + counts
			result[total] += counts
	result["for"] /= maxf(all, 0.001)
	result["against"] /= maxf(all, 0.001)
	return result


static func group_name(state: GameState, facts: Dictionary, pop: Pop) -> String:
	if pop.owner != 0:
		return "enslaved people"
	if facts.owners.has(pop.id):
		return "gentry who own people"
	var name: String = state.classes[pop.pop_class].name.to_lower()
	if facts.enslaved.has(pop.culture):
		return "free %s" % state.cultures[pop.culture].name
	return name if facts.first.get(pop.culture, true) else "%s %s" % [state.cultures[pop.culture].name, name]


# --- Changing a law ---

static func react(state: GameState, facts: Dictionary, before: Dictionary, compensated: bool) -> void:
	## Calms those who wanted the change and angers those who did not. "before" is what each pop felt, from feelings().
	var rules: Dictionary = state.rules.laws
	for pop: Pop in before.views:
		var change: float = before.views[pop] * rules.swing
		if change < 0.0 and compensated and facts.owners.has(pop.id):
			change *= 1.0 - rules.compensation_calms
		UnrestMechanic.stir(pop, -change)


static func feelings(state: GameState, facts: Dictionary, kind: String, law: String) -> Dictionary:
	## Pop -> how much better or worse this setting is for it than the law now.
	var now := current(state, facts.country, kind)
	var views := {}
	for province: Province in facts.country.provinces:
		for pop in province.pops:
			views[pop] = view(state, facts, kind, pop, law) - view(state, facts, kind, pop, now)
	return {"views": views}


# --- Petitions ---

static func run(state: GameState) -> void:
	for country: Country in state.countries.values():
		if country.provinces.is_empty():
			continue
		if not country.petition.is_empty():
			if months(state) >= country.petition.until:
				Commands.answer_petition(state, country.id, false)
		elif not AssemblyMechanic.exists(country) and state.rng.randf() < state.rules.petitions.chance_yearly / 12.0:
			_write_petition(state, country)


static func months(state: GameState) -> int:
	return state.calendar.year * 12 + state.calendar.month


static func _write_petition(state: GameState, country: Country) -> void:
	## People who see a remedy ask for it. The demand with the most weight behind it is sent.
	var rules: Dictionary = state.rules.petitions
	var facts := context(state, country.id)
	var demands: Array[Dictionary] = []
	for kind: String in state.laws.menu:
		if not matters(state, country, kind):
			continue
		for law: String in next_settings(state, country, kind):
			demands.append({"asks": "law", "kind": kind, "law": law})
	for estate: String in country.estates:
		var cut := tax_cut(state, country, estate)
		if not cut.is_empty():
			demands.append(cut)
	if not country.granary_open:
		demands.append({"asks": "granary"})
	if FoodMechanic.aid_is_wanted(state, country):
		demands.append({"asks": "subsidy", "level": "relief"})
	var best := {}
	var most := 0.0
	var all := 0.0
	for province in country.provinces:
		for pop in province.pops:
			all += weight(pop)
	for demand in demands:
		if months(state) < country.refused.get(demand_key(demand), -INF) + rules.years_before_asking_again * 12.0:
			continue
		var wanted := 0.0
		var people := 0.0
		var groups := {}
		var senders := {}   ## Estate -> weight.
		for pop in backers(state, facts, demand):
			wanted += weight(pop) * (0.5 + pop.militancy / 5.0)
			people += pop.size
			var group := group_name(state, facts, pop)
			groups[group] = groups.get(group, 0.0) + pop.size
			if country.estates.has(pop.pop_class):
				senders[pop.pop_class] = senders.get(pop.pop_class, 0.0) + weight(pop)
		if wanted > most and wanted >= all * rules.min_share:
			most = wanted
			best = demand
			best.people = people
			best.groups = _largest(groups, 3)
			best.sender = "" if senders.is_empty() else _largest(senders, 1)[0]
			if best.sender != "":
				best.leader = country.estates[best.sender].leader.name
	if best.is_empty():
		return
	best.until = months(state) + int(rules.months_to_answer)
	country.petition = best
	state.log_event(country.id, "Petition: %s" % petition_text(state, best), "petition")


static func demand_key(demand: Dictionary) -> String:
	return "%s %s %s" % [demand.asks, demand.get("kind", demand.get("estate", demand.get("culture", ""))), demand.get("law", demand.get("level", demand.get("privilege", "")))]


static func _largest(groups: Dictionary, count: int) -> Array:
	var names := groups.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return groups[a] > groups[b])
	return names.slice(0, count)


static func petition_text(state: GameState, petition: Dictionary) -> String:
	var wants := EstateDeals.demand_text(state, petition)
	if petition.get("ultimatum", false):
		return "%s, who leads the %s, demands %s. If refused: %s" % [petition.leader, EstateMechanic.name_of(state, petition.sender), wants,
			EstateDeals.threat_text(state, petition.sender)]
	if petition.get("sender", "") != "":
		return "%s of the %s asks for %s, in the name of %s people. Most of them are %s." % [petition.leader, EstateMechanic.name_of(state, petition.sender), wants,
			roundi(petition.people), Chronicle.join_words(petition.groups)]
	return "%s people ask for %s. Most of them are %s." % [roundi(petition.people), wants, Chronicle.join_words(petition.groups)]


static func backers(state: GameState, facts: Dictionary, demand: Dictionary) -> Array[Pop]:
	var rules: Dictionary = state.rules.petitions
	var result: Array[Pop] = []
	for province: Province in facts.country.provinces:
		for pop in province.pops:
			if pop.consciousness < rules.consciousness or pop.militancy < rules.militancy or pop.revolt != 0:
				continue
			var wants := false
			match demand.asks:
				"tariff":
					wants = pop.pop_class == demand.sender
				"law":
					wants = view(state, facts, demand.kind, pop, demand.law) - view(state, facts, demand.kind, pop, current(state, facts.country, demand.kind)) >= rules.law_must_be_better_by
				"taxes":
					wants = pop.pop_class == demand.estate and UnrestMechanic.tax_points(state, facts.country.tax_on(demand.estate)) >= rules.taxes_hurt_at and pop.living_standard < 1.0
				"granary":
					wants = pop.owner == 0 and pop.food < 0.95
				"subsidy":
					wants = pop.owner == 0 and pop.pop_class in state.food_rules.subsidies[demand.level].classes and pop.living_standard < 1.0
			if wants:
				result.append(pop)
	return result


static func tax_cut(state: GameState, country: Country, estate: String) -> Dictionary:
	## The demand for a lower tax on one estate, or empty if it pays the least already.
	var rules: Dictionary = state.estate_rules.rules
	var rate := country.tax_on(estate)
	if rate <= rules.tax_least + 0.001:
		return {}
	return {"asks": "taxes", "estate": estate, "from": rate, "rate": snappedf(maxf(rules.tax_least, rate - rules.tax_cut_asked), 0.01)}


static func grant(state: GameState, country: Country, demand: Dictionary, by_force := false) -> String:
	## Does what a petition or a rising asked for.
	match demand.asks:
		"law":
			if by_force:
				return Commands.decree_law(state, country.id, demand.kind, demand.law)
			return Commands.change_law(state, country.id, demand.kind, demand.law)
		"taxes":
			return Commands.set_tax(state, country.id, demand.estate, minf(demand.rate, country.tax_on(demand.estate)))
		"tariff":
			return Commands.set_tariff(state, country.id, demand.level)
		"granary":
			return Commands.set_granary(state, country.id, true)
		"subsidy":
			return Commands.set_food_subsidy(state, country.id, demand.level)
		"privilege":
			if not AssemblyMechanic.is_settled(state, country, demand):
				EstateDeals.grant_privilege(state, country, demand.estate, demand.privilege)
		"end_privilege":
			if not AssemblyMechanic.is_settled(state, country, demand):
				EstateDeals.end_privilege(state, country, demand.estate, demand.privilege)
		"primary":   ## Only rebels ask for this. What becomes of the old people is still to be decided.
			EventMechanic.fire(state, country, "rebels_lead", demand.culture, demand.province)
	return ""
