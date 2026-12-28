class_name EstateMechanic
extends RefCounted
## The six estates: every free person in a country, sorted by class. This file keeps their power, their satisfaction
## and why, their leaders, their common purse and the money they spend in fights over laws.
## An estate is a plain Dictionary in Country.estates under its class, so that saves need nothing special. See new_estate().
## Tax rates are in Country.taxes. Every other number and all words are in data/estates.json.


static func begin(state: GameState) -> void:
	for id: String in state.countries:
		run_country(state, id)


static func new_estate() -> Dictionary:
	return {
		"leader": {},           ## {name, woman, genes, culture, class, temperament, born}
		"satisfaction": 50.0,   ## 0 to 100.
		"causes": {},           ## Why it is where it is heading: cause -> points, on top of 50.
		"power": 0.0,           ## Share of all power in the country, next to the other estates and the state.
		"purse": 0.0,
		"dues": 0.0,            ## Collected last month.
		"people": 0.0,
		"living": 1.0,          ## Average living standard, and the one its people are used to.
		"expected": 0.9,
		"taxable": 0.0,         ## What its people earn in a month before tax.
		"control": 1.0,         ## How much of a tax on it the state can collect.
		"seated": 1.0,          ## Share of its people, by weight, whose standing lets them count for seats in an assembly.
		"opinions": {},         ## Laws and policies it likes or hates: text -> points.
		"privileges": {},       ## Privilege -> month it was given.
		"memories": [],         ## Favours and grudges: {text, points, month, year}
		"promise": {},          ## What it was promised: a demand, with "until" in months. See EstateDeals.
		"furious_until": 0,     ## Month until which it does all the harm it can.
		"project": {},          ## What it is saving for. See EstateProjects.
		"next_project": 0,      ## Month in which it will think of the next one.
	}


static func name_of(state: GameState, id: String) -> String:
	## Such as "craftsmen".
	return state.estate_rules.estates[id].name


static func body_of(state: GameState, country: Country, id: String) -> String:
	## What the estate calls its own assembly here, such as "Fellowship of Trades".
	var bodies: Dictionary = state.estate_rules.estates[id].bodies
	return bodies.get(country.id, bodies.default)


static func by_power(country: Country) -> Array:
	var ids := country.estates.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return country.estates[a].power > country.estates[b].power)
	return ids


static func state_power(country: Country) -> float:
	## The slice of the government itself.
	var rest := 1.0
	for id: String in country.estates:
		rest -= country.estates[id].power
	return maxf(0.0, rest)


# --- Each month ---

static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	if country.provinces.is_empty():
		country.estates.clear()
		return
	var rules: Dictionary = state.estate_rules.rules
	var facts := PoliticsMechanic.context(state, id)
	var gathered := _gather(state, facts, country)
	var voices: Dictionary = gathered.voices
	var added := _apply_counts(state, country, gathered.sums)
	_weigh(state, country, voices, gathered.held, gathered.people)
	for estate_id: String in country.estates:
		var estate: Dictionary = country.estates[estate_id]
		estate.opinions = _opinions(state, facts, voices[estate_id], estate_id)
		_forget(state, estate)
	for estate_id: String in country.estates:
		var estate: Dictionary = country.estates[estate_id]
		_lead(state, country, estate_id, voices[estate_id])
		estate.causes = causes(state, country, estate_id)
		var target := heading_for(estate)
		if added.has(estate_id):
			estate.satisfaction = target
			estate.purse = estate.taxable * rules.dues * rules.starting_purse_months
		estate.satisfaction = lerpf(estate.satisfaction, target, rules.satisfaction_drift)
		estate.purse *= 1.0 - rules.purse_upkeep * trait_of(state, estate, "saves", 1.0)
	_wake(state, country)


static func collect_dues(state: GameState) -> void:
	## Members pay out of what the tax collector left them.
	var share: float = state.estate_rules.rules.dues
	for country: Country in state.countries.values():
		for id: String in country.estates:
			country.estates[id].dues = 0.0
		for province in country.provinces:
			for pop in province.pops:
				if pop.income <= 0.0 or not country.estates.has(pop.pop_class):
					continue
				var paid := pop.income * share
				pop.income -= paid
				country.estates[pop.pop_class].dues += paid * pop.size
				country.estates[pop.pop_class].purse += paid * pop.size


