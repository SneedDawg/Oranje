class_name DriftMechanic
extends RefCounted
## Looks spread within a people by chance and by taste. Small, isolated groups grow alike,
## peoples become known for a trait, and a community cut off for long enough becomes a new people.
## Runs once a year, in January.


static func run(state: GameState) -> void:
	var plan := {}
	look_around(state, plan)
	spread(state, plan)
	count_traits(state, plan)
	judge(state, plan)
	part_ways(state)


static func look_around(state: GameState, plan: Dictionary) -> void:
	## Step 1. The plan is shared with step 2.
	if state.calendar.month != 1:
		return
	var by_province := {}
	var civilians := {}
	plan.by_province = by_province
	plan.civilians = civilians
	for province: Province in state.provinces.values():
		by_province[province.id] = _pops_by_culture(state, province)
		civilians[province.id] = province.people_by("culture")


static func spread(state: GameState, plan: Dictionary, first := 0, last := 1 << 30) -> void:
	## Step 2. first and last pick a run of provinces.
	if state.calendar.month != 1:
		return
	var by_province: Dictionary = plan.by_province
	var civilians: Dictionary = plan.civilians
	for province: Province in state.provinces.values().slice(first, last):
		for culture: String in by_province[province.id]:
			_spread_traits(state, province, culture, by_province)
			_count_years_apart(state, province, culture, by_province[province.id][culture], civilians)


static func count_traits(state: GameState, plan: Dictionary, first := 0, last := 1 << 30) -> void:
	## Step 3. first and last pick a run of provinces. Soldiers are counted with the first.
	if state.calendar.month != 1:
		return
	if not plan.has("traits"):
		plan.traits = _no_traits(state)
	_add_traits(state, plan.traits, state.provinces.values().slice(first, last), first == 0)


static func judge(state: GameState, plan: Dictionary, first := 0, last := 1 << 30) -> void:
	## Step 4. first and last pick a run of peoples.
	if state.calendar.month == 1:
		_judge_peoples(state, plan.traits, state.cultures.keys().slice(first, last), false)


static func part_ways(state: GameState, first := 0, last := 1 << 30) -> void:
	## Step 5. first and last pick a run of provinces.
	if state.calendar.month != 1:
		return
	for province: Province in state.provinces.values().slice(first, last):
		_found_offshoots(state, province)


static func _pops_by_culture(state: GameState, province: Province) -> Dictionary:
	var groups := {}
	for pop in state.everyone_in(province):
		groups.get_or_add(pop.culture, []).append(pop)
	return groups


# --- Traits spreading ---

static func _spread_traits(state: GameState, province: Province, culture: String, by_province: Dictionary) -> void:
	var rules: Dictionary = state.rules.drift
	var body: Array[int] = []
	for i in state.gene_slots.size():
		if state.gene_slots[i].part == "body":
			body.append(i)
	var next_door: Array = []
	for neighbour in province.neighbours:
		next_door.append_array(by_province[neighbour].get(culture, []))
	for pop: Pop in by_province[province.id][culture]:
		var families := maxf(1.0, pop.size / state.rules.pops.normal_size)   ## Each hundred people may copy someone.
		var copies: float = families * rules.copy_chance_yearly
		for i in floori(copies) + int(state.rng.randf() < fposmod(copies, 1.0)):
			_copy_someone(state, culture, pop, by_province[province.id][culture], next_door, body, 1.0 / families)


static func _copy_someone(state: GameState, culture: String, pop: Pop, here: Array, next_door: Array, body: Array[int], amount: float) -> void:
	## amount: the share of the pop that takes on the look.
	var rules: Dictionary = state.rules.drift
	var models := here
	if not next_door.is_empty() and state.rng.randf() < rules.from_neighbours:
		models = next_door
	var model: Pop = models[state.rng.rand_weighted(PackedFloat32Array(models.map(func(other: Pop) -> float: return other.size)))]
	var slot: int = body[state.rng.randi_range(0, body.size() - 1)]
	var seen := ""
	if state.rng.randf() < rules.admired_spread:   ## What people admire is copied more often.
		var admired := BeautyMechanic.someone_admired(state, culture, body, models)
		if not admired.is_empty():
			model = admired.model
			slot = admired.slot
			seen = admired.letter
	if seen == "":
		seen = Looks.pick(state, model, slot)
	var own := Looks.pick(state, pop, slot)
	if own != seen and not _taste_refuses(state, culture, slot, own, seen):
		Looks.shift(state, pop, slot, own, seen, amount)


static func _taste_refuses(state: GameState, culture: String, slot: int, own: String, other: String) -> bool:
	## A people sometimes holds on to a trait it prizes.
	var prized: String = state.cultures[culture].get("prizes", {}).get(state.gene_slots[slot].name, "")
	return own == prized and other != prized and state.rng.randf() < state.rules.drift.taste_strength


# --- Famous traits ---

