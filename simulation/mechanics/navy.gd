class_name NavyMechanic
extends RefCounted
## Warships: sailing from tile to tile, patrols, blockades and battles at sea. Numbers are under "sea" in data/war.json.
## A warship is an ArmyUnit whose pop.province is its home port and whose tile is where it is.


static func is_ship(state: GameState, unit: ArmyUnit) -> bool:
	return ArmyMechanic.kind(state, unit).category == "ships"


static func launch(state: GameState, unit: ArmyUnit) -> void:
	unit.at_sea = true
	unit.tile = Seas.port(state, unit.province())
	var news := "%s is back in service in %s." if unit.laid_up else "%s has been launched in %s."
	unit.laid_up = false
	state.log_event(unit.country, news % [unit.name, state.provinces[unit.province()].name])


static func on_patrol(state: GameState, unit: ArmyUnit) -> bool:
	return unit.patrol and unit.at_sea and not unit.retreating and unit.voyage.is_empty() and is_ship(state, unit)


static func sail_one_day(state: GameState, unit: ArmyUnit) -> void:
	if unit.voyage.is_empty():
		if unit.hull < 1.0 and in_port(state, unit):
			unit.hull = minf(1.0, unit.hull + repairs_daily(state, haven(state, unit)))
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


# --- In port and mothballed ---

static func haven(state: GameState, unit: ArmyUnit) -> String:
	## The best harbour in its tile that can take this ship: its own nation's or a war ally's, and not occupied. "" if there is none.
	var best := ""
	for coast: String in state.sea_tiles[unit.tile].coasts if unit.tile != "" else {}:
		var place: Province = state.provinces.get(coast)
		if place == null or place.occupier != "" or place.harbour < ArmyMechanic.kind(state, unit).harbour:
			continue
		if place.owner != unit.country and not WarMechanic.together(state, unit.country, place.owner):
			continue
		if best == "" or place.harbour > state.provinces[best].harbour:
			best = coast
	return best


static func in_port(state: GameState, unit: ArmyUnit) -> bool:
	## A ship in port cannot be attacked and is repaired, but does nothing at sea.
	return not unit.patrol and unit.at_sea and unit.voyage.is_empty() and is_ship(state, unit) and haven(state, unit) != ""


static func nearest_port(state: GameState, unit: ArmyUnit) -> String:
	## The tile of the nearest harbour of its own nation that can take it, or "".
	var best := ""
	for province in state.countries[unit.country].provinces:
		var tile := Seas.port(state, province.id)
		if tile != "" and province.occupier == "" and province.harbour >= ArmyMechanic.kind(state, unit).harbour and can_reach(state, unit, tile) \
				and Seas.far(state, unit.tile, tile) < (INF if best == "" else Seas.far(state, unit.tile, best)):
			best = tile
	return best


static func repairs_daily(state: GameState, province: String) -> float:
	return state.war_rules.sea.repairs_daily * Seas.harbour(state, province).repairs


static func build_days(state: GameState, type: String, province: Province) -> int:
	## Better harbours build ships faster.
	return maxi(1, roundi(state.unit_types[type].muster_days * state.countries[province.owner].effect("muster") / Seas.harbour(state, province.id).shipbuilding))


static func refit_days(state: GameState, unit: ArmyUnit) -> int:
	return maxi(1, roundi(build_days(state, unit.type, state.provinces[unit.province()]) * state.war_rules.mothball.refit_days))


static func refit_goods(state: GameState, unit: ArmyUnit) -> Dictionary:
	var goods := {}
	for good: String in ArmyMechanic.kind(state, unit).goods:
		goods[good] = ArmyMechanic.kind(state, unit).goods[good] * state.war_rules.mothball.refit_goods
	return goods


static func problem_with_mothballing(state: GameState, unit: ArmyUnit) -> String:
	if unit.laid_up:
		return "%s is already mothballed." % unit.name
	if unit.mustering > 0:
		return "%s is still being built." % unit.name
	if not in_port(state, unit) or state.provinces[haven(state, unit)].owner != unit.country:
		return "%s must first be in one of your ports." % unit.name
	return ""


static func lay_up(state: GameState, unit: ArmyUnit) -> void:
	## Most of the crew go ashore and back to work. A watch stays aboard.
	var port: Province = state.provinces[haven(state, unit)]
	unit.pop.province = port.id   ## This is now its home port.
	unit.laid_up = true
	unit.stack = 0
	var ashore: float = unit.pop.size * (1.0 - state.war_rules.mothball.watch)
	var men := state.add_pop(unit.pop.culture, unit.pop.genes, unit.pop.pop_class, port.id, 0.0)
	unit.pop.split_off(ashore, men)
	_settle(state, men, port)