static func _gather(state: GameState, facts: Dictionary, country: Country) -> Dictionary:
	## Single pass over a country's pops collecting voices, estate counts, and control-weighted population.
	var cid := country.id
	var voices := {}
	var sums := {}
	var tax_by_class := {}
	for id: String in state.estate_rules.estates:
		voices[id] = {}
		sums[id] = {"people": 0.0, "living": 0.0, "expected": 0.0, "taxable": 0.0, "held": 0.0, "weight": 0.0, "seated": 0.0}
		tax_by_class[id] = country.tax_on(id)
	var entry_cache := {}
	var charter_tax_cache := {}
	var faith_bars: bool = country.faith != "" and FaithMechanic.law_of(state, country).get("bars_office", false)
	var headmen_tax: float = state.rules.unrest.headmen_tax
	var held := 0.0
	var people := 0.0
	for province in country.provinces:
		var rebel_tax := RebellionMechanic.tax_share(state, province)
		var prov_base := province.control * rebel_tax
		var prov_pop := 0.0
		var headmen := province.headmen
		for pop in province.pops:
			prov_pop += pop.size
			var cls := pop.pop_class
			if not sums.has(cls):
				continue
			var culture := pop.culture
			var entry: Variant = entry_cache.get(culture)
			if entry == null:
				entry = StandingMechanic.entry(state, cid, culture)
				entry_cache[culture] = entry
			var ctax: Variant = charter_tax_cache.get(culture)
			if ctax == null:
				ctax = CharterMechanic.tax_share(state, country, pop)
				charter_tax_cache[culture] = ctax
			var weight := PoliticsMechanic.weight(pop)
			var kinds: Dictionary = voices[cls]
			var kind := PoliticsMechanic.kind_of(facts, pop)
			var v: Variant = kinds.get(kind)
			if v == null:
				v = {"weight": 0.0, "pop": pop}
				kinds[kind] = v
			v.weight += weight * entry.voice
			var rate: float = tax_by_class[cls]
			var stax := 1.0
			if rate > 0.0:
				stax = (rate + entry.tax) / rate
				if headmen == culture and StandingMechanic.led_by_own(state, country, pop):
					stax *= headmen_tax
			var reached: float = prov_base * stax * ctax
			var earned: float = pop.usual_income * pop.size / maxf(0.1, 1.0 - rate * reached)
			var sum: Dictionary = sums[cls]
			sum.weight += weight
			if entry.seats and (not faith_bars or pop.faith == country.faith or FaithMechanic.strangeness(state, country, pop.faith) < 1.0):
				sum.seated += weight
			sum.people += pop.size
			sum.living += pop.living_standard * pop.size
			sum.expected += pop.expected * pop.size
			sum.taxable += earned
			sum.held += earned * reached
		held += province.control * prov_pop
		people += prov_pop
	return {"voices": voices, "sums": sums, "held": held, "people": people}


static func _apply_counts(state: GameState, country: Country, sums: Dictionary) -> Dictionary:
	var added := {}
	for id: String in sums:
		var sum: Dictionary = sums[id]
		if sum.people < state.estate_rules.rules.exists_at:
			country.estates.erase(id)
			continue
		if not country.estates.has(id):
			country.estates[id] = new_estate()
			country.estates[id].privileges = EstateDeals.starting_privileges(state, country, id)
			added[id] = true
		var estate: Dictionary = country.estates[id]
		estate.people = sum.people
		estate.living = sum.living / sum.people
		estate.expected = sum.expected / sum.people
		estate.taxable = sum.taxable
		estate.seated = sum.seated / maxf(sum.weight, 0.001)
		estate.control = sum.held / maxf(sum.taxable, 0.001)
	return added


