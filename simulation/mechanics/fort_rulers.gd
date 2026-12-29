class_name FortRulerMechanic
extends RefCounted
## How computer nations build, man and storm forts. Numbers are under "rulers" in data/war.json.


static func run(state: GameState, country: Country, ruler: Dictionary, yearly: bool, at_war: bool) -> void:
	_man(state, country, at_war)
	if at_war:
		_storm(state, country)
	elif yearly:
		_build(state, country, ruler)


static func _man(state: GameState, country: Country, at_war: bool) -> void:
	## Soldiers already there go in first. Otherwise an idle company is sent, or a new one raised on the spot.
	var rules: Dictionary = state.war_rules.rulers
	var forts := country.provinces.filter(func(place: Province) -> bool:
		return place.defences >= FortMechanic.fort_level(state) and place.occupier == "" and place.siege_by == "" and not state.revolts.has(place.id))
	if forts.is_empty():
		return
	var wanted: int = rules.garrison_in_war if at_war else rules.garrison
	var units := state.units_of(country.id).filter(func(unit: ArmyUnit) -> bool:
		return ArmyMechanic.holds_land(state, unit) and ArmyMechanic.is_regular(state, unit) and not unit.garrison and not unit.at_sea and not unit.retreating)
	for fort: Province in forts:
		var missing := wanted - FortMechanic.garrison_of(state, fort).size()
		for unit: ArmyUnit in units:
			if missing > 0 and unit.province() == fort.id and unit.route.is_empty():
				if unit.mustering > 0 or Commands.set_garrison(state, country.id, unit.id, true) == "":   ## One that is mustering goes in when it is ready.
					missing -= 1
			elif missing > 0 and not unit.route.is_empty() and unit.route.back() == fort.id:
				missing -= 1
		if missing <= 0:
			continue
		if not at_war and state.revolts.is_empty():
			for unit: ArmyUnit in units:
				var from: Province = state.provinces[unit.province()]
				if unit.mustering == 0 and unit.route.is_empty() and not from in forts and Commands.move_unit(state, country.id, unit.id, fort.id) == "":
					missing -= 1
					break
		if missing > 0 and country.treasury > RulerMechanic.monthly_costs(country) * (1.0 if at_war else float(rules.garrison_months)):
			WarRulerMechanic._raise_one(state, country, [fort], "company")


static func peace_garrisons(state: GameState, country: Country) -> Array[ArmyUnit]:
	## The units that stay in arms when the army goes home. None when money is short.
	var kept: Array[ArmyUnit] = []
	if RulerMechanic.months_saved(country) < state.war_rules.rulers.garrison_sent_home:
		return kept
	for province in country.provinces:
		if province.defences < FortMechanic.fort_level(state) or province.occupier != "":
			continue
		var units := state.units_in(province.id).filter(func(unit: ArmyUnit) -> bool:
			return unit.country == country.id and not unit.at_sea and unit.route.is_empty() and ArmyMechanic.holds_land(state, unit))
		units.sort_custom(func(a: ArmyUnit, b: ArmyUnit) -> bool: return a.garrison and not b.garrison)
		for i in mini(units.size(), int(state.war_rules.rulers.garrison)):
			kept.append(units[i])
	return kept


static func _storm(state: GameState, country: Country) -> void:
	for province: Province in state.provinces.values():
		if province.siege_by == "" or FortMechanic.problem_with_storm(state, country.id, province) != "":
			continue
		var garrison := FortMechanic.garrison_of(state, province)
		if garrison.is_empty():
			continue
		var odds := FortMechanic.storm_odds(state, country.id, province, garrison)
		if odds.ours >= odds.theirs * state.war_rules.rulers.storms_at:
			Commands.storm_fort(state, country.id, province.id)


static func _build(state: GameState, country: Country, ruler: Dictionary) -> void:
	## One step a year at most, where it is needed most: the capital and borders with nations it has reason to fear.
	if country.provinces.any(func(place: Province) -> bool: return not place.public_work.is_empty()):
		return
	var rules: Dictionary = state.war_rules.rulers
	var top := FortMechanic.fort_level(state)
	var spare: float = country.treasury - RulerMechanic.monthly_costs(country) * ruler.saves
	var forts := country.provinces.filter(func(place: Province) -> bool: return place.defences >= top).size()
	var best: Province = null
	var most := 0.0
	for province in country.provinces:
		if FortMechanic.problem_with_defences(state, province) != "" or state.revolts.has(province.id):
			continue
		var need := _need(state, country, province)
		if need <= most:
			continue
		var is_fort := province.defences + 1 == top
		if is_fort and (forts >= ceili(country.provinces.size() / float(rules.provinces_per_fort)) or not _can_keep(state, country)):
			continue
		var plan := PublicWorksMechanic.plan(state, province, "defences")
		if PublicWorksMechanic.price(state, province, plan) * (rules.fort_spare if is_fort else rules.stockade_spare) > spare or not RulerMechanic._can_supply(state.market_at(province), plan):
			continue
		best = province
		most = need
	if best != null:
		Commands.build_defences(state, country.id, best.id)


static func _need(state: GameState, country: Country, province: Province) -> float:
	var need := 3.0 if province.id == country.capital else 0.0
	var seen := {}
	for id in province.neighbours:
		var other: String = state.provinces[id].owner
		if other == "" or other == country.id or seen.has(other):
			continue
		seen[other] = true
		need += 1.0
		if state.rivals.get(country.id, "") == other or state.rivals.get(other, "") == country.id:
			need += 2.0
		if DiplomacyMechanic.standing(state, country.id, other) < 0.0:
			need += 1.0
	if need > 0.0:
		need += FortMechanic.chokepoint_score(state, province) * 1.5
	return need


static func _can_keep(state: GameState, country: Country) -> bool:
	## Whether last month's surplus covers the upkeep and one company.
	var cost: float = FortMechanic.rules(state).upkeep + state.rules.armies.men * state.unit_types[ArmyMechanic.foot_of(state, country.id)].pay_per_man
	return country.budget.get("Taxes", 0.0) - RulerMechanic.monthly_costs(country) >= cost
