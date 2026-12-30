class_name RebelMarchMechanic
extends RefCounted
## Rebels who hold a province may march on the next one. The numbers are under "march" in revolts.json.
## Who marches follows from what they want: a law or the state is won in the capital, and a people that wants to leave
## takes the land where it is the majority. Those who want food, land or lower taxes stay home, and so do slave revolts.
##
## The army belongs to the revolt in the province it leaves from (Revolt.target, leaving and advance), and the units that
## go have ArmyUnit.marches. Taking a province puts a revolt with the same cause there, and the army then belongs to it.


static func run(state: GameState) -> void:
	for revolt: Revolt in state.revolts.values():
		_wear_down(state, revolt)
	for country: Country in state.countries.values():
		for party in RebellionMechanic.parties(state, country):
			var on_the_way: Array = party.revolts.filter(func(revolt: Revolt) -> bool: return revolt.target != "")
			if on_the_way.is_empty():
				_consider(state, country, party)
			for revolt: Revolt in on_the_way:
				_press_on(state, revolt)


static func run_day(state: GameState) -> void:
	for revolt: Revolt in state.revolts.values():
		if revolt.leaving > 0:
			revolt.leaving -= 1
			if revolt.leaving == 0:
				_set_out(state, revolt)


static func marching_on(state: GameState, country: String) -> Array[Revolt]:
	## Revolts whose army is preparing to march, on the road or fighting for the next province.
	var result: Array[Revolt] = []
	for revolt: Revolt in state.revolts.values():
		if revolt.country == country and revolt.target != "":
			result.append(revolt)
	return result


static func threat_to(state: GameState, province: String) -> Revolt:
	for revolt: Revolt in state.revolts.values():
		if revolt.target == province:
			return revolt
	return null


static func army_of(state: GameState, revolt: Revolt) -> Array[ArmyUnit]:
	return RevoltMechanic.bands(state, revolt).filter(func(unit: ArmyUnit) -> bool: return unit.marches)


static func strength_of(state: GameState, revolt: Revolt) -> float:
	## Of the army that marches, as it would fight in the province it marches on.
	return BattleMechanic.power_of(state, army_of(state, revolt), state.provinces[revolt.target])


static func resistance(state: GameState, revolt: Revolt, province: Province) -> float:
	## The state's soldiers there, the gentry and the calm people. Those who would join the rebels do not count.
	var sum := RevoltMechanic._locals(state, province, revolt)
	for unit in state.units_in(province.id):
		if unit.country == revolt.country and not unit.at_sea and not unit.retreating and not NavyMechanic.is_ship(state, unit):
			sum += BattleMechanic.strength(state, unit, province) * (FortMechanic.full_walls(state, province) if FortMechanic.in_fort(state, unit) else 1.0)
	return sum


# --- Whether and where to ---

static func _consider(state: GameState, country: Country, party: Dictionary) -> void:
	var rules: Dictionary = state.revolt_rules.march
	var now := PoliticsMechanic.months(state)
	var men := 0.0
	for revolt: Revolt in party.revolts:
		if revolt.rests_until > now or state.battles.has(revolt.province) or RevoltMechanic.soldiers_in(state, state.provinces[revolt.province]) > 0.0:
			return
		men += RevoltMechanic.men_in_arms(state, revolt)
	if men < rules.least_men:
		return
	var step := _next_step(state, country, party)
	if step.is_empty():
		return
	var place: Province = state.provinces[step.to]
	var power := 0.0
	for revolt: Revolt in party.revolts:
		power += BattleMechanic.power_of(state, RevoltMechanic.bands(state, revolt), place) * (1.0 - rules.stay_home)
	if power >= resistance(state, party.lead, place) * rules.stronger_by:
		_prepare(state, country, party, step)


static func _next_step(state: GameState, country: Country, party: Dictionary) -> Dictionary:
	## {from, to}, or empty. The next province on the weakest road to what they want.
	var aim := RebellionMechanic.aim_of(party.lead)
	match aim:
		"leave":
			return _weakest(state, party, func(place: Province) -> bool: return place.population() > 0.0 and (_share_of(place, party.lead.culture) > 0.5 if party.lead.kind == "national" else NationMechanic.is_neglected(state, place)))
		"law", "state":
			if not state.provinces[country.capital] in party.provinces:
				return _road(state, party, country.capital)
			if aim == "state" and party.scale != "overthrow":
				return _weakest(state, party, func(_place: Province) -> bool: return true)
	return {}


