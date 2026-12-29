class_name SeaLaneMechanic
extends RefCounted
## Feeds armies abroad over the sea. The game picks the coast an army draws from and the harbour its supplies leave from.
## A coast can land food for a set number of men: its harbour, if they hold it, and warships on patrol in its water.
## The state pays the freight, and enemy patrols along the way take a share. Numbers are under "lanes" in data/war.json.


static func run(state: GameState, country: Country, units: Array[ArmyUnit], by_land: Dictionary, patrols: Dictionary) -> void:
	## Sets the supply line of units ashore. by_land: province -> share that gets there overland. patrols: from patrols_of.
	state.sea_lanes.erase(country.id)
	var men := {}   ## Province -> men to feed there.
	for unit in units:
		var place := unit.province()
		unit.line = by_land.get(place, 0.0)
		unit.coast = ""
		if unit.line < 1.0:
			men[place] = men.get(place, 0.0) + mouths(state, unit)
	if men.is_empty():
		return
	var harbours := _open_harbours(state, country)
	if harbours.is_empty():
		return
	var zoc := FortMechanic.hostile_zoc(state, country.id)
	var lanes := {}
	var draws := {}   ## Province -> [coast, share left after the way inland].
	var places := men.keys()
	places.sort_custom(func(a: String, b: String) -> bool: return men[a] > men[b] or men[a] == men[b] and a < b)
	for place: String in places:
		var coasts := coasts_for(state, country, place, zoc)
		var best := ""
		var most: float = by_land.get(place, 0.0) + 0.001
		for coast: String in coasts:
			if not lanes.has(coast):
				lanes[coast] = _open(state, country, coast, harbours, patrols)
			var lane: Dictionary = lanes[coast]
			if lane.is_empty():
				continue
			var share: float = coasts[coast] * (1.0 - lane.raided) * minf(1.0, lane.room / maxf(lane.men + men[place], 1.0))
			if share > most:
				most = share
				best = coast
		if best != "":
			lanes[best].men += men[place]
			draws[place] = [best, coasts[best]]
	for coast: String in lanes.keys():
		if lanes[coast].is_empty() or lanes[coast].men <= 0.0:
			lanes.erase(coast)
	if lanes.is_empty():
		return
	_pay(state, country, lanes)
	for unit in units:
		if not draws.has(unit.province()):
			continue
		var draw: Array = draws[unit.province()]
		var share: float = lanes[draw[0]].share * draw[1]
		if share > unit.line:
			unit.line = share
			unit.coast = draw[0]
	state.sea_lanes[country.id] = lanes


static func mouths(state: GameState, unit: ArmyUnit) -> float:
	## Men it takes supplies for, with its animals. Units that live off the land need only what they did not find last month.
	var kind := ArmyMechanic.kind(state, unit)
	var found := 0.0
	if unit.foraging or kind.get("lives_off_land", false):
		found = minf(1.0, unit.foraged / maxf(unit.pop.size, 1.0))
	return unit.pop.size * (1.0 + kind.get("fodder", 0.0)) * (1.0 - found)


# --- Where supplies land ---

static func room(state: GameState, country: String, coast: String, patrols: Dictionary) -> Dictionary:
	## Men a coast can land supplies for in a month: {harbour, ships}. An enemy harbour is no better than a beach.
	var place: Province = state.provinces[coast]
	var holder := WarMechanic.holder(place)
	var open: bool = holder != "" and not WarMechanic.at_war(state, country, holder)
	var harbours: Array = state.public_works.harbours
	var ships := 0.0
	for ship: ArmyUnit in patrols.get(Seas.port(state, coast), []):
		if ship.country == country or WarMechanic.together(state, country, ship.country):
			ships += landed_by(state, ship)
	return {"harbour": float(harbours[place.harbour if open else 0].feeds), "ships": ships}


static func landed_by(state: GameState, ship: ArmyUnit) -> float:
	## Men a warship offshore lands supplies for with its boats.
	var rules: Dictionary = state.war_rules.lanes
	return ship.pop.size / 100.0 * ship.hull * (rules.boats_land if ArmyMechanic.kind(state, ship).get("near_home", false) else rules.ship_lands)


static func units_loaded(state: GameState, country: String, coast: String) -> int:
	## Units a coast can put aboard ship in a month. Abroad the boats of warships offshore help: one unit for each 100 of their crew.
	var loads := int(Seas.harbour(state, coast).loads)
	if state.provinces[coast].owner == country:
		return loads
	return loads + floori(room(state, country, coast, patrols_of(state)).ships / float(state.war_rules.lanes.ship_lands) + 0.2)


static func coasts_for(state: GameState, country: Country, place: String, zoc: Dictionary) -> Dictionary:
	## Coast -> share of what lands there that can get to a province. Forts block the way as they do on land.
	var lost: float = state.rules.armies.supply_lost_per_province * country.effect("supply_lost")
	var harsh: float = state.war_rules.land.harsh_ground_supply.get(state.provinces[place].ground, 0.0)
	var steps := _steps_around(state, country, place, zoc, lost)
	var result := {}
	for id: String in steps:
		var share: float = 1.0 - steps[id] * lost - (harsh if id != place else 0.0)
		if share > 0.0 and state.provinces[id].owner != country.id and Seas.port(state, id) != "":
			result[id] = share
	return result


