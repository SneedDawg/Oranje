class_name SlaveTradeMechanic
extends RefCounted
## Gentry buy captives from overseas, on credit, when forced work on open land would repay the price.
## Some of those taken aboard die on the crossing. The rest belong to the buyer from the day they land.
## Owners also sell people to each other within a country, and those people move with the sale.
## Prices, deaths and peoples are in data/slave_trade.json. The import law is "slave_trade" in laws.json.


static func run(state: GameState) -> void:
	state.landed_last_year *= 11.0 / 12.0
	for country: Country in state.countries.values():
		if not SlaveryMechanic.is_allowed(state, country.id) or country.provinces.is_empty():
			continue
		var openings := {}   ## province -> the best forced work with room for more people. Filled when asked for.
		_sell_up(state, country, openings)
		if SlaveryMechanic.may_own(state, country, "gentry"):
			_buy(state, country, openings)
		StateSlaveryMechanic.run(state, country)


static func law_in(state: GameState, country: Country) -> Dictionary:
	return state.laws.slave_trade[country.slave_trade_law]


# --- Prices ---

static func overseas_price(state: GameState) -> float:
	## Coins for one person before any import law. It follows how many all countries together bought in the last year.
	var rules: Dictionary = state.slave_trade
	var level := pow(state.landed_last_year / rules.normal_yearly, rules.price_bends)
	return rules.price * clampf(level, rules.price_range[0], rules.price_range[1])


static func price_in(state: GameState, country: Country) -> float:
	## What a buyer pays for one person, with any duty. Sales between owners follow the same price.
	var law := law_in(state, country)
	return overseas_price(state) * law.get("price", 1.0) + law.get("duty", 0.0)


# --- Whether to buy ---

static func opening(state: GameState, province: Province, people: float) -> Dictionary:
	## The forced work that would earn an owner most here and has room: {job, gain}, or empty.
	## gain: coins a month from one person, after tax, food, clothes and overseers.
	var best := {}
	if province.no_slavery:
		return best
	for job: String in state.jobs:
		if state.jobs[job].get("gang_work", 0.0) < state.slave_trade.suited_above:
			continue
		if WorkMechanic.free_places(state, province, job) < people:
			continue
		var gain := gain_from(state, province, job)
		if gain > best.get("gain", 0.0):
			best = {"job": job, "gain": gain}
	return best


static func gain_from(state: GameState, province: Province, job: String) -> float:
	## Coins a month an owner makes from one person in this work, after tax, food, clothes and overseers.
	var country: Country = state.countries[province.owner]
	var output: float = state.laws.slavery[country.slavery_law].get("output", 1.0)
	var keep: float = MarketMechanic.needs_at(state, province, "enslaved") + state.rules.slavery.overseers_per_person
	return (SlaveryMechanic.earns(state, province, job) * output - keep) * (1.0 - country.tax_on("gentry"))


static func would_buy(state: GameState, buyer: Pop, people: float, openings: Dictionary) -> bool:
	## True when a gentry pop has the money and credit, and work that would repay the price in time.
	var province: Province = state.provinces[buyer.province]
	var country: Country = state.countries[province.owner]
	var rules: Dictionary = state.slave_trade
	if buyer.pop_class != "gentry" or buyer.governs or buyer.revolt != 0 or state.revolts.has(province.id) or buyer.months_behind > 0:
		return false
	var cost := price_in(state, country) * people
	if buyer.savings * buyer.size < cost * rules.paid_at_once:
		return false
	if buyer.debt * buyer.size + cost * (1.0 - rules.paid_at_once) > buyer.usual_income * buyer.size * rules.most_debt_months:
		return false
	if not openings.has(province.id):
		openings[province.id] = opening(state, province, people)
	var work: Dictionary = openings[province.id]
	## Where the trade is banned, owners accept a longer wait in step with the higher price.
	var patience: float = rules.repaid_within_months * law_in(state, country).get("price", 1.0)
	return not work.is_empty() and work.gain * patience >= price_in(state, country)


static func gentry_in(country: Country) -> Array[Pop]:
	var result: Array[Pop] = []
	for province in country.provinces:
		for pop in province.pops:
			if pop.pop_class == "gentry":
				result.append(pop)
	return result


# --- Buying ---