static func _share_of(province: Province, culture: String) -> float:
	var people := 0.0
	for pop in province.pops:
		people += pop.size if pop.culture == culture else 0.0
	return people / maxf(province.population(), 1.0)


static func _is_open(state: GameState, lead: Revolt, province: Province) -> bool:
	## They stay inside the state they rose against, and out of the way of other revolts.
	if province.owner != lead.country or province.occupier != "":
		return false
	return not state.revolts.has(province.id) or _is_ally(state, lead, state.revolts[province.id]) and state.revolts[province.id].gathering == 0


static func _is_ally(_state: GameState, revolt: Revolt, other: Revolt) -> bool:
	return other.country == revolt.country and RebellionMechanic.cause_of(other) == RebellionMechanic.cause_of(revolt)


static func _weakest(state: GameState, party: Dictionary, fits: Callable) -> Dictionary:
	var best := {}
	var least := INF
	for from: Province in party.provinces:
		for id in from.neighbours:
			var place: Province = state.provinces[id]
			if place in party.provinces or not _is_open(state, party.lead, place) or not fits.call(place):
				continue
			var against := resistance(state, party.lead, place)
			if against < least:
				least = against
				best = {"from": from.id, "to": id}
	return best


static func _road(state: GameState, party: Dictionary, goal: String) -> Dictionary:
	## The way to the goal with the least resistance in all, by land.
	var cost := {}
	var before := {}
	var open := {}
	for place: Province in party.provinces:
		cost[place.id] = 0.0
		open[place.id] = true
	while not open.is_empty():
		var here: String = open.keys()[0]
		for id: String in open:
			if cost[id] < cost[here]:
				here = id
		open.erase(here)
		if here == goal:
			while cost[before[here]] > 0.0:
				here = before[here]
			return {"from": before[here], "to": here}
		for id in state.provinces[here].neighbours:
			var place: Province = state.provinces[id]
			if not _is_open(state, party.lead, place):
				continue
			var sum: float = cost[here] + resistance(state, party.lead, place) + state.revolt_rules.march.each_step
			if sum < cost.get(id, INF):
				cost[id] = sum
				before[id] = here
				open[id] = true
	return {}


static func _way(state: GameState, country: String, from: String, to: String) -> Array[String]:
	## The shortest way by land through the state's own provinces, without the first. Empty if there is none.
	var before := {from: ""}
	var line: Array[String] = [from]
	var at := 0
	while at < line.size() and not before.has(to):
		for id in state.provinces[line[at]].neighbours:
			if not before.has(id) and state.provinces[id].owner == country:
				before[id] = line[at]
				line.append(id)
		at += 1
	var way: Array[String] = []
	if before.has(to):
		var here := to
		while here != from:
			way.push_front(here)
			here = before[here]
	return way


# --- Preparing and setting out ---

static func _prepare(state: GameState, country: Country, party: Dictionary, step: Dictionary) -> void:
	## Everyone who can be spared gathers in the province they leave from.
	var rules: Dictionary = state.revolt_rules.march
	var lead: Revolt = state.revolts[step.from]
	lead.target = step.to
	lead.advance = 0.0
	lead.leaving = int(rules.prepare_days)
	for revolt: Revolt in party.revolts:
		var goers := _choose(state, revolt)
		if revolt != lead:
			var way := _way(state, country.id, revolt.province, lead.province)
			var days := 1
			var here := revolt.province
			for next in way:
				days += MarchingMechanic.days_between(state, here, next)
				here = next
			lead.leaving = maxi(lead.leaving, days)
			for unit in goers:
				unit.route = way.duplicate()
			_hand_over(goers, lead)
	var told := {}
	for revolt: Revolt in party.revolts:
		told.merge(revolt.told)
	var place: Province = state.provinces[step.to]
	var great: bool = not told.has("march") or place.id == country.capital and not told.has("capital")
	told["march"] = true
	if place.id == country.capital:
		told["capital"] = true
	for revolt: Revolt in party.revolts:
		revolt.told = told.duplicate()
	state.log_event(country.id, "Rebels in %s are preparing to march on %s. %s" % [state.provinces[lead.province].name, place.name, text(state, lead)], "rebels_march" if great else "rebels_move", place.id)


