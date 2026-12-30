class_name EffectMechanic
extends RefCounted
## What the answers to events and the decisions do. Both use the same effects, described in events.json.
## Effects at once are carried out by apply(). Lasting ones are looked up each time from Country.answers, so that
## changes to the data files also reach saved games. To add one, write it in apply() or active(), in lines(),
## and in DataShapes.EFFECTS.

const WORDS := ["who", "custom", "place", "people", "share", "faith", "before", "after", "damage", "country", "primary", "nation", "left", "river", "debt", "good", "coins"]   ## What fill() can fill in.


static func of(state: GameState, record: Dictionary) -> Array:
	## The effects behind a record in Country.answers. A decision has no answer to choose.
	if record.source == "decisions":
		return state.decisions[record.id].effects
	return state.events.events[record.id].answers[record.answer].effects


static func apply(state: GameState, country: Country, scope: Dictionary, effects: Array) -> void:
	for effect: Dictionary in effects:
		match effect.type:
			"estates":
				for id: String in effect.estates:
					if country.estates.has(id):
						EstateMechanic.remember(state, country.estates[id], effect.why, effect.points)
			"leave":
				leave(state, country, scope, effect.share, effect.to == "abroad")
			"price":
				var price := cost_of(state, country, scope, effects)
				var label: String = "Ending an old custom" if scope.who.has("custom") else "Payment to the %s" % state.cultures[scope.culture].name
				country.note_money(label, -minf(price, maxf(country.treasury, 0.0)))
			"primary", "standing":
				if effect.get("by_force", false) or not AssemblyMechanic.exists(country):
					if effect.type == "primary":
						StandingMechanic.make_primary(state, country, scope.who.culture, effect.get("old", ""))
					else:
						StandingMechanic.set_exception(state, country, scope.who.culture, next_standing(state, country, scope.who.culture, int(effect.steps)))
				else:
					Commands.bring_issue(state, country.id, _issue(state, country, scope, effect))
			"faith":
				FaithMechanic.change_state_faith(state, country, FaithMechanic.rival(country).get("faith", country.faith))
			"charter":
				CharterMechanic.grant(state, country, scope.who.culture, CharterMechanic.propose(state, country, scope.who.culture, int(effect.get("rights_less", 0))))
			"end_charter":
				CharterMechanic.break_it(state, country, scope.who.culture)
			"stills":
				IntoxicantMechanic.stop_stills(state, country)
			"calm_enslaved":
				for province in country.provinces:
					for pop in province.pops:
						if SlaveryMechanic.is_owned(state, pop) and pop.revolt == 0:
							pop.militancy = state.revolt_rules.slave.calms_to
			"end_custom":
				CustomMechanic.end(state, country, scope.who.custom, effect.points)
			"proclaim":
				NationMechanic.proclaim(state, country, scope.who.culture)
			"unite":
				if effect.answer == "yes":
					NationMechanic.unite(state, scope.nation, country.id)
				else:
					DiplomacyMechanic.remember(state, scope.nation, country.id, "Refused to become one nation", effect.standing)
			"guide":
				if effect.side == "new":
					NationMechanic.guide(state, scope.nation)
			"debt":
				DebtMechanic.settle(state, country, effect.answer)
			"town":
				if effect.close:
					HealthMechanic.close(state.provinces[scope.province])
			"trade":
				TradePolicyMechanic.answer(state, country, scope, effect.answer)
			"water":
				WaterMechanic.choose(state, country, scope.river, effect.first)
			"hunting":
				TribeMechanic.answer(state, country, state.provinces[scope.province], effect.answer)
			"quarrel":
				var outside: Province = state.provinces[scope.province]
				if SettlingMechanic.settlers_from(outside, country.id) > 0.0:   ## They may have left while the choice waited.
					SettlingMechanic.settle_quarrel(state, country, outside, effect.answer)


