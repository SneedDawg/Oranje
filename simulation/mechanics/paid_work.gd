class_name PaidWorkMechanic
extends RefCounted
## Coins that buyers, sellers and the state pay for carrying, building and administration go to the people who do that work.
## The numbers are under "paid_work" in rules.json. Country.note_money sets aside what the state pays, see SET_ASIDE.

const SET_ASIDE := {"Administration": "office_money", "Building": "building_money"}   ## Line of the budget -> variable of Country.


static func pay(state: GameState, country: Country) -> void:
	for province in country.provinces:
		_pay_carriers(state, province)
	var by_class := {}
	for province in country.provinces:
		for pop: Pop in province.pops:
			if pop.revolt == 0 and not SlaveryMechanic.is_owned(state, pop):
				by_class.get_or_add(pop.pop_class, []).append(pop)
	_pay_builders(state, country, by_class)
	CourtMechanic.furnish_offices(state, country)
	_pay_offices(state, country, by_class)
	CourtMechanic.run(state, country)


static func office_shares(state: GameState, country: Country) -> Dictionary:
	## Class -> share of the cost of administration, by the rank law.
	return state.rules.paid_work.offices[country.rank_law]


static func _pay_carriers(state: GameState, province: Province) -> void:
	## Whoever is missing here leaves the share to the others.
	var shares: Dictionary = state.rules.paid_work.carrying
	var pops := {}
	var present := 0.0
	for pop_class: String in shares:
		var here := province.pops.filter(func(pop: Pop) -> bool: return pop.pop_class == pop_class and pop.revolt == 0)
		if not here.is_empty():
			pops[pop_class] = here
			present += shares[pop_class]
	for pop_class: String in pops:
		_give(pops[pop_class], province.carrying * shares[pop_class] / present)
	province.carrying = 0.0


static func _pay_builders(state: GameState, country: Country, by_class: Dictionary) -> void:
	## Building takes months, so its wages are spread over them.
	var month: float = country.building_money / state.rules.paid_work.building_months
	if _give(_of(by_class, state.rules.paid_work.builders), month):
		country.building_money -= month


static func _pay_offices(state: GameState, country: Country, by_class: Dictionary) -> void:
	## Nobody gets more from office than office_most times the list of their class. The rest goes to the clerks and porters.
	var left := country.office_money
	var shares := office_shares(state, country)
	for pop_class: String in shares:
		var people := 0.0
		for pop: Pop in by_class.get(pop_class, []):
			people += pop.size
		var coins: float = minf(country.office_money * shares[pop_class], people * ExpectationMechanic.list_cost(state, pop_class) * state.rules.paid_work.office_most)
		if _give(by_class.get(pop_class, []), coins):
			left -= coins
	if not _give(_of(by_class, state.rules.paid_work.builders), left):
		_give(by_class.get("farmers", []), left)
	country.office_money = 0.0


static func _of(by_class: Dictionary, classes: Array) -> Array:
	var found := []
	for pop_class: String in classes:
		found.append_array(by_class.get(pop_class, []))
	return found


static func _give(pops: Array, coins: float) -> bool:
	## The same for each person. False if there is nobody.
	var people := 0.0
	for pop: Pop in pops:
		people += pop.size
	if people <= 0.0:
		return false
	for pop: Pop in pops:
		pop.income += coins / people
	return true
