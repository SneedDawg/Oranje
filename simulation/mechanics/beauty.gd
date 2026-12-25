class_name BeautyMechanic
extends RefCounted
## What each people finds beautiful, kept under "prizes" in its entry: trait -> character. Tastes change slowly, and
## always for a reason. Admired traits spread faster within a people (see DriftMechanic). They never decide who marries
## whom. Runs once a year, in January.


static func run(state: GameState) -> void:
	if state.calendar.month != 1:
		return
	var rules: Dictionary = state.rules.beauty
	for culture: String in state.cultures.keys():
		if AssimilationMechanic.is_mixed(state, culture) or state.cultures[culture].get("gone", false):
			continue
		var since: int = state.cultures[culture].get("taste", {}).get("year", int(state.rules.start.year))
		if state.calendar.year - since >= rules.settled_years and state.rng.randf() < rules.chance_yearly:
			change(state, culture)


static func change(state: GameState, culture: String) -> void:
	var rules: Dictionary = state.rules.beauty
	var pops := Chronicle.pops_of(state, culture)
	if DriftMechanic.people_in(pops) < rules.min_people:
		return
	var idea := _from_hunger(state, pops)
	if idea.is_empty() and state.rng.randf() < rules.pride:
		idea = _from_pride(state, culture, pops)
	if idea.is_empty():
		idea = _from_the_high_born(state, pops)
	var prizes: Dictionary = state.cultures[culture].get_or_add("prizes", {})
	if idea.is_empty() or prizes.get(idea.trait, "") == idea.letter:
		return
	if not prizes.has(idea.trait) and prizes.size() >= rules.most:
		prizes.erase(prizes.keys()[0])   ## The oldest goes out of fashion.
	prizes.erase(idea.trait)
	prizes[idea.trait] = idea.letter
	var words := DriftMechanic.trait_words(state, Genes.slot_index(state, idea.trait), idea.letter)
	state.cultures[culture].taste = {"year": state.calendar.year, "words": words, "why": idea.why}
	Chronicle.note(state, culture, "The %s began to admire %s. %s" % [state.cultures[culture].name, words, idea.why])


# --- Reasons ---

static func _from_hunger(state: GameState, pops: Array[Pop]) -> Dictionary:
	var food := 0.0
	for pop in pops:
		food += pop.food * pop.size
	if food / DriftMechanic.people_in(pops) >= state.rules.beauty.hungry_below:
		return {}
	return {"trait": "build", "letter": "e", "why": "Food was short, and only the well-off could look well fed."}


static func _from_pride(state: GameState, culture: String, pops: Array[Pop]) -> Dictionary:
	## People whom the law ranks low come to admire what sets them apart from those on top.
	var country := _where_most_live(state, pops)
	if country == "" or CasteMechanic.rank(state, country, culture) >= CasteMechanic.TOP_RANK:
		return {}
	var first: String = state.countries[country].first_people
	var slot := _any_slot(state)
	var own := DriftMechanic.most_common_trait(pops, slot)
	if own.letter == state.cultures[first].genes[slot] or _is_nothing(state, slot, own.letter):
		return {}
	return {"trait": state.gene_slots[slot].name, "letter": own.letter,
		"why": "The law of %s ranked them low, and they took pride in what set them apart from the %s." % [state.countries[country].name, state.cultures[first].name]}


static func _from_the_high_born(state: GameState, pops: Array[Pop]) -> Dictionary:
	## Someone rich who lives among them sets the fashion.
	var homes := {}
	for pop in pops:
		homes[pop.province] = true
	var rich: Array[Pop] = []
	for home: String in homes:
		for pop in state.provinces[home].pops:
			if state.classes[pop.pop_class].rank >= 2:
				rich.append(pop)
	if rich.is_empty():
		return {}
	var model := rich[state.rng.randi_range(0, rich.size() - 1)]
	var slot := _any_slot(state)
	if _is_nothing(state, slot, model.genes[slot]):
		return {}
	var country: String = state.provinces[model.province].owner
	if country != "" and state.countries[country].first_people == model.culture and CasteMechanic.rank(state, country, pops[0].culture) < CasteMechanic.TOP_RANK:
		return {"trait": state.gene_slots[slot].name, "letter": model.genes[slot],
			"why": "The law of %s put the %s on top, and their looks carried prestige." % [state.countries[country].name, state.cultures[model.culture].name]}
	return {"trait": state.gene_slots[slot].name, "letter": model.genes[slot], "why": "The fashion began among the %s %s of %s." % [
		state.cultures[model.culture].name, state.classes[model.pop_class].name.to_lower(), state.provinces[model.province].name]}


static func _any_slot(state: GameState) -> int:
	## Anything one can see on a person.
	var slots: Array[int] = []
	for i in state.gene_slots.size():
		if not state.gene_slots[i].name in ["table", "music", "homes", "garment", "trim"]:
			slots.append(i)
	return slots[state.rng.randi_range(0, slots.size() - 1)]


static func _is_nothing(state: GameState, slot: int, letter: String) -> bool:
	## True for what nobody would remark on, such as middling height.
	return letter in state.gene_slots[slot].get("never_famous", []) or Genes.word(state, state.gene_slots[slot].name, letter).begins_with("no ")


static func _where_most_live(state: GameState, pops: Array[Pop]) -> String:
	var people := {}
	var best := ""
	for pop in pops:
		var owner: String = state.provinces[pop.province].owner
		people[owner] = people.get(owner, 0.0) + pop.size
		if people[owner] > people.get(best, 0.0):
			best = owner
	return best


# --- What it does ---

static func someone_admired(state: GameState, culture: String, body: Array[int], models: Array) -> Dictionary:
	## {model, slot} of someone nearby with a trait this people admires, or empty.
	var prizes: Dictionary = state.cultures[culture].get("prizes", {})
	if prizes.is_empty():
		return {}
	var admired: String = prizes.keys()[state.rng.randi_range(0, prizes.size() - 1)]
	var slot := Genes.slot_index(state, admired)
	if slot in body:
		for model: Pop in models:
			if Looks.share(model, slot, prizes[admired]) * model.size >= state.rules.pops.fewest_move:
				return {"model": model, "slot": slot, "letter": prizes[admired]}
	return {}


static func of_both(state: GameState, a: String, b: String) -> Dictionary:
	## A people born of two admires one thing from each.
	var result := {}
	for parent: String in [a, b]:
		var prizes: Dictionary = state.cultures[parent].get("prizes", {})
		var left := prizes.keys().filter(func(admired: String) -> bool: return not result.has(admired))
		if not left.is_empty():
			var admired: String = left[state.rng.randi_range(0, left.size() - 1)]
			result[admired] = prizes[admired]
	return result


static func describe(state: GameState, culture: String) -> String:
	var parts: Array[String] = []
	var prizes: Dictionary = state.cultures[culture].get("prizes", {})
	for admired: String in prizes:
		parts.append(DriftMechanic.trait_words(state, Genes.slot_index(state, admired), prizes[admired]))
	if parts.is_empty():
		return ""
	var text := "They admire %s." % Chronicle.join_words(parts)
	var taste: Dictionary = state.cultures[culture].get("taste", {})
	if not taste.is_empty():
		text += " They have admired %s since %d. %s" % [taste.words, taste.year, taste.why]
	return text
