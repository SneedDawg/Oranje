class_name StateSlaveryMechanic
extends RefCounted
## People the state holds as property, where the law on ownership (slave_owners in laws.json) allows it.
## Their gangs build public works near them first and take no wages. Otherwise they do forced work like any
## other enslaved people. The treasury takes what they earn and pays for their keep.
## Pop.owner of these people is SlaveryMechanic.STATE. Numbers are under "slavery" in rules.json.


static func pops_of(country: Country) -> Array[Pop]:
	var result: Array[Pop] = []
	for province in country.provinces:
		for pop in province.pops:
			if pop.owner == SlaveryMechanic.STATE:
				result.append(pop)
	return result


static func held(country: Country) -> float:
	return DriftMechanic.people_in(pops_of(country))


static func on_works(country: Country) -> float:
	var people := 0.0
	for pop in pops_of(country):
		people += pop.size * pop.crew_share
	return people


static func output(state: GameState, pop: Pop) -> float:
	## Next to the same people held by gentry. Time on public works is lost to the job.
	return state.rules.slavery.state_output * (1.0 - pop.crew_share)


# --- Public works ---

static func send_gangs(state: GameState, country: Country, sites: Array[Province]) -> void:
	## Every site takes the people held in its own province first, and then those next door.
	for province in sites:
		province.public_work.erase("gangs")
		province.public_work.erase("gang_labour")
	if not SlaveryMechanic.may_own(state, country, "state"):
		return
	for next_door: bool in [false, true]:
		for province in sites:
			if province.public_work.kind == "land":   ## Paid for in one sum when it began.
				continue
			if not next_door:
				_send(state, province, province)
				continue
			for id in province.neighbours:
				if state.provinces[id].owner == country.id:
					_send(state, state.provinces[id], province)


static func _send(state: GameState, from: Province, site: Province) -> void:
	if from.occupier != "" or site.occupier != "" or state.revolts.has(site.id):
		return
	var project := site.public_work
	for pop in from.pops:
		if pop.owner != SlaveryMechanic.STATE or pop.revolt != 0 or pop.crew_share >= 1.0:
			continue
		var each := gang_labour(state, pop)
		var people := minf(pop.size * (1.0 - pop.crew_share), PublicWorksMechanic.places_left(state, project))
		if people <= 0.0:
			continue
		pop.crew_share += people / pop.size
		project.gangs = project.get("gangs", 0.0) + people
		project.gang_labour = project.get("gang_labour", 0.0) + people * each


static func gang_labour(state: GameState, pop: Pop) -> float:
	## What one of them builds in a month next to a hired worker.
	return UnrestMechanic.effort(state, pop) * SlaveryMechanic.law_at(state, pop).get("output", 1.0) * state.rules.slavery.state_output


# --- Money ---

static func settle(state: GameState, country: Country) -> void:
	## Until now each pop's income is what its work earned. The treasury takes that, and pays for food, clothes
	## and overseers as far as it can.
	var earned := 0.0
	var keep := 0.0
	var overseers := 0.0
	var fed: Array[Pop] = []
	for province in country.provinces:
		var needs := -1.0
		for pop in province.pops:
			if pop.owner != SlaveryMechanic.STATE or pop.revolt != 0:   ## Rebels are settled with those of the gentry.
				continue
			if needs < 0.0:
				needs = MarketMechanic.needs_at(state, province, pop.pop_class)
			earned += pop.income * pop.size
			keep += needs * pop.size
			overseers += state.rules.slavery.overseers_per_person * pop.size
			pop.income = needs
			fed.append(pop)
	if fed.is_empty():
		return
	country.note_money("Work of enslaved people", earned)
	var share := clampf(country.treasury / maxf(keep, 0.001), 0.0, 1.0)
	for pop in fed:
		pop.income *= share
	country.note_money("Keep of enslaved people", -keep * share - minf(overseers, maxf(0.0, country.treasury - keep * share)))


# --- Where they go ---

static func gain_in(state: GameState, province: Province, people: float) -> float:
	## Coins a month the state makes from one more person here, or -INF where there is nothing to do.
	if province.no_slavery or province.occupier != "" or state.revolts.has(province.id):
		return -INF
	var best := -INF
	var law: Dictionary = state.laws.slavery[state.countries[province.owner].slavery_law]
	var share: float = law.get("output", 1.0) * state.rules.slavery.state_output
	var keep: float = MarketMechanic.needs_at(state, province, "enslaved") + state.rules.slavery.overseers_per_person
	for job: String in state.jobs:
		if state.jobs[job].get("gang_work", 0.0) >= state.slave_trade.suited_above and WorkMechanic.free_places(state, province, job) >= people:
			best = maxf(best, SlaveryMechanic.earns(state, province, job) * share - keep)
	if not province.public_work.is_empty() and province.public_work.kind != "land" and PublicWorksMechanic.places_left(state, province.public_work) >= people:
		best = maxf(best, state.public_works.crews.wage * share - keep)
	return best


static func place_for(state: GameState, country: Country, leaving: Province = null) -> Province:
	## Where the state would send people. The capital if no work waits anywhere, or else any province that allows it.
	var best: Province = null
	var most := -INF
	var spare: Province = null
	for province in country.provinces:
		if province == leaving or province.no_slavery or province.occupier != "" or state.revolts.has(province.id):
			continue
		if spare == null or province.id == country.capital:
			spare = province
		var gain := gain_in(state, province, state.slave_trade.group)
		if gain > most:
			most = gain
			best = province
	return best if best != null else spare


