class_name BattleMechanic
extends RefCounted
## Fighting on land, day by day, and the occupation of provinces. Numbers are in data/war.json.
## GameState.battles: province -> {country: {men, lost, fled, days, start, day}} while a battle lasts.


static func run_day(state: GameState) -> void:
	if state.wars.is_empty() and state.battles.is_empty() and state.revolts.is_empty():
		_rest(state, {})
		FortMechanic.run_day(state)
		return
	NavyMechanic.fight_one_day(state)
	var here := {}     ## province -> country -> units in the open
	var inside := {}   ## province -> units in its fort
	for unit: ArmyUnit in state.units.values():
		if FortMechanic.in_fort(state, unit):
			inside.get_or_add(unit.province(), []).append(unit)
		elif not unit.at_sea and not unit.retreating and not NavyMechanic.is_ship(state, unit):
			here.get_or_add(unit.province(), {}).get_or_add(unit.country, []).append(unit)
	var fighting := {}
	for id: String in here:
		if _fight(state, state.provinces[id], FortMechanic.sides(state, state.provinces[id], here[id], inside.get(id, []))):
			fighting[id] = true
	for id: String in state.battles.keys():
		if not fighting.has(id):
			_finish(state, state.provinces[id])
	_occupy(state, here, inside, fighting)
	LootingMechanic.run_day(state)
	_rest(state, fighting)
	FortMechanic.run_day(state)


static func in_battle(state: GameState, unit: ArmyUnit) -> bool:
	if FortMechanic.in_fort(state, unit) and state.provinces[unit.province()].storm_by == "":
		return false
	return state.battles.has(unit.province()) and state.battles[unit.province()].has(unit.country) and not unit.retreating and not unit.at_sea


static func sides_of(state: GameState, province: String) -> Array:
	## The countries in a battle as two lists. The player's side comes first.
	var fighting: Array = state.battles[province].keys()
	var first: String = state.player if state.player in fighting else fighting[0]
	var sides := [[], []]
	for country: String in fighting:
		sides[1 if country != first and WarMechanic.at_war(state, first, country) else 0].append(country)
	return sides


static func fighters(state: GameState, province: Province, countries: Array) -> Array[ArmyUnit]:
	return state.units_in(province.id).filter(func(unit: ArmyUnit) -> bool:
		return unit.country in countries and not NavyMechanic.is_ship(state, unit) and in_battle(state, unit))


static func meets_enemy(state: GameState, unit: ArmyUnit) -> bool:
	## Whether an enemy stands in the open in the same province.
	if state.wars.is_empty() and state.revolts.is_empty():
		return false
	return state.units_in(unit.province()).any(func(other: ArmyUnit) -> bool:
		return not other.at_sea and not other.retreating and not NavyMechanic.is_ship(state, other) and not FortMechanic.in_fort(state, other) and WarMechanic.at_war(state, unit.country, other.country))


static func known(state: GameState, country: String, effect: String) -> float:
	## What a nation's techs and customs multiply a rule by. Rebels have neither.
	return state.countries[country].effect(effect) if state.countries.has(country) else 1.0


static func man_strength(state: GameState, unit: ArmyUnit, province: Province) -> float:
	## How much one of its men counts here, with what they carry, before supplies, morale and the ground a defender holds.
	var kind := ArmyMechanic.kind(state, unit)
	if unit.type == "rebels" and unit.pop.pop_class == TribeMechanic.CLASS:   ## Rebels who know rough ground fight there like Warriors.
		return maxf(kind.fights, state.unit_types[state.tribe_rules.war.warriors].fights_on.get(province.ground, 0.0)) * EquipmentMechanic.blend(state, unit, "strength")
	var value: float = kind.get("fights", state.war_rules.land.fights[kind.category])
	value = kind.get("fights_on", {}).get(province.ground, value)
	if kind.has("fights_at_home") and unit.raised_in == province.id:
		value = kind.fights_at_home
	if kind.has("fights_landing") and unit.landed_in == province.id and province.owner != unit.country and unit.days_here < state.war_rules.landing.strong_days:
		value = kind.fights_landing
	if province.ground in kind.get("open_ground", []):
		value = _charge(state, unit, province)
	if kind.has("open_ground"):
		value *= known(state, unit.country, "horse_strength")
	if kind.get("arms", "") == "small_arms" and province.ground in state.war_rules.land.rough_ground:
		value *= known(state, unit.country, "rough_ground")
	if kind.has("fights_alone") and not _has_foot(state, unit):
		value *= kind.fights_alone
	return value * EquipmentMechanic.blend(state, unit, "strength")