static func problem_with(state: GameState, country: Country, scope: Dictionary, effects: Array) -> String:
	if cost_of(state, country, scope, effects) > country.treasury:
		return "You need %d coins." % ceili(cost_of(state, country, scope, effects))
	for effect: Dictionary in effects:
		match effect.type:
			"water":
				if not WaterMechanic.uses_of(state, country, scope.river).has(effect.first):
					return "You have none on this river."
			"standing":
				if next_standing(state, country, scope.who.culture, int(effect.steps)) == StandingMechanic.of(state, country.id, scope.who.culture):
					return "Their standing can rise no further."
			"hunting":
				return TribeMechanic.problem_with(state, country, state.provinces[scope.province], effect.answer)
			"trade":
				if effect.answer == "pay" and country.treasury < scope.coins:
					return "You need %d coins." % scope.coins
			"unite":
				if effect.answer == "yes":
					return NationMechanic.union_problem(state, country.id, scope.nation)
			"guide":
				if effect.side == "new" and state.countries[scope.nation].provinces.is_empty():
					return "It is no more."
			"charter":
				var charter := CharterMechanic.propose(state, country, scope.who.culture, int(effect.get("rights_less", 0)))
				return "They are gone." if charter.is_empty() else CharterMechanic.problem_with(state, country, scope.who.culture, charter)
		if effect.type in ["primary", "standing"] and not effect.get("by_force", false) and AssemblyMechanic.exists(country):
			return Commands.problem_with_bringing(state, country.id)
	return ""


static func next_standing(state: GameState, country: Country, culture: String, steps: int) -> String:
	## Primary is not a step on the ladder.
	var order := StandingMechanic.scale(state)
	return order[clampi(order.find(StandingMechanic.of(state, country.id, culture)) + steps, 0, order.find("accepted"))]


static func _issue(state: GameState, country: Country, scope: Dictionary, effect: Dictionary) -> Dictionary:
	var issue := {"asks": effect.type, "culture": scope.who.culture, "scope": scope}
	if effect.type == "standing":
		issue.standing = next_standing(state, country, scope.who.culture, int(effect.steps))
	return issue


static func cost_of(state: GameState, country: Country, scope: Dictionary, effects: Array) -> float:
	for effect: Dictionary in effects:
		if effect.type == "price":
			return maxf(effect.least, effect.coins * people(state, country, scope))
	return 0.0


# --- Whom it is about ---

static func is_theirs(state: GameState, scope: Dictionary, pop: Pop) -> bool:
	if pop.owner != 0:
		return false
	if scope.who.has("custom") or scope.who.has("nation"):   ## Customs bind everyone who is free.
		return true
	return pop.culture == scope.who.culture if scope.who.has("culture") else WaysMechanic.practises(state, pop, scope.who.way)


static func theirs(state: GameState, country: Country, scope: Dictionary) -> Array[Pop]:
	var result: Array[Pop] = []
	for province in country.provinces:
		for pop in province.pops:
			if is_theirs(state, scope, pop):
				result.append(pop)
	return result


static func people(state: GameState, country: Country, scope: Dictionary) -> float:
	var sum := 0.0
	for pop in theirs(state, country, scope):
		sum += pop.size
	return sum


static func neighbours(state: GameState, country: Country, scope: Dictionary) -> Array[Pop]:
	var result: Array[Pop] = []
	for province in country.provinces:
		if province.pops.any(func(pop: Pop) -> bool: return is_theirs(state, scope, pop)):
			result.append_array(province.pops.filter(func(pop: Pop) -> bool: return pop.owner == 0 and not is_theirs(state, scope, pop)))
	return result


static func average_militancy(pops: Array[Pop]) -> float:
	var anger := 0.0
	var all := 0.0
	for pop in pops:
		anger += pop.militancy * pop.size
		all += pop.size
	return anger / maxf(all, 1.0)


static func average_consciousness(pops: Array[Pop]) -> float:
	var sum := 0.0
	var all := 0.0
	for pop in pops:
		sum += pop.consciousness * pop.size
		all += pop.size
	return sum / maxf(all, 1.0)


# --- Leaving ---

static func leave(state: GameState, country: Country, scope: Dictionary, share: float, abroad: bool) -> void:
	var pops := theirs(state, country, scope)
	var leaving := people(state, country, scope) * share
	while leaving >= 1.0 and not pops.is_empty():
		var pop: Pop = pops.pop_at(state.rng.randi_range(0, pops.size() - 1))
		if pop.governs or pop.revolt != 0:
			continue
		if pop.size > leaving:
			var twin := state.add_pop(pop.culture, pop.genes, pop.pop_class, pop.province, 0.0)
			pop.split_off(leaving, twin)
			pop = twin
		leaving -= pop.size
		if not send_away(state, country, pop, abroad):
			return


static func send_away(state: GameState, country: Country, pop: Pop, abroad: bool) -> bool:
	## False if there is nowhere to go.
	var from: Province = state.provinces[pop.province]
	var to: Province = _abroad(state, country, pop) if abroad else null
	if to == null:
		to = _open_land(state, from)
	if to == null:
		return false
	MigrationMechanic._settle(state, pop, from, to)
	return true


