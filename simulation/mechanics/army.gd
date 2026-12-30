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


static func holds_land(state: GameState, unit: ArmyUnit) -> bool:
	## Whether its men count for occupying and besieging. Horse and Batteries need Foot for that.
	return kind(state, unit).category == "soldiers" and kind(state, unit).get("holds_land", true)


static func is_regular(state: GameState, unit: ArmyUnit) -> bool:
	## Soldiers who go where they are sent, so not the militia.
	return kind(state, unit).category == "soldiers" and not kind(state, unit).get("stays", false)


static func foot_of(state: GameState, country: String) -> String:
	## The kind that fights on foot: warriors where people live by custom, and companies elsewhere.
	for type: String in state.unit_types:
		if state.unit_types[type].get("society", "") != "" and state.unit_types[type].society == state.countries[country].society:
			return type
	return "company"


static func can_have(state: GameState, country: String, type: String) -> bool:
	## Whether a nation of its kind raises such units, one at a time. Any nation finds Warriors among its Tribesmen.
	var entry: Dictionary = state.unit_types[type]
	return type != "rebels" and not entry.get("stays", false) and (entry.get("society", "") == "" or entry.society == state.countries[country].society or state.countries[country].estates.has(TribeMechanic.CLASS)) \
		and (type != "company" or foot_of(state, country) == "company")


static func goods_to_raise(state: GameState, type: String, country: Country) -> Dictionary:
	## Everything a new unit takes from the market: good -> amount.
	var entry: Dictionary = state.unit_types[type]
	var men := men_in(state, type)
	var result: Dictionary = entry.get("goods", {}).duplicate()
	for good: String in entry.get("keeps", {}):
		result[good] = entry.keeps[good] * men
	var arms := EquipmentMechanic.goods_to_arm(state, country, type)
	for good: String in arms:
		result[good] = result.get(good, 0.0) + arms[good] * men
	return result


static func march_time(state: GameState, unit: ArmyUnit) -> float:
	## How many times the ordinary days it takes on the road. A stack keeps together, at the pace of its slowest unit.
	var slowest := 0.0
	for id in stack_of(state, unit):
		var other: ArmyUnit = state.units[id]
		if other == unit or other.province() == unit.province() and not other.route.is_empty() and other.route[0] == unit.route[0] and not other.at_sea and other.mustering == 0:
			slowest = maxf(slowest, kind(state, other).get("march", 1.0) * EquipmentMechanic.blend(state, other, "march"))
	return slowest / BattleMechanic.known(state, unit.country, "march_speed")


static func take_into_service(state: GameState, country: Country, pop: Pop, type: String) -> ArmyUnit:
	## Makes a unit of people who leave their work. The pop already has the right size.
	state.provinces[pop.province].pops.erase(pop)
	pop.job = ""
	var unit := ArmyUnit.new()
	unit.id = state.new_unit_id()
	unit.type = type
	unit.name = "%s %s %d" % [state.cultures[pop.culture].name, state.unit_types[type].name, unit.id]
	unit.mustering = NavyMechanic.build_days(state, type, state.provinces[pop.province]) if state.unit_types[type].category == "ships" \
		else roundi(state.unit_types[type].get("muster_days", state.rules.armies.muster_days) * country.effect("muster") * StateWorksMechanic.musters(state, state.provinces[pop.province]))
	unit.country = country.id
	unit.pop = pop
	unit.raised_in = pop.province
	pop.unit = unit.id
	state.units[unit.id] = unit
	EquipmentMechanic.start(state, country, unit)
	return unit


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
			unit.days_here = 0 if unit.at_sea or unit.days_left > 0 or unit.retreating else unit.days_here + 1
			if unit.days_here > 0 and unit.crossed_river and not BattleMechanic.in_battle(state, unit):
				unit.crossed_river = false


static func _ready(state: GameState, unit: ArmyUnit) -> void:
	## A new unit follows any order it was given while mustering. Otherwise it goes to the nearest rally point.
	if NavyMechanic.is_ship(state, unit):
		NavyMechanic.launch(state, unit)
		return
	if kind(state, unit).get("stays", false):
		return
	state.log_event(unit.country, "%s is ready in %s." % [unit.name, state.provinces[unit.province()].name])
	if unit.route.is_empty():
		Commands.rally_unit(state, unit.country, unit.id)


static func pay(state: GameState) -> void:
	for country: Country in state.countries.values():
		var kept := CharterMechanic.kept_by_charter(state, country)
		for unit: ArmyUnit in kept:   ## Their own people see to them.
			unit.pop.income = kind(state, unit).pay_per_man
			unit.paid = 1.0
		var level: float = country.spends.soldiers
		var due := wages(state, country) * level
		if due <= 0.0:
			continue
		var share: float = clampf(country.treasury / due, 0.0, 1.0)
		country.note_money("Army pay", -due * share)
		for unit in state.units_of(country.id):
			if kept.has(unit):
				continue
			unit.pop.income = kind(state, unit).pay_per_man * level * share
			unit.paid = share