static func _charge(state: GameState, unit: ArmyUnit, province: Province) -> float:
	## What a rider counts on open ground, by the weapons of the men who face them.
	var men := 0.0
	var sum := 0.0
	for other in state.units_in(province.id):
		if other.at_sea or other.retreating or not ArmyMechanic.holds_land(state, other) or not WarMechanic.at_war(state, unit.country, other.country):
			continue
		men += other.pop.size
		var charge := EquipmentMechanic.blend(state, other, "horse", state.war_rules.land.charge)
		if ArmyMechanic.kind(state, other).get("arms", "") == "small_arms":
			charge *= known(state, other.country, "enemy_horse")
		sum += other.pop.size * charge
	return sum / men if men > 0.0 else float(state.war_rules.land.charge)


static func _has_foot(state: GameState, unit: ArmyUnit) -> bool:
	## Whether someone on its side covers the guns.
	var battle: Dictionary = state.battles.get(unit.province(), {})
	return state.units_in(unit.province()).any(func(other: ArmyUnit) -> bool:
		return ArmyMechanic.holds_land(state, other) and not other.at_sea and not other.retreating \
			and (other.country == unit.country or battle.has(other.country) and not WarMechanic.at_war(state, unit.country, other.country)))


static func riders(state: GameState, units: Array) -> float:
	var men := 0.0
	for unit: ArmyUnit in units:
		if ArmyMechanic.kind(state, unit).has("open_ground"):
			men += unit.pop.size * EquipmentMechanic.share_of(unit, "horses")
	return men


static func river_crossing(state: GameState, from: String, to: String) -> Dictionary:
	## Returns {river, name, multiplier} if marching overland from `from` into `to` crosses a major river.
	## Marching between two provinces linked along the same river valley does not cross it. Full penalty regardless of roads.
	if from == "" or to == "" or not state.provinces[from].neighbours.has(to):
		return {}
	var rivers: Array = state.river_at.get(to, [])
	if rivers.is_empty():
		return {}
	var min_cap: int = int(state.war_rules.land.river_crossing_capacity)
	var best_river := ""
	var best_cap := 0
	for river_id: String in rivers:
		var info: Dictionary = state.rivers[river_id]
		var cap: int = int(info.capacity)
		if cap < min_cap:
			continue
		var along := false
		for link: Array in info.links:
			if (link[0] == from and link[1] == to) or (link[0] == to and link[1] == from):
				along = true
				break
		if not along and cap > best_cap:
			best_cap = cap
			best_river = river_id
	if best_river == "":
		return {}
	return {"river": best_river, "name": state.rivers[best_river].name, "multiplier": float(state.war_rules.land.river_crossing)}


