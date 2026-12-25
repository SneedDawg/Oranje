class_name NavyMechanic
extends RefCounted
## Warships: sailing from tile to tile, patrols, blockades and battles at sea. Numbers are under "sea" in data/war.json.
## A warship is an ArmyUnit whose pop.province is its home port and whose tile is where it is.


static func is_ship(state: GameState, unit: ArmyUnit) -> bool:
	return ArmyMechanic.kind(state, unit).category == "ships"


static func launch(state: GameState, unit: ArmyUnit) -> void:
	unit.at_sea = true
	unit.tile = Seas.port(state, unit.province())
	state.log_event(unit.country, "%s has been launched in %s." % [unit.name, state.provinces[unit.province()].name])


static func on_patrol(state: GameState, unit: ArmyUnit) -> bool:
	return unit.patrol and unit.at_sea and not unit.retreating and unit.voyage.is_empty() and is_ship(state, unit)


static func sail_one_day(state: GameState, unit: ArmyUnit) -> void:
	if unit.voyage.is_empty():
		if not unit.patrol and unit.hull < 1.0 and _is_docked(state, unit):
			unit.hull = minf(1.0, unit.hull + state.war_rules.sea.repairs_daily)
			if unit.hull >= 1.0:
				state.log_event(unit.country, "%s is fully repaired." % unit.name)
		return
	if unit.days_left <= 0:
		unit.days_left = Seas.days(state, Seas.far(state, unit.tile, unit.voyage[0]), unit.country)
	unit.days_left -= 1
	if unit.days_left <= 0:
		unit.tile = unit.voyage.pop_front()
		if unit.voyage.is_empty():
			unit.retreating = false
			state.log_event(unit.country, "%s has reached %s." % [unit.name, state.sea_tiles[unit.tile].name])


static func can_reach(state: GameState, unit: ArmyUnit, tile: String) -> bool:
	## War boats keep to their home waters and those next to them.
	var home := Seas.port(state, unit.province())
	return not ArmyMechanic.kind(state, unit).get("near_home", false) or tile == home or state.sea_tiles[tile].neighbours.has(home)


static func order(state: GameState, unit: ArmyUnit, tile: String) -> void:
	var way := Seas.way(state, unit.tile, tile)
	way.pop_front()
	unit.voyage = way
	unit.days_left = 0


static func _is_docked(state: GameState, unit: ArmyUnit) -> bool:
	for coast: String in state.sea_tiles[unit.tile].coasts:
		if state.provinces.has(coast) and state.provinces[coast].owner == unit.country and state.provinces[coast].harbour >= ArmyMechanic.kind(state, unit).harbour:
			return true
	return false


static func run(state: GameState) -> void:
	## Each month: wear, ships that have lost their port, and who is blockaded.
	for unit: ArmyUnit in state.units.values():
		if not is_ship(state, unit) or unit.mustering > 0:
			continue
		if on_patrol(state, unit):
			unit.hull = maxf(0.1, unit.hull - state.war_rules.sea.wear_monthly)
		keep_home(state, unit)
	find_blockades(state)


static func keep_home(state: GameState, unit: ArmyUnit) -> void:
	## A ship whose home port is lost moves to another coast. Without one the crew goes ashore.
	if state.provinces[unit.province()].owner == unit.country:
		return
	var best := ""
	for province in state.countries[unit.country].provinces:
		if Seas.port(state, province.id) != "" and (best == "" or province.harbour > state.provinces[best].harbour):
			best = province.id
	if best != "":
		unit.pop.province = best
	else:
		ArmyMechanic.break_up(state, unit)


static func supply_line(state: GameState, unit: ArmyUnit) -> float:
	## Ships are supplied well in home waters and worse in strange ones.
	if unit.tile == "" or unit.tile == Seas.port(state, unit.province()):
		return 1.0
	return clampf(0.5 + PresenceMechanic.of(state, unit.country, unit.tile), 0.0, 1.0)


# --- Blockades ---

static func find_blockades(state: GameState) -> void:
	## Country -> {tile: {enemy: true}}, where enemies patrol and it does not.
	state.blockades = {}
	if state.wars.is_empty():
		return
	var patrols := {}   ## tile -> {country: true}
	for unit: ArmyUnit in state.units.values():
		if on_patrol(state, unit):
			patrols.get_or_add(unit.tile, {})[unit.country] = true
	for tile: String in patrols:
		for war: Dictionary in state.wars.values():
			for country: String in war.attackers + war.defenders:
				if WarMechanic.friends(war, country).any(func(friend: String) -> bool: return patrols[tile].has(friend)):
					continue
				for enemy: String in WarMechanic.foes(war, country):
					if patrols[tile].has(enemy):
						state.blockades.get_or_add(country, {}).get_or_add(tile, {})[enemy] = true
	state.sea_days.clear()


static func is_blockaded(state: GameState, country: String, tile: String) -> bool:
	return state.blockades.get(country, {}).has(tile)


