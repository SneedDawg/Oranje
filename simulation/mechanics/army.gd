class_name ArmyMechanic
extends RefCounted
## Mustering, pay, losses and disbanding. Movement is in marching.gd and food in supply.gd.
## Battles are in battles.gd and ships in navy.gd.

const LEAST_GARRISON := 50.0   ## Fewer soldiers than this hold nothing for a military administration.


static func men_in(state: GameState, type: String) -> int:
	## How many people it takes to raise a unit.
	return int(state.unit_types[type].get("men", state.rules.armies.men))


static func kind(state: GameState, unit: ArmyUnit) -> Dictionary:
	return state.unit_types[unit.type]


static func stack_of(state: GameState, unit: ArmyUnit) -> Array[int]:
	## The unit and everyone in its stack, the unit itself first.
	var result: Array[int] = [unit.id]
	if unit.stack != 0:
		for other in state.units_of(unit.country):
			if other.stack == unit.stack and other != unit:
				result.append(other.id)
	return result


static func run_day(state: GameState) -> void:
	for unit: ArmyUnit in state.units.values():
		if unit.mustering > 0:
			unit.mustering -= 1
			if unit.mustering == 0:
				_ready(state, unit)
		elif NavyMechanic.is_ship(state, unit):
			NavyMechanic.sail_one_day(state, unit)
		else:
			MarchingMechanic.move_one_day(state, unit)


static func _ready(state: GameState, unit: ArmyUnit) -> void:
	## A new unit follows any order it was given while mustering. Otherwise it goes to the nearest rally point.
	if NavyMechanic.is_ship(state, unit):
		NavyMechanic.launch(state, unit)
		return
	state.log_event(unit.country, "%s is ready in %s." % [unit.name, state.provinces[unit.province()].name])
	if unit.route.is_empty():
		Commands.rally_unit(state, unit.country, unit.id)


static func pay(state: GameState) -> void:
	for country: Country in state.countries.values():
		var wages := 0.0
		var units := state.units_of(country.id)
		var kept := CharterMechanic.kept_by_charter(state, country)
		for unit: ArmyUnit in kept:   ## Their own people see to them.
			unit.pop.income = kind(state, unit).pay_per_man
			unit.paid = 1.0
		units = units.filter(func(unit: ArmyUnit) -> bool: return not kept.has(unit))
		for unit in units:
			wages += unit.pop.size * kind(state, unit).pay_per_man
		var due := wages * country.effect("soldier_pay")   ## Gentry who raise troops pay part of them.
		if wages <= 0.0:
			continue
		var share: float = clampf(country.treasury / due, 0.0, 1.0)
		country.note_money("Army pay", -due * share)
		for unit in units:
			unit.pop.income = kind(state, unit).pay_per_man * share
			unit.paid = share


static func apply_losses(state: GameState) -> void:
	var rules: Dictionary = state.rules.armies
	for unit: ArmyUnit in state.units.values():
		var keep := minf(unit.paid, unit.pop.food)
		unit.supply = minf(keep, minf(unit.gunpowder, unit.weapons))
		if unit.laid_up:   ## The harbour replaces men of the watch.
			continue
		var shortage: float = max(1.0 - keep, (1.0 - unit.gunpowder) * rules.gunpowder_shortage_effect)
		var losses: float = rules.deaths_yearly / 12.0 + rules.monthly_loss_without_supply * shortage
		if not unit.at_sea:
			losses += state.provinces[unit.province()].outbreak_severity
		if not state.wars.is_empty():
			WarRecordMechanic.lose(state, unit.country, "hardship", unit.pop.size * (losses - rules.deaths_yearly / 12.0))
		unit.pop.size *= 1.0 - losses
		if unit.pop.size < rules.disband_below:
			state.log_event(unit.country, "%s was too weak to continue and has disbanded." % unit.name)
			break_up(state, unit)


static func break_up(state: GameState, unit: ArmyUnit) -> void:
	## The men settle where they are. Those at sea settle where they land.
	var place: Province = state.provinces[unit.route[0] if unit.at_sea and not unit.route.is_empty() else unit.province()]
	unit.pop.province = place.id
	unit.pop.unit = 0
	unit.pop.job = ""
	unit.pop.months_here = 0
	unit.pop.veteran = true
	if place.owner == "":
		unit.pop.pop_class = "farmers"
	else:
		for good: String in unit.stores:
			state.market_at(place).stock[good] += unit.stores[good]
		LawEffectMechanic.come_home(state, unit.pop, place)
	place.pops.append(unit.pop)
	state.units.erase(unit.id)