static func strength(state: GameState, unit: ArmyUnit, province: Province) -> float:
	var rules: Dictionary = state.war_rules.land
	var least: float = rules.guns_without_supply if ArmyMechanic.kind(state, unit).get("arms", "") == "guns" else rules.men_without_supply
	var power: float = unit.pop.size * man_strength(state, unit, province) * lerpf(least, 1.0, unit.supply) * (0.5 + 0.5 * unit.morale)
	if state.countries.has(unit.country):   ## Rebels keep no customs.
		power *= state.countries[unit.country].effect("fights") * SpendingMechanic.strength(state, unit.country)
	if unit.mustering > 0:
		power *= 0.5
	if province.storm_by != "" and FortMechanic.in_fort(state, unit):
		power *= FortMechanic.walls(state, province) * _foot_defence(state, unit)
	elif RevoltMechanic.holds_ground(state, unit, province):
		power *= rules.ground.get(province.ground, 1.0) * _foot_defence(state, unit)
		if is_dug_in(state, unit):
			power *= known(state, unit.country, "trenches")
	elif unit.crossed_river:
		power *= float(rules.river_crossing)
	return power


static func _foot_defence(state: GameState, unit: ArmyUnit) -> float:
	return known(state, unit.country, "foot_defence") if ArmyMechanic.kind(state, unit).get("arms", "") == "small_arms" else 1.0


static func is_dug_in(state: GameState, unit: ArmyUnit) -> bool:
	## Whether Foot has stood long enough in one province to have trenches, once its nation knows how.
	return unit.days_here >= state.war_rules.land.trench_days and ArmyMechanic.kind(state, unit).get("arms", "") == "small_arms" and known(state, unit.country, "trenches") > 1.0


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
	var opposed := {}   ## country -> strength of everyone fighting it, who share its blows.
	for country: String in sides:
		opposed[country] = 0.0
		for foe: String in foes[country]:
			opposed[country] += power[foe]
	var battle: Dictionary = state.battles.get_or_add(province.id, {})
	var repelled := false
	var killed := 0.0
	for country: String in sides:
		if foes[country].is_empty():
			continue
		var against := 0.0
		for foe: String in foes[country]:
			against += power[foe] * power[country] / maxf(opposed[foe], 1.0)
		var share: float = clampf(against / maxf(power[country], 1.0), 0.1, 6.0) * state.rng.randf_range(1.0 - rules.luck, 1.0 + rules.luck)
		var deaths := minf(share * rules.deaths_daily, rules.most_deaths_daily) * known(state, country, "battle_deaths")
		var men := 0.0
		var lost := 0.0
		var morale := 0.0
		for unit: ArmyUnit in sides[country]:
			men += unit.pop.size
			lost += unit.pop.size * deaths
			RecordsMechanic.note_change(state, country, "Soldiers killed in battle", -unit.pop.size * deaths)
			unit.pop.size *= 1.0 - deaths
			unit.morale = clampf(unit.morale - share * rules.morale_daily, 0.0, 1.0)
			morale += unit.morale * unit.pop.size
		var record: Dictionary = battle.get_or_add(country, {"men": 0.0, "lost": 0.0, "fled": false, "days": 0, "start": state.calendar.text(), "day": WarRecordMechanic.today(state)})
		record.days = record.get("days", 0) + 1
		record.men = maxf(record.men, men + record.lost)
		record.lost += lost
		killed += lost
		WarRecordMechanic.lose_to(state, country, foes[country][0], "battle", lost)
		if province.storm_by != "":
			record.assault = true
		WarMechanic.note_losses(state, country, foes[country], lost / 100.0 * state.war_rules.score.per_100_dead)
		if morale / maxf(men - lost, 1.0) < rules.retreat_below:
			record.fled = true
			if not record.has("assault"):
				_pursue(state, country, sides, foes[country], record)
			if RevoltMechanic.is_rising(country):
				RevoltMechanic.break_army(state, province, country)
			elif FortMechanic.in_fort(state, sides[country][0]):
				FortMechanic.fall(state, province, "The garrison gave up under the assault.")
			elif record.has("assault") and sides.values().any(func(units: Array) -> bool: return FortMechanic.in_fort(state, units[0])):
				repelled = true   ## They go back to their camp and can go on with the siege.
			else:
				_retreat(state, province, sides[country])
	if repelled:
		province.storm_by = ""
	if not state.wars.is_empty():
		WarRecordMechanic.fighting_nearby(state, province, killed, sides.keys())
	return true


