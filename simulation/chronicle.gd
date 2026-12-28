class_name Chronicle
extends RefCounted
## Keeps each people's history for the encyclopedia. It watches the world and changes nothing in it.
## Each entry in a culture's "history" is {date, text}.

const CLEAR_LEAD := 0.05   ## A new largest people must lead by this share of the province.


static func begin(state: GameState) -> void:
	for province: Province in state.provinces.values():
		province.leading_culture = province.largest_culture()
	for culture: String in state.cultures:
		state.cultures[culture].homes = homes_of(state, culture)
	DriftMechanic.update_fame(state, true)


static func note(state: GameState, culture: String, text: String) -> void:
	state.cultures[culture].get_or_add("history", []).append({"date": state.calendar.text(), "text": text})


static func tell_countries(state: GameState, culture: String, text: String) -> void:
	## News for every country where this people lives.
	var told := {}
	for home in homes_of(state, culture):
		if state.provinces[home].owner != "":
			told[state.provinces[home].owner] = true
	for country: String in told:
		state.log_event(country, text, "culture", "", culture)


static func run(state: GameState) -> void:
	## A yearly count of who lives where.
	if state.calendar.month != 1:
		return
	var homes := {}   ## Culture -> the provinces where it lives, for everyone at once.
	var people := {}
	for province: Province in state.provinces.values():
		var here := province.people_by("culture")
		for culture: String in here:
			homes.get_or_add(culture, []).append(province.id)
			people[culture] = people.get(culture, 0.0) + here[culture]
	for unit: ArmyUnit in state.units.values():
		people[unit.pop.culture] = people.get(unit.pop.culture, 0.0) + unit.pop.size
	for culture: String in state.cultures:
		if not AssimilationMechanic.is_mixed(state, culture):
			_note_homes(state, culture, homes.get(culture, []), people.get(culture, 0.0))
	for province: Province in state.provinces.values():
		_note_leader(state, province)


static func _note_homes(state: GameState, culture: String, homes: Array, people: float) -> void:
	var entry: Dictionary = state.cultures[culture]
	var known: Array = entry.get_or_add("homes", [])
	for home: String in homes:
		if not home in known:
			known.append(home)
			note(state, culture, "%s families settled in %s." % [entry.name, state.provinces[home].name])
	var gone := people <= 0.0
	if gone and not entry.get("gone", false):
		note(state, culture, "The last %s communities disappeared." % entry.name)
	entry.gone = gone


static func _note_leader(state: GameState, province: Province) -> void:
	var people := province.people_by("culture")
	var leader := province.largest_culture()
	var before := province.leading_culture
	if leader == "" or leader == before or AssimilationMechanic.is_mixed(state, leader):
		return
	if people[leader] - people.get(before, 0.0) < province.population() * CLEAR_LEAD:
		return
	province.leading_culture = leader
	# A people that simply took a new name has not been overtaken.
	if before == "" or before in state.cultures[leader].get("parents", []) and not people.has(before):
		return
	var news := "The %s overtook the %s as the largest people in %s." % [state.cultures[leader].name, state.cultures[before].name, province.name]
	note(state, leader, news)
	note(state, before, news)
	state.log_event(province.owner, news, "culture", province.id, leader)


static func homes_of(state: GameState, culture: String) -> Array[String]:
	var homes: Array[String] = []
	for province: Province in state.provinces.values():
		for pop in province.pops:
			if pop.culture == culture:
				homes.append(province.id)
				break
	return homes


static func people_of(state: GameState, culture: String) -> float:
	## Civilians and soldiers.
	return DriftMechanic.people_in(pops_of(state, culture))


static func pops_of(state: GameState, culture: String) -> Array[Pop]:
	var result: Array[Pop] = []
	for province: Province in state.provinces.values():
		for pop in province.pops:
			if pop.culture == culture:
				result.append(pop)
	for unit: ArmyUnit in state.units.values():
		if unit.pop.culture == culture:
			result.append(unit.pop)
	return result


