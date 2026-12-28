class_name PresenceMechanic
extends RefCounted
## How much at home each nation is in each sea tile, from 0 to 1. Every nation has its own, so several can be strong in one tile.
## It comes from harbour works, coastal people, merchants and patrols, and fades with distance. Only enemies in a war cut it.
## A nation's control crosses its own waters quickly and strange waters slowly. See "seas" in rules.json.


static func run(state: GameState) -> void:
	var strengths := strengths_of_all(state)
	var step: float = state.rules.seas.monthly_change
	for country: String in state.countries:
		var targets := targets_of(state, country, strengths)
		var now: Dictionary = state.presence.get_or_add(country, {})
		for tile: String in state.sea_tiles:
			now[tile] = move_toward(now.get(tile, 0.0), targets.get(tile, 0.0), step)
	state.sea_days.clear()


static func settle(state: GameState) -> void:
	## At the start of a game every nation already has its proper presence.
	var strengths := strengths_of_all(state)
	for country: String in state.countries:
		state.presence[country] = targets_of(state, country, strengths)
	state.sea_days.clear()


static func of(state: GameState, country: String, tile: String) -> float:
	return state.presence.get(country, {}).get(tile, 0.0)


# --- Where it comes from ---

static func strengths_of_all(state: GameState) -> Dictionary:
	var result := {}
	for country: Country in state.countries.values():
		result[country.id] = strengths(state, country)
	return result


static func strengths(state: GameState, country: Country) -> Dictionary:
	## Tile -> strength before enemies are counted. It can pass 1: more works always help to outweigh an enemy.
	var result := {}
	var fade: float = state.rules.seas.halves_over
	for province in country.provinces:
		var port := Seas.port(state, province.id)
		if port == "":
			continue
		var source := from_coast(state, province)
		for tile: String in state.sea_far[port]:
			var share: float = source * pow(0.5, state.sea_far[port][tile] / fade)
			if share >= 0.005:
				result[tile] = result.get(tile, 0.0) + share
	for pact in DiplomacyMechanic.pacts_of(state, country.id):
		if pact.kind == "trading_post" and pact.a == country.id:
			var center := TradeWorksMechanic.post_center(state, pact)
			var harbour := Seas.port(state, center) if center != "" else ""
			if harbour != "":
				result[harbour] = result.get(harbour, 0.0) + state.market_rules.foreign_post.presence
	for unit in state.units_of(country.id):
		if NavyMechanic.on_patrol(state, unit):
			for tile: String in state.sea_far[unit.tile]:
				var share: float = state.war_rules.sea.presence * minf(1.0, ArmyMechanic.kind(state, unit).guns) * unit.hull * pow(0.5, state.sea_far[unit.tile][tile] / fade)
				if share >= 0.005:
					result[tile] = result.get(tile, 0.0) + share
	return result


static func from_coast(state: GameState, province: Province) -> float:
	## What one coastal province adds in its own tile.
	var rules: Dictionary = state.rules.seas
	var merchants := 0.0
	for pop in province.pops:
		if pop.pop_class == "merchants":
			merchants += pop.size
	return rules.any_coast + Seas.harbour(state, province.id).presence \
		+ minf(rules.most_from_people, province.population() / 1000.0 * rules.per_1000_people + merchants / 100.0 * rules.per_100_merchants)


static func targets_of(state: GameState, country: String, strengths_by_country: Dictionary) -> Dictionary:
	## Tile -> where presence is heading, once enemies have cut it.
	var own: Dictionary = strengths_by_country[country]
	var enemies: Array = [] if state.wars.is_empty() else strengths_by_country.keys().filter(func(other: String) -> bool: return other != country and WarMechanic.at_war(state, country, other))
	var result := {}
	for tile: String in own:
		var against := 0.0
		for enemy: String in enemies:
			against += strengths_by_country[enemy].get(tile, 0.0) * state.rules.seas.enemy
		result[tile] = minf(own[tile], 1.0) * own[tile] / maxf(own[tile] + against, 0.001)
	return result


# --- What it does ---

static func slowness(state: GameState, country: String, tile: String) -> float:
	## How many times longer than an ordinary voyage it takes officials to cross.
	var known: Dictionary = state.sea_days.get_or_add(country, {}).get_or_add("slow", {})
	if not known.has(tile):
		known[tile] = _work_out_slowness(state, country, tile)
	return known[tile]


