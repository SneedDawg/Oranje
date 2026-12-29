class_name MilitiaMechanic
extends RefCounted
## One order calls out the militia of the whole nation: in every province a share of the free farmers and artisans take
## up arms, and stay to defend it. The same order sends them home. Numbers are under "militia" in data/patterns.json.

const TYPE := "militia"


static func units(state: GameState, country: String) -> Array[ArmyUnit]:
	return state.units_of(country).filter(func(unit: ArmyUnit) -> bool: return unit.type == TYPE)


static func is_out(state: GameState, country: String) -> bool:
	return not units(state, country).is_empty()


static func would_come(state: GameState, province: Province) -> Dictionary:
	## {pop, men}: the most numerous kind of farmers or artisans, and how many of them come. Empty if too few would.
	var numbers: Dictionary = state.pattern_rules.militia
	if province.occupier != "" or province.siege_by != "" or state.revolts.has(province.id) or province.factor != "" or province.control < state.public_works.control.to_raise_soldiers:
		return {}
	var all := 0.0
	var best: Pop = null
	var most := 0.0
	for pop in province.pops:
		if not _serves(state, pop):
			continue
		all += pop.size
		var kind := 0.0
		for other in province.pops:
			if other == pop or other.matches(pop):
				kind += other.size
		if kind > most:
			most = kind
			best = pop
	var men := minf(minf(all * numbers.share, most * 0.5), numbers.most)
	return {} if best == null or men < numbers.least else {"pop": best, "men": floorf(men)}


static func _serves(state: GameState, pop: Pop) -> bool:
	return pop.pop_class in ["farmers", "artisans", "tribesmen"] and pop.owner == 0 and pop.revolt == 0 and pop.settles == "" \
		and not CharterMechanic.refuses_service(state, pop) and not WaysMechanic.refuses_weapons(state, pop)


static func men_who_would_come(state: GameState, country: Country) -> float:
	var men := 0.0
	for province in country.provinces:
		men += would_come(state, province).get("men", 0.0)
	return men


static func call_out(state: GameState, country: Country) -> void:
	for province in country.provinces:
		var come := would_come(state, province)
		if come.is_empty():
			continue
		Commands._make_exact_size(state, province, come.pop, come.men)
		var unit := ArmyMechanic.take_into_service(state, country, come.pop, TYPE)
		unit.name = "%s Militia" % province.name


static func send_home(state: GameState, country: String) -> void:
	for unit in units(state, country):
		if not BattleMechanic.in_battle(state, unit):
			ArmyMechanic.break_up(state, unit)
