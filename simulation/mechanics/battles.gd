class_name BattleMechanic
extends RefCounted
## Fighting on land, day by day, and the occupation of provinces. Numbers are in data/war.json.
## GameState.battles: province -> {country: {men, lost}} while a battle lasts.


static func run_day(state: GameState) -> void:
	if state.wars.is_empty() and state.battles.is_empty():
		_rest(state, {})
		return
	NavyMechanic.fight_one_day(state)
	var here := {}   ## province -> country -> units
	for unit: ArmyUnit in state.units.values():
		if not unit.at_sea and not unit.retreating and not NavyMechanic.is_ship(state, unit):
			here.get_or_add(unit.province(), {}).get_or_add(unit.country, []).append(unit)
	var fighting := {}
	for id: String in here:
		if _fight(state, state.provinces[id], here[id]):
			fighting[id] = true
	for id: String in state.battles.keys():
		if not fighting.has(id):
			_finish(state, state.provinces[id])
	_occupy(state, here, fighting)
	_rest(state, fighting)


static func in_battle(state: GameState, unit: ArmyUnit) -> bool:
	return state.battles.has(unit.province()) and state.battles[unit.province()].has(unit.country) and not unit.retreating and not unit.at_sea


static func strength(state: GameState, unit: ArmyUnit, province: Province) -> float:
	var rules: Dictionary = state.war_rules.land
	var power: float = unit.pop.size * rules.fights[ArmyMechanic.kind(state, unit).category] * (0.4 + 0.6 * unit.supply) * (0.5 + 0.5 * unit.morale)
	if unit.mustering > 0:
		power *= 0.5
	if WarMechanic.holder(province) == unit.country:
		power *= rules.ground.get(province.ground, 1.0)
	return power


static func power_of(state: GameState, units: Array, province: Province) -> float:
	var sum := 0.0
	for unit: ArmyUnit in units:
		sum += strength(state, unit, province)
	return sum


static func _fight(state: GameState, province: Province, sides: Dictionary) -> bool:
	## One day of battle. False when nobody here is at war with anybody else here.
	if sides.size() < 2:
		return false
	var rules: Dictionary = state.war_rules.land
	var power := {}
	var foes := {}
	for country: String in sides:
		power[country] = power_of(state, sides[country], province)
		foes[country] = sides.keys().filter(func(other: String) -> bool: return WarMechanic.at_war(state, country, other))
	if foes.values().all(func(list: Array) -> bool: return list.is_empty()):
		return false
	var battle: Dictionary = state.battles.get_or_add(province.id, {})
	for country: String in sides:
		if foes[country].is_empty():
			continue
		var against := 0.0
		for foe: String in foes[country]:
			against += power[foe]
		var share: float = clampf(against / maxf(power[country], 1.0), 0.1, 6.0) * state.rng.randf_range(1.0 - rules.luck, 1.0 + rules.luck)
		var deaths := minf(share * rules.deaths_daily, rules.most_deaths_daily)
		var men := 0.0
		var lost := 0.0
		var morale := 0.0
		for unit: ArmyUnit in sides[country]:
			men += unit.pop.size
			lost += unit.pop.size * deaths
			unit.pop.size *= 1.0 - deaths
			unit.morale = clampf(unit.morale - share * rules.morale_daily, 0.0, 1.0)
			morale += unit.morale * unit.pop.size
		var record: Dictionary = battle.get_or_add(country, {"men": 0.0, "lost": 0.0, "fled": false})
		record.men = maxf(record.men, men + record.lost)
		record.lost += lost
		WarMechanic.note_losses(state, country, foes[country], lost / 100.0 * state.war_rules.score.per_100_dead)
		if morale / maxf(men - lost, 1.0) < rules.retreat_below:
			record.fled = true
			_retreat(state, province, sides[country])
	return true


