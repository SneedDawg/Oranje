class_name Travel
extends RefCounted
## How many days it takes to get from one province to another. Everything that moves should ask here,
## so that a better road helps all of it.


static func step_days(state: GameState, from: String, to: String) -> float:
	## Between two neighbours over land, along the road that joins them if there is one, or by river boat.
	var speed := 1.0
	if not state.roads.is_empty() or not state.boat_ways.is_empty():
		var key := a_b_key(from, to)
		var road: Variant = state.roads.get(key)
		if road != null:
			var level: int = road.get("level", 0)
			if level > 0:
				speed = state.public_works.roads[level - 1].speed
		if state.boat_ways.has(key):
			speed = maxf(speed, state.water_rules.boats_speed)
	return days_without_road(state, from, to) / speed


static func a_b_key(a: String, b: String) -> String:
	return a + "+" + b if a < b else b + "+" + a


static func days_without_road(state: GameState, from: String, to: String) -> float:
	## Half of the way is on each province's ground.
	var known: Variant = state.open_days.get(from)
	if known != null:
		var cached: Variant = known.get(to)
		if cached != null:
			return cached
	else:
		known = {}
		state.open_days[from] = known
	var a: Province = state.provinces[from]
	var b: Province = state.provinces[to]
	var ground: Dictionary = state.public_works.travel.ground
	var value: float = a.center.distance_to(b.center) / 2.0 * (ground[a.ground] + ground[b.ground]) / state.public_works.travel.land_a_day
	known[to] = value
	return value


static func road_key(a: String, b: String) -> String:
	## The same for both directions. See GameState.roads.
	return a + "+" + b if a < b else b + "+" + a


static func road_level(state: GameState, a: String, b: String) -> int:
	## 0 for none, or a level in public_works.json.
	var road: Variant = state.roads.get(road_key(a, b))
	return road.get("level", 0) if road != null else 0


static func sea_days(state: GameState, country: String, from: String, to: String) -> float:
	## How long officials of a country take between two coasts, with loading. Waters where it has little
	## presence take longer. INF when there is no way by sea.
	if Routes.at_sea(state, from, to) == INF:
		return INF
	return maxf(1.0, PresenceMechanic.days_between(state, country, from, to)) + (Seas.loading_days(state, from) + Seas.loading_days(state, to)) / 2.0


static func days_from(state: GameState, start: Province) -> Dictionary:
	## Province id -> days from the start, through the owner's own land or by sea between its own coasts.
	var owner := start.owner
	var days := {start.id: 0.0}
	var done := {}
	var own: Array[Province] = state.provinces_of(owner)
	var own_coasts: Array[Province] = []
	var coast_ports: Dictionary = {}
	var coast_to_port: Dictionary = {}
	var coast_load: Dictionary = {}
	var coast_slow: Dictionary = {}
	var sea := state.sea
	var ports := state.ports
	var sea_tiles := state.sea_tiles
	var harbours: Array = state.public_works.harbours
	for province in own:
		if sea.has(province.id):
			own_coasts.append(province)
			var tile: String = ports[province.id]
			coast_ports[province.id] = tile
			coast_to_port[province.id] = float(sea_tiles[tile].coasts[province.id])
			coast_load[province.id] = float(harbours[province.harbour].loading_days)
			if not coast_slow.has(tile):
				coast_slow[tile] = PresenceMechanic.slowness(state, owner, tile)
	var ship_speed := Routes.ship_speed(state, owner) if own_coasts.size() > 1 else 1.0
	var provinces := state.provinces
	var sea_far := state.sea_far
	# Binary min-heap of (distance, province)
	var heap_d: Array[float] = [0.0]
	var heap_p: Array[Province] = [start]
	while not heap_p.is_empty():
		var here: Province = heap_p[0]
		var here_d: float = heap_d[0]
		var last_idx := heap_p.size() - 1
		if last_idx > 0:
			heap_p[0] = heap_p[last_idx]
			heap_d[0] = heap_d[last_idx]
		heap_p.resize(last_idx)
		heap_d.resize(last_idx)
		if last_idx > 0:
			var idx := 0
			while true:
				var left := idx * 2 + 1
				if left >= last_idx:
					break
				var smallest := left
				var right := left + 1
				if right < last_idx and heap_d[right] < heap_d[left]:
					smallest = right
				if heap_d[idx] <= heap_d[smallest]:
					break
				var tmp_d := heap_d[idx]
				var tmp_p := heap_p[idx]
				heap_d[idx] = heap_d[smallest]
				heap_p[idx] = heap_p[smallest]
				heap_d[smallest] = tmp_d
				heap_p[smallest] = tmp_p
				idx = smallest
		if done.has(here.id):
			continue
		done[here.id] = true
		for neighbour in here.neighbours:
			var nb_prov: Province = provinces[neighbour]
			if nb_prov.owner == owner and not done.has(neighbour):
				var when := here_d + step_days(state, here.id, neighbour)
				if when < days.get(neighbour, INF):
					days[neighbour] = when
					_heap_push(heap_d, heap_p, when, nb_prov)
		if own_coasts.size() > 1 and sea.has(here.id):
			var sea_from: Dictionary = sea[here.id]
			var from_tile: String = coast_ports[here.id]
			var from_to_port: float = coast_to_port[here.id]
			var from_weighted: float = from_to_port * coast_slow[from_tile]
			var from_load: float = coast_load[here.id]
			var easiest: Dictionary = PresenceMechanic._easiest_ways(state, owner, from_tile)
			var far_from: Dictionary = sea_far[from_tile]
			for province in own_coasts:
				var pid := province.id
				if pid == here.id or done.has(pid):
					continue
				var dist_sea: Variant = sea_from.get(pid)
				if dist_sea == null or dist_sea == INF:
					continue
				var to_tile: String = coast_ports[pid]
				var to_tp: float = coast_to_port[pid]
				var units: float = from_weighted + to_tp * coast_slow[to_tile] + easiest.get(to_tile, INF)
				var by_tiles: float = from_to_port + far_from.get(to_tile, INF) + to_tp
				var sail: float = units * minf(1.0, float(dist_sea) / maxf(by_tiles, 1.0)) / ship_speed
				var when: float = here_d + maxf(1.0, sail) + (from_load + coast_load[pid]) * 0.5
				if when < days.get(pid, INF):
					days[pid] = when
					_heap_push(heap_d, heap_p, when, province)
	return days


static func _heap_push(heap_d: Array[float], heap_p: Array[Province], dist: float, prov: Province) -> void:
	var idx := heap_p.size()
	heap_d.append(dist)
	heap_p.append(prov)
	while idx > 0:
		var parent := (idx - 1) >> 1
		if heap_d[parent] <= dist:
			break
		heap_d[idx] = heap_d[parent]
		heap_p[idx] = heap_p[parent]
		idx = parent
	heap_d[idx] = dist
	heap_p[idx] = prov


static func _reach(days: Dictionary, province: String, when: float) -> void:
	if when < days.get(province, INF):
		days[province] = when
