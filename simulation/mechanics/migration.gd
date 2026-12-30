class_name MigrationMechanic
extends RefCounted
## Part of a pop moves where their class lives better: to the next province, even across a border,
## or by sea from one coast to another. Leaving the country and crossing the sea both make a move less likely.
## The immigration law of the country they go to decides whether they may settle.


static func run(state: GameState) -> void:
	var plan := {}
	look_around(state, plan)
	weigh_coasts(state, plan)
	set_out(state, plan)


static func look_around(state: GameState, plan: Dictionary, first := 0, last := 1 << 30) -> void:
	## Step 1: what every province promises. first and last pick a run of provinces. The plan is shared by all steps.
	var outlook: Dictionary = plan.get_or_add("outlook", {})   ## province -> class -> living standard a newcomer could expect
	var offered: Dictionary = plan.get_or_add("offered", {})
	for province: Province in state.provinces.values().slice(first, last):
		if province.owner == "":
			outlook[province.id] = {}   ## People go there for land and not for wages. See SettlingMechanic.
			continue
		outlook[province.id] = prospects(state, province, WorkMechanic.offer_at(state, offered, province))


static func weigh_coasts(state: GameState, plan: Dictionary) -> void:
	## Step 2: the paid settlement, and the best coast of every country.
	var outlook: Dictionary = plan.outlook
	for country: Country in state.countries.values():
		var bonus := _bonus(state, country, country.settlement_province)
		if bonus > 0.0:
			for pop_class: String in outlook[country.settlement_province]:
				outlook[country.settlement_province][pop_class] += bonus
	var best_coasts := {}   ## country -> class -> its most attractive coastal province
	var living_here := {}   ## country -> the peoples already there
	for country: Country in state.countries.values():
		best_coasts[country.id] = _best_coasts(state, country, outlook)
		living_here[country.id] = peoples_in(country)
	plan.best_coasts = best_coasts
	plan.living_here = living_here


static func set_out(state: GameState, plan: Dictionary, first := 0, last := 1 << 30) -> void:
	## Step 3: people compare and move.
	var outlook: Dictionary = plan.outlook
	var best_coasts: Dictionary = plan.best_coasts
	var living_here: Dictionary = plan.living_here
	var let_in: Dictionary = plan.get_or_add("let_in", {})   ## country -> people -> whether it may settle, asked once a month
	var rules: Dictionary = state.rules.migration
	for province: Province in state.provinces.values().slice(first, last):
		if province.owner == "":
			continue   ## People without a state stay on their own land.
		if state.revolts.has(province.id):
			continue   ## Nobody travels through a rising.
		var country: Country = state.countries[province.owner]
		var bonus := _bonus(state, country, province.id)
		var by_sea := Routes.is_coast(state, province.id)
		var crossing := {}   ## Coast -> _ease_of_crossing
		var most := {}   ## Class -> the best living standard anywhere within reach, before law and distance.
		for pop: Pop in province.pops.duplicate():
			if SlaveryMechanic.is_owned(state, pop):
				continue   ## Enslaved people cannot choose to move. They go where their owner goes.
			if ResettleMechanic.is_held(state, pop):
				continue   ## The state sent them here.
			if WardshipMechanic.is_ward(state, pop):
				continue   ## They are bound to the place where they serve.
			if pop.pop_class == TribeMechanic.CLASS:
				continue   ## They follow the game and not wages. See TribeMechanic.
			if pop.governs:
				continue   ## A governor stays at the seat.
			var here: float = pop.living_standard + bonus - FaithMechanic.push(state, country, pop) - (1.0 - pop.food) * state.food_rules.growth.leave_when_hungry
			if not most.has(pop.pop_class):
				most[pop.pop_class] = _best_in_reach(province, pop.pop_class, outlook, best_coasts, by_sea)
			if most[pop.pop_class] - here <= 0.0:
				continue   ## Nowhere is better.
			var best := ""
			var best_gap := 0.0
			for neighbour in province.neighbours:
				var gap: float = outlook[neighbour].get(pop.pop_class, 0.0) - here
				if gap > best_gap:   ## Only now is it worth asking whether the law lets it in.
					gap *= ease_of_entry(state, pop, province.owner, state.provinces[neighbour].owner, living_here, let_in) * _keeps_property(state, pop, neighbour) * FoodMechanic.draws(state, state.provinces[neighbour]) * HealthMechanic.draws(state, state.provinces[neighbour])
					if gap > best_gap:
						best_gap = gap
						best = neighbour
			if by_sea:
				for other: String in best_coasts:
					var there: String = best_coasts[other].get(pop.pop_class, "")
					if there == "" or there == province.id:
						continue
					var gap: float = outlook[there][pop.pop_class] - here
					if gap > best_gap:
						if not crossing.has(there):
							crossing[there] = _ease_of_crossing(state, province.id, there)
						gap *= crossing[there] * FoodMechanic.draws(state, state.provinces[there]) * HealthMechanic.draws(state, state.provinces[there])
						if gap > best_gap:
							gap *= ease_of_entry(state, pop, province.owner, other, living_here, let_in) * _keeps_property(state, pop, there)
							if gap > best_gap:
								best_gap = gap
								best = there
			if best == "":
				continue
			var chance: float = min(rules.max_chance_yearly, rules.chance_yearly * best_gap) / 12.0 * country.effect("move") * ExpectationMechanic.keenness(state, pop)
			if pop.pop_class == "farmers":
				chance *= country.effect("farmers_move")
			var people := Portions.how_many(state, pop, chance)
			if people > 0.0:
				_settle(state, Portions.take(state, pop, people, true), province, state.provinces[best])


