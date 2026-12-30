class_name FortMechanic
extends RefCounted
## Stockades, blockhouses and forts, and what soldiers do in and around a fort. Numbers are under "defences" in
## data/public_works.json. Stockades and blockhouses only make a province take longer to occupy. A fort with soldiers
## inside cannot be passed over: it must be starved out or stormed before the province can be occupied.
## Units inside have ArmyUnit.garrison. Province.siege_by is the enemy around them, storm_by one that attacks the walls.


static func level(state: GameState, province: Province) -> Dictionary:
	return state.public_works.defences[province.defences]


static func rules(state: GameState) -> Dictionary:
	return state.public_works.defences[fort_level(state)]


static func fort_level(state: GameState) -> int:
	return state.public_works.defences.size() - 1


static func in_fort(state: GameState, unit: ArmyUnit) -> bool:
	## Whether walls stand between it and others. Against rebels in the same province a garrison comes out.
	if not unit.garrison:
		return false
	return state.provinces[unit.province()].siege_by != "" or not state.revolts.has(unit.province())


static func is_surrounded(state: GameState, unit: ArmyUnit) -> bool:
	return unit.garrison and state.provinces[unit.province()].siege_by != ""


static func garrison_of(state: GameState, province: Province) -> Array[ArmyUnit]:
	var result: Array[ArmyUnit] = []
	if province.defences < fort_level(state):
		return result
	for unit in state.units_in(province.id):
		if unit.garrison:
			result.append(unit)
	return result


static func men_in(units: Array) -> float:
	var men := 0.0
	for unit: ArmyUnit in units:
		men += unit.pop.size
	return men


static func fort_months(state: GameState) -> float:
	return rules(state).food_months


static func food_months(state: GameState, province: Province) -> float:
	## How long full stores last. A state granary in the same province makes it longer.
	return fort_months(state) + state.public_works.granaries[province.granary].fort_months


static func food_days(state: GameState, province: Province) -> int:
	return ceili(province.fort_food * food_months(state, province) * 30.0)


# --- Zone of control and chokepoints ---

static func is_active_fort(state: GameState, province: Province) -> bool:
	## Only a manned fort (top defence level) projects a zone of control and blocks supply lines.
	## Stockades and blockhouses only slow occupation.
	return province.defences >= fort_level(state) and not garrison_of(state, province).is_empty()


static func zoc_of(state: GameState, fort: Province) -> Array[String]:
	## The fort province and adjacent provinces held by its holder or unowned frontier neighbours.
	var covered: Array[String] = []
	if not is_active_fort(state, fort):
		return covered
	var holder := WarMechanic.holder(fort)
	covered.append(fort.id)
	for id in fort.neighbours:
		var other: Province = state.provinces[id]
		var other_holder := WarMechanic.holder(other)
		if other_holder == holder or other.owner == "":
			covered.append(id)
	return covered


static func hostile_zoc(state: GameState, country: String) -> Dictionary:
	## Province id -> Array[String] of active enemy fort ids whose zone of control reaches it.
	var zoc := {}
	if state.wars.is_empty():
		return zoc
	var seen_forts := {}
	var top := fort_level(state)
	for unit: ArmyUnit in state.units.values():
		if not unit.garrison:
			continue
		var fort_id := unit.province()
		if seen_forts.has(fort_id):
			continue
		seen_forts[fort_id] = true
		var fort: Province = state.provinces[fort_id]
		if fort.defences < top:
			continue
		var holder := WarMechanic.holder(fort)
		if holder == "" or not WarMechanic.at_war(state, country, holder):
			continue
		for id in zoc_of(state, fort):
			var list: Array = zoc.get_or_add(id, [])
			if not fort_id in list:
				list.append(fort_id)
	return zoc


static func _friendly_held(state: GameState, country: String, province_id: String) -> bool:
	var place: Province = state.provinces[province_id]
	if place.owner == "":
		return false
	var holder := WarMechanic.holder(place)
	return holder == country or WarMechanic.together(state, country, holder)


static func can_step(state: GameState, country: String, from: String, to: String, zoc: Dictionary, entered_from := "") -> bool:
	## Whether an army may march overland from `from` to neighbour `to` under hostile fort zones of control.
	## Stepping out of an enemy ZoC is allowed only onto a covering fort (to besiege it), back to entered_from,
	## or into friendly-held territory.
	if not zoc.has(from):
		return true
	if to in zoc[from]:
		return true
	if entered_from != "" and to == entered_from:
		return true
	if _friendly_held(state, country, to):
		return true
	return false


