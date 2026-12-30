class_name BlendingMechanic
extends RefCounted
## Peoples who share a province marry. Their mixed families become pops with mixed looks,
## and in time a new culture. Both sides give the same number of people and nobody is lost.


static func run(state: GameState, first := 0, last := 1 << 30) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	var fought := BondsMechanic.foes(state)
	for province: Province in state.provinces.values().slice(first, last):
		var pops: Array[Pop] = state.everyone_in(province).duplicate()
		var people := AssimilationMechanic.count_people(pops)
		var law: float = BondsMechanic.rate_of_law(state, province.owner)
		var traders := OriginMechanic.traders_among(state, pops) if people.size() > 1 else {}
		var pairs := pairs_in(state, province.owner, people, traders)
		var faiths := BondsMechanic.faiths_of(pops) if not pairs.is_empty() else {}
		if not pairs.is_empty():
			var food := _average_food(pops)
			var pace := _average_pace(state, pops) if law > 0.0 else {}
			for pair in pairs:
				_grow_familiar(state, province, pair, food, law, fought)
				if law > 0.0:
					_court(state, province, pair, pace, people, law, traders, faiths)
		_form_pops(state, province, pops)
		_found_cultures(state, province)


static func begin(state: GameState) -> void:
	## Gives the mixed peoples in data/cultures.json what one born during the game has.
	for culture: String in state.cultures:
		var entry: Dictionary = state.cultures[culture]
		if entry.has("family") or not entry.has("parents"):
			continue
		var pair: Array = entry.parents
		entry.band = "middle"
		entry.caste = false
		entry.ancestry = Ancestry.average([Ancestry.of_culture(state, pair[0]), Ancestry.of_culture(state, pair[1])])
		entry.ancestors = ancestors(state, pair[0]) + ancestors(state, pair[1])


# --- Who can mix ---

static func pairs_in(state: GameState, country: String, people: Dictionary, traders := {}) -> Array[Array]:
	## Every two groups that are numerous enough here and can marry. traders: see OriginMechanic.traders_among.
	var totals := {}
	var everyone := 0.0
	for culture: String in people:
		totals[culture] = 0.0
		for pop_class: String in people[culture]:
			totals[culture] += people[culture][pop_class]
		everyone += totals[culture]
	var groups := totals.keys()
	groups.sort()
	var pairs: Array[Array] = []
	for i in groups.size():
		for j in range(i + 1, groups.size()):
			var a: String = groups[i]
			var b: String = groups[j]
			var smaller: float = min(totals[a], totals[b])
			if is_step(state, country, a, b):
				if smaller >= state.rules.pops.normal_size:
					pairs.append([a, b])
			elif (smaller >= everyone * state.rules.blending.min_share or OriginMechanic.has_enough_traders(state, traders, a if totals[a] < totals[b] else b, everyone)) and not are_related(state, a, b) \
					and not AssimilationMechanic.is_mixed(state, a) and not AssimilationMechanic.is_mixed(state, b):
				pairs.append([a, b])
	return pairs


static func is_step(state: GameState, country: String, a: String, b: String) -> bool:
	## Mixed families of two distant peoples also marry those peoples and each other, a step at a time.
	## A people born from such families does so only where castes keep the steps apart.
	var pair := founding_pair(state, a, b)
	if pair == [a, b] or not Ancestry.are_distant(state, pair[0], pair[1]):
		return false
	for culture: String in [a, b]:
		if not culture in pair and state.cultures[culture].get("parents", []) != pair:
			return false
	return AssimilationMechanic.is_mixed(state, a) or AssimilationMechanic.is_mixed(state, b) \
		or CasteMechanic.law_in(state, country).sorting == "bands"


static func founding_pair(state: GameState, a: String, b: String) -> Array:
	## The two peoples behind a marriage. For two full, unrelated peoples it is simply those two.
	for culture: String in [a, b]:
		var parents: Array = state.cultures[culture].get("parents", [])
		if parents.size() == 2 and (a in parents or b in parents or state.cultures[a].get("parents", []) == state.cultures[b].get("parents", [])):
			return parents
	return [a, b]


static func are_related(state: GameState, a: String, b: String) -> bool:
	for ancestor in ancestors(state, a):
		if ancestor in ancestors(state, b):
			return true
	return false


static func ancestors(state: GameState, culture: String) -> Array:
	return state.cultures[culture].get("ancestors", [culture])


# --- Month by month ---

static func _grow_familiar(state: GameState, province: Province, pair: Array, food: float, law: float, fought: Dictionary) -> void:
	var step: float = 1.0 / (state.rules.blending.familiar_after_years * 12.0)
	if law <= 0.0 or food < state.rules.blending.hungry_below or BondsMechanic.bad_blood(state, province, pair[0], pair[1], fought) != "":
		step = -step
	var key := "|".join(pair)
	province.familiarity[key] = clampf(province.familiarity.get(key, 0.0) + step, 0.0, 1.0)