static func change_crew(state: GameState, unit: ArmyUnit, crew: Pop) -> void:
	## A new crew comes aboard and the watch goes ashore.
	var port: Province = state.provinces[unit.province()]
	var watch := unit.pop
	watch.unit = 0
	port.pops.append(watch)
	_settle(state, watch, port)
	port.pops.erase(crew)
	crew.job = ""
	crew.unit = unit.id
	unit.pop = crew


static func _settle(state: GameState, men: Pop, port: Province) -> void:
	men.job = ""
	men.months_here = 0
	men.veteran = true
	LawEffectMechanic.come_home(state, men, port)


static func burn_laid_up(state: GameState, province: Province, enemy: String) -> void:
	## An enemy who takes a harbour burns the mothballed ships in it.
	for unit: ArmyUnit in state.units.values():
		if not unit.laid_up or unit.province() != province.id or not WarMechanic.at_war(state, unit.country, enemy):
			continue
		var kind := ArmyMechanic.kind(state, unit)
		var war := WarMechanic.between(state, enemy, unit.country)
		if not war.is_empty():
			WarMechanic.note_losses(state, unit.country, [enemy], state.war_rules.score.ship * ArmyMechanic.men_in(state, unit.type) / 100.0 * kind.guns)
			WarMechanic.tell(state, war, "%s has burnt %s, of %s, which lay mothballed in %s." % [
				state.countries[enemy].name, unit.name, state.countries[unit.country].name, province.name], "battle", province.id)
		unit.at_sea = false
		ArmyMechanic.break_up(state, unit)   ## The watch gets ashore.


# --- Each month ---

static func run(state: GameState) -> void:
	## Each month: wear, ships that have lost their port, and who is blockaded.
	for unit: ArmyUnit in state.units.values():
		if not is_ship(state, unit) or unit.mustering > 0 and not unit.laid_up:
			continue
		if on_patrol(state, unit):
			unit.hull = maxf(0.1, unit.hull - state.war_rules.sea.wear_monthly * BattleMechanic.known(state, unit.country, "ship_wear"))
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
		if unit.laid_up:   ## It is towed there.
			unit.tile = Seas.port(state, best)
	else:
		ArmyMechanic.break_up(state, unit)


static func fuel_needed(state: GameState, unit: ArmyUnit) -> float:
	## What its engines burn in a month at sea. In port they are cold.
	return ArmyMechanic.kind(state, unit).get("fuel_per_man", 0.0) * unit.pop.size


static func stoke(state: GameState, country: Country, unit: ArmyUnit) -> void:
	## Buys fuel for a steam warship. One that gets less than half of it makes for port.
	if unit.mustering > 0 or unit.laid_up or in_port(state, unit):
		unit.fires = 1.0
		return
	var wanted := fuel_needed(state, unit)
	unit.fires = SupplyMechanic.issue(state, country, unit, HeatingMechanic.GOOD, wanted) / maxf(wanted, 0.001)
	if unit.fires >= 0.5 or not unit.voyage.is_empty():
		return
	var tile := nearest_port(state, unit)
	if tile == "":
		return
	unit.patrol = false
	if tile != unit.tile:
		order(state, unit, tile)
	state.log_event(country.id, "%s has no fuel and goes into port." % unit.name, "routine", unit.province())


static func problem_with_fuel(state: GameState, unit: ArmyUnit) -> String:
	## Why a steam warship cannot leave port, or "".
	var wanted := fuel_needed(state, unit)
	if wanted <= 0.0 or not in_port(state, unit) or SupplyMechanic.market_of(state, unit).stock[HeatingMechanic.GOOD] >= wanted * 0.5:
		return ""
	return "%s needs %d fuel a month, and the market has only %d. It stays in port." % [unit.name, wanted, SupplyMechanic.market_of(state, unit).stock[HeatingMechanic.GOOD]]


static func supply_line(state: GameState, unit: ArmyUnit) -> float:
	## Ships are supplied well in home waters and worse in strange ones.
	if unit.tile == "" or unit.tile == Seas.port(state, unit.province()) or in_port(state, unit):
		return 1.0
	return clampf(0.5 + PresenceMechanic.of(state, unit.country, unit.tile), 0.0, 1.0)


# --- Blockades ---