static func _choose(state: GameState, revolt: Revolt) -> Array[ArmyUnit]:
	## Marks those who march. Some stay to hold the province.
	var units := RevoltMechanic.bands(state, revolt)
	units.sort_custom(func(a: ArmyUnit, b: ArmyUnit) -> bool: return a.pop.size > b.pop.size if a.pop.size != b.pop.size else a.id < b.id)
	var left: float = RevoltMechanic.men_in_arms(state, revolt) * (1.0 - state.revolt_rules.march.stay_home)
	var goers: Array[ArmyUnit] = []
	for unit in units:
		if left < state.rules.revolts.least_in_band:
			break
		if unit.pop.size - left >= state.rules.revolts.least_in_band:
			_split(state, unit, unit.pop.size - left)
		left -= unit.pop.size
		unit.marches = true
		goers.append(unit)
	return goers


static func _split(state: GameState, unit: ArmyUnit, men: float) -> void:
	## The part that stays behind becomes a band of its own.
	var province: Province = state.provinces[unit.province()]
	var pop := state.add_pop(unit.pop.culture, unit.pop.genes, unit.pop.pop_class, province.id, 0.0)
	province.pops.erase(pop)
	unit.pop.split_off(men, pop)
	pop.revolt = unit.pop.revolt
	var rest := ArmyUnit.new()
	rest.id = state.new_unit_id()
	rest.type = unit.type
	rest.name = unit.name + ", home guard"
	rest.country = unit.country
	rest.home = unit.home
	rest.pop = pop
	pop.unit = rest.id
	state.units[rest.id] = rest
	RevoltMechanic._equip(state, rest)


static func _set_out(state: GameState, revolt: Revolt) -> void:
	var place: Province = state.provinces[revolt.target]
	for unit in army_of(state, revolt):
		if unit.province() != revolt.province:
			unit.marches = false   ## Too late. It stays where it was going.
	if not _is_open(state, revolt, place) or strength_of(state, revolt) < resistance(state, revolt, place):
		_call_off(state, revolt)
		return
	for unit in army_of(state, revolt):
		unit.route = [place.id] as Array[String]
		unit.days_left = 0


static func _call_off(state: GameState, revolt: Revolt) -> void:
	state.log_event(revolt.country, "The rebels in %s have given up their march on %s. It is too strong for them now." % [state.provinces[revolt.province].name, state.provinces[revolt.target].name], "rebels_move", revolt.province)
	_stand_down(state, revolt, int(state.revolt_rules.march.rest_months))


static func _stand_down(state: GameState, revolt: Revolt, months: int) -> void:
	for unit in army_of(state, revolt):
		unit.marches = false
	revolt.target = ""
	revolt.leaving = 0
	revolt.advance = 0.0
	revolt.rests_until = maxi(revolt.rests_until, PoliticsMechanic.months(state) + months)


# --- Fighting for a province ---

static func _press_on(state: GameState, revolt: Revolt) -> void:
	## One month of the army on its way. Soldiers it meets fight it in BattleMechanic.
	var place: Province = state.provinces[revolt.target]
	var there := army_of(state, revolt).filter(func(unit: ArmyUnit) -> bool: return unit.province() == place.id and not unit.retreating)
	if revolt.leaving > 0:
		return
	if there.is_empty():
		if army_of(state, revolt).all(func(unit: ArmyUnit) -> bool: return unit.route.is_empty()):
			_stand_down(state, revolt, int(state.revolt_rules.march.rest_months))
		return
	var other: Revolt = state.revolts.get(place.id)
	if place.owner != revolt.country or place.occupier != "" or other != null and not _is_ally(state, revolt, other):
		_turn_back(state, revolt, int(state.revolt_rules.march.rest_months))
		return
	if state.battles.has(place.id):
		return
	if other != null:
		if other.gathering > 0:
			RevoltMechanic._rise(state, place, other)
		other.told = revolt.told.duplicate()
		_hand_over(there, other)
		_stand_down(state, revolt, 0)
		if other.held:
			other.rests_until = PoliticsMechanic.months(state) + int(state.revolt_rules.march.rest_months)
		return
	var rules: Dictionary = state.rules.revolts
	var ours := BattleMechanic.power_of(state, there, place)
	var theirs := resistance(state, revolt, place)
	if ours < theirs * state.revolt_rules.march.gives_up_below:
		state.log_event(revolt.country, "The people of %s have driven off the rebels from %s." % [place.name, state.provinces[revolt.province].name], "rebels_move", place.id)
		_turn_back(state, revolt, int(state.revolt_rules.march.beaten_months))
		return
	var share := ours / maxf(ours + theirs, 0.001)
	revolt.advance += _monthly(state, ours, theirs)
	for unit: ArmyUnit in there:
		unit.pop.size *= 1.0 - rules.deaths_monthly * (1.0 - share)
	for pop in place.pops:
		if pop.pop_class == "gentry" and not RevoltMechanic._joins(state, revolt, pop):
			RecordsMechanic.note_change(state, place.owner, "Killed in revolts", -pop.size * rules.deaths_monthly * share)
			pop.size *= 1.0 - rules.deaths_monthly * share
	if revolt.advance >= 1.0:
		_take(state, revolt, place, there)


