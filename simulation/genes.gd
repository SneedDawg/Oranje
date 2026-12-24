class_name Genes
extends RefCounted
## Reads, varies and mixes gene codes. Codes only decide how a pop looks.
## The meaning of each character is in data/portraits.json, under "slots".

const DIGITS := "0123456789"
const CAPITALS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"


static func problem_with(slots: Array, genes: String) -> String:
	## Empty if the code is fine, otherwise what is wrong with it in plain words.
	if slots.is_empty():
		return "data/portraits.json is missing or has a typing mistake"
	if genes.length() != slots.size():
		return "\"%s\" should have %d characters" % [genes, slots.size()]
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var known: bool = slot.letters.has(genes[i]) if slot.kind == "pick" else color_index(slot, genes[i]) >= 0
		if not known:
			return "\"%s\": character %d, \"%s\", is not a choice for %s" % [genes, i + 1, genes[i], slot.name]
	return ""


static func color_index(slot: Dictionary, letter: String) -> int:
	## Digits count from 0. Capitals count from A. Returns -1 if there is no such colour.
	var index := (CAPITALS if slot.kind == "ring" else DIGITS).find(letter)
	return index if index < choices(slot) else -1


static func choices(slot: Dictionary) -> int:
	## How many steps a ramp or ring has. A trait that is not drawn has names and no colours.
	return slot.get("colors", slot.names).size()


static func blend(state: GameState, a: String, b: String, luck := true) -> String:
	## A child of two codes. Without luck, colours land exactly halfway and picks follow the first parent.
	var child := ""
	for i in state.gene_slots.size():
		var slot: Dictionary = state.gene_slots[i]
		var copies: bool = slot.kind == "pick" or (luck and state.rng.randf() < slot.get("takes_after_parent", 0.0))
		if copies:
			child += b[i] if luck and state.rng.randf() < 0.5 else a[i]
			continue
		var count := choices(slot)
		var from := color_index(slot, a[i])
		var gap := float(color_index(slot, b[i]) - from)
		if slot.kind == "ring":
			gap = wrapf(gap, -count / 2.0, count / 2.0)
			var nudge := state.rng.randf_range(-0.49, 0.49) if luck else 0.0
			child += CAPITALS[posmod(roundi(from + gap / 2.0 + nudge), count)]
		else:
			var nudge := state.rng.randf_range(-1.0, 1.0) if luck else 0.0
			var shade := DIGITS[clampi(roundi(from + gap / 2.0 + nudge), 0, count - 1)]
			child += a[i] if shade in slot.get("rare", []) and shade != b[i] else shade
	return child


static func vary(state: GameState, genes: String, varies := {}) -> String:
	## The same customs with a slightly different body. "varies" lists what is found among a people,
	## such as {"hair": "567"}. Half of the pops have the usual look for each trait anyway.
	var result := ""
	for i in state.gene_slots.size():
		var slot: Dictionary = state.gene_slots[i]
		if slot.part == "custom":
			result += genes[i]
		elif not varies.is_empty():
			var choices: String = varies.get(slot.name, genes[i])
			result += genes[i] if state.rng.randf() < 0.5 else choices[state.rng.randi_range(0, choices.length() - 1)]
		elif slot.kind == "pick":
			var letters: Array = slot.letters.keys().filter(func(letter: String) -> bool: return not letter in slot.get("rare", []))
			result += letters[state.rng.randi_range(0, letters.size() - 1)] if state.rng.randf() < 0.25 else genes[i]
		else:
			result += DIGITS[clampi(color_index(slot, genes[i]) + state.rng.randi_range(-1, 1), 0, choices(slot) - 1)]
	return result


static func with_customs_of(state: GameState, body: String, customs: String) -> String:
	## What a pop looks like after taking up another people's ways.
	var result := ""
	for i in state.gene_slots.size():
		result += customs[i] if state.gene_slots[i].part == "custom" else body[i]
	return result


static func most_common(codes: Array[String]) -> String:
	## The typical code of a group: the most frequent character in each place.
	var result := ""
	for i in codes[0].length():
		var counts := {}
		var best := codes[0][i]
		for code in codes:
			counts[code[i]] = counts.get(code[i], 0) + 1
			if counts[code[i]] > counts.get(best, 0):
				best = code[i]
		result += best
	return result


static func cloth_color(state: GameState, genes: String) -> String:
	for i in state.gene_slots.size():
		if state.gene_slots[i].kind == "ring":
			return state.gene_slots[i].colors[color_index(state.gene_slots[i], genes[i])]
	return "#888888"


static func slot_index(state: GameState, slot_name: String) -> int:
	for i in state.gene_slots.size():
		if state.gene_slots[i].name == slot_name:
			return i
	return -1


static func word(state: GameState, slot_name: String, letter: String) -> String:
	## What a character means, in words, such as "auburn" or "long braids".
	var slot: Dictionary = state.gene_slots[slot_index(state, slot_name)]
	if slot.kind == "pick":
		return slot.letters[letter]
	return slot.names[color_index(slot, letter)]


static func drawn(slots: Array, genes: String) -> String:
	## Only the characters that a portrait shows.
	var result := ""
	for i in slots.size():
		if slots[i].get("drawn", true):
			result += genes[i]
	return result


static func described(slots: Array, genes: String) -> String:
	## Only the characters that a portrait does not show.
	var result := ""
	for i in slots.size():
		if not slots[i].get("drawn", true):
			result += genes[i]
	return result


static func with_letter(genes: String, index: int, letter: String) -> String:
	return genes.substr(0, index) + letter + genes.substr(index + 1)
