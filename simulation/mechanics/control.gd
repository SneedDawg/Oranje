class_name ControlMechanic
extends RefCounted
## How firmly a country holds each of its provinces, from 0 to 1. Control fades with the days of travel
## from the capital or from a governor, whichever holds the province better.
## Unpaid officials weaken it everywhere. It decides how much tax arrives and whether soldiers can be raised.


static func run(state: GameState) -> void:
	for id: String in state.countries.keys():
		run_country(state, id)


static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	_keep_a_capital(state, country)
	FactorMechanic.check(state, country)
	var targets := targets_of(state, country)
	var step: float = state.public_works.control.monthly_change
	for province in country.provinces:
		province.control_target = targets[province.id] if province.occupier == "" else 0.0
		province.control = minf(move_toward(province.control, province.control_target, step), RebellionMechanic.most_control(state, province))
		NationMechanic.note_neglect(state, province)


static func settle(state: GameState) -> void:
	## At the start of a game every province is already at its proper level.
	run(state)
	for country: Country in state.countries.values():
		for province in country.provinces:
			province.control = province.control_target


static func targets_of(state: GameState, country: Country, extra_seat := "", without_manor := "", seat_days := {}) -> Dictionary:
	## Province id -> the control it is heading for. extra_seat asks "what if a governor sat here?", and without_manor "what if no manor stood there?"
	## seat_days: seat -> days to the rest of the country. Pass the same one while no road or harbour changes.
	var targets := {}
	for province in country.provinces:
		targets[province.id] = float(state.public_works.control.lowest)
	for seat in country.provinces:
		var strength := strength_of(state, country, seat)
		if seat.id == extra_seat:
			strength = maxf(strength, state.public_works.governor.control)
		if strength <= 0.0:
			continue
		strength *= lerpf(state.public_works.control.when_officials_unpaid, 1.0, country.officials_paid)
		strength *= country.effect("control") * SpendingMechanic.hold(state, country.spends.officials)
		if not seat_days.has(seat.id):
			seat_days[seat.id] = Travel.days_from(state, seat)
		var days: Dictionary = seat_days[seat.id]
		for id: String in days:
			targets[id] = clampf(strength - loss(state, country, days[id]), targets[id], 1.0)
	var garrisoned: float = ClientMechanic.type_of(state, country.id).get("garrison_control", 0.0)
	if garrisoned > 0.0:
		for province in country.provinces:
			if RevoltMechanic.soldiers_in(state, province) >= ArmyMechanic.LEAST_GARRISON:
				targets[province.id] = maxf(targets[province.id], garrisoned)
	if not country.charters.is_empty():
		for province in country.provinces:
			targets[province.id] = maxf(targets[province.id] + CharterMechanic.control(state, province), state.public_works.control.lowest)
	for province in country.provinces:
		targets[province.id] = minf(1.0, targets[province.id] + FaithMechanic.control_bonus(state, country, province))
	EstateBuildingMechanic.hold(state, country, targets, without_manor)
	StateWorksMechanic.hold(state, country, targets)
	FactorMechanic.hold(state, country, targets)
	for province in country.provinces:
		targets[province.id] = minf(targets[province.id], RebellionMechanic.most_control(state, province))
	return targets


static func strength_of(state: GameState, country: Country, seat: Province) -> float:
	if seat.id == country.capital:
		return 1.0
	if seat.has_seat and GovernorMechanic.household(seat) != null:
		return state.public_works.governor.control * seat.governor_paid
	return 0.0


static func loss(state: GameState, country: Country, days: float) -> float:
	var rules: Dictionary = state.public_works.control
	return maxf(0.0, days - rules.full_within_days) / (rules.fades_over_days * country.effect("control_reach"))


static func nearest_seat(state: GameState, province: Province) -> Dictionary:
	## The capital or governor that holds this province best, and the days it takes to get there.
	var country: Country = state.countries[province.owner]
	var best := {"seat": "", "days": INF}
	var most := -INF
	for seat in country.provinces:
		var strength := strength_of(state, country, seat)
		if strength <= 0.0:
			continue
		var days: float = Travel.days_from(state, seat).get(province.id, INF)
		if strength - loss(state, country, days) > most and days < INF:
			most = strength - loss(state, country, days)
			best = {"seat": seat.id, "days": days}
	return best


static func _keep_a_capital(state: GameState, country: Country) -> void:
	## If the capital is lost, the government moves to the province with the most people.
	if country.provinces.is_empty() or state.provinces.has(country.capital) and state.provinces[country.capital].owner == country.id:
		return
	var best := country.provinces[0]
	for province in country.provinces:
		if province.population() > best.population():
			best = province
	country.capital = best.id
	country.capital_lost = PoliticsMechanic.months(state)
	state.log_event(country.id, "The capital has moved to %s." % best.name)
