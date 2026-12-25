class_name Seas
extends RefCounted
## The tiles of the sea and the ways between them. The tiles are in data/sea_tiles.json and map/seas.png.
## How firmly nations hold them is in mechanics/presence.gd.


static func begin(state: GameState, tiles: Dictionary) -> void:
	## Finds the port of every coast in the game and the shortest ways between all tiles.
	state.sea_tiles = tiles
	for tile: String in tiles:
		for coast: String in tiles[tile].coasts:
			if state.sea.has(coast):
				state.ports[coast] = tile
	var far := {}
	for a: String in tiles:
		far[a] = {a: 0.0}
		state.sea_ways[a] = {}
		for b: String in tiles[a].neighbours:
			far[a][b] = float(tiles[a].neighbours[b])
			state.sea_ways[a][b] = b
	for through: String in tiles:
		for a: String in tiles:
			if not far[a].has(through) or a == through:
				continue
			for b: String in far[through]:
				var total: float = far[a][through] + far[through][b]
				if total < far[a].get(b, INF):
					far[a][b] = total
					state.sea_ways[a][b] = state.sea_ways[a][through]
	state.sea_far = far


static func port(state: GameState, province: String) -> String:
	## The tile that ships from a province sail out to. "" when it has no coast.
	return state.ports.get(province, "")


static func far(state: GameState, a: String, b: String) -> float:
	## Map units between the middles of two tiles.
	return state.sea_far[a].get(b, INF)


static func to_port(state: GameState, province: String) -> float:
	## Map units from a coast to the middle of its tile.
	return state.sea_tiles[port(state, province)].coasts[province]


static func way(state: GameState, from: String, to: String) -> Array[String]:
	## Every tile on the shortest way, both ends included.
	var tiles: Array[String] = [from]
	while from != to:
		from = state.sea_ways[from][to]
		tiles.append(from)
	return tiles


static func voyage(state: GameState, from: String, to: String) -> Array[String]:
	## The tiles a ship passes between two coasts.
	return way(state, port(state, from), port(state, to))


static func days(state: GameState, units: float, country := "") -> int:
	return maxi(1, ceili(units / Routes.ship_speed(state, country)))


# --- Harbours ---

static func harbour(state: GameState, province: String) -> Dictionary:
	## What the harbour works of a coast can do. See harbours in data/public_works.json.
	return state.public_works.harbours[state.provinces[province].harbour]


static func loading_days(state: GameState, province: String) -> int:
	return int(harbour(state, province).loading_days)


# --- Troopships ---

static func is_landing(state: GameState, country: String, coast: String) -> bool:
	## Whether an army needs ships fitted out for war to go ashore there: in a war, on any coast that is not its own.
	## Empty land counts, or every enemy could be reached by the beach next door.
	var holder := WarMechanic.holder(state.provinces[coast])
	return holder != country and not WarMechanic.wars_of(state, country).is_empty() and not WarMechanic.together(state, country, holder)


static func boarding_days(state: GameState, country: String, coast: String) -> int:
	## Days to gather ships for a crossing to a coast.
	return int(state.war_rules.landing.gather_ships_days if is_landing(state, country, coast) else state.rules.armies.gather_ships_days)


static func fare(state: GameState, from: String, to: String, landing: bool) -> float:
	## Coins to carry one unit between two coasts. landing: against an enemy.
	var rules: Dictionary = state.rules.armies
	var coins: float = rules.shipping_cost + rules.shipping_cost_a_day * Routes.sailing_days(state, from, to)
	return coins * (state.war_rules.landing.fare_times if landing else 1.0)