# --- Descriptions of peoples born during the game ---

static func describe_mixed(state: GameState, province: Province, culture: String, members: Array[Pop], years: int) -> void:
	var entry: Dictionary = state.cultures[culture]
	var a: Dictionary = state.cultures[entry.parents[0]]
	var b: Dictionary = state.cultures[entry.parents[1]]
	var law: String = state.countries[province.owner].marriage_law if province.owner != "" else "stateless"
	var blanks := {"name": entry.name, "a": a.name, "b": b.name, "province": province.name, "year": state.calendar.year,
		"years": years, "class": _usual_class(state, members), "law": state.texts.laws.get(law, "")}
	var texts: Dictionary = state.texts.caste if entry.get("caste", false) else state.texts.mixed
	entry.origins = texts.origins.format(blanks)
	entry.character = texts.character.format(blanks)
	entry.reasons = _reasons_for_mix(state, entry.genes, a, b)


static func _usual_class(state: GameState, pops: Array[Pop]) -> String:
	var counts := {}
	var best := ""
	for pop in pops:
		counts[pop.pop_class] = counts.get(pop.pop_class, 0.0) + pop.size
		if best == "" or counts[pop.pop_class] > counts[best]:
			best = pop.pop_class
	return state.classes[best].name.to_lower()


static func _reasons_for_mix(state: GameState, genes: String, a: Dictionary, b: Dictionary) -> String:
	## Says which parent each custom came from.
	var from := {"a": [], "b": [], "both": []}
	var sentences: Array[String] = []
	for i in state.gene_slots.size():
		var slot: Dictionary = state.gene_slots[i]
		if slot.part != "custom":
			continue
		var words := Genes.word(state, slot.name, genes[i])
		if words.begins_with("no ") or not slot.get("drawn", true):
			continue
		if slot.kind == "ring":
			if genes[i] != a.genes[i] and genes[i] != b.genes[i]:
				sentences.append(state.texts.reasons.new_dye.format({"dye": words,
					"a_dye": Genes.word(state, slot.name, a.genes[i]), "b_dye": Genes.word(state, slot.name, b.genes[i])}))
				continue
			words += " cloth"
		if genes[i] == a.genes[i] and genes[i] == b.genes[i]:
			from.both.append(words)
		elif genes[i] == a.genes[i]:
			from.a.append(words)
		else:
			from.b.append(words)
	if not from.a.is_empty():
		sentences.append(state.texts.reasons.from_parent.format({"customs": join_words(from.a), "parent": a.name}))
	if not from.b.is_empty():
		sentences.append(state.texts.reasons.from_parent.format({"customs": join_words(from.b), "parent": b.name}))
	if not from.both.is_empty():
		sentences.append(state.texts.reasons.shared.format({"customs": join_words(from.both)}))
	return " ".join(sentences)


static func describe_offshoot(state: GameState, province: Province, culture: String, years: int) -> void:
	var entry: Dictionary = state.cultures[culture]
	var parent: Dictionary = state.cultures[entry.parents[0]]
	var blanks := {"name": entry.name, "parent": parent.name, "province": province.name, "year": state.calendar.year, "years": years}
	entry.origins = state.texts.offshoot.origins.format(blanks)
	entry.character = state.texts.offshoot.character.format(blanks)
	var sentences: Array[String] = []
	for i in state.gene_slots.size():
		var slot: Dictionary = state.gene_slots[i]
		if slot.part == "custom" and entry.genes[i] != parent.genes[i]:
			var ending := " cloth" if slot.kind == "ring" else ""
			sentences.append(state.texts.reasons.drifted.format({"old": Genes.word(state, slot.name, parent.genes[i]) + ending,
				"new": Genes.word(state, slot.name, entry.genes[i]) + ending}))
	entry.reasons = " ".join(sentences)


static func join_words(words: Array) -> String:
	## "a", "a and b" or "a, b and c".
	if words.size() < 2:
		return "".join(words)
	return ", ".join(words.slice(0, -1)) + " and " + words[-1]