static func _best_in_reach(province: Province, pop_class: String, outlook: Dictionary, best_coasts: Dictionary, by_sea: bool) -> float:
	var most := 0.0
	for neighbour in province.neighbours:
		most = maxf(most, outlook[neighbour].get(pop_class, 0.0))
	if by_sea:
		for other: String in best_coasts:
			var there: String = best_coasts[other].get(pop_class, "")
			if there != "":
				most = maxf(most, outlook[there][pop_class])
	return most


static func _frontier(state: GameState, province: Province) -> Dictionary:
	## Land without a state takes in working people while it can feed more of them.
	var people := province.population()
	var feeds := SubsistenceMechanic.feeds(state, province)
	if feeds < people + state.rules.pops.normal_size:
		return {}
	var result := {}
	for pop_class: String in state.classes:
		if state.class_works(pop_class):
			result[pop_class] = state.rules.stateless.appeal * (1.0 - people / feeds)   ## Empty land draws settlers.
	return result


static func _best_coasts(state: GameState, country: Country, outlook: Dictionary) -> Dictionary:
	var best := {}
	var most := {}
	for province in country.provinces:
		if not Routes.is_coast(state, province.id):
			continue
		for pop_class: String in outlook[province.id]:
			var living: float = outlook[province.id][pop_class]
			if living > most.get(pop_class, 0.0):
				most[pop_class] = living
				best[pop_class] = province.id
	return best


static func _ease_of_crossing(state: GameState, from: String, to: String) -> float:
	var rules: Dictionary = state.rules.migration
	return rules.by_sea * pow(0.5, Routes.at_sea(state, from, to) / rules.distance_halves)


# --- Who may settle ---

static func peoples_in(country: Country) -> Dictionary:
	var peoples := {}
	for province in country.provinces:
		for pop in province.pops:
			peoples[pop.culture] = true
	return peoples


static func is_kindred(state: GameState, country: Country, culture: String, within: float) -> bool:
	## Close enough to the first people. A country that puts nobody first has no kin.
	if country.first_people == "":
		return false
	return Ancestry.distance(state, Ancestry.of_culture(state, culture), Ancestry.of_culture(state, country.first_people)) <= within


static func may_settle(state: GameState, country: Country, culture: String, peoples: Dictionary) -> bool:
	if not ClientTypeMechanic.lets_in(state, country, culture):
		return false
	if not StandingMechanic.entry(state, country.id, culture).enters:
		return false
	var law: Dictionary = state.laws.immigration[country.immigration_law]
	match law.welcomes:
		"nobody":
			return false
		"kindred":
			return peoples.has(culture) or is_kindred(state, country, culture, law.kindred_within)
	return true


static func ease_of_entry(state: GameState, pop: Pop, from: String, to: String, living_here: Dictionary, let_in := {}) -> float:
	## 1 within a country, 0 where the pop may not settle. let_in keeps the answers for a whole month.
	if from == to:
		return 1.0
	var rules: Dictionary = state.rules.migration
	if to == "":
		return rules.across_border
	var country: Country = state.countries[to]
	var answers: Dictionary = let_in.get_or_add(to, {})
	if not living_here.has(to):   ## A nation born since the month began.
		living_here[to] = peoples_in(country)
	if not answers.has(pop.culture):
		answers[pop.culture] = may_settle(state, country, pop.culture, living_here[to])
	if not answers[pop.culture]:
		return 0.0
	if not SlaveryMechanic.is_allowed(state, to) and not SlaveryMechanic.people_of(state, pop).is_empty():
		return 0.0   ## Owners do not take their property where it would be freed.
	return (rules.across_border if living_here[to].has(pop.culture) else rules.for_strangers) * FaithMechanic.welcome(state, country, pop.faith)


static func _keeps_property(state: GameState, pop: Pop, to: String) -> float:
	## 0 where the state forbids slavery in that province and this pop holds people.
	return 0.0 if state.provinces[to].no_slavery and not SlaveryMechanic.people_of(state, pop).is_empty() else 1.0