static func _count(state: GameState, country: Country) -> Dictionary:
	## Counts people, living standards and incomes. Returns the estates that are new here.
	var sums := {}
	for id: String in state.estate_rules.estates:
		sums[id] = {"people": 0.0, "living": 0.0, "expected": 0.0, "taxable": 0.0, "held": 0.0, "weight": 0.0, "seated": 0.0}
	for province in country.provinces:
		for pop in province.pops:
			if not sums.has(pop.pop_class):
				continue
			var sum: Dictionary = sums[pop.pop_class]
			var reached := province.control * StandingMechanic.tax_share(state, country, pop) * CharterMechanic.tax_share(state, country, pop) * RebellionMechanic.tax_share(state, province)
			var earned: float = pop.usual_income * pop.size / maxf(0.1, 1.0 - country.tax_on(pop.pop_class) * reached)
			var weight := PoliticsMechanic.weight(pop)
			sum.weight += weight
			sum.seated += weight if StandingMechanic.entry(state, country.id, pop.culture).seats and FaithMechanic.may_hold_office(state, country, pop) else 0.0
			sum.people += pop.size
			sum.living += pop.living_standard * pop.size
			sum.expected += pop.expected * pop.size
			sum.taxable += earned
			sum.held += earned * reached
	return _apply_counts(state, country, sums)


static func voices_of(state: GameState, facts: Dictionary) -> Dictionary:
	## Estate -> kind of pop -> {weight, pop}. Pops of one kind think alike, so one of them can speak for all.
	var result := {}
	for id: String in state.estate_rules.estates:
		result[id] = {}
	for province: Province in facts.country.provinces:
		for pop in province.pops:
			if not result.has(pop.pop_class):
				continue
			var kinds: Dictionary = result[pop.pop_class]
			var kind := PoliticsMechanic.kind_of(facts, pop)
			if not kinds.has(kind):
				kinds[kind] = {"weight": 0.0, "pop": pop}
			kinds[kind].weight += PoliticsMechanic.weight(pop) * StandingMechanic.voice(state, facts.country.id, pop.culture)
	return result


static func _weigh(state: GameState, country: Country, voices: Dictionary, held := -1.0, people := -1.0) -> void:
	## Shares out 100% between the estates and the state itself.
	var rules: Dictionary = state.estate_rules.rules
	var weights := {}
	var all := 0.0
	for id: String in country.estates:
		weights[id] = 0.0
		for kind: String in voices[id]:
			weights[id] += voices[id][kind].weight
		all += weights[id]
	# Land counts beside people and money, and privileges multiply both.
	var land: float = all * state.land_rules.owners.power
	all = 0.0
	for id: String in weights:
		weights[id] += land * (country.land_shares.get(id, 0.0) + (country.land_shares.get("kept", 0.0) if id == "farmers" else 0.0))
		weights[id] *= pow(rules.privilege_weight, country.estates[id].privileges.size())
		all += weights[id]
	if held < 0.0:
		held = 0.0
		people = 0.0
		for province in country.provinces:
			var p := province.population()
			held += province.control * p
			people += p
	var government: float = all * rules.state_control * held / maxf(people, 1.0) * country.officials_paid + land * country.land_shares.get("state", 0.0)
	for unit in state.units_of(country.id):
		government += PoliticsMechanic.weight(unit.pop) * rules.state_soldiers
	for id: String in country.estates:
		country.estates[id].power = weights[id] / maxf(all + government, 0.001)


static func _wake(state: GameState, country: Country) -> void:
	## Some leaders and privileges make people think.
	var wakes := {}
	for id: String in country.estates:
		var points: float = trait_of(state, country.estates[id], "wakes", 0.0)
		for privilege: String in country.estates[id].privileges:
			points += state.estate_rules.estates[id].privileges[privilege].get("wakes", 0.0)
		if points > 0.0:
			wakes[id] = points
	if wakes.is_empty():
		return
	for province in country.provinces:
		for pop in province.pops:
			if wakes.has(pop.pop_class):
				UnrestMechanic.stir(pop, 0.0, wakes[pop.pop_class])


# --- Satisfaction ---