static func _pursue(state: GameState, country: String, sides: Dictionary, foes: Array, record: Dictionary) -> void:
	## Riders cut down part of an army that flees, unless it has as many riders of its own.
	var chasing := 0.0
	var skill := 1.0
	for foe: String in foes:
		chasing += riders(state, sides[foe])
		if riders(state, sides[foe]) > 0.0:
			skill = maxf(skill, known(state, foe, "pursuit"))
	if chasing <= riders(state, sides[country]):
		return
	var share: float = state.war_rules.land.pursuit * skill
	var lost := 0.0
	for unit: ArmyUnit in sides[country]:
		lost += unit.pop.size * share
		RecordsMechanic.note_change(state, country, "Soldiers killed in battle", -unit.pop.size * share)
		unit.pop.size *= 1.0 - share
	record.lost += lost
	record.pursued = lost
	WarRecordMechanic.lose_to(state, country, foes[0], "battle", lost)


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
		if ArmyMechanic.kind(state, unit).get("stays", false):   ## They throw down their weapons and go home.
			ArmyMechanic.break_up(state, unit)
			continue
		if best == "" or unit.mustering > 0:
			state.log_event(country, "%s was surrounded in %s and has laid down its arms." % [unit.name, province.name], "battle", province.id)
			var record: Dictionary = state.battles.get(province.id, {}).get(country, {})
			if not record.is_empty():
				record.captured = record.get("captured", 0.0) + unit.pop.size
				for foe: String in state.battles[province.id]:
					if WarMechanic.at_war(state, country, foe):
						WarRecordMechanic.lose_to(state, country, foe, "captured", unit.pop.size)
						break
			RecordsMechanic.note_change(state, country, "Soldiers captured", -unit.pop.size)
			state.units.erase(unit.id)
			continue
		unit.route = [best] as Array[String]
		unit.days_left = MarchingMechanic.march_days(state, unit, province.id, best)
		unit.retreating = true
		unit.garrison = false
		MarchingMechanic.cancel_ship(unit)


static func _finish(state: GameState, province: Province) -> void:
	var battle: Dictionary = state.battles[province.id]
	state.battles.erase(province.id)
	province.storm_by = ""
	for unit in state.units_in(province.id):
		unit.crossed_river = false
	WarRecordMechanic.note_battle(state, province, battle)
	if RevoltMechanic.after_battle(state, province, battle):
		return
	_score(state, battle)
	var words: Array[String] = []
	var winner := ""
	var decided := battle.values().any(func(record: Dictionary) -> bool: return record.fled)   ## Peace can end a battle that nobody has won.
	for country: String in battle:
		if decided and not battle[country].fled:
			winner = country
		words.append("%s lost %d of %d men" % [_side_name(state, country), roundi(battle[country].lost), roundi(battle[country].men)])
	var assault := battle.values().any(func(record: Dictionary) -> bool: return record.has("assault"))
	var text := "%s is over. %s%s." % ["The assault on the fort of " + province.name if assault else "The battle of " + province.name,
		"" if winner == "" else _side_name(state, winner) + (" had the better of it. " if assault else " held the field. "), "; ".join(words)]
	for country: String in battle:
		state.log_event(country, text, "battle", province.id)
	if not battle.has(state.player) and not battle.keys().any(RevoltMechanic.is_rising):
		state.log_event(state.player, text, "war_abroad", province.id)


static func _score(state: GameState, battle: Dictionary) -> void:
	## Beating an army counts in the war, by the share of the enemy's soldiers who were in it.
	for loser: String in battle:
		if not battle[loser].fled or battle[loser].has("assault") or not state.countries.has(loser):
			continue
		var winners := battle.keys().filter(func(other: String) -> bool: return not battle[other].fled and WarMechanic.at_war(state, loser, other))
		if winners.is_empty():
			continue
		var all: float = battle[loser].lost + battle[loser].get("captured", 0.0)
		for unit in state.units_of(loser):
			if ArmyMechanic.kind(state, unit).category == "soldiers":
				all += unit.pop.size
		WarMechanic.note_losses(state, loser, winners, state.war_rules.score.army_beaten * minf(1.0, battle[loser].men / maxf(all, 1.0)))


