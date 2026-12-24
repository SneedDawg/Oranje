class_name MarchingMechanic
extends RefCounted
## Moves units by road and by sea, and finds their way.
## Units may cross their own country's land, land without a state and the land of an enemy.


static func may_enter(state: GameState, country: String, province: String) -> bool:
	## Access treaties would be checked here.
	var place: Province = state.provinces[province]
	return place.owner == country or place.owner == "" or place.occupier == country or WarMechanic.at_war(state, country, place.owner)


# --- Finding the way ---

static func days_between(state: GameState, from: String, to: String) -> int:
	## Days for one step: a march to a neighbour, or a crossing from coast to coast with its loading.
	if state.provinces[from].neighbours.has(to):
		return maxi(1, roundi(state.rules.armies.days_per_march * Routes.step(state, from, to)))
	return Routes.sailing_days(state, from, to) + Seas.loading_days(state, from)


static func ways_from(state: GameState, country: String, from: String) -> Dictionary:
	## Every province a unit can reach: {id: {days, before}}, where "before" is the previous stop.
	## This looks at every pair of coasts, so what does not change on the way is asked only once.
	var days := {from: 0.0}
	var before := {from: ""}
	var open := {from: true}
	var enters := {}
	var a_day: float = state.rules.travel.sea_units_a_day
	var by_sea: float = state.rules.armies.sea_worth_saving_days
	while not open.is_empty():
		var here := ""
		var least := INF
		for id: String in open:
			var when: float = days[id]
			if here == "" or when < least:
				here = id
				least = when
		open.erase(here)
		var neighbours: Array[String] = state.provinces[here].neighbours
		for next in neighbours:
			_try_step(state, country, days, before, open, enters, here, next, least + days_between(state, here, next))
		var lanes: Dictionary = state.sea.get(here, {})
		if lanes.is_empty():
			continue
		var loading := Seas.loading_days(state, here)
		for next: String in lanes:
			var arrives := least + (maxi(1, ceili(lanes[next] / a_day)) + loading) + by_sea
			if arrives < days.get(next, INF) and not next in neighbours:
				_try_step(state, country, days, before, open, enters, here, next, arrives)
	var ways := {}
	for id: String in days:
		ways[id] = {"days": days[id], "before": before[id]}
	return ways


static func _try_step(state: GameState, country: String, days: Dictionary, before: Dictionary, open: Dictionary, enters: Dictionary, here: String, next: String, arrives: float) -> void:
	if arrives >= days.get(next, INF):
		return
	if not enters.has(next):
		enters[next] = may_enter(state, country, next)
	if enters[next]:
		days[next] = arrives
		before[next] = here
		open[next] = true


static func route_to(ways: Dictionary, to: String) -> Array[String]:
	var route: Array[String] = []
	var step := to
	while ways.has(step) and ways[step].before != "":
		route.push_front(step)
		step = ways[step].before
	return route


static func days_to_go(state: GameState, unit: ArmyUnit) -> int:
	## Days until it reaches the end of its route.
	var total := unit.mustering
	var here := unit.province()
	for i in unit.route.size():
		total += unit.days_left if i == 0 and unit.days_left > 0 else days_between(state, here, unit.route[i])
		here = unit.route[i]
	return total


# --- Moving ---

static func move_one_day(state: GameState, unit: ArmyUnit) -> void:
	if unit.route.is_empty():
		return
	if unit.days_left <= 0 and not _set_out(state, unit):
		return
	unit.days_left -= 1
	if not unit.at_sea:
		unit.days_marched += 1
	elif unit.days_left > 0:
		_follow_voyage(state, unit)
	if unit.days_left <= 0:
		unit.at_sea = false
		unit.retreating = false
		unit.tile = ""
		unit.voyage.clear()
		unit.pop.province = unit.route.pop_front()
		if unit.route.is_empty():
			state.log_event(unit.country, "%s has arrived in %s." % [unit.name, state.provinces[unit.province()].name])


static func _set_out(state: GameState, unit: ArmyUnit) -> bool:
	## A march can start at once. A crossing needs a free ship, the fare and food for the voyage.
	unit.waiting = ""
	if BattleMechanic.in_battle(state, unit):
		unit.waiting = "Fighting."
		return false
	if unit.by_sea_next(state):
		var rules: Dictionary = state.rules.armies
		var coast: Province = state.provinces[unit.province()]
		var country: Country = state.countries[unit.country]
		if coast.ships_loaded >= int(Seas.harbour(state, coast.id).loads):
			unit.waiting = "Waiting for a ship. This coast has loaded all it can this month."
			return false
		if country.treasury < rules.shipping_cost:
			unit.waiting = "Waiting for %d coins to pay for a ship." % rules.shipping_cost
			return false
		coast.ships_loaded += 1
		country.note_money("Shipping", -rules.shipping_cost)
		SupplyMechanic.load_rations(state, unit)
		unit.at_sea = true
		unit.voyage = Seas.voyage(state, unit.province(), unit.route[0])
		unit.tile = unit.voyage[0]
		unit.voyage_days = days_between(state, unit.province(), unit.route[0])
	unit.days_left = days_between(state, unit.province(), unit.route[0])
	return true


# --- At sea ---

static func _follow_voyage(state: GameState, unit: ArmyUnit) -> void:
	## Moves a unit aboard ship on to the tile it has reached.
	if unit.voyage.is_empty():   ## From a save made before the sea had tiles.
		unit.voyage = Seas.voyage(state, unit.province(), unit.route[0])
		unit.voyage_days = maxi(unit.days_left, days_between(state, unit.province(), unit.route[0]))
	var done := clampf(1.0 - unit.days_left / float(maxi(unit.voyage_days, 1)), 0.0, 1.0)
	unit.tile = unit.voyage[mini(floori(done * unit.voyage.size()), unit.voyage.size() - 1)]


static func turn_ship(state: GameState, unit: ArmyUnit, target: String) -> String:
	## New orders for a unit aboard ship. It lands at the coast from which it gets to the target soonest.
	var best := ""
	var soonest := INF
	var back := ways_from(state, unit.country, target)   ## Marching takes as long in both directions.
	for coast: String in state.ports:
		if back.has(coast) and may_enter(state, unit.country, coast):
			var total: float = _days_from_tile(state, unit.tile, coast) + back[coast].days
			if total < soonest:
				soonest = total
				best = coast
	if best == "":
		return "There is no way there."
	unit.voyage = Seas.way(state, unit.tile, Seas.port(state, best))
	unit.voyage_days = _days_from_tile(state, unit.tile, best)
	unit.days_left = unit.voyage_days
	unit.route = [best] as Array[String]
	unit.route.append_array(route_to(ways_from(state, unit.country, best), target))
	return ""


static func _days_from_tile(state: GameState, tile: String, coast: String) -> int:
	return Seas.days(state, Seas.far(state, tile, Seas.port(state, coast)) + Seas.to_port(state, coast))