static func find_blockades(state: GameState) -> void:
	## Country -> {tile: {enemy: true}}, where enemies patrol and its side has less than breaks_blockade of their strength.
	state.blockades = {}
	if state.wars.is_empty():
		return
	var patrols := {}   ## tile -> {country: strength}
	for unit: ArmyUnit in state.units.values():
		if on_patrol(state, unit):
			var here: Dictionary = patrols.get_or_add(unit.tile, {})
			here[unit.country] = here.get(unit.country, 0.0) + strength(state, unit)
	for tile: String in patrols:
		for war: Dictionary in state.wars.values():
			for country: String in war.attackers + war.defenders:
				var ours := 0.0
				var theirs := 0.0
				for friend: String in WarMechanic.friends(war, country):
					ours += patrols[tile].get(friend, 0.0)
				for enemy: String in WarMechanic.foes(war, country):
					theirs += patrols[tile].get(enemy, 0.0)
				if ours >= theirs * state.war_rules.sea.breaks_blockade:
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

static func full_guns(state: GameState, type: String) -> float:
	## Strength of a new ship, before techs.
	return ArmyMechanic.men_in(state, type) / 100.0 * state.unit_types[type].guns


static func guns(state: GameState, unit: ArmyUnit) -> float:
	## Strength when whole and well supplied. A frigate with a full crew has 1.
	return unit.pop.size / 100.0 * ArmyMechanic.kind(state, unit).guns * (BattleMechanic.known(state, unit.country, "liner_guns") if unit.type == "ship_of_the_line" else 1.0)


static func strength(state: GameState, unit: ArmyUnit) -> float:
	return guns(state, unit) * (0.3 + 0.7 * unit.hull) * (0.5 + 0.5 * unit.supply) * SpendingMechanic.strength(state, unit.country)


static func fight_one_day(state: GameState) -> void:
	var rules: Dictionary = state.war_rules.sea
	var here := {}   ## tile -> country -> warships
	var transports: Array[ArmyUnit] = []
	for unit: ArmyUnit in state.units.values():
		if not unit.at_sea or unit.tile == "" or unit.retreating or in_port(state, unit):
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
						chance += ArmyMechanic.kind(state, ship).catches_daily * (BattleMechanic.known(state, country, "frigate_catches") if ship.type == "frigate" else 1.0)
						hunter = country
		if chance <= 0.0 or here[unit.tile].has(unit.country) or state.rng.randf() > chance:
			continue
		WarMechanic.note_losses(state, unit.country, [hunter], unit.pop.size / 100.0 * state.war_rules.score.per_100_dead)
		WarMechanic.tell(state, WarMechanic.between(state, hunter, unit.country), "Ships of %s have caught %s on %s. The troopship went down with everyone aboard." % [
			state.countries[hunter].name, unit.name, state.sea_tiles[unit.tile].name], "battle", unit.route[0] if not unit.route.is_empty() else "")
		WarRecordMechanic.note_ship(state, WarMechanic.between(state, hunter, unit.country), unit, state.sea_tiles[unit.tile].name, unit.pop.size, [hunter])
		WarRecordMechanic.lose(state, unit.country, "battle", unit.pop.size, WarMechanic.between(state, hunter, unit.country))
		RecordsMechanic.note_change(state, unit.country, "Lost in battle at sea", -unit.pop.size)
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
			RecordsMechanic.note_change(state, country, "Lost in battle at sea", -ship.pop.size * harm * 0.4)
			ship.pop.size *= 1.0 - harm * 0.4
			if ship.hull <= 0.0 or ship.pop.size < state.rules.armies.disband_below:
				WarMechanic.note_losses(state, country, enemies, state.war_rules.score.ship * ArmyMechanic.men_in(state, ship.type) / 100.0 * ArmyMechanic.kind(state, ship).guns)
				WarMechanic.tell(state, WarMechanic.between(state, country, enemies[0]), "%s, of %s, has been sunk on %s." % [
					ship.name, state.countries[country].name, state.sea_tiles[tile].name], "battle", ship.province())
				WarRecordMechanic.note_ship(state, WarMechanic.between(state, country, enemies[0]), ship, state.sea_tiles[tile].name, ship.pop.size, enemies)
				WarRecordMechanic.lose(state, country, "battle", ship.pop.size, WarMechanic.between(state, country, enemies[0]))
				RecordsMechanic.note_change(state, country, "Lost in battle at sea", -ship.pop.size)
				state.units.erase(ship.id)
			elif ship.hull < rules.flees_below:
				var home := Seas.port(state, ship.province())
				if haven(state, ship) != "":
					ship.patrol = false
					ship.voyage.clear()
					state.log_event(country, "%s is badly damaged and has gone into port in %s." % [ship.name, state.provinces[haven(state, ship)].name], "battle", ship.province())
				elif home != "" and home != tile:
					ship.patrol = false
					ship.retreating = true
					order(state, ship, home)
					state.log_event(country, "%s is badly damaged and is making for home." % ship.name, "battle", ship.province())