static func causes(state: GameState, country: Country, id: String, taxes: Dictionary = country.taxes, living := -1.0) -> Dictionary:
	## Cause -> points, on top of 50. The last two let the interface ask "what if".
	var rules: Dictionary = state.estate_rules.rules
	var estate: Dictionary = country.estates[id]
	var result := {}
	var rate: float = taxes.get(id, 0.0)
	var over: float = (rate - rules.tax_neutral) * 100.0
	result["Taxes of %d%%" % roundi(rate * 100.0)] = clampf(-over * (rules.tax_above if over > 0.0 else rules.tax_below), rules.tax_points[0], rules.tax_points[1])

	var level: float = living if living >= 0.0 else estate.living
	var beyond := ExpectationMechanic.gap(level, estate.expected)
	result["Living standard %.1f, expected %.1f" % [LivingScale.points(state, id, level), LivingScale.points(state, id, estate.expected)]] = clampf(beyond * (rules.living_beyond if beyond > 0.0 else rules.living_short), rules.living_points[0], rules.living_points[1])

	var unfair := {}
	var others := 0.0
	for other: String in country.estates:
		if other == id:
			continue
		others += taxes.get(other, 0.0) / (country.estates.size() - 1)
		if country.estates[other].power > rules.rival_from:
			unfair["The %s hold %d%% of all power" % [name_of(state, other), roundi(country.estates[other].power * 100.0)]] = (rules.rival_from - country.estates[other].power) * 100.0 * rules.rival_points
	if country.estates.size() > 1 and rate > others + 0.0001:
		unfair["Taxed more than the others"] = (others - rate) * 100.0
	result.merge(_within(unfair, rules.share_points))
	result.merge(_within(OwnersMechanic.causes(state, country, id), state.land_rules.owners.land_points))

	var given: Array = estate.privileges.keys()
	given.sort_custom(func(a: String, b: String) -> bool: return estate.privileges[a] > estate.privileges[b])   ## Newest first.
	var thanks := {}
	for i in given.size():
		var years: float = (PoliticsMechanic.months(state) - estate.privileges[given[i]]) / 12.0
		var left := clampf(1.0 - years / rules.privilege_years, 0.0, 1.0)
		thanks["Privilege: %s" % state.estate_rules.estates[id].privileges[given[i]].name] = rules.privilege_first * pow(rules.privilege_next, i) * left
	result.merge(_within(thanks, [0, rules.privilege_most]))

	var views: Dictionary = estate.opinions.duplicate()
	for memory: Dictionary in estate.memories:
		var text := "%s, %d" % [memory.text, int(memory.year)]
		views[text] = views.get(text, 0.0) + _left_of(state, memory)
	result.merge(_within(views, rules.memory_points))
	return result


static func heading_for(estate: Dictionary) -> float:
	## Where satisfaction moves to.
	return clampf(50.0 + _sum(estate.causes), 0.0, 100.0)


static func if_taxed(state: GameState, country: Country, id: String, rate: float) -> Dictionary:
	## What another tax rate would do: {tax, living, satisfaction}, each [now, after], with satisfaction for every estate.
	var estate: Dictionary = country.estates[id]
	var taxes := country.taxes.duplicate()
	taxes[id] = rate
	var before := country.tax_on(id)
	var living: float = estate.living * (1.0 - rate * estate.control) / maxf(0.1, 1.0 - before * estate.control)
	var result := {"tax": [estate.taxable * estate.control * before, estate.taxable * estate.control * rate], "living": [estate.living, living], "satisfaction": {}}
	for other: String in country.estates:
		result.satisfaction[other] = [clampf(50.0 + _sum(causes(state, country, other)), 0.0, 100.0),
			clampf(50.0 + _sum(causes(state, country, other, taxes, living if other == id else -1.0)), 0.0, 100.0)]
	return result


static func tax_points(state: GameState, country: Country, rates: Dictionary) -> Dictionary:
	## Estate -> satisfaction that it would gain or lose if these estates paid these rates.
	var taxes := country.taxes.duplicate()
	taxes.merge(rates, true)
	var result := {}
	for id: String in country.estates:
		var living := -1.0
		if rates.has(id):
			var estate: Dictionary = country.estates[id]
			living = estate.living * (1.0 - rates[id] * estate.control) / maxf(0.1, 1.0 - country.tax_on(id) * estate.control)
		result[id] = _sum(causes(state, country, id, taxes, living)) - _sum(causes(state, country, id))
	return result


