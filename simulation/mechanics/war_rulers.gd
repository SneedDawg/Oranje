class_name WarRulerMechanic
extends RefCounted
## How computer nations start, fight and end wars. They use Commands like the player.
## Their appetite is under "war" in data/rulers.json and the pace is under "rulers" in data/war.json.


static func run(state: GameState, country: Country, ruler: Dictionary, yearly: bool) -> void:
	var wars := WarMechanic.wars_of(state, country.id)
	if wars.is_empty():
		_lay_up_ships(state, country)
		if yearly:
			_consider(state, country, ruler)
		return
	_raise(state, country, wars)
	_order_ships(state, country, wars)
	_order_army(state, country, wars)
	for war in wars:
		if state.wars.has(war.id):
			_seek_peace(state, country, war)


static func power(state: GameState, country: String) -> float:
	## Soldiers it has, and could soon raise and pay.
	var rules: Dictionary = state.war_rules.rulers
	var men := 0.0
	for unit in state.units_of(country):
		if ArmyMechanic.kind(state, unit).category == "soldiers":
			men += unit.pop.size
	var could: float = state.population_of(country) * rules.draft * clampf(state.countries[country].treasury / rules.treasury, 0.2, 1.5)
	return maxf(men, could)


# --- Starting ---

static func _consider(state: GameState, country: Country, ruler: Dictionary) -> void:
	var rules: Dictionary = state.war_rules.rulers
	var taste: Dictionary = ruler.get("war", {})
	if taste.is_empty() or state.calendar.year - int(state.rules.start.year) < rules.peaceful_years or state.rng.randf() > taste.eager:
		return
	if country.treasury < rules.treasury + RulerMechanic.monthly_costs(country) * 3.0 or country.provinces.any(func(place: Province) -> bool: return state.revolts.has(place.id)):
		return
	var ours := power(state, country.id)
	var wants: Array = ruler.get("claims", {}).get("wants", [])
	var worth: Dictionary = state.claims_rules.rulers.worth
	var best: Province = null
	var most := 0.0
	for other: Country in state.countries.values():
		if other.id == state.hospital_rules.country or WarMechanic.problem(state, country.id, other.id) != "":
			continue
		var odds := ours / maxf(power(state, other.id), 1.0)
		if odds < rules.stronger_by:
			continue
		for province in WarMechanic.targets(state, country.id, other.id):
			var next_door := province.neighbours.any(func(id: String) -> bool: return state.provinces[id].owner == country.id)
			if not next_door and not taste.get("by_sea", false) or province.id == other.capital:
				continue
			var score: float = worth.get(province.worth, 1) + (2.0 if next_door else 0.0)
			for good: String in wants:
				score += 1.5 if province.known_for.has(good) else 0.0
			if WarMechanic.cause(state, country.id, other.id, "province", province.id) != "":
				score *= 2.0
			score *= minf(odds, 3.0)
			if score > most:
				most = score
				best = province
	if best != null:
		Commands.declare_war(state, country.id, best.owner, "province", best.id)


# --- Fighting ---

static func _raise(state: GameState, country: Country, wars: Array[Dictionary]) -> void:
	var rules: Dictionary = state.war_rules.rulers
	var companies := 0
	var ships := 0
	for unit in state.units_of(country.id):
		match ArmyMechanic.kind(state, unit).category:
			"soldiers":
				companies += 1
			"ships":
				ships += 1
	var theirs := 0
	for war in wars:
		for unit in state.units_of(WarMechanic.foe(war, country.id)):
			theirs += int(ArmyMechanic.kind(state, unit).category == "soldiers")
	var wanted := clampi(ceili(state.population_of(country.id) * rules.draft_raised / state.rules.armies.men), int(rules.least_companies), int(rules.most_companies))
	wanted = mini(maxi(wanted, theirs + 1), int(rules.most_companies))
	var places := country.provinces.filter(func(place: Province) -> bool: return place.occupier == "" and not state.revolts.has(place.id))
	places.sort_custom(func(a: Province, b: Province) -> bool: return a.population() > b.population())
	var spare := 250.0 if wars.any(func(war: Dictionary) -> bool: return war.defender == country.id) else 500.0
	for i in int(rules.raise_monthly):
		if companies < wanted and country.treasury > spare and _raise_one(state, country, places, "company"):
			companies += 1
	if ships < rules.frigates and country.treasury > rules.treasury:
		_raise_one(state, country, places.filter(func(place: Province) -> bool: return Routes.is_harbour(state, place.id) and Routes.is_coast(state, place.id)), "frigate")


static func _raise_one(state: GameState, country: Country, places: Array, type: String) -> bool:
	for place: Province in places:
		for pop in place.pops:
			if pop.pop_class in ["farmers", "labourers"] and not SlaveryMechanic.is_owned(state, pop) and Commands.raise_unit(state, country.id, pop.id, type) == "":
				return true
	return false