static func with_sea(state: GameState, country: Country, lines: Dictionary) -> Dictionary:
	## Adds to supply lines overland what this month's sea lanes bring to the land around their coasts, for the map.
	var lost: float = state.rules.armies.supply_lost_per_province * country.effect("supply_lost")
	var zoc := FortMechanic.hostile_zoc(state, country.id)
	for coast: String in state.sea_lanes.get(country.id, {}):
		var steps := _steps_around(state, country, coast, zoc, lost)
		for id: String in steps:
			var harsh: float = state.war_rules.land.harsh_ground_supply.get(state.provinces[id].ground, 0.0) if id != coast else 0.0
			lines[id] = maxf(lines.get(id, 0.0), state.sea_lanes[country.id][coast].share * (1.0 - steps[id] * lost - harsh))
	return lines


static func _steps_around(state: GameState, country: Country, place: String, zoc: Dictionary, lost: float) -> Dictionary:
	## Province -> ordinary marches from a place, as far as anything still arrives.
	var steps := {place: 0.0}
	var queue: Array[String] = [place]
	var next := 0
	while next < queue.size():
		var here := queue[next]
		next += 1
		for id: String in state.provinces[here].neighbours:
			var total: float = steps[here] + Routes.step(state, id, here)
			if total * lost < 1.0 and total < steps.get(id, INF) and MarchingMechanic.may_enter(state, country.id, id) \
					and not FortMechanic.supply_blocked(state, country.id, id, zoc):
				steps[id] = total
				queue.append(id)
	return steps


# --- The lane ---

static func _open_harbours(state: GameState, country: Country) -> Array[String]:
	## Where supplies can leave from: coasts in the market where the state buys, or else any other of its own.
	var center := state.home_market(country).center
	var near: Array[String] = []
	var others: Array[String] = []
	for province in country.provinces:
		var tile := Seas.port(state, province.id)
		if tile == "" or province.occupier != "" or province.siege_by != "" or state.revolts.has(province.id) or NavyMechanic.is_blockaded(state, country.id, tile):
			continue
		if province.market == center:
			near.append(province.id)
		else:
			others.append(province.id)
	return others if near.is_empty() else near


static func _open(state: GameState, country: Country, coast: String, harbours: Array[String], patrols: Dictionary) -> Dictionary:
	## The quickest lane to a coast, or nothing if the enemy has shut its water.
	if NavyMechanic.is_blockaded(state, country.id, Seas.port(state, coast)):
		return {}
	var from := ""
	var days := INF
	for harbour in harbours:
		var way := PresenceMechanic.days_between(state, country.id, harbour, coast)
		if way < days:
			days = way
			from = harbour
	if from == "":
		return {}
	var lane := {"from": from, "days": days, "men": 0.0, "share": 0.0, "spare": 0.0, "paid": 1.0, "freight": 0.0}
	lane.merge(room(state, country.id, coast, patrols))
	lane.room = lane.harbour + lane.ships
	lane.merge(raiders_on(state, country.id, Seas.voyage(state, from, coast), patrols))
	return lane


static func patrols_of(state: GameState) -> Dictionary:
	## Sea tile -> warships on patrol there.
	var result := {}
	for unit: ArmyUnit in state.units.values():
		if NavyMechanic.on_patrol(state, unit):
			result.get_or_add(unit.tile, []).append(unit)
	return result


static func raiders_on(state: GameState, country: String, tiles: Array[String], patrols: Dictionary) -> Dictionary:
	## What enemy patrols take on a lane: {raided: share, takers: {country: part of that}, worst: the tile where most is lost}.
	var rules: Dictionary = state.war_rules.lanes
	var left := 1.0
	var takers := {}
	var worst := ""
	var most := 0.0
	for i in tiles.size():
		var enemies := {}
		var power := 0.0
		var guards := 0.0
		for ship: ArmyUnit in patrols.get(tiles[i], []):
			if WarMechanic.at_war(state, country, ship.country):
				enemies[ship.country] = enemies.get(ship.country, 0.0) + catches(state, ship)
				power += NavyMechanic.strength(state, ship)
			elif ship.country == country or WarMechanic.together(state, country, ship.country):
				guards += NavyMechanic.strength(state, ship)
		if enemies.is_empty():
			continue
		var exposed := _exposure(state, tiles, i) * clampf(1.0 - guards / maxf(power, 0.01), 0.0, 1.0)
		var taken := 0.0
		for enemy: String in enemies:
			var part: float = enemies[enemy] * exposed
			taken += part
			takers[enemy] = takers.get(enemy, 0.0) + part
		taken = minf(taken, 0.95)
		left *= 1.0 - taken
		if taken > most:
			most = taken
			worst = tiles[i]
	var all: float = takers.values().reduce(func(sum: float, part: float) -> float: return sum + part, 0.0)
	for enemy: String in takers:
		takers[enemy] /= maxf(all, 0.0001)
	return {"raided": minf(1.0 - left, rules.most_raided), "takers": takers, "worst": worst}


