class_name GovernorMechanic
extends RefCounted
## A governor's seat is staffed by one gentry pop, which leaves its estates and lives on a salary.
## A country needs a large gentry for every governor, which is what keeps them rare.


static func run(state: GameState) -> void:
	## Pays the households, and finds a new one where a seat stands empty.
	for country: Country in state.countries.values():
		for seat in country.provinces:
			if not seat.has_seat:
				continue
			var governor := household(seat)
			if governor == null:
				governor = appoint(state, country, seat)
			seat.governor_paid = 0.0
			if governor == null:
				continue
			var salary: float = state.public_works.governor.salary
			var paid: float = clampf(country.treasury, 0.0, salary)
			country.note_money("Governors", -paid)
			governor.income = paid / governor.size
			seat.governor_paid = paid / salary


static func household(seat: Province) -> Pop:
	for pop in seat.pops:
		if pop.governs:
			return pop
	return null


static func appoint(state: GameState, country: Country, seat: Province) -> Pop:
	## The largest gentry pop that owns nobody. Someone who already lives there comes first.
	var best: Pop = null
	for province in country.provinces:
		for pop in province.pops:
			if pop.pop_class != "gentry" or pop.governs or pop.size < state.rules.pops.normal_size * 0.5 or not SlaveryMechanic.people_of(state, pop).is_empty() \
					or not FaithMechanic.may_hold_office(state, country, pop):
				continue
			if best == null or _suits(pop, seat) > _suits(best, seat):
				best = pop
	if best == null:
		return null
	if best.size > state.rules.pops.normal_size * 1.5:   ## One household goes, not every family.
		best = Portions.take(state, best, state.rules.pops.normal_size, best.province != seat.id)
	if best.province != seat.id:
		MigrationMechanic.move(state, best, state.provinces[best.province], seat)
	best.governs = true
	state.log_event(country.id, "%s gentry now govern from %s." % [state.cultures[best.culture].name, seat.name])
	return best


static func _suits(pop: Pop, seat: Province) -> float:
	return pop.size + (1000.0 if pop.province == seat.id else 0.0)


static func gentry_of(country: Country) -> float:
	var people := 0.0
	for province in country.provinces:
		people += province.people_by("pop_class").get("gentry", 0.0)
	return people


static func allowed(state: GameState, country: Country) -> int:
	## How many governors the gentry can supply.
	return floori(gentry_of(country) / state.public_works.governor.gentry_for_each)


static func count(country: Country) -> int:
	## Seats standing or being built.
	var seats := 0
	for province in country.provinces:
		if province.has_seat or province.public_work.get("kind", "") == "governor":
			seats += 1
	return seats


static func problem_with_seat(state: GameState, country: Country, place: Province) -> String:
	## "" when a seat could be founded here, apart from its price.
	var rules: Dictionary = state.public_works.governor
	if place.id == country.capital:
		return "The capital needs no governor."
	if place.has_seat:
		return "%s already has a governor." % place.name
	if place.factor != "":
		return "A factor holds this area. Close the post first."
	if count(country) >= allowed(state, country):
		return "Each governor needs %d gentry in the country. You have %d gentry and %d governors." % [
			rules.gentry_for_each, roundi(gentry_of(country)), count(country)]
	var days := Travel.days_from(state, place)
	for other in country.provinces:
		if (other.id == country.capital or other.has_seat or other.public_work.get("kind", "") == "governor") and days.get(other.id, INF) < rules.days_apart:
			return "%s is only %d days from %s. A new seat must be %d days from the capital and from other governors." % [
				place.name, roundi(days[other.id]), other.name, rules.days_apart]
	return ""