static func supply_blocked(state: GameState, country: String, province_id: String, zoc: Dictionary) -> bool:
	## True if overland supply for `country` cannot transit through `province_id` due to an active enemy fort or its ZoC.
	if not zoc.has(province_id):
		return false
	if province_id in zoc[province_id]:
		return true   ## Active enemy fort itself never transits enemy supply.
	return not _friendly_held(state, country, province_id)


static func chokepoint_score(state: GameState, province: Province) -> float:
	## 0 to 1.5+: how naturally defensible and narrow a province is (terrain defence, few neighbours, river/coast).
	var ground_def: float = state.war_rules.land.ground.get(province.ground, 1.0) - 1.0
	var narrow: float = clampf((5.0 - float(province.neighbours.size())) / 3.0, 0.0, 1.0)
	var river := 0.2 if state.river_at.has(province.id) else 0.0
	var coast := 0.1 if Routes.is_coast(state, province.id) and province.neighbours.size() <= 4 else 0.0
	return ground_def * 1.4 + narrow * 0.45 + river + coast


static func is_chokepoint(state: GameState, province: Province) -> bool:
	return chokepoint_score(state, province) >= 0.55


# --- What can be ordered ---

static func problem_with_defences(state: GameState, province: Province) -> String:
	if province.defences >= fort_level(state):
		return "The defences of %s cannot get any better." % province.name
	if province.occupier != "" or province.siege_by != "":
		return "The enemy is in %s." % province.name
	return ""


static func problem_with_garrison(state: GameState, unit: ArmyUnit) -> String:
	var province: Province = state.provinces[unit.province()]
	if province.defences < fort_level(state) or WarMechanic.holder(province) != unit.country:
		return "You hold no fort in %s." % province.name
	if not ArmyMechanic.holds_land(state, unit):
		return "Only soldiers on foot can man a fort."
	if unit.mustering > 0 or unit.at_sea or unit.retreating or unit.days_left > 0 or BattleMechanic.in_battle(state, unit):
		return "%s is not ready to man a fort." % unit.name
	if BattleMechanic.meets_enemy(state, unit):
		return "The enemy is already outside the fort."
	if not unit.garrison and garrison_of(state, province).size() >= rules(state).garrison:
		return "The fort has room for %d companies." % rules(state).garrison
	return ""


static func problem_with_storm(state: GameState, country: String, province: Province) -> String:
	if province.storm_by != "":
		return "The fort is already being stormed."
	if province.siege_by == "" or not WarMechanic.at_war(state, country, WarMechanic.holder(province)):
		return "You need %d men outside for each man inside." % rules(state).surround
	var ours := _outside(state, country, province)
	if ours.is_empty():
		return "You have no soldiers there."
	if ours.any(func(unit: ArmyUnit) -> bool: return BattleMechanic.meets_enemy(state, unit)):
		return "An enemy army stands outside the fort."
	var morale := 0.0
	for unit in ours:
		morale += unit.morale * unit.pop.size
	if morale / maxf(men_in(ours), 1.0) < rules(state).storm_morale:
		return "Your men need %d%% morale to storm a fort." % roundi(rules(state).storm_morale * 100.0)
	return ""


static func storm_odds(state: GameState, country: String, province: Province, garrison: Array[ArmyUnit]) -> Dictionary:
	## {ours, theirs}, as they would fight if the storm began now.
	var before := province.storm_by
	province.storm_by = country
	var odds := {"ours": BattleMechanic.power_of(state, _outside(state, country, province), province), "theirs": BattleMechanic.power_of(state, garrison, province)}
	province.storm_by = before
	return odds


static func walls(state: GameState, province: Province) -> float:
	## How many times its own strength a garrison fights at. Batteries outside bring it down.
	var guns := _outside(state, province.storm_by, province).filter(func(unit: ArmyUnit) -> bool: return ArmyMechanic.kind(state, unit).get("arms", "") == "guns").size()
	var whole := full_walls(state, province)
	var each: float = rules(state).storm_per_battery * BattleMechanic.known(state, province.storm_by, "siege_guns")
	return maxf(minf(whole, rules(state).storm_least), whole - guns * each)


static func full_walls(state: GameState, province: Province) -> float:
	## The same with no Battery outside. Techs of whoever holds the fort make it stronger.
	return rules(state).storm * BattleMechanic.known(state, WarMechanic.holder(province), "fort_walls")


static func _outside(state: GameState, country: String, province: Province) -> Array[ArmyUnit]:
	return state.units_in(province.id).filter(func(unit: ArmyUnit) -> bool:
		return unit.country == country and unit.mustering == 0 and not unit.at_sea and not unit.retreating and ArmyMechanic.kind(state, unit).category == "soldiers")


static func can_surround(state: GameState, province: Province, units: Array) -> bool:
	## Whether these units would be enough for the garrison there, if there is one.
	var garrison := garrison_of(state, province)
	return garrison.is_empty() or _soldiers(state, units) >= men_in(garrison) * rules(state).surround