static func _average_food(pops: Array[Pop]) -> float:
	var food := 0.0
	var people := 0.0
	for pop in pops:
		food += pop.food * pop.size
		people += pop.size
	return food / max(people, 1.0)


static func _court(state: GameState, province: Province, pair: Array, pace: Dictionary, people: Dictionary, law: float, traders: Dictionary, faiths: Dictionary) -> void:
	## Adds this month's marriages for each combination of classes. Children take the humbler parent's class.
	var familiar: float = 1.0 if is_step(state, province.owner, pair[0], pair[1]) else province.familiarity["|".join(pair)]
	var apart := Ancestry.distance(state, Ancestry.of_culture(state, pair[0]), Ancestry.of_culture(state, pair[1]))
	var speed: float = state.rules.blending.rate_yearly / 12.0 * law * familiar \
		* (1.0 - state.rules.blending.distance_slows * apart) * CasteMechanic.marriage(state, province.owner, pair[0], pair[1]) \
		* BondsMechanic.times(BondsMechanic.marriage(state, province, pair[0], pair[1], people, faiths))
	var founders := not AssimilationMechanic.is_mixed(state, pair[0]) and not AssimilationMechanic.is_mixed(state, pair[1]) and founding_pair(state, pair[0], pair[1]) == pair
	for class_a: String in people[pair[0]]:
		for class_b: String in people[pair[1]]:
			var a: float = people[pair[0]][class_a]
			var b: float = people[pair[1]][class_b]
			if a + b <= 0.0:
				continue
			var evenness := 4.0 * a * b / ((a + b) * (a + b))
			var close: float = ContactMechanic.between(state, class_a, class_b)[1]
			var far_a := 0.0
			var far_b := 0.0
			if founders and OriginMechanic.kind_of(state, class_a, class_b) != "bondage":
				far_a = OriginMechanic.far_from_home(state, traders, people, pair[0], class_a)
				far_b = OriginMechanic.far_from_home(state, traders, people, pair[1], class_b)
			var far := maxf(far_a, far_b)
			if far > 0.0:   ## Traders and soldiers with few of their own to marry.
				close = lerpf(close, 1.0, far)
				evenness = lerpf(evenness, state.mixing_rules.marriages.trader_rate, far)
			var givers: float = speed * close * evenness * min(a, b) \
				* sqrt(pace[pair[0]][class_a] * pace[pair[1]][class_b])
			if givers > 0.0 and province.owner != "":
				BondsMechanic.pay_bounty(state, province.owner, givers * 2.0)
			if founders and givers > 0.0:
				OriginMechanic.note(state, province, pair, class_a, class_b, givers, far_a, far_b)
			var humbler := class_a if state.classes[class_a].rank <= state.classes[class_b].rank else class_b
			var waiting: Dictionary = province.courtships.get_or_add("|".join(pair), {}).get_or_add(humbler, {})
			waiting[[pair[0], class_a]] = waiting.get([pair[0], class_a], 0.0) + givers
			waiting[[pair[1], class_b]] = waiting.get([pair[1], class_b], 0.0) + givers


static func _average_pace(state: GameState, pops: Array[Pop]) -> Dictionary:
	## culture -> class -> average pace of life
	var sums := {}
	var sizes := {}
	for pop in pops:
		var key := [pop.culture, pop.pop_class]
		sums[key] = sums.get(key, 0.0) + ContactMechanic.pace(state, pop) * pop.size
		sizes[key] = sizes.get(key, 0.0) + pop.size
	var result := {}
	for key: Array in sums:
		result.get_or_add(key[0], {})[key[1]] = sums[key] / max(sizes[key], 0.001)
	return result


# --- Mixed pops ---

static func _form_pops(state: GameState, province: Province, pops: Array[Pop]) -> void:
	## Once enough families are waiting, they leave their old pops and form a new one.
	for pair_key: String in province.courtships:
		for pop_class: String in province.courtships[pair_key]:
			var waiting: Dictionary = province.courtships[pair_key][pop_class]
			var total := 0.0
			for source: Array in waiting:
				total += waiting[source]
			if total < state.rules.pops.normal_size:
				continue
			_form_pop(state, province, pops, pair_key, pop_class, waiting)
			waiting.clear()