static func _buy(state: GameState, country: Country, openings: Dictionary) -> void:
	## Each willing buyer takes people nobody here has work for, or else a group from overseas.
	var law := law_in(state, country)
	var by_sea: Province = null
	if country.homeland or not state.slave_trade.only_colonies:
		by_sea = ArrivalsMechanic.landing_place(state, country)
	var idle := _without_work(state, country)
	var buyers: Array[Pop] = []
	for pop in gentry_in(country):   ## A larger pop is several families, and each can buy.
		for i in maxi(1, roundi(pop.size / state.rules.pops.normal_size)):
			buyers.append(pop)
	for i in range(buyers.size() - 1, 0, -1):   ## In a new order each month.
		var other := state.rng.randi_range(0, i)
		var held := buyers[i]
		buyers[i] = buyers[other]
		buyers[other] = held
	for buyer in buyers:
		var group: float = state.slave_trade.group
		if not would_buy(state, buyer, group, openings):
			continue
		var bought := false
		for pop in idle:
			var people := minf(pop.size, state.rules.pops.normal_size)
			if pop.owner != buyer.id and pop.province != buyer.province and would_buy(state, buyer, people, openings):
				if people >= pop.size - 0.5:
					idle.erase(pop)
				_change_hands(state, country, Portions.take(state, pop, people), buyer, openings)
				bought = true
				break
		if not bought and by_sea != null and state.rng.randf() < law.get("gets_through", 1.0):
			land(state, country, by_sea, buyer, group, openings)


static func land(state: GameState, country: Country, harbour: Province, buyer: Pop, people: float, openings: Dictionary) -> Pop:
	## A ship brings one group. They go straight to the buyer's estate.
	var home: Province = state.provinces[buyer.province]
	_charge(state, buyer, price_in(state, country) * people)
	var duty: float = law_in(state, country).get("duty", 0.0) * people
	if duty > 0.0:
		country.note_money("Duty on captives", duty)
	openings.erase(home.id)
	return arrive(state, country, harbour, home, people, buyer.id)


static func arrive(state: GameState, country: Country, harbour: Province, home: Province, people: float, owner: int) -> Pop:
	## Those who lived through the crossing. owner: a gentry pop in home, or SlaveryMechanic.STATE.
	var rules: Dictionary = state.slave_trade
	var culture: String = rules.peoples.keys()[state.rng.rand_weighted(PackedFloat32Array(rules.peoples.values()))]
	var share := state.rng.randf_range(rules.crossing_deaths[0], rules.crossing_deaths[1])
	var died := people * share / (1.0 - share)
	state.landed_last_year += people
	var entry: Dictionary = state.cultures[culture]
	var pop := state.add_pop(culture, Genes.vary(state, entry.genes, entry.get("varies", {})), "enslaved", home.id, people)
	pop.owner = owner
	pop.usual_income = MarketMechanic.needs_at(state, home, "enslaved")
	pop.living_standard = pop.usual_income / MarketMechanic.needs_at(state, home, state.classes.enslaved.measured_by)
	pop.expected = state.rules.expectations.plain_life   ## They remember being free.
	pop.job = opening(state, home, people).get("job", "")
	var facts := {"country": country, "enslaved": {culture: true}, "owners": {}, "first": {}, "rank": {}, "law_points": {}}
	pop.consciousness = state.classes.enslaved.awareness
	pop.militancy = minf(UnrestMechanic.total(UnrestMechanic.causes(state, facts, pop)), UnrestMechanic.MOST)
	RecordsMechanic.count_landing(state, home, people, "Enslaved people landed by ship")
	MigrationMechanic.note_movement(state, country.id, "by_force", culture, people)
	MigrationMechanic.note_movement(state, country.id, "died_crossing", culture, died)
	state.log_event(country.id, "A slave ship reached %s. %d %s people died on the crossing. %d survived and are held %s in %s." % [
		harbour.name, roundi(died), entry.name, roundi(people), "by the state" if owner == SlaveryMechanic.STATE else "on an estate", home.name])
	return pop


static func _charge(state: GameState, buyer: Pop, cost: float) -> void:
	## Part is paid at once and the rest is owed. Both are kept for each person of the buyer.
	var now: float = cost * state.slave_trade.paid_at_once
	buyer.savings = maxf(0.0, buyer.savings - now / buyer.size)
	buyer.debt += (cost - now) / buyer.size
	buyer.debt_payment = buyer.debt / state.slave_trade.months_to_repay