static func _monthly(state: GameState, ours: float, theirs: float) -> float:
	## Share of the way to taking a province in one month.
	var rules: Dictionary = state.revolt_rules.march
	return clampf(ours / maxf(theirs, 1.0) / rules.equal_months, 0.0, 1.0 / rules.least_months)


static func _spread(state: GameState, revolt: Revolt, place: Province, army: Array) -> Revolt:
	## The same revolt begins there too. Those with the same anger join, and some of them take up arms.
	var next := Revolt.new()
	next.id = state.new_revolt_id()
	next.province = place.id
	for what: String in ["country", "kind", "faith", "culture"]:
		next.set(what, revolt.get(what))
	next.demand = revolt.demand.duplicate(true)
	next.classes = revolt.classes.duplicate()
	next.told = revolt.told.duplicate()
	state.revolts[place.id] = next
	var followers := RevoltMechanic._would_join(state, place, next)
	for pop in followers:
		pop.revolt = next.id
	RevoltMechanic._arm(state, place, next, followers)
	_hand_over(army, next)
	return next


static func _take(state: GameState, revolt: Revolt, place: Province, army: Array) -> void:
	for unit in FortMechanic.garrison_of(state, place):
		RecordsMechanic.note_change(state, unit.country, "Soldiers captured", -unit.pop.size)
		state.units.erase(unit.id)
		state.log_event(revolt.country, "%s has laid down its arms in the fort of %s." % [unit.name, place.name], "rebels_move", place.id)
	var next := _spread(state, revolt, place, army)
	_stand_down(state, revolt, 0)
	next.rests_until = PoliticsMechanic.months(state) + int(state.revolt_rules.march.rest_months)
	var followers := RevoltMechanic.people_in(RevoltMechanic.rebels_in(state, place))
	if followers >= 1.0:
		state.log_event(revolt.country, "%d people of %s have joined the rebels who marched there." % [roundi(followers), place.name], "rebels_move", place.id)
	RebellionMechanic.hold(state, place)


static func _hand_over(units: Array, revolt: Revolt) -> void:
	for unit: ArmyUnit in units:
		unit.country = RevoltMechanic.SIDE + str(revolt.id)
		unit.pop.revolt = revolt.id


# --- Falling back ---

static func _turn_back(state: GameState, revolt: Revolt, months: int) -> void:
	## The army walks back to the province it came from.
	for unit in army_of(state, revolt):
		if unit.province() != revolt.province:
			_walk(state, unit, revolt.country, revolt.province)
	_stand_down(state, revolt, months)


static func _walk(state: GameState, unit: ArmyUnit, country: String, to: String) -> void:
	unit.route = _way(state, country, unit.province(), to)
	if not unit.route.is_empty():
		unit.days_left = MarchingMechanic.days_between(state, unit.province(), unit.route[0])
		unit.retreating = true


static func beaten_away(state: GameState, revolt: Revolt) -> void:
	## Beaten in battle outside its own province. The survivors go home and stay there for a year.
	_turn_back(state, revolt, int(state.revolt_rules.march.beaten_months))