static func _form_pop(state: GameState, province: Province, pops: Array[Pop], pair_key: String, pop_class: String, waiting: Dictionary) -> void:
	var pair := pair_key.split("|")
	var parents := {}
	for culture in pair:
		parents[culture] = _pick_parent(state, pops, culture, waiting)
		if parents[culture] == null:
			return
	var genes := Genes.blend(state, Looks.someone(state, parents[pair[0]]), Looks.someone(state, parents[pair[1]]))
	var ancestry := Ancestry.average([parents[pair[0]].ancestry, parents[pair[1]].ancestry])
	var founders := founding_pair(state, pair[0], pair[1])
	var people := _mixed_people(state, province, founders, ancestry)
	if not AssimilationMechanic.is_mixed(state, people):
		genes = Genes.with_customs_of(state, genes, state.cultures[people].genes)
	var child := state.add_pop(people, genes, pop_class, province.id, 0.0)
	if AssimilationMechanic.is_mixed(state, people):
		child.way = OriginMechanic.way_of_families(state, province, pops.filter(func(pop: Pop) -> bool:
			return pop.size > 0.0 and waiting.get([pop.culture, pop.pop_class], 0.0) > 0.0))
	child.ancestry = ancestry
	child.faith = parents[pair[0]].faith
	if province.owner != "" and parents[pair[1]].faith == state.countries[province.owner].faith:
		child.faith = parents[pair[1]].faith   ## The state's faith wins in a mixed family.
	var example: Pop = parents[pair[0]]
	child.usual_income = example.usual_income
	child.living_standard = example.living_standard
	child.food = example.food
	child.months_here = example.months_here
	for source: Array in waiting:
		_take_people(pops, source[0], source[1], waiting[source], child)
	var seen: Array = state.cultures[people].get_or_add("seen_in", [])
	if AssimilationMechanic.is_mixed(state, people) and not province.id in seen:
		seen.append(province.id)
		var news := "The first %s families have appeared in %s." % [state.cultures[people].name, province.name]
		state.log_event(province.owner, news, "culture", province.id, people)
		for culture: String in founders:
			Chronicle.note(state, culture, news)


static func _pick_parent(state: GameState, pops: Array[Pop], culture: String, waiting: Dictionary) -> Pop:
	var choices: Array[Pop] = pops.filter(func(pop: Pop) -> bool:
		return pop.culture == culture and waiting.get([culture, pop.pop_class], 0.0) > 0.0 and pop.size > 0.0)
	return null if choices.is_empty() else choices[state.rng.rand_weighted(PackedFloat32Array(choices.map(func(pop: Pop) -> float: return pop.size)))]


static func _take_people(pops: Array[Pop], culture: String, pop_class: String, people: float, child: Pop) -> void:
	## Takes an equal share from every pop of that culture and class.
	var available := 0.0
	for pop in pops:
		if pop.culture == culture and pop.pop_class == pop_class:
			available += pop.size
	if available <= 0.0:
		return
	var share: float = min(1.0, people / available)
	for pop in pops:
		if pop.culture == culture and pop.pop_class == pop_class and pop.size > 0.0:
			child.absorb(pop, pop.size * share)


static func _mixed_people(state: GameState, province: Province, pair: Array, ancestry: Dictionary) -> String:
	## The law decides for distant peoples. Otherwise a new culture of this pair here or next door
	## welcomes them, or they carry both names.
	if Ancestry.are_distant(state, pair[0], pair[1]):
		return CasteMechanic.group_for(state, province, pair, ancestry)
	var existing := people_nearby(state, province, pair)
	return existing if existing != "" else mixed_group(state, pair)


static func mixed_group(state: GameState, pair: Array) -> String:
	## The id of the families between two peoples who are not yet a people themselves.
	var id := "+".join(pair)
	if not state.cultures.has(id):
		var genes := Genes.blend(state, state.cultures[pair[0]].genes, state.cultures[pair[1]].genes, false)
		state.cultures[id] = {"name": "%s-%s" % [state.cultures[pair[0]].name, state.cultures[pair[1]].name],
			"color": Genes.cloth_color(state, genes), "genes": genes, "mixed": true, "band": "middle", "parents": pair,
			"ancestry": Ancestry.average([Ancestry.of_culture(state, pair[0]), Ancestry.of_culture(state, pair[1])]),
			"ancestors": ancestors(state, pair[0]) + ancestors(state, pair[1])}
	return id


static func people_nearby(state: GameState, province: Province, parents: Array, band := "middle") -> String:
	## A full culture with these parents living here or next door, or "".
	var nearby: Array[Province] = [province]
	for neighbour in province.neighbours:
		nearby.append(state.provinces[neighbour])
	for place in nearby:
		for pop in place.pops:
			var entry: Dictionary = state.cultures[pop.culture]
			if entry.get("parents", []) == parents and entry.get("band", "") == band and not AssimilationMechanic.is_mixed(state, pop.culture):
				return pop.culture
	return ""


# --- New cultures ---

