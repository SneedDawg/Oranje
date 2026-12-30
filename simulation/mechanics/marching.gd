class_name MarchingMechanic
extends RefCounted
## Moves units by road and by sea, and finds their way.
## Units may cross their own country's land, land without a state and the land of an enemy.


static func may_enter(state: GameState, country: String, province: String) -> bool:
	var place: Province = state.provinces[province]
	return place.owner == country or place.owner == "" or place.occupier == country \
		or WarMechanic.at_war(state, country, place.owner) or DiplomacyMechanic.may_pass(state, country, place.owner)


# --- Finding the way ---

static func days_between(state: GameState, from: String, to: String, country := "") -> int:
	## Days for one step: a march to a neighbour, or a crossing from coast to coast with its loading.
	if state.provinces[from].neighbours.has(to):
		return maxi(1, roundi(state.rules.armies.days_per_march * Routes.step(state, from, to)))
	return Routes.sailing_days(state, from, to, country) + Seas.loading_days(state, from)


static func march_days(state: GameState, unit: ArmyUnit, from: String, to: String) -> int:
	## The same for one unit. Guns are slow on the road and warriors are quick.
	var days := days_between(state, from, to, unit.country)
	return maxi(1, roundi(days * ArmyMechanic.march_time(state, unit))) if state.provinces[from].neighbours.has(to) else days


static func ways_from(state: GameState, country: String, from: String, entered_from := "") -> Dictionary:
	## Every province a unit can reach: {id: {days, before}}, where "before" is the previous stop.
	## Enforces hostile manned fort Zones of Control on overland steps.
	var zoc := FortMechanic.hostile_zoc(state, country)
	var days := {from: 0.0}
	var before := {from: ""}
	var open := {from: true}
	var enters := {}
	var boarding := {}   ## Coast -> days to gather ships for it.
	var a_day := Routes.ship_speed(state, country)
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
		var prev: String = entered_from if here == from else before[here]
		var neighbours: Array[String] = state.provinces[here].neighbours
		for next in neighbours:
			if not FortMechanic.can_step(state, country, here, next, zoc, prev):
				continue
			_try_step(state, country, days, before, open, enters, here, next, least + days_between(state, here, next, country))
		var lanes: Dictionary = state.sea.get(here, {})
		if lanes.is_empty():
			continue
		var loading := Seas.loading_days(state, here)
		for next: String in lanes:
			var arrives := least + (maxi(1, ceili(lanes[next] / a_day)) + loading) + by_sea
			if arrives < days.get(next, INF) and not next in neighbours:
				if not boarding.has(next):
					boarding[next] = Seas.boarding_days(state, country, next)
				arrives += boarding[next]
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
		if not state.provinces[here].neighbours.has(unit.route[i]) and not (i == 0 and unit.at_sea):
			total += unit.boarding if i == 0 and unit.boarding > 0 else Seas.boarding_days(state, unit.country, unit.route[i])
		total += unit.days_left if i == 0 and unit.days_left > 0 else march_days(state, unit, here, unit.route[i])
		here = unit.route[i]
	return total


# --- Moving ---

static func move_one_day(state: GameState, unit: ArmyUnit) -> void:
	if unit.route.is_empty():
		return
	if unit.days_left <= 0 and not _set_out(state, unit):
		return
	if not unit.at_sea and not unit.retreating and BattleMechanic.meets_enemy(state, unit):
		unit.waiting = "Fighting."   ## Armies that meet on the road stop and fight.
		return
	unit.waiting = ""
	unit.days_left -= 1
	if not unit.at_sea:
		unit.days_marched += 1
	else:
		var lost: float = state.rules.armies.lost_a_day_at_sea * BattleMechanic.known(state, unit.country, "sea_deaths")
		if not state.wars.is_empty():
			WarRecordMechanic.lose(state, unit.country, "sea", unit.pop.size * lost)
		RecordsMechanic.note_change(state, unit.country, "Soldiers who died on voyages", -unit.pop.size * lost)
		unit.pop.size *= 1.0 - lost
		if unit.days_left > 0:
			_follow_voyage(state, unit)
	if unit.days_left <= 0:
		var prev_prov := unit.province()
		var was_sea := unit.at_sea
		if unit.landing and unit.at_sea and WarMechanic.at_war(state, unit.country, WarMechanic.holder(state.provinces[unit.route[0]])):
			unit.morale = minf(unit.morale, landing_morale(state, unit))
		unit.landing = false
		unit.at_sea = false
		if was_sea:
			unit.rations = minf(unit.rations, ArmyMechanic.kind(state, unit).get("rations_ashore", state.rules.armies.rations_ashore))
		unit.retreating = false
		unit.tile = ""
		unit.voyage.clear()
		var arrived: String = unit.route.pop_front()
		unit.pop.province = arrived
		unit.landed_in = arrived if was_sea else ""
		unit.landed_month = PoliticsMechanic.months(state)
		unit.days_here = 0
		var zoc := FortMechanic.hostile_zoc(state, unit.country)
		if zoc.has(arrived):
			if not zoc.has(prev_prov) or unit.entered_from == "":
				unit.entered_from = prev_prov
		else:
			unit.entered_from = ""
		unit.crossed_river = not was_sea and not BattleMechanic.river_crossing(state, prev_prov, arrived).is_empty() and BattleMechanic.meets_enemy(state, unit)
		if unit.route.is_empty():
			state.log_event(unit.country, "%s has arrived in %s." % [unit.name, state.provinces[unit.province()].name])