static func move_out(state: GameState, country: Country, province: Province) -> float:
	## Sends everyone the state holds in a province to other provinces.
	var people := 0.0
	for pop: Pop in province.pops.duplicate():
		while pop.owner == SlaveryMechanic.STATE and pop.province == province.id:
			var part := Portions.take(state, pop, minf(pop.size, state.rules.pops.normal_size))
			people += part.size
			MigrationMechanic.move(state, part, province, place_for(state, country, province))
	return people


# --- Each month ---

static func run(state: GameState, country: Country) -> void:
	if not SlaveryMechanic.may_own(state, country, "state"):
		return
	_move_idle(state, country)
	_buy(state, country)


static func _move_idle(state: GameState, country: Country) -> void:
	## People without work for some months go where there is some, a group at a time.
	for pop in pops_of(country):
		if pop.job != "" or pop.crew_share > 0.0 or pop.revolt != 0 or pop.unit != 0 or pop.months_here < state.slave_trade.idle_months:
			continue
		var from: Province = state.provinces[pop.province]
		var to := place_for(state, country, from)
		if to == null or state.revolts.has(from.id) or gain_in(state, to, state.slave_trade.group) == -INF:
			continue
		var people := Portions.take(state, pop, minf(pop.size, state.rules.pops.normal_size))
		MigrationMechanic.move(state, people, from, to)
		state.log_event(country.id, "The state moved %d enslaved %s people from %s to work in %s." % [
			roundi(people.size), state.cultures[people.culture].name, from.name, to.name])


static func _buy(state: GameState, country: Country) -> void:
	## Up to the number wanted: first people whom gentry have no work for, then captives from overseas.
	var missing := country.slaves_wanted - held(country)
	var group: float = state.slave_trade.group
	var idle: Array[Pop] = []
	if missing >= group:
		idle = SlaveTradeMechanic._without_work(state, country)
	var by_sea: Province = null
	if country.slave_trade_law != "banned" and (country.homeland or not state.slave_trade.only_colonies):
		by_sea = ArrivalsMechanic.landing_place(state, country)
	for i in int(state.rules.slavery.state_buys_monthly):
		var price := SlaveTradeMechanic.overseas_price(state)
		if missing < group or country.treasury < price * group or idle.is_empty() and by_sea == null:
			return
		var home := place_for(state, country)
		if home == null:
			return
		country.note_money("People bought", -price * group if idle.is_empty() else 0.0)
		if idle.is_empty():
			SlaveTradeMechanic.arrive(state, country, by_sea, home, group, SlaveryMechanic.STATE)
			missing -= group
			continue
		var pop: Pop = idle.pop_back()
		var part := Portions.take(state, pop, minf(pop.size, group))
		var from: Province = state.provinces[part.province]
		country.note_money("People bought", -price * part.size)
		for seller in from.pops:
			if seller.id == part.owner:
				var owed := minf(seller.debt, price * part.size / seller.size)   ## The lenders are paid first.
				seller.debt -= owed
				seller.savings += price * part.size / seller.size - owed
		part.owner = SlaveryMechanic.STATE
		missing -= part.size
		if from != home:
			MigrationMechanic.move(state, part, from, home)


# --- When the law changes ---

static func months_barred(state: GameState, country: Country) -> int:
	## Months until the state may sell people back to the gentry.
	return maxi(0, country.slaves_seized + int(state.rules.slavery.no_resale_years) * 12 - PoliticsMechanic.months(state))


static func note_seizure(state: GameState, country: Country) -> void:
	## The gentry remember people taken without payment.
	if SlaveryMechanic.compensation(state, country.id) <= 0.0:
		return
	country.slaves_seized = PoliticsMechanic.months(state)
	EstateMechanic.remember(state, country.estates.gentry, "People taken without payment", state.rules.slavery.seized_satisfaction)


static func take_all(state: GameState, country: Country) -> void:
	var people := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if pop.owner > 0:
				pop.owner = SlaveryMechanic.STATE
				people += pop.size
	country.slaves_wanted = roundi(held(country))
	if people > 0.0:
		state.log_event(country.id, "The state now owns the %d people the gentry held." % roundi(people))


static func sell_all(state: GameState, country: Country) -> void:
	## To gentry in the same province, or else the richest elsewhere, for the usual price or whatever they have saved.
	var price := SlaveTradeMechanic.overseas_price(state)
	var sold := 0.0
	var paid := 0.0
	country.slaves_wanted = 0
	for province: Province in country.provinces.duplicate():
		if state.revolts.has(province.id):   ## Afterwards the nearest heir takes them. See SlaveryMechanic.run.
			continue
		for pop: Pop in province.pops.duplicate():
			while pop.owner == SlaveryMechanic.STATE and pop.province == province.id:
				var buyer: Pop = null
				for other in province.pops:
					if other.pop_class == "gentry" and not other.governs and other.revolt == 0 and (buyer == null or other.savings * other.size > buyer.savings * buyer.size):
						buyer = other
				if buyer == null:
					buyer = SlaveTradeMechanic.buyer_elsewhere(country, province)
				if buyer == null:
					break
				var part := Portions.take(state, pop, minf(pop.size, state.rules.pops.normal_size))
				var cost := minf(price * part.size, buyer.savings * buyer.size)
				buyer.savings -= cost / buyer.size
				paid += cost
				sold += part.size
				part.owner = buyer.id
				if buyer.province != province.id:
					MigrationMechanic.move(state, part, province, state.provinces[buyer.province])
	if sold > 0.0:
		country.note_money("People sold", paid)
		state.log_event(country.id, "The state sold %d people to the gentry for %d coins." % [roundi(sold), roundi(paid)])