static func blockaded_share(state: GameState, country: String, by := "") -> float:
	## Share of a country's harbours that enemies, or one enemy, have shut.
	if not state.blockades.has(country):
		return 0.0
	var shut := 0.0
	var all := 0.0
	for province in state.countries[country].provinces:
		var tile := Seas.port(state, province.id)
		if tile == "":
			continue
		var loads: float = Seas.harbour(state, province.id).loads
		all += loads
		var enemies: Dictionary = state.blockades[country].get(tile, {})
		if not enemies.is_empty() and (by == "" or enemies.has(by)):
			shut += loads
	return shut / maxf(all, 1.0)


# --- Fighting ---

static func guns(state: GameState, unit: ArmyUnit) -> float:
	## Strength when whole and well supplied. A frigate with a full crew has 1.
	return unit.pop.size / 100.0 * ArmyMechanic.kind(state, unit).guns


static func strength(state: GameState, unit: ArmyUnit) -> float:
	return guns(state, unit) * (0.3 + 0.7 * unit.hull) * (0.5 + 0.5 * unit.supply)


static func fight_one_day(state: GameState) -> void:
	var rules: Dictionary = state.war_rules.sea
	var here := {}   ## tile -> country -> warships
	var transports: Array[ArmyUnit] = []
	for unit: ArmyUnit in state.units.values():
		if not unit.at_sea or unit.tile == "" or unit.retreating:
			continue
		if is_ship(state, unit):
			here.get_or_add(unit.tile, {}).get_or_add(unit.country, []).append(unit)
		else:
			transports.append(unit)
	for tile: String in here:
		_fight_in(state, tile, here[tile], rules)
	for unit in transports:
		var chance := 0.0
		var hunter := ""
		for country: String in here.get(unit.tile, {}):
			if WarMechanic.at_war(state, country, unit.country):
				for ship: ArmyUnit in here[unit.tile][country]:
					if on_patrol(state, ship):
						chance += ArmyMechanic.kind(state, ship).catches_daily
						hunter = country
		if chance <= 0.0 or here[unit.tile].has(unit.country) or state.rng.randf() > chance:
			continue
		WarMechanic.note_losses(state, unit.country, [hunter], unit.pop.size / 100.0 * state.war_rules.score.per_100_dead)
		WarMechanic.tell(state, WarMechanic.between(state, hunter, unit.country), "Ships of %s have caught %s on %s. The troopship went down with everyone aboard." % [
			state.countries[hunter].name, unit.name, state.sea_tiles[unit.tile].name], "battle", unit.route[0] if not unit.route.is_empty() else "")
		WarRecordMechanic.note_ship(state, WarMechanic.between(state, hunter, unit.country), unit, state.sea_tiles[unit.tile].name, unit.pop.size, [hunter])
		WarRecordMechanic.lose(state, unit.country, "battle", unit.pop.size, WarMechanic.between(state, hunter, unit.country))
		state.units.erase(unit.id)


static func _fight_in(state: GameState, tile: String, sides: Dictionary, rules: Dictionary) -> void:
	if sides.size() < 2:
		return
	var power := {}
	for country: String in sides:
		power[country] = 0.0
		for ship: ArmyUnit in sides[country]:
			power[country] += strength(state, ship)
	for country: String in sides:
		var enemies := sides.keys().filter(func(other: String) -> bool: return WarMechanic.at_war(state, country, other))
		var against := 0.0
		for enemy: String in enemies:
			against += power[enemy]
		if against <= 0.0:
			continue
		var harm: float = clampf(against / maxf(power[country], 0.05), 0.2, 4.0) * rules.hull_daily * state.rng.randf_range(0.5, 1.5)
		for ship: ArmyUnit in sides[country]:
			ship.hull -= harm
			WarRecordMechanic.lose(state, country, "battle", ship.pop.size * harm * 0.4, WarMechanic.between(state, country, enemies[0]))
			ship.pop.size *= 1.0 - harm * 0.4
			if ship.hull <= 0.0 or ship.pop.size < state.rules.armies.disband_below:
				WarMechanic.note_losses(state, country, enemies, state.war_rules.score.ship * ArmyMechanic.men_in(state, ship.type) / 100.0 * ArmyMechanic.kind(state, ship).guns)
				WarMechanic.tell(state, WarMechanic.between(state, country, enemies[0]), "%s, of %s, has been sunk on %s." % [
					ship.name, state.countries[country].name, state.sea_tiles[tile].name], "battle", ship.province())
				WarRecordMechanic.note_ship(state, WarMechanic.between(state, country, enemies[0]), ship, state.sea_tiles[tile].name, ship.pop.size, enemies)
				WarRecordMechanic.lose(state, country, "battle", ship.pop.size, WarMechanic.between(state, country, enemies[0]))
				state.units.erase(ship.id)
			elif ship.hull < rules.flees_below:
				var home := Seas.port(state, ship.province())
				if home != "" and home != tile:
					ship.patrol = false
					ship.retreating = true
					order(state, ship, home)
					state.log_event(country, "%s is badly damaged and is making for home." % ship.name, "battle", ship.province())