static func _work_out_slowness(state: GameState, country: String, tile: String) -> float:
	var slow: float = lerpf(state.rules.seas.slowest, state.rules.seas.fastest, of(state, country, tile))
	return slow * state.war_rules.sea.blockaded_slowness if NavyMechanic.is_blockaded(state, country, tile) else slow


static func days_between(state: GameState, country: String, from: String, to: String) -> float:
	## Days for officials to sail between two coasts, without loading.
	return _slowed(state, country, from, to) / Routes.ship_speed(state, country)


static func _slowed(state: GameState, country: String, from: String, to: String) -> float:
	## Map units between two coasts, with strange waters counted as longer. Kept until presence changes.
	var known: Dictionary = state.sea_days.get_or_add(country, {}).get_or_add("from " + from, {})
	if not known.has(to):
		known[to] = _measure_way(state, country, from, to)
	return known[to]


static func ways_from(state: GameState, country: String, from: String) -> Dictionary:
	## Coast -> the same, for every coast that ships can reach.
	var known: Dictionary = state.sea_days.get_or_add(country, {})
	if not known.has("all from " + from):
		var ways := {}
		var start := Seas.port(state, from)
		var out := Seas.to_port(state, from)
		var out_slow := out * slowness(state, country, start)
		var easiest := _easiest_ways(state, country, start)
		var far: Dictionary = state.sea_far[start]
		var lanes: Dictionary = state.sea[from]
		var tiles := {}   ## Tile -> how slow it is.
		for to: String in state.ports:
			var lane: float = lanes.get(to, INF)
			if lane == INF:
				continue
			var end: String = state.ports[to]
			if not tiles.has(end):
				tiles[end] = slowness(state, country, end)
			var in_port: float = state.sea_tiles[end].coasts[to]
			var units: float = out_slow + in_port * tiles[end] + easiest.get(end, INF)   ## The same as _measure_way, but quick.
			ways[to] = units * minf(1.0, lane / maxf(out + far.get(end, INF) + in_port, 1.0))
		known["all from " + from] = ways
	return known["all from " + from]


static func _measure_way(state: GameState, country: String, from: String, to: String) -> float:
	var start := Seas.port(state, from)
	var end := Seas.port(state, to)
	var units := Seas.to_port(state, from) * slowness(state, country, start) + Seas.to_port(state, to) * slowness(state, country, end)
	units += _easiest_ways(state, country, start).get(end, INF)
	# Ships do not really pass through the middle of every tile, so this is measured against the true distance.
	var by_tiles := Seas.to_port(state, from) + Seas.far(state, start, end) + Seas.to_port(state, to)
	return units * minf(1.0, Routes.at_sea(state, from, to) / maxf(by_tiles, 1.0))


static func _easiest_ways(state: GameState, country: String, start: String) -> Dictionary:
	## Tile -> map units from the start, with strange waters counted as longer. Kept until presence changes.
	var known: Dictionary = state.sea_days.get_or_add(country, {})
	if known.has(start):
		return known[start]
	var units := {start: 0.0}
	var done := {}
	var waiting := PackedFloat64Array([0.0])   ## See Travel.reach.
	var places: Array[String] = [start]
	while not places.is_empty():
		var here: String = places.pop_back()
		waiting.remove_at(waiting.size() - 1)
		if done.has(here):
			continue   ## A shorter way was found after this one.
		done[here] = true
		var slow := slowness(state, country, here)
		var neighbours: Dictionary = state.sea_tiles[here].neighbours
		for next: String in neighbours:
			if not done.has(next):
				Travel.reach(units, waiting, places, next, units[here] + neighbours[next] * (slow + slowness(state, country, next)) / 2.0)
	known[start] = units
	return units


static func with_harbour(state: GameState, country: Country, province: Province) -> Dictionary:
	## The control every province would come to have if the harbour here were one level better.
	var before: Dictionary = state.presence[country.id]
	var known: Dictionary = state.sea_days
	state.sea_days = {}
	province.harbour += 1
	var needed := {country.id: strengths(state, country)}   ## Only its own strength and that of its enemies matter.
	for other: String in state.countries:
		if not state.wars.is_empty() and other != country.id and WarMechanic.at_war(state, country.id, other):
			needed[other] = strengths(state, state.countries[other])
	state.presence[country.id] = targets_of(state, country.id, needed)
	var control := ControlMechanic.targets_of(state, country)
	province.harbour -= 1
	state.presence[country.id] = before
	state.sea_days = known
	return control
