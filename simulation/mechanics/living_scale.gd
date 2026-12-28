class_name LivingScale
extends RefCounted
## Living standard as the player sees it: 1 to 99, on one scale for every class.
## The rules work with Pop.living_standard, which is income next to the cost of the list of its own class. A gentleman and
## a labourer who can both buy half of their lists live very differently, so the scale counts how many times over each
## could buy the list of a farmer. It changes nothing in the world. The numbers are under "living_scale" in rules.json.


const INV_LN2 := 1.4426950408889634


static func points(state: GameState, pop_class: String, living: float) -> float:
	## living: a living standard as the rules count it, of someone of this class.
	var scale: Dictionary = state.rules.living_scale
	return clampf(scale.farmers_list + scale.doubling * log(maxf(living * _list_next_to_farmers(state, pop_class), 0.001)) * INV_LN2, scale.least, scale.most)


static func of_pop(state: GameState, pop: Pop) -> float:
	return points(state, pop.pop_class, pop.living_standard)


static func expected_by(state: GameState, pop: Pop) -> float:
	return points(state, pop.pop_class, pop.expected)


static func average(state: GameState, pops: Array) -> float:
	var total := 0.0
	var people := 0.0
	for pop: Pop in pops:
		total += of_pop(state, pop) * pop.size
		people += pop.size
	return total / maxf(people, 1.0)


static func name_of(state: GameState, value: float) -> String:
	## Such as "Struggling".
	var found := ""
	var levels: Dictionary = state.rules.living_scale.levels
	for level: String in levels:
		if found == "" or roundi(value) >= int(levels[level]):
			found = level
	return found


static func text(state: GameState, value: float) -> String:
	return "%d, %s" % [roundi(value), name_of(state, value).to_lower()]


static func convert_records(state: GameState) -> void:
	## For saves from before the scale. The average of a whole place is read as if everyone were a farmer.
	if state.records.is_empty() or state.records.has("living_scale"):
		return
	state.records.living_scale = true
	for book: Dictionary in [state.records.provinces, state.records.countries]:
		for id: String in book:
			for lists: Dictionary in [book[id].recent, book[id].yearly]:
				for series: String in lists:
					if series != "living" and series != "expected" and not series.begins_with("living/"):
						continue
					var pop_class := series.get_slice("/", 1) if series.contains("/") else "farmers"
					var values: PackedFloat32Array = lists[series]
					for i in values.size():
						if values[i] > 0.0:   ## 0 stands for nobody there.
							values[i] = points(state, pop_class, values[i])
					lists[series] = values


static func _list_next_to_farmers(state: GameState, pop_class: String) -> float:
	var measure: String = state.classes[pop_class].get("measured_by", pop_class) if state.classes.has(pop_class) else "farmers"
	return ExpectationMechanic.list_cost(state, measure) / ExpectationMechanic.list_cost(state, "farmers")