static func _found_cultures(state: GameState, province: Province) -> void:
	## Mixed families become a people when they are numerous and have been here long enough.
	var rules: Dictionary = state.rules.blending
	var present := province.people_by("culture")
	for mixed: String in province.mixed_since.keys():
		if not present.has(mixed):
			province.mixed_since.erase(mixed)
	for culture: String in present:
		if AssimilationMechanic.is_mixed(state, culture) and not province.mixed_since.has(culture):
			province.mixed_since[culture] = _month_number(state)
	for mixed: String in province.mixed_since.keys():
		var members: Array[Pop] = province.pops.filter(func(pop: Pop) -> bool: return pop.culture == mixed)
		var people := 0.0
		for pop in members:
			people += pop.size
		var origin := OriginMechanic.of(province, state.cultures[mixed].parents)
		if people < rules.culture_people or people < province.population() * rules.culture_share \
				or _month_number(state) - province.mixed_since[mixed] < OriginMechanic.entry(state, origin).years * 12:
			continue
		found(state, province, mixed)


static func found(state: GameState, province: Province, mixed: String) -> void:
	## The mixed families here become a people, or join the one with the same parents here or next door.
	var members: Array[Pop] = province.pops.filter(func(pop: Pop) -> bool: return pop.culture == mixed)
	var parents: Array = state.cultures[mixed].parents
	var origin := OriginMechanic.of(province, parents)
	var years := floori((_month_number(state) - province.mixed_since.get(mixed, _month_number(state))) / 12.0)
	var shares: Array[Dictionary] = []
	for pop in members:
		shares.append(pop.ancestry)
	var culture := people_nearby(state, province, parents, state.cultures[mixed].band)
	var is_new := culture == ""
	if is_new:
		var customs := OriginMechanic.settle_customs(state, province, parents, Looks.most_common(members), origin)
		culture = _add_culture(state, province, mixed, customs.genes)
		state.cultures[culture].dressed_by = customs.dressed_by
		state.cultures[culture].origin = origin
		state.cultures[culture].years_to_form = years
		OriginMechanic.give_ways(state, province, culture, members, origin)
		state.cultures[culture].ancestry = Ancestry.average(shares)
		state.known_distances.clear()
		state.known_kin.clear()
		Chronicle.describe_mixed(state, province, culture, members, years)
	for pop in members:
		pop.culture = culture
		pop.genes = Genes.with_customs_of(state, pop.genes, state.cultures[culture].genes)
		if is_new:
			pop.consciousness = minf(UnrestMechanic.MOST, pop.consciousness + OriginMechanic.entry(state, origin).get("consciousness", 0.0))
	province.mixed_since.erase(mixed)
	var news := ("A new people, the %s, has emerged in %s." if is_new else "The mixed families now count as %s in %s.") \
		% [state.cultures[culture].name, province.name]
	state.log_event(province.owner, news, "people" if is_new else "culture", province.id, culture)
	if is_new:
		state.log_abroad(province.owner, news, province.id, culture)
	Chronicle.note(state, culture, news)
	if is_new:
		for parent: String in parents:
			Chronicle.note(state, parent, news)


static func _add_culture(state: GameState, province: Province, mixed: String, genes: String) -> String:
	var parents: Array = state.cultures[mixed].parents
	var parts := PeopleNames.choose(state, province, parents[0], parents[1])
	var name: String = parts.start + parts.end
	if state.cultures[mixed].has("caste"):
		name = state.cultures[mixed].name   ## A caste keeps the name the law gave it.
	if _is_people(state, name):
		name = "%s %s" % [province.name, name]
	var id := "%s@%s" % [mixed.replace("+", "_").replace(":", "_"), province.id]
	while state.cultures.has(id):
		id += "_"
	state.cultures[id] = {"name": name, "name_start": parts.start, "name_end": parts.end, "color": Genes.cloth_color(state, genes),
		"genes": genes, "parents": parents, "band": state.cultures[mixed].band, "caste": state.cultures[mixed].has("caste"), "ancestors": state.cultures[mixed].ancestors,
		"prizes": BeautyMechanic.of_both(state, parents[0], parents[1]), "favourite": MarketMechanic.favourite_of(state, parents[state.rng.randi_range(0, 1)]), "homes": [province.id], "born": state.calendar.year}
	return id


static func _is_people(state: GameState, name: String) -> bool:
	for culture: String in state.cultures:
		if state.cultures[culture].name == name and not AssimilationMechanic.is_mixed(state, culture):
			return true
	return false


static func name_taken(state: GameState, name: String) -> bool:
	for culture: String in state.cultures:
		if state.cultures[culture].name == name:
			return true
	return false


static func _month_number(state: GameState) -> int:
	return state.calendar.year * 12 + state.calendar.month
