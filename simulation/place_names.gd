class_name PlaceNames
extends RefCounted
## What the owner of a province calls it. The names are in data/province_names.json, and most provinces have none.
## Only the name that is shown changes. The id, and the name of the area, stay as they are.


static func give(state: GameState, province: Province) -> void:
	## Call when the province has a new owner, or its owner a new primary people.
	province.name = name_for(state, province, state.countries[province.owner].first_people if state.countries.has(province.owner) else "")


static func name_for(state: GameState, province: Province, people: String) -> String:
	## The people's own name for it, then that of its closest family, then the usual name.
	var names: Dictionary = state.place_names.get(province.id, {})
	if names.is_empty() or not state.cultures.has(people):
		return province.base_name
	for speaker in speakers(state, people):
		if names.has(speaker):
			return names[speaker]
	return province.base_name


static func speakers(state: GameState, people: String) -> Array[String]:
	## Whose names a people uses, in order. One that grew out of another during the game also uses its parent's.
	## Mixed peoples have two parents, so they use only the names of the families both share.
	var result: Array[String] = [people]
	var parents: Array = state.cultures[people].get("parents", [])
	while parents.size() == 1 and state.cultures.has(parents[0]) and not parents[0] in result:
		result.append(parents[0])
		parents = state.cultures[parents[0]].get("parents", [])
	result.append_array(Ancestry.families_of(state, people))
	return result