static func catches(state: GameState, ship: ArmyUnit) -> float:
	## Share of the cargo one patrol takes where all of it passes close by.
	return ArmyMechanic.kind(state, ship).catches_daily * state.war_rules.lanes.raids * ship.hull \
		* (BattleMechanic.known(state, ship.country, "frigate_catches") if ship.type == "frigate" else 1.0)


static func _exposure(state: GameState, tiles: Array[String], i: int) -> float:
	## Ships come together at both ends of a lane and in straits. In the open ocean they are hard to find.
	var rules: Dictionary = state.war_rules.lanes
	var from_end := mini(i, tiles.size() - 1 - i)
	if from_end == 0:
		return 1.0
	return rules.near_ends if from_end == 1 or tiles[i] in rules.straits else rules.open_ocean


static func _pay(state: GameState, country: Country, lanes: Dictionary) -> void:
	## The state pays the freight and for what is lost. The captors sell that.
	var due := 0.0
	for lane: Dictionary in lanes.values():
		lane.rate = lane.days * state.market_rules.between_centers_a_day
		lane.freight = minf(lane.men, lane.room) * state.goods.grain.bulk * lane.rate
		due += lane.freight
	var paid := clampf(country.treasury / maxf(due, 0.001), 0.0, 1.0)
	if due > 0.0:
		country.note_money("Supply ships", -due * paid)
	var market := state.home_market(country)
	for lane: Dictionary in lanes.values():
		lane.paid = paid
		lane.freight *= paid
		lane.share = minf(1.0, lane.room / maxf(lane.men, 1.0)) * (1.0 - lane.raided) * paid
		lane.spare = maxf(0.0, lane.room - lane.men) * paid
		if lane.raided > 0.0:
			var stolen := SupplyMechanic.buy(country, market, "grain", minf(lane.men, lane.room) * paid * lane.raided)
			for enemy: String in lane.takers:
				if state.countries.has(enemy):
					state.countries[enemy].note_money("Prizes at sea", stolen * lane.takers[enemy] * market.prices.grain)


static func fill(state: GameState, country: Country, unit: ArmyUnit, good: String, amount: float) -> float:
	## How much of a good for the stores of supply units still fits on the ships. The state pays the freight.
	var lane: Dictionary = state.sea_lanes.get(country.id, {}).get(unit.coast, {})
	if lane.is_empty():
		return amount
	var grain := good == "grain"
	var fits: float = minf(amount, lane.spare * (1.0 - lane.raided)) if grain else amount
	if fits <= 0.0:
		return 0.0
	if grain:
		lane.spare -= fits / maxf(1.0 - lane.raided, 0.01)
	var cost: float = fits * state.goods[good].bulk * lane.rate
	country.note_money("Supply ships", -minf(cost, maxf(country.treasury, 0.0)))
	lane.freight += cost
	return fits


# --- Before a landing ---

static func men_fed(state: GameState, country: String, coast: String, ships: Array) -> float:
	## Men a landing on a coast could be supplied for over the sea if these warships went along.
	var fed: float = room(state, country, coast, {}).harbour
	for ship: ArmyUnit in ships:
		fed += landed_by(state, ship)
	return fed


# --- Words ---

static func weakest_link(state: GameState, unit: ArmyUnit) -> String:
	## What keeps most supplies from a unit abroad, or "" when nearly all of them arrive.
	if unit.at_sea or unit.line >= 0.95 or state.provinces[unit.province()].owner == unit.country:
		return ""
	var lane: Dictionary = state.sea_lanes.get(unit.country, {}).get(unit.coast, {})
	if lane.is_empty():
		return "Distance and rough ground take the rest." if unit.line > 0.0 else "No road from your land and no open sea lane reaches it."
	var coast: String = state.provinces[unit.coast].name
	var lands: float = minf(1.0, lane.room / maxf(lane.men, 1.0))
	var inland: float = unit.line / maxf(lane.share, 0.001)
	var least := minf(minf(lands, inland), minf(1.0 - lane.raided, lane.paid))
	if least == lands:
		var ships := " Warships offshore land supplies for %s of them." % str(roundi(lane.ships)) if lane.ships > 0.0 else ""
		return "Supplies for %s of %s men can land at %s.%s" % [str(roundi(lane.room)), str(roundi(lane.men)), coast, ships]
	if least == 1.0 - lane.raided:
		return "Enemy ships take %d%% of its supplies, most of it on %s." % [roundi(lane.raided * 100.0), state.sea_tiles[lane.worst].name]
	if least == lane.paid:
		return "The treasury paid for %d%% of the freight." % roundi(lane.paid * 100.0)
	return "The way inland from %s takes %d%% of its supplies." % [coast, roundi((1.0 - inland) * 100.0)]
