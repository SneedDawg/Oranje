class_name Travel
extends RefCounted
## How many days it takes to get from one province to another. Everything that moves should ask here,
## so that a better road helps all of it.


static func step_days(state: GameState, from: String, to: String) -> float:
	## Between two neighbours over land, along the road that joins them if there is one, or by river boat.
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
	var own: Array[Province] = state.provinces_of(start.owner)
	while true:
		var here: Province = null
		for province in own:
			if days.has(province.id) and not done.has(province.id) and (here == null or days[province.id] < days[here.id]):
				here = province
		if here == null:
			return days
		done[here.id] = true
		for neighbour in here.neighbours:
			if state.provinces[neighbour].owner == start.owner:
				_reach(days, neighbour, days[here.id] + step_days(state, here.id, neighbour))
		if Routes.is_coast(state, here.id):
			for province in own:
				if province != here and Routes.is_coast(state, province.id):
					_reach(days, province.id, days[here.id] + sea_days(state, start.owner, here.id, province.id))
	return days


static func _reach(days: Dictionary, province: String, when: float) -> void:
	if when < days.get(province, INF):
		days[province] = when