# --- Moving ---

static func _settle(state: GameState, pop: Pop, from: Province, to: Province) -> void:
	if from.owner != to.owner:
		note_movement(state, from.owner, "left", pop.culture, pop.size)
		note_movement(state, to.owner, "came", pop.culture, pop.size)
	move(state, pop, from, to)
	if to.owner == "":
		SettlingMechanic.settle_beyond(pop, from.owner)


static func note_movement(state: GameState, country: String, side: String, culture: String, people: float) -> void:
	## Counts who came and left, for the interface. See Country.movement.
	if country != "":
		var counts: Dictionary = state.countries[country].movement[side]
		counts[culture] = counts.get(culture, 0.0) + people


static func prospects(state: GameState, province: Province, offer: Dictionary) -> Dictionary:
	## Class -> the living standard a newcomer of that class could expect here. offer is from WorkMechanic.offer_at.
	var living := {}
	var people := {}
	var jobless := {}
	for pop in province.pops:
		living[pop.pop_class] = living.get(pop.pop_class, 0.0) + pop.living_standard * pop.size
		people[pop.pop_class] = people.get(pop.pop_class, 0.0) + pop.size
		if PopulationMechanic.is_jobless(state, pop):
			jobless[pop.pop_class] = true
	var country: Country = state.countries[province.owner]
	var newcomer: float = state.rules.pops.normal_size
	var best_open_pay := {}
	var free := TreatyMechanic.open_to_newcomers(state, province, WorkMechanic.free_here(state, province, offer))
	free = CharterMechanic.open_to(state, CharterMechanic.bars(state, province), "", free)   ## Newcomers are taken for strangers to any charter.
	var pay := {}   ## See WorkMechanic.pay_here.
	for job: String in offer.supplied:
		var pop_class: String = offer.supplied[job]
		if not jobless.has(pop_class) and WorkMechanic.room_at(free, offer.fields, offer.site[job]) >= newcomer:
			best_open_pay[pop_class] = maxf(best_open_pay.get(pop_class, 0.0), WorkMechanic.pay_here(state, province, offer, pay, job))
	var result := {}
	var paid := {}   ## Classes whose prospects come from pay. The rest are living standards already.
	for pop_class: String in state.classes:
		if best_open_pay.get(pop_class, 0.0) > 0.0:
			paid[pop_class] = true
			result[pop_class] = best_open_pay[pop_class] * (1.0 - country.tax_on(pop_class)) \
				/ WorkMechanic.needs_here(state, province, offer, pop_class)
		else:
			result[pop_class] = living[pop_class] / people[pop_class] if people.has(pop_class) else 0.0
	result[ClergyMechanic.CLASS] = ClergyMechanic.prospect(state, province)
	paid[ClergyMechanic.CLASS] = true
	var market := state.market_at(province)
	if not people.has("merchants") and market.merchant_income <= 0.0:
		# With no merchants in the market, the first ones could carry the cargoes nobody takes now.
		paid.merchants = true
		var trade: float = min(state.rules.merchants.trade_value_per_person, market.missed_trade / newcomer)
		result.merchants = trade * market.missed_profit / maxf(market.missed_trade, 1.0) / WorkMechanic.needs_here(state, province, offer, "merchants")
	if not people.has("merchants") and province.post_income > 0.0:
		paid.merchants = true
		result.merchants = maxf(result.get("merchants", 0.0), province.post_income / newcomer / WorkMechanic.needs_here(state, province, offer, "merchants"))
	for pop_class: String in paid:
		if result[pop_class] > 1.0:
			result[pop_class] = MarketMechanic.living(result[pop_class], MarketMechanic.dearness_of_comforts(state, market, pop_class))
	return result


static func _bonus(state: GameState, country: Country, province: String) -> float:
	if country.settlement_province == province and GovernmentMechanic.settlement_is_funded(state, country):
		return state.rules.migration.settlement_bonus
	return 0.0


static func move(state: GameState, pop: Pop, from: Province, to: Province) -> void:
	## The one place where a civilian pop changes province. Everyone a pop owns moves with it.
	var owned := SlaveryMechanic.people_of(state, pop)
	RecordsMechanic.count_move(state, from, to, pop.size, SlaveryMechanic.is_owned(state, pop))
	var lived_with: Dictionary = state.held.get(from.area, {})
	from.pops.erase(pop)
	pop.province = to.id
	pop.job = ""
	pop.months_here = 0
	pop.veteran = false
	pop.revolt = 0
	to.pops.append(pop)
	if from.area != to.area:
		InstitutionMechanic.bring(state, pop.size, to, lived_with)
	for other in owned:
		move(state, other, from, to)
	if SlaveryMechanic.is_owned(state, pop) and not SlaveryMechanic.is_allowed_in(state, to):
		SlaveryMechanic.set_free(state, pop)