static func leave_before_defeat(state: GameState, province: Province, revolt: Revolt) -> void:
	## The revolt here is about to end. An army that is already fighting for the next province goes on alone, and those
	## who came from another province that is still held fall back to it.
	if revolt.target != "":
		var place: Province = state.provinces[revolt.target]
		var there := army_of(state, revolt).filter(func(unit: ArmyUnit) -> bool: return unit.province() == place.id and not unit.retreating)
		if RevoltMechanic.is_enough(there) and _is_open(state, revolt, place):
			var next: Revolt = state.revolts.get(place.id)
			if next == null:
				next = _spread(state, revolt, place, there)
				next.progress = revolt.advance * state.rules.revolts.ends_at
				state.log_event(revolt.country, "The rebels have lost %s, but their army fights on in %s." % [province.name, place.name], "rebels_move", place.id)
			else:
				_hand_over(there, next)
			for unit: ArmyUnit in there:
				unit.marches = false
		_stand_down(state, revolt, 0)
	for unit in RevoltMechanic.bands(state, revolt):
		if unit.home != province.id and has_home(state, revolt, unit):
			var home: Revolt = state.revolts[unit.home]
			_hand_over([unit], home)
			unit.marches = false
			_walk(state, unit, revolt.country, unit.home)
			home.rests_until = PoliticsMechanic.months(state) + int(state.revolt_rules.march.beaten_months)


static func has_home(state: GameState, revolt: Revolt, unit: ArmyUnit) -> bool:
	return RebellionMechanic.is_held(state, unit.home) and _is_ally(state, revolt, state.revolts[unit.home])


static func _wear_down(state: GameState, revolt: Revolt) -> void:
	## Men drift away from an army far from home, and faster once it has no home to go back to.
	var rules: Dictionary = state.revolt_rules.march
	for unit in RevoltMechanic.bands(state, revolt):
		if unit.home == "" or unit.home == unit.province():
			continue
		var lost: float = rules.homeless_loss
		if has_home(state, revolt, unit):
			lost = minf(lost, rules.loss_per_province * _way(state, revolt.country, unit.home, unit.province()).size())
		var home: Province = state.provinces[unit.home]
		if home.owner != revolt.country:
			unit.pop.size *= 1.0 - lost
			continue
		var pop := state.add_pop(unit.pop.culture, unit.pop.genes, unit.pop.pop_class, home.id, 0.0)   ## They walk home.
		unit.pop.split_off(unit.pop.size * lost, pop)
		RecordsMechanic.note_change(state, home.owner, "Rebels who went home", pop.size)
		pop.job = ""
		pop.revolt = state.revolts[home.id].id if has_home(state, revolt, unit) else 0


# --- For the interface ---

static func text(state: GameState, revolt: Revolt) -> String:
	## What the player needs in order to answer a march.
	var place: Province = state.provinces[revolt.target]
	var ours := strength_of(state, revolt)
	var theirs := resistance(state, revolt, place)
	var lines := ["They want %s." % RevoltMechanic.demand_text(state, revolt.demand)]
	var army := army_of(state, revolt)
	if army.any(func(unit: ArmyUnit) -> bool: return unit.province() == place.id):
		if state.battles.has(place.id):
			lines.append("They are in battle in %s." % place.name)
		else:
			lines.append("They are in %s. The people there resist them, and at this pace the rebels take it in %d months." % [place.name, maxi(1, ceili((1.0 - revolt.advance) / maxf(_monthly(state, ours, theirs), 0.01)))])
	elif revolt.leaving > 0:
		lines.append("They leave in %d days and arrive in %d." % [revolt.leaving, revolt.leaving + MarchingMechanic.days_between(state, revolt.province, place.id)])
	else:
		var days := 0
		for unit in army:
			days = maxi(days, unit.days_left)
		lines.append("They arrive in %d days." % maxi(days, 1))
	lines.append("Their strength is %d. %s has %d." % [roundi(ours), place.name, roundi(theirs)])
	var company: float = state.rules.armies.men * state.unit_types.company.get("fights", state.war_rules.land.fights.soldiers) * state.war_rules.land.ground.get(place.ground, 1.0)
	lines.append("A company at full supply adds about %d there." % roundi(company))
	return "\n".join(lines)
