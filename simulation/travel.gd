class_name Travel
extends RefCounted
## How many days it takes to get from one province to another. Everything that moves should ask here,
## so that a better road helps all of it.


static func step_days(state: GameState, from: String, to: String) -> float:
	## Between two neighbours over land, along the road that joins them if there is one, or by river boat.
	return steps_from(state, from)[to] if steps_from(state, from).has(to) else _measure_step(state, from, to)


static func steps_from(state: GameState, from: String) -> Dictionary:
	## Neighbour -> step_days, for all neighbours at once. Kept until a road or the boats change. Do not change it.
	if not state.steps_known.has(from):
		var steps := {}
		for id in state.provinces[from].neighbours:
			steps[id] = _measure_step(state, from, id)
		state.steps_known[from] = steps
	return state.steps_known[from]


static func road_changed(state: GameState, a: String, b: String) -> void:
	## To be called after every change to GameState.roads.
	state.steps_known.erase(a)
	state.steps_known.erase(b)


static func _measure_step(state: GameState, from: String, to: String) -> float:
	var level := road_level(state, from, to)
	var speed: float = state.public_works.roads[level - 1].speed if level > 0 else 1.0
	if state.boat_ways.has(road_key(from, to)):
		speed = maxf(speed, state.water_rules.boats_speed)
	return days_without_road(state, from, to) / speed


static func days_without_road(state: GameState, from: String, to: String) -> float:
	## Half of the way is on each province's ground.
	var known: Dictionary = state.open_days.get_or_add(from, {})
	if known.has(to):
		return known[to]
	var a: Province = state.provinces[from]
	var b: Province = state.provinces[to]
	var ground: Dictionary = state.public_works.travel.ground
	known[to] = a.center.distance_to(b.center) / 2.0 * (ground[a.ground] + ground[b.ground]) / state.public_works.travel.land_a_day
	return known[to]


static func road_key(a: String, b: String) -> String:
	## The same for both directions. See GameState.roads.
	return a + "+" + b if a < b else b + "+" + a


static func road_level(state: GameState, a: String, b: String) -> int:
	## 0 for none, or a level in public_works.json.
	var road: Dictionary = state.roads.get(road_key(a, b), {})
	return road.get("level", 0)


static func sea_days(state: GameState, country: String, from: String, to: String) -> float:
	## How long officials of a country take between two coasts, with loading. Waters where it has little
	## presence take longer. INF when there is no way by sea.
	if Routes.at_sea(state, from, to) == INF:
		return INF
	return maxf(1.0, PresenceMechanic.days_between(state, country, from, to)) + (Seas.loading_days(state, from) + Seas.loading_days(state, to)) / 2.0


static func days_from(state: GameState, start: Province) -> Dictionary:
	## Province id -> days from the start, through the owner's own land or by sea between its own coasts.
	var days := {start.id: 0.0}
	var done := {}
	var coasts: Array[String] = []
	for province in state.provinces_of(start.owner):
		if Routes.is_coast(state, province.id):
			coasts.append(province.id)
	var waiting := PackedFloat64Array([0.0])   ## Sorted, the longest first. places are the provinces they belong to.
	var places: Array[String] = [start.id]
	while not places.is_empty():
		var here: String = places.pop_back()
		var so_far := waiting[-1]
		waiting.remove_at(waiting.size() - 1)
		so_far = -so_far
		if done.has(here):
			continue   ## A shorter way was found after this one.
		done[here] = true
		var steps := steps_from(state, here)
		for neighbour: String in steps:
			if state.provinces[neighbour].owner == start.owner:
				reach(days, waiting, places, neighbour, so_far + steps[neighbour])
		if Routes.is_coast(state, here):
			for coast in coasts:
				if not done.has(coast):
					reach(days, waiting, places, coast, so_far + sea_days(state, start.owner, here, coast))
	return days


static func reach(days: Dictionary, waiting: PackedFloat64Array, places: Array[String], province: String, when: float) -> void:
	## Notes a way that is shorter than any so far. The nearest place is always the last of places.
	if when < days.get(province, INF):
		days[province] = when
		var place := waiting.bsearch(-when)   ## Kept as numbers below 0, because bsearch wants the smallest first.
		waiting.insert(place, -when)
		places.insert(place, province)