static func break_off(state: GameState, ours: Array, theirs: Array) -> void:
	## Peace between two sides ends their battles, which then still count for the war.
	for id: String in state.battles.keys():
		var fighting: Array = state.battles[id].keys()
		if fighting.any(func(country: String) -> bool: return country in ours) and fighting.any(func(country: String) -> bool: return country in theirs):
			_finish(state, state.provinces[id])


static func _side_name(state: GameState, country: String) -> String:
	return "The rebels" if RevoltMechanic.is_rising(country) else String(state.countries[country].name)


# --- Occupation ---

static func men_needed(state: GameState, province: Province) -> float:
	var rules: Dictionary = state.war_rules.occupation
	return maxf(rules.least_men, province.population() * rules.men_per_inhabitant)


static func days_to_take(state: GameState, province: Province) -> float:
	## With enough men and no garrison in a fort.
	return (state.war_rules.occupation.days + FortMechanic.level(state, province).days) * CharterMechanic.siege_time(state, province)


static func _occupy(state: GameState, here: Dictionary, inside: Dictionary, fighting: Dictionary) -> void:
	var rules: Dictionary = state.war_rules.occupation
	for id: String in here:
		var province: Province = state.provinces[id]
		if province.owner == "" or fighting.has(id):
			continue
		var now := WarMechanic.holder(province)
		if inside.has(id):
			FortMechanic.besiege(state, province, here[id], inside[id])
			continue
		for country: String in here[id]:
			if country == now or RevoltMechanic.is_rising(country) or not WarMechanic.at_war(state, country, now):
				continue
			var men := 0.0
			for unit: ArmyUnit in here[id][country]:
				if unit.mustering == 0 and ArmyMechanic.holds_land(state, unit):
					men += unit.pop.size
			if men <= 0.0:
				continue
			if province.siege_by != country:
				province.siege_by = country
				province.siege = 0.0
			province.siege += minf(1.0, men / men_needed(state, province)) / days_to_take(state, province)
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
	var freed := country == province.owner or not WarMechanic.at_war(state, country, province.owner)   ## By its own army or an ally's.
	if freed:
		province.occupier = ""
		province.control = province.control_before * state.war_rules.occupation.control_left
	else:
		WarRecordMechanic.reach(state, WarMechanic.between(state, country, before), province)
		if province.occupier == "":
			province.control_before = province.control
		province.occupier = country
		province.control = 0.0
		FoodMechanic.put(province, province.state_grain)   ## The enemy breaks open the granary, and feeds its soldiers from it.
		province.state_grain = 0.0
		NavyMechanic.burn_laid_up(state, province, country)
	WarMechanic.tell(state, WarMechanic.between(state, country, before), "%s %s %s." % [state.countries[country].name,
		"has freed" if freed else "now occupies", province.name], "battle", province.id)


static func _rest(state: GameState, fighting: Dictionary) -> void:
	for unit: ArmyUnit in state.units.values():
		if fighting.has(unit.province()):
			continue
		var most := morale_most(state, unit)
		if unit.morale < most:
			unit.morale = minf(most, unit.morale + state.war_rules.land.morale_recovers_daily * known(state, unit.country, "morale") * maxf(0.2, unit.supply))
		elif unit.morale > most:
			unit.morale = maxf(most, unit.morale - state.war_rules.land.morale_recovers_daily)


static func morale_most(state: GameState, unit: ArmyUnit) -> float:
	## Hungry and unpaid men lose heart.
	return lerpf(state.war_rules.land.morale_without_food, 1.0, clampf(minf(unit.pop.food, unit.paid), 0.0, 1.0))
