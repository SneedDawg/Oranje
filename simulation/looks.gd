class_name Looks
extends RefCounted
## What share of a pop's people have each look. A pop's gene code shows its most common looks, and Pop.looks holds
## the shares wherever its people differ: place in the code -> character -> share. A trait that is not listed there
## is the same for everyone. Only the body differs within a pop. Customs belong to the whole people.

const FAMILY := 5.0        ## People who look alike when a group leaves.
const LEAST := 0.0005      ## A look that fewer than 1 in 2,000 carry has died out.


static func of(pop: Pop, slot: int) -> Dictionary:
	## Character -> share, adding up to 1.
	return pop.looks[slot] if pop.looks.has(slot) else {pop.genes[slot]: 1.0}


static func share(pop: Pop, slot: int, letter: String) -> float:
	if pop.looks.has(slot):
		return pop.looks[slot].get(letter, 0.0)
	return 1.0 if pop.genes[slot] == letter else 0.0


static func put(state: GameState, pop: Pop, slot: int, shares: Dictionary) -> void:
	## Sets the shares of one trait. The gene code changes only once another look clearly leads.
	var total := 0.0
	var best := ""
	for letter: String in shares.keys():
		if shares[letter] < LEAST:
			shares.erase(letter)
			continue
		total += shares[letter]
		if best == "" or shares[letter] > shares[best]:
			best = letter
	if best == "":
		return
	for letter: String in shares:
		shares[letter] /= total
	if shares[best] - shares.get(pop.genes[slot], 0.0) >= state.rules.pops.look_leads_by or not shares.has(pop.genes[slot]):
		pop.genes = Genes.with_letter(pop.genes, slot, best)
	if shares.size() == 1:
		pop.looks.erase(slot)
	else:
		pop.looks[slot] = shares


static func join(state: GameState, pop: Pop, other: Pop, people: float) -> void:
	## Counts the looks of people who come over from another pop. Call it before Pop.absorb.
	var weight := people / maxf(pop.size + people, 0.001)
	for slot in state.gene_slots.size():
		if state.gene_slots[slot].part != "body" or not pop.looks.has(slot) and not other.looks.has(slot) and pop.genes[slot] == other.genes[slot]:
			continue
		var shares := {}
		var here := of(pop, slot)
		var there := of(other, slot)
		for letter: String in here:
			shares[letter] = here[letter] * (1.0 - weight)
		for letter: String in there:
			shares[letter] = shares.get(letter, 0.0) + there[letter] * weight
		put(state, pop, slot, shares)


static func shift(state: GameState, pop: Pop, slot: int, from: String, to: String, amount: float) -> void:
	## Some of its people take on another look.
	var shares := of(pop, slot).duplicate()
	var moved := minf(amount, shares.get(from, 0.0))
	shares[from] = shares.get(from, 0.0) - moved
	shares[to] = shares.get(to, 0.0) + moved
	put(state, pop, slot, shares)


static func pick(state: GameState, pop: Pop, slot: int) -> String:
	## The look of someone in the pop, taken at random.
	if not pop.looks.has(slot):
		return pop.genes[slot]
	var shares: Dictionary = pop.looks[slot]
	return shares.keys()[state.rng.rand_weighted(PackedFloat32Array(shares.values()))]


static func someone(state: GameState, pop: Pop) -> String:
	## The gene code of one family in the pop, taken at random.
	var genes := pop.genes
	for slot: int in pop.looks:
		genes = Genes.with_letter(genes, slot, pick(state, pop, slot))
	return genes


static func sample(state: GameState, pop: Pop) -> void:
	## Those who leave are a few families and not a copy of everyone, so a small group can look different from home.
	var families := clampi(roundi(pop.size / FAMILY), 1, 40)
	for slot: int in pop.looks.keys():
		var shares := {}
		for i in families:
			var letter := pick(state, pop, slot)
			shares[letter] = shares.get(letter, 0.0) + 1.0 / families
		put(state, pop, slot, shares)


static func among(pops: Array, slot: int) -> Dictionary:
	## Character -> people, for several pops.
	var people := {}
	for pop: Pop in pops:
		if pop.looks.has(slot):
			for letter: String in pop.looks[slot]:
				people[letter] = people.get(letter, 0.0) + pop.looks[slot][letter] * pop.size
		else:
			people[pop.genes[slot]] = people.get(pop.genes[slot], 0.0) + pop.size
	return people


static func most_common(pops: Array) -> String:
	## The typical gene code of a group, counted by people.
	var result := ""
	for slot in (pops[0] as Pop).genes.length():
		var people := among(pops, slot)
		var best := ""
		for letter: String in people:
			if best == "" or people[letter] > people[best]:
				best = letter
		result += best
	return result


static func describe(state: GameState, pop: Pop) -> String:
	## One line for each trait in which its people differ, the most common look first.
	var lines := PackedStringArray()
	for slot in state.gene_slots.size():
		if not pop.looks.has(slot):
			continue
		var shares: Dictionary = pop.looks[slot]
		var letters := shares.keys()
		letters.sort_custom(func(a: String, b: String) -> bool: return shares[a] > shares[b])
		var by_word := {}   ## Two steps of a ramp can share a name.
		for letter: String in letters:
			var word := Genes.word(state, state.gene_slots[slot].name, letter)
			by_word[word] = by_word.get(word, 0.0) + shares[letter]
		var parts := PackedStringArray()
		for word: String in by_word:
			parts.append("%s %s" % ["%d%%" % roundi(by_word[word] * 100.0) if by_word[word] >= 0.01 else "under 1%", word])
		lines.append("%s: %s" % [state.gene_slots[slot].name.capitalize(), ", ".join(parts)])
	return "\n".join(lines)
