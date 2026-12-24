class_name Routes
extends RefCounted
## How far apart places are, over land and by sea. Goods, people and soldiers all use this.


static func is_coast(state: GameState, province: String) -> bool:
	return state.sea.has(province)


static func is_harbour(state: GameState, province: String) -> bool:
	## Docks or better, where ships can load at a quay.
	return state.provinces[province].harbour >= 2


static func at_sea(state: GameState, from: String, to: String) -> float:
	## Map units along the shipping lanes. INF when there is no way by sea.
	return state.sea.get(from, {}).get(to, INF)


static func sailing_days(state: GameState, from: String, to: String) -> int:
	## Time on the water, without loading.
	return maxi(1, ceili(at_sea(state, from, to) / state.rules.travel.sea_units_a_day))


static func step(state: GameState, from: String, to: String) -> float:
	## How hard it is to go overland from a province to its neighbour. 1 is an ordinary march of
	## days_per_march. Marching, supply lines and overland freight all use this. Ground and roads decide it: see Travel.
	## Freight is worked out again whenever a road changes.
	return Travel.step_days(state, from, to) / state.public_works.travel.ordinary_step_days


static func steps_from(state: GameState, country: String, may_pass: Callable) -> Dictionary:
	## Province -> the easiest way there overland from anywhere in a country, counted with step().
	var steps := {}
	var queue: Array[String] = []
	for province in state.provinces_of(country):
		steps[province.id] = 0.0
		queue.append(province.id)
	var next := 0
	while next < queue.size():
		var here := queue[next]
		next += 1
		for neighbour: String in state.provinces[here].neighbours:
			var total: float = steps[here] + step(state, here, neighbour)
			if total < steps.get(neighbour, INF) and may_pass.call(neighbour):
				steps[neighbour] = total
				queue.append(neighbour)
	return steps


# --- Between countries ---

static func freight(state: GameState, a: String, b: String) -> float:
	## What it costs to carry one unit of grain between two countries, by the cheaper way.
	var key := "%s+%s" % ([a, b] if a < b else [b, a])
	if not state.freight.has(key):
		state.freight[key] = _work_out_freight(state, a, b)
	return state.freight[key] * HospitalMechanic.danger(state, a, b)


static func _work_out_freight(state: GameState, a: String, b: String) -> float:
	return minf(_sea_freight(state, _shortest_voyage(state, a, b).distance), _land_freight(state, a, b))


static func _sea_freight(state: GameState, distance: float) -> float:
	return state.rules.trade.sea_freight + state.rules.trade.sea_freight_per_map_unit * distance


static func _land_freight(state: GameState, a: String, b: String) -> float:
	return state.rules.trade.land_freight + state.rules.trade.land_freight_per_province * _provinces_between(state, a, b)


static func forget(state: GameState, country: String) -> void:
	## Call this when a country gains or loses land. Only what involves that country is worked out again.
	if country == "":
		return
	state.land_ways.erase(country)
	for known: Dictionary in [state.freight, state.passing, state.voyages]:
		for key: String in known.keys():
			if country in key.split("+"):
				known.erase(key)


static func forget_all(state: GameState) -> void:
	## Call this when a road changes.
	state.land_ways.clear()
	state.freight.clear()
	state.passing.clear()


static func _shortest_voyage(state: GameState, a: String, b: String) -> Dictionary:
	## The two closest coasts of two countries. The distance is INF when they do not both have one.
	var key := a + "+" + b
	if not state.voyages.has(key):
		state.voyages[key] = _work_out_voyage(state, a, b)
	return state.voyages[key]


static func _work_out_voyage(state: GameState, a: String, b: String) -> Dictionary:
	var best := {"from": "", "to": "", "distance": INF}
	for from in state.provinces_of(a):
		var ways: Dictionary = state.sea.get(from.id, {})
		if ways.is_empty():
			continue
		for to in state.provinces_of(b):
			var distance: float = ways.get(to.id, INF)
			if distance < best.distance:
				best = {"from": from.id, "to": to.id, "distance": distance}
	return best


static func passes(state: GameState, a: String, b: String, island: String, detour: float) -> bool:
	## Whether goods between two countries go by sea, and near enough to an island that calling there
	## would make the voyage at most "detour" times as long.
	var key := "%s+%s" % ([a, b] if a < b else [b, a])
	if not state.passing.has(key):
		var voyage := _shortest_voyage(state, a, b)
		state.passing[key] = voyage.distance < INF and _sea_freight(state, voyage.distance) <= _land_freight(state, a, b) \
			and at_sea(state, voyage.from, island) + at_sea(state, island, voyage.to) <= voyage.distance * detour
	return state.passing[key]


static func _provinces_between(state: GameState, a: String, b: String) -> float:
	## Steps from the land of one country to the land of the other. INF when only the sea joins them.
	if not state.land_ways.has(a):
		state.land_ways[a] = steps_from(state, a, func(_id: String) -> bool: return true)
	var steps: Dictionary = state.land_ways[a]
	var fewest := INF
	for province in state.provinces_of(b):
		fewest = minf(fewest, steps.get(province.id, INF))
	return fewest


static func freight_to_homeland(state: GameState, country: String) -> float:
	## What it costs to carry one unit of grain to or from the Old World. INF without a coast.
	var nearest := INF
	for province in state.provinces_of(country):
		nearest = minf(nearest, state.to_west_edge.get(province.id, INF))
	return state.homeland.freight + state.homeland.freight_per_map_unit * nearest