static func _within(parts: Dictionary, limits: Array) -> Dictionary:
	## Shrinks a group of causes together, so that their sum stays within its limits.
	var sum := _sum(parts)
	var allowed := clampf(sum, limits[0], limits[1])
	var result := {}
	for text: String in parts:
		var points: float = parts[text] * (allowed / sum if sum != allowed else 1.0)
		if absf(points) >= 0.05:
			result[text] = points
	return result


static func _opinions(state: GameState, facts: Dictionary, voices: Dictionary, id: String) -> Dictionary:
	var rules: Dictionary = state.estate_rules.rules
	var country: Country = facts.country
	var entry: Dictionary = state.estate_rules.estates[id]
	var result := {}
	for kind: String in state.laws.menu:
		if PoliticsMechanic.matters(state, country, kind):
			var points: float = opinion(state, facts, voices, kind, PoliticsMechanic.current(state, country, kind)) * rules.law_points * state.laws.menu[kind].get("weight", 1.0)
			if absf(points) >= 0.5:
				result["%s law" % state.laws.menu[kind].name] = points
	for policy: String in entry.policies:
		var points: float = entry.policies[policy].get(str(country.get(policy)), 0.0) * rules.policy_points
		if absf(points) >= 0.5:
			result[_policy_text(country, policy)] = points
	var embargoes: float = entry.get("embargo", 0.0) * country.embargoes.size() * rules.policy_points
	if embargoes != 0.0:
		result["Embargoes"] = embargoes
	if id == "gentry":
		var bans := SlaveryMechanic.ban_points(state, country)
		if bans < 0.0:
			result["Slavery forbidden in single provinces"] = bans
	return result


static func _policy_text(country: Country, policy: String) -> String:
	match policy:
		"tariff":
			return "No tariffs" if country.tariff == "none" else "%s tariffs" % country.tariff.capitalize()
		"granary_open":
			return "Granary open" if country.granary_open else "Granary closed"
		"food_subsidy":
			return "Food subsidy"
		"learning":
			return "State pays learned people: %s" % country.learning
	return policy.capitalize()


static func opinion(state: GameState, facts: Dictionary, voices: Dictionary, kind: String, law: String) -> float:
	## What an estate thinks of a setting on average, from -1 to 1. voices is its part of voices_of().
	var sum := 0.0
	var all := 0.0
	for key: String in voices:
		sum += PoliticsMechanic.view(state, facts, kind, voices[key].pop, law) * voices[key].weight
		all += voices[key].weight
	return sum / maxf(all, 0.001)


static func shock(state: GameState, estate: Dictionary, points: float) -> void:
	estate.satisfaction = clampf(estate.satisfaction + points * trait_of(state, estate, "swing", 1.0), 0.0, 100.0)


static func remember(state: GameState, estate: Dictionary, text: String, points: float) -> void:
	## A favour or a grudge. It moves satisfaction a little now, and pulls on it for years.
	estate.memories.append({"text": text, "points": points, "month": PoliticsMechanic.months(state), "year": state.calendar.year})
	shock(state, estate, points * 0.5)


static func _left_of(state: GameState, memory: Dictionary) -> float:
	return memory.points * maxf(0.0, 1.0 - (PoliticsMechanic.months(state) - memory.month) / (state.estate_rules.rules.memory_years * 12.0))


static func _forget(state: GameState, estate: Dictionary) -> void:
	estate.memories = estate.memories.filter(func(memory: Dictionary) -> bool: return _left_of(state, memory) != 0.0)


# --- Leaders ---