static func _retreat(state: GameState, province: Province, units: Array) -> void:
	## To the neighbour that is safest. An army with nowhere to go lays down its arms.
	var country: String = units[0].country
	var best := ""
	var most := -1
	for id in province.neighbours:
		if not MarchingMechanic.may_enter(state, country, id):
			continue
		var enemies := state.units_in(id).any(func(unit: ArmyUnit) -> bool: return not unit.at_sea and WarMechanic.at_war(state, country, unit.country))
		if enemies:
			continue
		var place: Province = state.provinces[id]
		var worth := 2 if WarMechanic.holder(place) == country else 1 if place.owner == "" else 0
		if worth > most:
			most = worth
			best = id
	for unit: ArmyUnit in units:
		if best == "" or unit.mustering > 0:
			state.log_event(country, "%s was surrounded in %s and has laid down its arms." % [unit.name, province.name], "battle", province.id)
			state.units.erase(unit.id)
			continue
		unit.route = [best] as Array[String]
		unit.days_left = MarchingMechanic.days_between(state, province.id, best)
		unit.retreating = true


static func _finish(state: GameState, province: Province) -> void:
	var battle: Dictionary = state.battles[province.id]
	state.battles.erase(province.id)
	var words: Array[String] = []
	var winner := ""
	for country: String in battle:
		if not battle[country].fled:
			winner = country
		words.append("%s lost %d of %d men" % [state.countries[country].name, roundi(battle[country].lost), roundi(battle[country].men)])
	var text := "The battle of %s is over. %s%s." % [province.name, state.countries[winner].name + " held the field. " if winner != "" else "", ", and ".join(words)]
	for country: String in battle:
		state.log_event(country, text, "battle", province.id)
	if not battle.has(state.player):
		state.log_event(state.player, text, "war_abroad", province.id)


# --- Occupation ---

static func men_needed(state: GameState, province: Province) -> float:
	var rules: Dictionary = state.war_rules.occupation
	return maxf(rules.least_men, province.population() * rules.men_per_inhabitant)


static func _occupy(state: GameState, here: Dictionary, fighting: Dictionary) -> void:
	var rules: Dictionary = state.war_rules.occupation
	for id: String in here:
		var province: Province = state.provinces[id]
		if province.owner == "" or fighting.has(id):
			continue
		var now := WarMechanic.holder(province)
		for country: String in here[id]:
			if country == now or not WarMechanic.at_war(state, country, now):
				continue
			var men := 0.0
			for unit: ArmyUnit in here[id][country]:
				if unit.mustering == 0 and ArmyMechanic.kind(state, unit).category == "soldiers":
					men += unit.pop.size
			if men <= 0.0:
				continue
			if province.siege_by != country:
				province.siege_by = country
				province.siege = 0.0
			province.siege += minf(1.0, men / men_needed(state, province)) / rules.days
			if province.siege >= 1.0:
				_take(state, province, country)
			break
	for province: Province in state.provinces.values():
		if province.siege_by != "" and not here.get(province.id, {}).has(province.siege_by):
			province.siege -= 1.0 / rules.days
			if province.siege <= 0.0:
				province.siege_by = ""
				province.siege = 0.0


static func _take(state: GameState, province: Province, country: String) -> void:
	province.siege = 0.0
	province.siege_by = ""
	var before := WarMechanic.holder(province)
	if country == province.owner:
		province.occupier = ""
		province.control = province.control_before * state.war_rules.occupation.control_left
	else:
		if province.occupier == "":
			province.control_before = province.control
		province.occupier = country
		province.control = 0.0
	WarMechanic.tell(state, WarMechanic.between(state, country, before), "%s %s %s." % [state.countries[country].name,
		"has freed" if country == province.owner else "now occupies", province.name], "battle", province.id)


static func _rest(state: GameState, fighting: Dictionary) -> void:
	for unit: ArmyUnit in state.units.values():
		if unit.morale < 1.0 and not fighting.has(unit.province()):
			unit.morale = minf(1.0, unit.morale + state.war_rules.land.morale_recovers_daily * maxf(0.2, unit.supply))