static func _open_land(state: GameState, from: Province) -> Province:
	## The nearest land without a state that can feed them.
	var seen := {from.id: true}
	var next: Array[Province] = [from]
	while not next.is_empty():
		var place: Province = next.pop_front()
		if place.owner == "" and not MigrationMechanic._frontier(state, place).is_empty():
			return place
		for neighbour in place.neighbours:
			if state.provinces.has(neighbour) and not seen.has(neighbour):
				seen[neighbour] = true
				next.append(state.provinces[neighbour])
	return null


static func _abroad(state: GameState, country: Country, pop: Pop) -> Province:
	## The harbour of a nation that lets them in and has not wronged them, first of all one where kin live.
	var best: Country = null
	var most := -1.0
	for other: Country in state.countries.values():
		if other == country or other.provinces.is_empty() or ArrivalsMechanic.landing_place(state, other) == null \
				or ships(state, other, pop.culture) == 0.0 or must_serve(state, other, pop):
			continue
		var peoples := {}
		var kin := 0.0
		for province in other.provinces:
			for neighbour in province.pops:
				peoples[neighbour.culture] = true
				if neighbour.culture == pop.culture:
					kin += neighbour.size
		if MigrationMechanic.may_settle(state, other, pop.culture, peoples) and kin > most:
			most = kin
			best = other
	return ArrivalsMechanic.landing_place(state, best) if best != null else null


# --- Lasting effects ---

static func active(state: GameState, country: Country, type: String) -> Array[Dictionary]:
	## The effects of one type that still last: [{effect, record}].
	var result: Array[Dictionary] = []
	for key: String in country.answers:
		var record: Dictionary = country.answers[key]
		for effect: Dictionary in of(state, record):
			if effect.type == type and not (effect.has("years") and PoliticsMechanic.months(state) - record.month >= effect.years * 12):
				result.append({"effect": effect, "record": record})
	return result