static func _lead(state: GameState, country: Country, id: String, voices: Dictionary) -> void:
	var estate: Dictionary = country.estates[id]
	if estate.leader.has("until") and state.calendar.year >= estate.leader.until:
		_hand_over(state, country, id)
		return
	if not estate.leader.is_empty():
		var age: int = state.calendar.year - int(estate.leader.born)
		var risk := maxf(0.0, (age - state.estate_rules.rules.leader_dies_yearly_from) * 0.01) / 12.0
		if state.rng.randf() >= risk:
			return
	var before: String = estate.leader.get("name", "")
	estate.leader = _new_leader(state, country, id, voices)
	if before != "":
		state.log_event(country.id, "%s, who led the %s, has died. %s takes over, %s." % [before, name_of(state, id), estate.leader.name,
			with_article(state.estate_rules.temperaments[estate.leader.temperament].name.to_lower())] + (" " + HouseholdMechanic.reason_text(state, estate.leader)).trim_suffix(" "), "estates")


static func _hand_over(state: GameState, country: Country, id: String) -> void:
	## The heir a regent led for is grown.
	var regent: Dictionary = country.estates[id].leader
	var heir := regent.duplicate()
	heir.erase("until")
	heir.erase("reason")
	var firsts: Array = _names_for(state, regent.culture).men
	var kinds: Array = state.estate_rules.temperaments.keys()
	heir.name = "%s %s" % [firsts[state.rng.randi() % firsts.size()], regent.name.substr(regent.name.find(" ") + 1)]
	heir.woman = false
	heir.born = state.calendar.year - 21
	heir.temperament = kinds[state.rng.randi() % kinds.size()]
	country.estates[id].leader = heir
	state.log_event(country.id, "%s is of age and takes over the leadership of the %s from his mother, %s." % [heir.name, name_of(state, id), regent.name], "estates")


static func with_article(word: String) -> String:
	var low := word.to_lower()
	var use_an := (low.left(1) in "aeiou" and not low.begins_with("uni") and not low.begins_with("use") and not low.begins_with("usu")) or low.begins_with("hour") or low.begins_with("honour") or low.begins_with("honest")
	return ("an " if use_an else "a ") + word


static func _new_leader(state: GameState, country: Country, id: String, voices: Dictionary) -> Dictionary:
	## One of its people. Larger and richer pops are likelier to supply one.
	var all := 0.0
	for kind: String in voices:
		all += voices[kind].weight
	var pick := state.rng.randf() * all
	var chosen: Pop = voices[voices.keys()[0]].pop
	for province in country.provinces:
		for pop in province.pops:
			if pick > 0.0 and pop.pop_class == id:
				chosen = pop
				pick -= PoliticsMechanic.weight(pop)
	var names := _names_for(state, chosen.culture)
	var woman := state.rng.randf() < HouseholdMechanic.leads_chance(state, country, id, chosen.culture, chosen.faith)
	var firsts: Array = names.women if woman else names.men
	var ages: Array = state.estate_rules.rules.leader_ages
	var kinds: Array = state.estate_rules.temperaments.keys()
	var leader := {
		"name": "%s %s" % [firsts[state.rng.randi() % firsts.size()], names.last[state.rng.randi() % names.last.size()]],
		"woman": woman, "genes": chosen.genes, "culture": chosen.culture, "class": chosen.pop_class,
		"temperament": kinds[state.rng.randi() % kinds.size()],
		"born": state.calendar.year - state.rng.randi_range(int(ages[0]), int(ages[1])),
	}
	if woman:
		leader.merge(HouseholdMechanic.reason_for(state, chosen))
	return leader


static func _names_for(state: GameState, culture: String) -> Dictionary:
	## Its own names, those of its family of peoples, or those of the wider family around that.
	var lists: Dictionary = state.estate_rules.people
	if lists.has(culture):
		return lists[culture]
	var family: String = state.cultures[culture].get("family", "")
	while family != "" and not lists.has(family):
		family = state.families.get(family, {}).get("within", "")
	return lists.get(family, lists.default)


# --- Small helpers ---

static func trait_of(state: GameState, estate: Dictionary, key: String, otherwise: float) -> float:
	return state.estate_rules.temperaments.get(estate.leader.get("temperament", ""), {}).get(key, otherwise)


static func _sum(numbers: Dictionary) -> float:
	var total := 0.0
	for key: String in numbers:
		total += numbers[key]
	return total