static func update_fame(state: GameState, at_start := false) -> void:
	## Looks at each people as a whole, then at each of its communities.
	## What is already true when the game starts counts at once and is not news.
	var traits := _no_traits(state)
	_add_traits(state, traits, state.provinces.values(), true)
	_judge_peoples(state, traits, state.cultures.keys(), at_start)


static func _no_traits(state: GameState) -> Dictionary:
	var slots: Array[int] = []
	for slot in state.gene_slots.size():
		if state.gene_slots[slot].has("famous_for"):
			slots.append(slot)
	return {"slots": slots, "everyone": {"people": 0.0, "traits": {}}, "by_culture": {}}


static func _add_traits(state: GameState, traits: Dictionary, provinces: Array, and_soldiers: bool) -> void:
	## traits.by_culture: culture -> its count, and one count for each province in "places".
	for province: Province in provinces:
		for pop in province.pops:
			_count_traits(pop, traits.slots, traits.everyone, traits.by_culture)
	if and_soldiers:
		for unit: ArmyUnit in state.units.values():
			_count_traits(unit.pop, traits.slots, traits.everyone, traits.by_culture)


static func _judge_peoples(state: GameState, traits: Dictionary, cultures: Array, at_start: bool) -> void:
	## traits: from _add_traits.
	var slots: Array[int] = traits.slots
	var everyone: Dictionary = traits.everyone
	var by_culture: Dictionary = traits.by_culture
	for culture: String in cultures:
		if AssimilationMechanic.is_mixed(state, culture) or not by_culture.has(culture):
			continue
		var own: Dictionary = by_culture[culture]
		for slot in slots:
			_judge(state, culture, slot, own, own, everyone, "", at_start)
			var places := {}
			for place: String in own.places:
				places[place] = true
			for key: String in state.cultures[culture].get("famous", {}):
				if key.begins_with(state.gene_slots[slot].name + "/") and not key.ends_with("/"):
					places[key.get_slice("/", 1)] = true   ## Known there once, perhaps gone now.
			for place: String in places:
				_judge(state, culture, slot, own.places.get(place, {"people": 0.0, "traits": {}}), own, everyone, place, at_start)


static func _count_traits(pop: Pop, slots: Array[int], everyone: Dictionary, by_culture: Dictionary) -> void:
	## A count is {people, traits}, where traits is slot -> character -> people.
	if not by_culture.has(pop.culture):
		by_culture[pop.culture] = {"people": 0.0, "traits": {}, "places": {}}
	var own: Dictionary = by_culture[pop.culture]
	if not own.places.has(pop.province):
		own.places[pop.province] = {"people": 0.0, "traits": {}}
	for count: Dictionary in [everyone, own, own.places[pop.province]]:
		count.people += pop.size
		for slot in slots:
			var letters: Dictionary = count.traits.get_or_add(slot, {})
			for letter: String in Looks.of(pop, slot):
				letters[letter] = letters.get(letter, 0.0) + pop.size * Looks.share(pop, slot, letter)


static func _judge(state: GameState, culture: String, slot: int, group: Dictionary, own: Dictionary, everyone: Dictionary, place: String, at_start: bool) -> void:
	## An empty place means the whole people.
	var rules: Dictionary = state.rules.drift
	var fame: Dictionary = state.cultures[culture].get_or_add("famous", {})
	var name: String = state.gene_slots[slot].name
	var key := "%s/%s" % [name, place]
	var letters: Dictionary = group.traits.get(slot, {})
	if fame.has(key):
		if letters.get(fame[key], 0.0) / max(group.people, 1.0) < rules.forgotten_below:
			var lost: String = fame[key]
			fame.erase(key)
			_announce(state, culture, place, "%s are no longer known for their %s." % [_who(state, culture, place), trait_words(state, slot, lost)])
		return
	var building: Dictionary = state.cultures[culture].get_or_add("fame_building", {})   ## Years each trait has stood out.
	if group.people < rules.min_people:
		building.erase(key)
		return
	var common := ""
	for letter: String in letters:
		if common == "" or letters[letter] > letters[common]:
			common = letter
	var elsewhere: float = everyone.traits[slot][common] - own.traits[slot].get(common, 0.0)
	if letters[common] / group.people < rules.famous_above \
			or elsewhere / max(everyone.people - own.people, 1.0) >= rules.others_below \
			or common in state.gene_slots[slot].get("never_famous", []):
		building.erase(key)
		return
	building[key] = building.get(key, 0) + 1
	if building[key] < rules.famous_after_years and not at_start:
		return
	if place != "" and fame.get(name + "/", "") == common:
		return
	building.erase(key)
	fame[key] = common
	if at_start:
		return
	if place == "":
		state.cultures[culture].genes = Genes.with_letter(state.cultures[culture].genes, slot, common)
	_announce(state, culture, place, "%s are now known for their %s." % [_who(state, culture, place), trait_words(state, slot, common)])


static func most_common_trait(pops: Array, slot: int) -> Dictionary:
	## Returns {letter, share}, counted by people.
	var counts := Looks.among(pops, slot)
	var best := ""
	for letter: String in counts:
		if best == "" or counts[letter] > counts[best]:
			best = letter
	return {"letter": best, "share": counts.get(best, 0.0) / max(people_in(pops), 1.0)}


