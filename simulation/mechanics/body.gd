class_name BodyMechanic
extends RefCounted
## Height, build and the small marks of a people. The genes set how tall a pop could be, and food and comfort in
## childhood add or take a few centimetres. Nothing else in the game depends on it. Runs once a year, in January.


static func run(state: GameState) -> void:
	if state.calendar.month != 1:
		return
	var rules: Dictionary = state.rules.body
	for province: Province in state.provinces.values():
		for pop in state.everyone_in(province):
			var living := pop.living_standard
			if province.owner == "":
				living += 1.0 - state.rules.stateless.living_standard   ## Used to life off the market. See births.
			var heading: float = clampf((living - 1.0) * rules.for_living - (1.0 - pop.food) * rules.for_hunger, -rules.most_lost, rules.most_gained)
			pop.growth += (heading - pop.growth) * rules.grows_yearly


static func height(state: GameState, pop: Pop) -> float:
	## Centimetres, for a grown man.
	var place := Genes.slot_index(state, "height")
	var slot: Dictionary = state.gene_slots[place]
	var steps := 0.0
	for letter: String in Looks.of(pop, place):
		steps += Genes.color_index(slot, letter) * Looks.share(pop, place, letter)
	return slot.shortest_cm + slot.step_cm * steps + pop.growth


static func average_height(state: GameState, pops: Array[Pop]) -> float:
	var total := 0.0
	for pop in pops:
		total += height(state, pop) * pop.size
	return total / maxf(DriftMechanic.people_in(pops), 1.0)


# --- Words ---

static func describe(state: GameState, pop: Pop) -> String:
	## For the details of one pop.
	var words := {}
	for i in state.gene_slots.size():
		if not state.gene_slots[i].get("drawn", true):
			words[state.gene_slots[i].name] = Genes.word(state, state.gene_slots[i].name, pop.genes[i])
	return "Height: men about %d cm%s\nBody: %s, %s\nTable: %s\nMusic: %s\nHomes: %s" % [
		roundi(height(state, pop)), _change(pop.growth), words.build, words.mark, words.table, words.music, words.homes]


static func describe_people(state: GameState, pops: Array[Pop]) -> String:
	## For the encyclopedia.
	if pops.is_empty():
		return ""
	var everyone: Array[Pop] = []
	for province: Province in state.provinces.values():
		everyone.append_array(state.everyone_in(province))
	var own := average_height(state, pops)
	var gap := roundi(own - average_height(state, everyone))
	var growth := 0.0
	for pop in pops:
		growth += pop.growth * pop.size
	growth /= maxf(DriftMechanic.people_in(pops), 1.0)
	var text := "Average height of men: %d cm%s, %s." % [roundi(own), _change(growth),
		"the same as the world average" if gap == 0 else "%d cm %s the world average" % [absi(gap), "above" if gap > 0 else "below"]]
	var build := DriftMechanic.most_common_trait(pops, Genes.slot_index(state, "build"))
	var mark := DriftMechanic.most_common_trait(pops, Genes.slot_index(state, "mark"))
	var common := [Genes.word(state, "build", build.letter)]
	if not Genes.word(state, "mark", mark.letter).begins_with("no "):
		common.append(Genes.word(state, "mark", mark.letter))
	return text + " Common among them: %s." % Chronicle.join_words(common)


static func _change(growth: float) -> String:
	return "" if absf(growth) < 0.5 else " (%+.1f from %s)" % [growth, "good living" if growth > 0.0 else "poor living"]