static func _order_ships(state: GameState, country: Country, wars: Array[Dictionary]) -> void:
	## Blockade the enemy's best harbour if its ships there are no stronger, or else guard the home port.
	var ships := state.units_of(country.id).filter(func(unit: ArmyUnit) -> bool: return NavyMechanic.is_ship(state, unit) and unit.tile != "" and not unit.retreating)
	if ships.is_empty():
		return
	var target := ""
	var best := -1
	for province in state.countries[WarMechanic.foe(wars[0], country.id)].provinces:
		if Seas.port(state, province.id) != "" and province.harbour > best:
			best = province.harbour
			target = Seas.port(state, province.id)
	var ours := 0.0
	var theirs := 0.0
	for ship: ArmyUnit in ships:
		ours += NavyMechanic.strength(ship) if ship.hull > 0.6 else 0.0
	for unit: ArmyUnit in state.units.values():
		if unit.tile == target and target != "" and NavyMechanic.is_ship(state, unit) and WarMechanic.at_war(state, country.id, unit.country):
			theirs += NavyMechanic.strength(unit)
	for ship: ArmyUnit in ships:
		var home := Seas.port(state, ship.province())
		var to := target if target != "" and ours > theirs and ship.hull > 0.6 else home
		ship.patrol = ship.hull > 0.6
		if ship.tile != to and (ship.voyage.is_empty() or ship.voyage.back() != to):
			Commands.sail(state, country.id, ship.id, to)


static func _lay_up_ships(state: GameState, country: Country) -> void:
	## In peace, ships guard their home port, and are sold when money is short.
	for unit in state.units_of(country.id):
		if not NavyMechanic.is_ship(state, unit) or unit.tile == "":
			continue
		var home := Seas.port(state, unit.province())
		if RulerMechanic.months_saved(country) < 2.0:
			Commands.disband_unit(state, country.id, unit.id)
		elif unit.tile != home and unit.voyage.is_empty():
			Commands.sail(state, country.id, unit.id, home)
		else:
			unit.patrol = unit.hull > 0.6 if unit.patrol else unit.hull >= 1.0


static func enemies_in(state: GameState, country: String, province: Province) -> float:
	var sum := 0.0
	for unit in state.units_in(province.id):
		if not unit.at_sea and not NavyMechanic.is_ship(state, unit) and WarMechanic.at_war(state, country, unit.country):
			sum += BattleMechanic.strength(state, unit, province)
	return sum


static func _order_army(state: GameState, country: Country, wars: Array[Dictionary]) -> void:
	## Everyone goes to one place: first to free their own land, and then to what the war is about.
	var units := state.units_of(country.id).filter(func(unit: ArmyUnit) -> bool:
		return not NavyMechanic.is_ship(state, unit) and not unit.at_sea and unit.mustering == 0 and not unit.retreating and not BattleMechanic.in_battle(state, unit))
	if units.is_empty():
		return
	var ours := 0.0
	for unit: ArmyUnit in units:
		ours += BattleMechanic.strength(state, unit, state.provinces[unit.province()])
	var target := ""
	var least := INF
	var in_danger := false
	for province in country.provinces:
		var against := enemies_in(state, country.id, province)
		if (against > 0.0 or province.occupier != "" or province.siege_by != "") and against < least:
			in_danger = true
			least = against
			target = province.id
	if in_danger and ours < least * 0.7:
		target = ""   ## Too strong for us now. Stay together at home until more companies are ready.
	elif not in_danger:
		target = _attack_target(state, country, wars, units, ours)
	if target == "":
		target = country.capital if state.provinces[country.capital].occupier == "" else WarMechanic.nearest_own(state, country.id, units[0].province())
	var known := {}
	for unit: ArmyUnit in units:
		if target != "" and unit.province() != target and (unit.route.is_empty() or unit.route.back() != target) and not _is_holding(state, unit):
			Commands.move_unit(state, country.id, unit.id, target, known)


static func _is_holding(state: GameState, unit: ArmyUnit) -> bool:
	## An army that is about to take a province stays to finish.
	return state.provinces[unit.province()].siege_by == unit.country


static func _attack_target(state: GameState, country: Country, wars: Array[Dictionary], units: Array, ours: float) -> String:
	for war in wars:
		var enemy := WarMechanic.foe(war, country.id)
		if ours < 0.8 * _army_of(state, enemy) or ours < 200.0:
			continue
		if war.attacker == country.id and war.aim == "province" and state.provinces[war.province].occupier != country.id:
			return war.province
		var ways := MarchingMechanic.ways_from(state, country.id, units[0].province())
		var best := ""
		for province in state.countries[enemy].provinces:
			if province.occupier == "" and ways.has(province.id) and enemies_in(state, country.id, province) < ours * 0.8 \
					and (best == "" or ways[province.id].days < ways[best].days):
				best = province.id
		if best != "":
			return best
		if war.attacker == country.id and war.aim == "province":
			return war.province
	return ""


static func _army_of(state: GameState, country: String) -> float:
	var sum := 0.0
	for unit in state.units_of(country):
		if not NavyMechanic.is_ship(state, unit):
			sum += BattleMechanic.strength(state, unit, state.provinces[unit.province()])
	return sum


# --- Peace ---

static func _seek_peace(state: GameState, country: Country, war: Dictionary) -> void:
	var win := "aim" if war.attacker == country.id else "payment"
	var lose := "payment" if win == "aim" else "aim"
	var terms := ""
	if WarMechanic.can_dictate(state, war, country.id, win):
		terms = win
	elif WarMechanic.would_accept(state, war, country.id, lose):
		terms = lose
	elif WarMechanic.would_accept(state, war, country.id, "even") and state.rng.randf() < 0.25:
		terms = "even"
	if terms != "":
		Commands.offer_peace(state, country.id, war.id, terms)