static func militancy(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## Cause -> points, for UnrestMechanic.
	var result := {}
	if not context.has("lasting"):
		context.lasting = active(state, context.country, "militancy")
	for entry: Dictionary in context.lasting:
		var hit := is_theirs(state, entry.record, pop)
		if entry.effect.whose == "neighbours":
			hit = not hit and pop.owner == 0 and state.provinces[pop.province].pops.any(func(other: Pop) -> bool: return is_theirs(state, entry.record, other))
		if hit:
			result[entry.effect.why] = result.get(entry.effect.why, 0.0) + entry.effect.points
	return result


static func consciousness(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## {level, monthly, why}: how much higher consciousness settles by now, and how much it gains each month.
	if not context.has("waking"):
		context.waking = active(state, context.country, "consciousness")
	var result := {"level": 0.0, "monthly": 0.0, "why": ""}
	for entry: Dictionary in context.waking:
		if is_theirs(state, entry.record, pop):
			result.monthly += entry.effect.monthly
			result.level += entry.effect.monthly * (PoliticsMechanic.months(state) - entry.record.since)
			result.why = entry.effect.why
	return result


static func pay_upkeep(state: GameState, country: Country) -> void:
	for entry in active(state, country, "upkeep"):
		country.note_money(entry.effect.label, -minf(entry.effect.coins, maxf(country.treasury, 0.0)))


static func ships(state: GameState, country: Country, culture: String) -> float:
	## How many of a people sail for this country, next to normal.
	var share := CharterMechanic.ships(state, country, culture)
	for entry in active(state, country, "ships"):
		if entry.record.who.get("culture", "") == culture:
			share *= entry.effect.times
	return share


static func may_burn(state: GameState, country: Country, timber: bool) -> bool:
	for entry in active(state, country, "burning"):
		if entry.effect.rule == "stop" or timber:
			return false
	return true


static func must_serve(state: GameState, country: Country, pop: Pop) -> bool:
	return active(state, country, "serve").any(func(entry: Dictionary) -> bool: return is_theirs(state, entry.record, pop))


# --- Words ---

static func fill(state: GameState, country: Country, scope: Dictionary, words: String) -> String:
	return words.format({"who": state.cultures[scope.culture].name if scope.culture != "" else "people",
		"custom": CustomMechanic.about(state, scope.who.custom).name.to_lower() if scope.get("who", {}).has("custom") else "", "place": state.provinces[scope.province].name,
		"people": roundi(scope.get("people", 0)), "share": scope.get("share", 0), "faith": FaithMechanic.phrase(state, scope.get("faith", "")), "before": scope.get("before", ""), "after": scope.get("after", ""), "damage": scope.get("damage", ""), "left": scope.get("left", 0),
		"nation": state.countries[scope.nation].name if scope.has("nation") else "", "country": country.map_name if country.map_name != "" else country.name,
		"river": scope.get("river_name", ""), "debt": scope.get("debt", 0), "good": scope.get("good", ""), "coins": scope.get("coins", 0),
		"primary": state.cultures[scope.primary].name if scope.get("primary", "") != "" else "old rulers"})


static func lines(state: GameState, country: Country, scope: Dictionary, effects: Array) -> PackedStringArray:
	## What the effects change, with today's numbers before and after.
	var result := PackedStringArray()
	var about: Dictionary = state.decisions[scope.id].about if scope.source == "decisions" else state.events.events[scope.id].about
	var name := fill(state, country, scope, about.them)
	var number := people(state, country, scope)
	for effect: Dictionary in effects:
		var lasting := " for %d years" % int(effect.years) if effect.has("years") else ""
		if effect.get("years", 0) == 1:
			lasting = " for 1 year"
		match effect.type:
			"militancy":
				var pops := theirs(state, country, scope) if effect.whose == "them" else neighbours(state, country, scope)
				var now := average_militancy(pops)
				result.append("Militancy of %s %+.1f%s. %.1f → %.1f." % ["the " + name if effect.whose == "them" else "their neighbours", effect.points, lasting,
					now, clampf(now + effect.points, 0.0, UnrestMechanic.MOST)])
			"consciousness":
				result.append("Consciousness of the %s %+.2f every month until they lead the state. In ten years %+.1f." % [name, effect.monthly, effect.monthly * 120.0])
			"estates":
				for id: String in effect.estates:
					if country.estates.has(id):
						var estate: Dictionary = country.estates[id]
						var after := clampf(estate.satisfaction + effect.points * 0.5 * EstateMechanic.trait_of(state, estate, "swing", 1.0), 0.0, 100.0)
						result.append("%s satisfaction %+d. %d → %d." % [EstateMechanic.name_of(state, id).capitalize(),
							roundi(after) - roundi(estate.satisfaction), roundi(estate.satisfaction), roundi(after)])
			"leave":
				result.append("%d%% of the %s leave for %s. %d → %d people." % [roundi(effect.share * 100.0), name,
					"other nations" if effect.to == "abroad" else "land without a state", roundi(number), roundi(number * (1.0 - effect.share))])
			"burning":
				result.append("No more woods are burned." if effect.rule == "stop" else "Timber woods are no longer burned. Wild woods still are.")
			"upkeep":
				result.append("%s cost %d coins a month." % [effect.label, int(effect.coins)])
			"price":
				var price := cost_of(state, country, scope, effects)
				result.append("Costs %d coins. Treasury %d → %d." % [roundi(price), roundi(country.treasury), roundi(country.treasury - price)])
			"ships":
				result.append("%s arrivals by ship %+d%%%s." % [name, roundi((effect.times - 1.0) * 100.0), lasting])
			"serve":
				if theirs(state, country, scope).any(func(pop: Pop) -> bool: return WaysMechanic.practises(state, pop, "common_purse")):
					result.append("Those who live by the common purse can be raised as soldiers.")
			"faith":
				var people := FaithMechanic.in_country(country)
				var total: float = maxf(people.values().reduce(func(a: float, b: float) -> float: return a + b, 0.0), 1.0)
				var next: String = FaithMechanic.rival(country).get("faith", country.faith)
				result.append("People of the state's faith: %d%% → %d%%. The faith law stays: %s." % [roundi(100.0 * people.get(country.faith, 0.0) / total),
					roundi(100.0 * people.get(next, 0.0) / total), state.laws.faith[country.faith_law].name])
				result.append("Zealot revolts are more likely for %d months." % int(state.revolt_rules.rules.spark_months))
			"primary":
				var culture: String = scope.who.culture
				var exceptions := country.exceptions.duplicate()
				exceptions.erase(culture)
				if effect.has("old") and country.first_people != "":
					exceptions[country.first_people] = effect.old
				result.append_array(standing_lines(state, country, [culture, country.first_people], culture, country.peoples_law, exceptions))
				if not effect.get("by_force", false):
					result.append_array(vote_line(state, country, _issue(state, country, scope, effect)))
			"standing":
				var exceptions := country.exceptions.duplicate()
				exceptions[scope.who.culture] = next_standing(state, country, scope.who.culture, int(effect.steps))
				result.append_array(standing_lines(state, country, [scope.who.culture], country.first_people, country.peoples_law, exceptions))
				result.append_array(vote_line(state, country, _issue(state, country, scope, effect)))
			"charter":
				var charter := CharterMechanic.propose(state, country, scope.who.culture, int(effect.get("rights_less", 0)))
				if not charter.is_empty():
					result.append_array(CharterMechanic.lines(state, country, scope.who.culture, charter, true))
			"end_charter":
				var rules: Dictionary = state.standing.charters
				var now := average_militancy(theirs(state, country, scope))
				var rise: float = rules.broken - CharterMechanic.calm_of(state, CharterMechanic.of(country, scope.who.culture))
				result.append("Militancy of the %s %+.1f, fading over %d years. %.1f → %.1f." % [name, rise, int(rules.broken_years), now, clampf(now + rise, 0.0, UnrestMechanic.MOST)])
				result.append("%d%% of them leave. %d → %d people." % [roundi(rules.broken_leave * 100.0), roundi(number), roundi(number * (1.0 - rules.broken_leave))])
				result.append("None of them come by ship for %d years." % int(rules.no_ships_years))
			"stills":
				result.append_array(IntoxicantMechanic.stop_lines(state, country))
			"end_custom":
				result.append_array(CustomMechanic.ending_lines(state, country, scope.who.custom))
				result.append_array(lines(state, country, scope, [{"type": "estates", "estates": [CustomMechanic.about(state, scope.who.custom).estate], "points": effect.points}]))
			"proclaim":
				var people: String = scope.who.culture
				var now := average_militancy(theirs(state, country, scope))
				result.append("%s is called %s." % [country.name, NationMechanic.proclaimed_name(state, people)])
				result.append("Militancy of the %s %+.1f. %.1f → %.1f." % [name, state.nation_rules.proclaim.militancy, now, clampf(now + state.nation_rules.proclaim.militancy, 0.0, UnrestMechanic.MOST)])
				result.append("Standing with other nations where the %s are a majority %d." % [name, int(state.nation_rules.proclaim.standing)])
			"unite":
				result.append(NationMechanic.union_line(state, scope.nation, country.id) if effect.answer == "yes" else "Standing with %s %d." % [state.countries[scope.nation].name, int(effect.standing)])
			"guide":
				result.append(NationMechanic.side_line(state, state.countries[scope.nation] if effect.side == "new" else country))
			"debt":
				result.append_array(DebtMechanic.answer_lines(state, country, effect.answer))
			"town":
				result.append_array(HealthMechanic.answer_lines(state, state.provinces[scope.province], effect.close))
			"trade":
				result.append_array(TradePolicyMechanic.answer_lines(state, country, scope, effect.answer))
			"water":
				result.append_array(WaterMechanic.choice_lines(state, country, scope.river, effect.first))
			"hunting":
				result.append_array(TribeMechanic.answer_lines(state, country, state.provinces[scope.province], effect.answer))
			"quarrel":
				result.append_array(SettlingMechanic.answer_lines(state, country, state.provinces[scope.province], effect.answer))
	return result


static func standing_lines(state: GameState, country: Country, cultures: Array, primary: String, law: String, exceptions: Dictionary) -> PackedStringArray:
	## How peoples would stand after a change, and what it does to their militancy.
	var result := PackedStringArray()
	for culture: String in cultures:
		if culture == "":
			continue
		var before := StandingMechanic.of(state, country.id, culture)
		var after := StandingMechanic.under(state, country, culture, primary, law, exceptions)
		if before == after:
			continue
		var them := theirs(state, country, {"who": {"culture": culture}})
		var felt := UnrestMechanic.slighted(state, average_consciousness(them))
		var points := [StandingMechanic.points(state, country, before), StandingMechanic.points(state, country, after, law)]
		if before != "primary" and points[0] > 0.0:
			points[0] *= felt
		if after != "primary" and points[1] > 0.0:
			points[1] *= felt
		var change: float = points[1] - points[0]
		var now := average_militancy(them)
		result.append("%s: %s → %s. Militancy %+.1f. %.1f → %.1f." % [state.cultures[culture].name, state.standing.standings[before].name,
			state.standing.standings[after].name, change, now, clampf(now + change, 0.0, UnrestMechanic.MOST)])
	return result


static func vote_line(state: GameState, country: Country, issue: Dictionary) -> PackedStringArray:
	if not AssemblyMechanic.exists(country) or country.assembly.is_empty():
		return []
	var count := AssemblyMechanic.tally(state, country, AssemblyMechanic.with_votes(issue, 1))
	return ["The %s votes on it at its next meeting. If it voted today, %d%% would be for it." % [country.assembly_name, roundi(count.yes * 100.0)]]
