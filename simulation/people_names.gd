class_name PeopleNames
extends RefCounted
## Names a people born from two others. A name may join parts of the parents' names, come from the province,
## or come from the land around it. Names too close to an existing people are thrown out.
## The endings, words and weights are under "names" in data/encyclopedia.json.


static func choose(state: GameState, province: Province, a: String, b: String) -> Dictionary:
	## Returns {start, end}. Together they are the name, and later peoples can borrow either part.
	var good: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	for choice in candidates(state, province, a, b):
		if not too_close(state, choice.start + choice.end):
			good.append(choice)
			weights.append(state.texts.names.weights[choice.kind])
	if not good.is_empty():
		return good[state.rng.rand_weighted(weights)]
	## Every short name is taken, so the province is named as well.
	var choices := candidates(state, province, a, b)
	for before: String in ["", "New ", "Upper ", "Lower ", "Far "]:
		for i in [3, 0, 1]:
			var name: String = "%s%s %s" % [before, province.name, choices[i].start + choices[i].end]
			if not BlendingMechanic.name_taken(state, name):
				return {"start": name, "end": ""}
	return {"start": province.name + " " + choices[3].start, "end": choices[3].end}


static func candidates(state: GameState, province: Province, a: String, b: String) -> Array[Dictionary]:
	var first: Dictionary = state.cultures[a]
	var second: Dictionary = state.cultures[b]
	var result: Array[Dictionary] = [
		{"kind": "joined", "start": first.name_start, "end": second.name_end},
		{"kind": "joined", "start": second.name_start, "end": first.name_end},
		_from_place(state, province, a, b),
		_from_land(state.texts.names.land[province.ground]),
	]
	if Routes.is_coast(state, province.id):
		result.append(_from_land(state.texts.names.coast))
	return result


static func too_close(state: GameState, name: String) -> bool:
	## True when a player could mistake it for a people that exists or once did.
	for culture: String in state.cultures:
		if letters_apart(name.to_lower(), str(state.cultures[culture].name).to_lower()) < state.texts.names.letters_apart:
			return true
	return false


static func letters_apart(a: String, b: String) -> int:
	## How many letters must be added, dropped or changed to turn one word into the other.
	var row := range(b.length() + 1)
	for i in a.length():
		var before := row
		row = [i + 1]
		for j in b.length():
			row.append(mini(mini(before[j + 1], row[j]) + 1, before[j] + int(a[i] != b[j])))
	return row[-1]


static func _from_place(state: GameState, province: Province, a: String, b: String) -> Dictionary:
	## Port Merrow gives Merrower, Kinoke gives Kinokan and Suikerbaai gives Suikerban.
	var stem: String = province.name.replace("-", " ").split(" ")[-1]
	var last := stem.right(1)
	if last in "aeiou":
		return {"kind": "place", "start": stem.rstrip("aeiou"), "end": "an"}
	var settlers := "old_world" in Ancestry.families_of(state, a) or "old_world" in Ancestry.families_of(state, b)
	return {"kind": "place", "start": stem, "end": state.texts.names.settler_ending if settlers else state.texts.names.native_ending}


static func _from_land(word: String) -> Dictionary:
	return {"kind": "land", "start": word.trim_suffix("folk"), "end": "folk" if word.ends_with("folk") else ""}