static func _soldiers(state: GameState, units: Array) -> float:
	return men_in(units.filter(func(unit: ArmyUnit) -> bool: return unit.mustering == 0 and ArmyMechanic.holds_land(state, unit)))


# --- Each day, called by BattleMechanic ---

static func sides(state: GameState, province: Province, here: Dictionary, inside: Array) -> Dictionary:
	## Who fights today: those in the open, or the two sides of a storm. An army that comes to help ends a storm.
	if province.storm_by == "":
		return here
	var holder := WarMechanic.holder(province)
	var stormers := province.storm_by
	if not here.has(stormers) or inside.is_empty() or not WarMechanic.at_war(state, stormers, holder) \
			or here.keys().any(func(other: String) -> bool: return WarMechanic.at_war(state, stormers, other)):
		province.storm_by = ""
		return here
	return {stormers: here[stormers], holder: inside}


static func besiege(state: GameState, province: Province, here: Dictionary, inside: Array) -> void:
	## Everyone at war with the garrison counts. The stores run down while there are enough of them.
	var holder := WarMechanic.holder(province)
	var men := 0.0
	var first := ""
	for country: String in here:
		if RevoltMechanic.is_rising(country) or not WarMechanic.at_war(state, country, holder):
			continue
		var soldiers := _soldiers(state, here[country])
		if first == "" and soldiers > 0.0:
			first = country
		men += soldiers
	if first == "" or men < men_in(inside) * rules(state).surround:
		province.siege_by = ""
		return
	if province.siege_by == "":
		WarMechanic.tell(state, WarMechanic.between(state, first, holder), "%s has surrounded the fort of %s. Its food lasts %d days." % [
			state.countries[first].name, province.name, food_days(state, province)], "battle", province.id)
		WarRecordMechanic.note_siege(state, WarMechanic.between(state, first, holder), province, first, men, holder, men_in(inside))
	province.siege_by = first
	province.siege = 0.0
	province.fort_food = maxf(0.0, province.fort_food - 1.0 / (food_months(state, province) * 30.0))
	if province.fort_food <= 0.0:
		fall(state, province, "Its food ran out.")


static func fall(state: GameState, province: Province, how: String) -> void:
	## The garrison lays down its arms. The enemy can now begin to occupy the province.
	var holder := WarMechanic.holder(province)
	var men := 0.0
	for unit in garrison_of(state, province):
		men += unit.pop.size
		RecordsMechanic.note_change(state, unit.country, "Soldiers captured", -unit.pop.size)
		state.units.erase(unit.id)
	province.fort_food = 0.0
	var by := province.siege_by if province.siege_by != "" else province.storm_by
	WarRecordMechanic.note_fall(state, WarMechanic.between(state, by, holder), province, holder, men, province.storm_by != "")
	WarMechanic.tell(state, WarMechanic.between(state, by, holder), "The fort of %s has fallen to %s. %s %d men laid down their arms." % [
		province.name, state.countries[by].name, how, roundi(men)], "battle", province.id)


static func run_day(state: GameState) -> void:
	## Refills the stores of forts that are not surrounded, and sends out units whose fort is no longer theirs.
	var refill: float = 1.0 / rules(state).refill_days
	var top := fort_level(state)
	for province: Province in state.provinces.values():
		if province.defences == top and province.siege_by == "" and province.fort_food < 1.0:
			## Out of the store of the province, for a full garrison.
			var needed: float = refill * food_months(state, province) * rules(state).garrison * state.rules.armies.men
			province.fort_food = minf(1.0, province.fort_food + refill * FoodMechanic.take(state, province, needed, false) / needed)
	for unit: ArmyUnit in state.units.values():
		if unit.garrison:
			var province: Province = state.provinces[unit.province()]
			if province.defences < top or WarMechanic.holder(province) != unit.country:
				unit.garrison = false


# --- Upkeep ---

static func pay_upkeep(state: GameState) -> void:
	## Defences that go unpaid for too long lose a step, like harbours.
	for country: Country in state.countries.values():
		for province in country.provinces:
			if province.defences == 0:
				continue
			var now := level(state, province)
			var upkeep: float = now.upkeep * country.effect("fort_upkeep")
			if country.treasury >= upkeep:
				country.note_money("Upkeep of defences", -upkeep)
				province.defences_neglect = maxi(0, province.defences_neglect - 1)
				continue
			province.defences_neglect += 1
			if province.defences_neglect >= state.public_works.neglect_months:
				province.defences -= 1
				province.defences_neglect = 0
				state.log_event(country.id, "Without upkeep, the defences of %s have decayed. What is left: %s." % [province.name, String(level(state, province).name).to_lower()])