static func wages(state: GameState, country: Country) -> float:
	## Usual pay of everyone under arms in a month. Units that a charter keeps cost the state nothing.
	var kept := CharterMechanic.kept_by_charter(state, country)
	var sum := 0.0
	for unit in state.units_of(country.id):
		if not kept.has(unit):
			sum += unit.pop.size * kind(state, unit).pay_per_man
	return sum * country.effect("soldier_pay")   ## Gentry who raise troops pay part of them.


static func apply_losses(state: GameState) -> void:
	var rules: Dictionary = state.rules.armies
	for unit: ArmyUnit in state.units.values():
		var keep := minf(unit.paid, unit.pop.food)
		unit.supply = minf(minf(keep, unit.fires), minf(unit.gunpowder, minf(unit.weapons, EquipmentMechanic.kit_share(state, unit))))
		if unit.laid_up:   ## The harbour replaces men of the watch.
			continue
		var usual: float = rules.deaths_yearly / 12.0 * EquipmentMechanic.deaths(state, unit)
		var losses := usual
		var leaving := 0.0
		if NavyMechanic.is_ship(state, unit):
			losses += rules.crew_loss_without_supply * (1.0 - keep)
		else:
			## A little less food hardly matters. Much less breaks an army up.
			var hunger: float = (rules.militia_hunger_loss if kind(state, unit).get("stays", false) else rules.hunger_loss) * pow(1.0 - unit.pop.food, 2.0)
			var stuck := unit.at_sea or FortMechanic.is_surrounded(state, unit)   ## Nobody can run away from there.
			leaving = 0.0 if stuck else hunger * rules.hungry_who_desert + rules.unpaid_desertion * (1.0 - unit.paid)
			losses += hunger * (1.0 if stuck else 1.0 - rules.hungry_who_desert)
		if not unit.at_sea:
			losses += state.provinces[unit.province()].outbreak_severity
		var gone := _desert(state, unit, unit.pop.size * leaving)
		if not state.wars.is_empty():
			WarRecordMechanic.lose(state, unit.country, "hardship", unit.pop.size * (losses - usual) + gone)
		RecordsMechanic.note_change(state, unit.country, "Soldiers lost to hunger and illness", -unit.pop.size * losses)
		unit.pop.size *= 1.0 - losses
		if unit.pop.size < rules.disband_below:
			state.log_event(unit.country, "%s was too weak to continue and has disbanded." % unit.name)
			break_up(state, unit)
	EquipmentMechanic.recruit(state)


static func _desert(state: GameState, unit: ArmyUnit, men: float) -> float:
	## In their own land men who desert go back to other work. Abroad they are lost. Returns how many are.
	if men <= 0.0:
		return 0.0
	var place: Province = state.provinces[unit.province()]
	if place.owner != unit.country or not state.countries.has(unit.country):
		RecordsMechanic.note_change(state, unit.country, "Deserters abroad", -men)
		unit.pop.size -= men
		return men
	if men >= 1.0:
		var home := state.add_pop(unit.pop.culture, unit.pop.genes, unit.pop.pop_class, place.id, 0.0)
		unit.pop.split_off(men, home)
		home.job = ""
		home.months_here = 0
	return 0.0


static func break_up(state: GameState, unit: ArmyUnit) -> void:
	## The men settle where they are. Those at sea settle where they land.
	var place: Province = state.provinces[unit.route[0] if unit.at_sea and not unit.route.is_empty() else unit.province()]
	unit.pop.province = place.id
	unit.pop.unit = 0
	unit.pop.job = ""
	unit.pop.months_here = 0
	var served: bool = not kind(state, unit).get("stays", false)   ## The militia only leaves its fields for a while.
	unit.pop.veteran = unit.pop.veteran or served
	if place.owner == "":
		if unit.pop.pop_class != TribeMechanic.CLASS:
			unit.pop.pop_class = "farmers"
	else:
		for good: String in unit.stores:
			state.market_at(place).stock[good] += unit.stores[good]
		if served:
			LawEffectMechanic.come_home(state, unit.pop, place)
	if place.owner != unit.country:
		RecordsMechanic.note_change(state, unit.country, "Soldiers who settled abroad", -unit.pop.size)
		RecordsMechanic.note_change(state, place.owner, "Foreign soldiers who settled here", unit.pop.size)
	place.pops.append(unit.pop)
	state.units.erase(unit.id)