# --- Sales between owners ---

static func _without_work(state: GameState, country: Country) -> Array[Pop]:
	var result: Array[Pop] = []
	for province in country.provinces:
		if state.revolts.has(province.id):
			continue
		for pop in province.pops:
			if pop.owner > 0 and pop.job == "" and pop.months_here >= state.slave_trade.idle_months:
				result.append(pop)
	return result


static func _change_hands(state: GameState, country: Country, pop: Pop, buyer: Pop, openings: Dictionary, most := INF) -> void:
	## most: the highest price the buyer can be asked for the whole group.
	var from: Province = state.provinces[pop.province]
	var to: Province = state.provinces[buyer.province]
	var cost := minf(price_in(state, country) * pop.size, most)
	for seller in from.pops:
		if seller.id == pop.owner:
			var owed := minf(seller.debt, cost / seller.size)   ## The lenders are paid first.
			seller.debt -= owed
			seller.savings += cost / seller.size - owed
	if most < INF:
		buyer.savings -= cost / buyer.size
	else:
		_charge(state, buyer, cost)
	pop.owner = buyer.id
	pop.freedom_fund = 0.0
	if from != to:
		MigrationMechanic.move(state, pop, from, to)
		pop.job = opening(state, to, pop.size).get("job", "")
	openings.erase(from.id)
	openings.erase(to.id)
	state.log_event(country.id, "%d enslaved %s people were sold from %s to an estate in %s." % [
		roundi(pop.size), state.cultures[pop.culture].name, from.name, to.name])


static func buyer_elsewhere(country: Country, province: Province) -> Pop:
	## Who would take people that have to leave a province: the gentry with the most savings where slavery is allowed.
	var best: Pop = null
	for other in country.provinces:
		if other == province or other.no_slavery:
			continue
		for pop in other.pops:
			if pop.pop_class == "gentry" and not pop.governs and pop.revolt == 0 and (best == null or pop.savings * pop.size > best.savings * best.size):
				best = pop
	return best


static func sell_off(state: GameState, country: Country, province: Province) -> float:
	## Owners sell everyone they hold here to owners elsewhere, for the usual price or whatever the buyer has saved.
	var people := 0.0
	for pop: Pop in province.pops.duplicate():
		if SlaveryMechanic.is_owned(state, pop):
			var buyer := buyer_elsewhere(country, province)
			people += pop.size
			_change_hands(state, country, pop, buyer, {}, buyer.savings * buyer.size)
	return people


# --- Debts ---

static func collect_debts(state: GameState) -> void:
	## Owners repay what they owe from this month's income, and then from savings.
	for country: Country in state.countries.values():
		for pop in gentry_in(country):
			if pop.debt <= 0.0:
				continue
			var due := minf(pop.debt_payment, pop.debt)
			var from_income := minf(due, pop.income * state.slave_trade.most_of_income)
			var from_savings := minf(due - from_income, pop.savings)
			pop.income -= from_income
			pop.savings -= from_savings
			pop.debt -= from_income + from_savings
			if from_income + from_savings < due * 0.99:
				pop.months_behind += 1
			else:
				pop.months_behind = maxi(0, pop.months_behind - 1)
			if pop.debt < 0.001:
				pop.debt = 0.0
				pop.months_behind = 0


static func _sell_up(state: GameState, country: Country, openings: Dictionary) -> void:
	## Lenders sell the people of an owner who has stopped paying. With nobody left to sell, the debt is lost.
	for debtor in gentry_in(country):
		if debtor.months_behind < state.slave_trade.months_behind_before_sale:
			continue
		var held := SlaveryMechanic.people_of(state, debtor)
		for pop in held:
			if debtor.debt <= 0.0:
				break
			var people := minf(pop.size, state.rules.pops.normal_size)   ## One group a month out of a larger pop.
			for buyer in gentry_in(country):
				if buyer != debtor and pop.revolt == 0 and would_buy(state, buyer, people, openings):
					_change_hands(state, country, Portions.take(state, pop, people), buyer, openings)
					break
		if held.is_empty() or debtor.debt <= 0.0:
			if debtor.debt > 0.0:
				state.log_event(country.id, "Gentry in %s could not repay their debts and are ruined." % state.provinces[debtor.province].name)
			debtor.debt = 0.0
			debtor.months_behind = 0