static func landing_morale(state: GameState, unit: ArmyUnit) -> float:
	## The most morale it has left after wading ashore on enemy land. Marines keep more than others.
	var usual: float = state.war_rules.landing.morale * BattleMechanic.known(state, unit.country, "landing")
	return minf(1.0, maxf(usual, ArmyMechanic.kind(state, unit).get("landing_morale", 0.0)))


static func _set_out(state: GameState, unit: ArmyUnit) -> bool:
	## A march can start at once. A crossing needs a free ship, the fare, time to gather the ships and food for the voyage.
	unit.waiting = ""
	if BattleMechanic.in_battle(state, unit) or BattleMechanic.meets_enemy(state, unit):
		unit.waiting = "Fighting."
		return false
	if not unit.by_sea_next(state) and not unit.retreating:
		var zoc := FortMechanic.hostile_zoc(state, unit.country)
		if not FortMechanic.can_step(state, unit.country, unit.province(), unit.route[0], zoc, unit.entered_from):
			var blocker: String = state.provinces[zoc[unit.province()][0]].name
			unit.waiting = "Blocked by the fort of %s." % blocker
			unit.route.clear()
			return false
	if unit.by_sea_next(state):
		var coast: Province = state.provinces[unit.province()]
		var country: Country = state.countries[unit.country]
		if unit.boarding == 0:
			var fare := Seas.fare(state, coast.id, unit.route[0], Seas.is_landing(state, unit.country, unit.route[0]))
			if state.provinces[unit.route[0]].owner == country.id and coast.owner != country.id:
				fare = minf(fare, maxf(country.treasury, 0.0))   ## Nobody is left abroad for want of coins.
			if coast.ships_loaded >= SeaLaneMechanic.units_loaded(state, country.id, coast.id):
				unit.waiting = "Waiting for a ship. This coast has loaded all it can this month."
				return false
			if country.treasury < fare:
				unit.waiting = "Waiting for %d coins to pay for a ship." % ceili(fare)
				return false
			coast.ships_loaded += 1
			country.note_money("Shipping", -fare)
			unit.landing = Seas.is_landing(state, unit.country, unit.route[0])
			unit.boarding = 1 + Seas.boarding_days(state, unit.country, unit.route[0])
		if unit.landing and unit.boarding == 1 and _fleet_is_loading(state, unit):
			unit.waiting = "Ready to sail. Waiting for the rest of the fleet."
			return false
		unit.boarding -= 1
		if unit.boarding > 0:
			unit.waiting = "%s It sails in %d days." % ["Gathering ships for a landing." if unit.landing else "Gathering ships.", unit.boarding]
			return false
		var days := days_between(state, unit.province(), unit.route[0], unit.country)
		SupplyMechanic.load_rations(state, unit, days)
		unit.at_sea = true
		unit.voyage = Seas.voyage(state, unit.province(), unit.route[0])
		unit.tile = unit.voyage[0]
		unit.voyage_days = days
	unit.days_left = march_days(state, unit, unit.province(), unit.route[0])
	return true


static func _fleet_is_loading(state: GameState, unit: ArmyUnit) -> bool:
	## Units that go to land on the same coast from the same harbour sail together.
	return state.units_of(unit.country).any(func(other: ArmyUnit) -> bool:
		return other.landing and other.boarding > 1 and other.province() == unit.province() and not other.route.is_empty() and other.route[0] == unit.route[0])


static func cancel_ship(unit: ArmyUnit) -> void:
	## New orders send the hired ships away. The fare is lost.
	unit.boarding = 0
	unit.landing = false


# --- At sea ---

static func _follow_voyage(state: GameState, unit: ArmyUnit) -> void:
	## Moves a unit aboard ship on to the tile it has reached.
	if unit.voyage.is_empty():   ## From a save made before the sea had tiles.
		unit.voyage = Seas.voyage(state, unit.province(), unit.route[0])
		unit.voyage_days = maxi(unit.days_left, days_between(state, unit.province(), unit.route[0], unit.country))
	var done := clampf(1.0 - unit.days_left / float(maxi(unit.voyage_days, 1)), 0.0, 1.0)
	unit.tile = unit.voyage[mini(floori(done * unit.voyage.size()), unit.voyage.size() - 1)]


static func turn_ship(state: GameState, unit: ArmyUnit, target: String) -> String:
	## New orders for a unit aboard ship. It lands at the coast from which it gets to the target soonest.
	## Ships that were not fitted out for it cannot make a landing.
	var best := ""
	var soonest := INF
	var back := ways_from(state, unit.country, target)   ## Marching takes as long in both directions.
	for coast: String in state.ports:
		if back.has(coast) and may_enter(state, unit.country, coast) and (unit.landing or not Seas.is_landing(state, unit.country, coast)):
			var total: float = _days_from_tile(state, unit.tile, coast, unit.country) + back[coast].days
			if total < soonest:
				soonest = total
				best = coast
	if best == "":
		return "These ships cannot get there. They must be fitted out in port for a landing in wartime."
	unit.voyage = Seas.way(state, unit.tile, Seas.port(state, best))
	unit.voyage_days = _days_from_tile(state, unit.tile, best, unit.country)
	unit.days_left = unit.voyage_days
	unit.route = [best] as Array[String]
	unit.route.append_array(route_to(ways_from(state, unit.country, best), target))
	return ""


static func _days_from_tile(state: GameState, tile: String, coast: String, country: String) -> int:
	return Seas.days(state, Seas.far(state, tile, Seas.port(state, coast)) + Seas.to_port(state, coast), country)