static func share_with(pops: Array, slot: int, letter: String) -> float:
	var total := 0.0
	for pop: Pop in pops:
		total += pop.size * Looks.share(pop, slot, letter)
	return total / max(people_in(pops), 1.0)


static func people_in(pops: Array) -> float:
	var total := 0.0
	for pop: Pop in pops:
		total += pop.size
	return total


static func trait_words(state: GameState, slot: int, letter: String) -> String:
	var words := Genes.word(state, state.gene_slots[slot].name, letter)
	if state.gene_slots[slot].name == "dye":
		words += " cloth"
	return state.gene_slots[slot].get("famous_for", "%s") % words


static func _who(state: GameState, culture: String, place: String) -> String:
	var name: String = state.cultures[culture].name
	return "The " + name if place == "" else "The %s of %s" % [name, state.provinces[place].name]


static func _announce(state: GameState, culture: String, place: String, text: String) -> void:
	## News of one community stays in its country. News of a whole people goes wherever it lives.
	Chronicle.note(state, culture, text)
	if place == "":
		Chronicle.tell_countries(state, culture, text)
	else:
		state.log_event(state.provinces[place].owner, text, "culture", place, culture)


# --- Communities growing apart ---

static func _count_years_apart(state: GameState, province: Province, culture: String, pops: Array, civilians: Dictionary) -> void:
	## A community with kin next door never drifts away from them.
	for neighbour in province.neighbours:
		if civilians[neighbour].get(culture, 0.0) >= state.rules.pops.normal_size:
			province.years_apart[culture] = 0.0
			return
	var newcomers := 0.0
	for pop: Pop in pops:
		if pop.months_here < 12:
			newcomers += pop.size / state.rules.pops.normal_size
	var change: float = 1.0 - newcomers * state.rules.drift.newcomer_sets_back_years
	province.years_apart[culture] = maxf(0.0, province.years_apart.get(culture, 0.0) + change)


static func _found_offshoots(state: GameState, province: Province) -> void:
	var rules: Dictionary = state.rules.drift
	var here := province.people_by("culture")
	for culture: String in province.years_apart.keys():
		if not here.has(culture):
			province.years_apart.erase(culture)
		elif province.years_apart[culture] >= rules.apart_years and here[culture] >= rules.min_people \
				and not AssimilationMechanic.is_mixed(state, culture) and here[culture] < Chronicle.people_of(state, culture) * 0.5:
			_found_offshoot(state, province, culture, int(province.years_apart[culture]))


static func _found_offshoot(state: GameState, province: Province, parent: String, years: int) -> void:
	var old: Dictionary = state.cultures[parent]
	var name := "%s %s" % [province.name, old.name]
	if BlendingMechanic.name_taken(state, name):
		return
	var members: Array[Pop] = province.pops.filter(func(pop: Pop) -> bool: return pop.culture == parent)
	var genes := _changed_customs(state, Looks.most_common(members))
	var id := "%s@%s" % [parent, province.id]
	while state.cultures.has(id):
		id += "_"
	state.cultures[id] = {"name": name, "name_start": old.name_start, "name_end": old.name_end, "color": Genes.cloth_color(state, genes),
		"genes": genes, "parents": [parent], "ancestry": Ancestry.of_culture(state, parent), "ancestors": BlendingMechanic.ancestors(state, parent),
		"prizes": old.get("prizes", {}).duplicate(), "homes": [province.id], "born": state.calendar.year}
	Chronicle.describe_offshoot(state, province, id, years)
	for pop in members:
		pop.culture = id
		pop.genes = Genes.with_customs_of(state, pop.genes, genes)
	province.years_apart.erase(parent)
	var news := "After %d years apart, the %s of %s have become a people of their own, the %s." % [years, old.name, province.name, name]
	state.log_event(province.owner, news, "people", province.id, id)
	state.log_abroad(province.owner, news, province.id, id)
	Chronicle.note(state, id, news)
	Chronicle.note(state, parent, news)


static func _changed_customs(state: GameState, genes: String) -> String:
	## A neighbouring dye, and one other custom swapped for something new.
	var picks: Array[int] = []
	for i in state.gene_slots.size():
		var slot: Dictionary = state.gene_slots[i]
		if slot.part != "custom":
			continue
		if slot.kind == "ring":
			var step := 1 if state.rng.randf() < 0.5 else -1
			genes = Genes.with_letter(genes, i, Genes.CAPITALS[posmod(Genes.color_index(slot, genes[i]) + step, slot.colors.size())])
		else:
			picks.append(i)
	var changed: int = picks[state.rng.randi_range(0, picks.size() - 1)]
	var choices: Array = state.gene_slots[changed].letters.keys()
	choices.erase(genes[changed])
	return Genes.with_letter(genes, changed, choices[state.rng.randi_range(0, choices.size() - 1)])
