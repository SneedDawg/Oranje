class_name SlaveryMechanic
extends RefCounted
## Some peoples are held as property by gentry or by the state (see StateSlaveryMechanic). Every other enslaved pop has one owner, a gentry pop in the same
## province, and never moves unless its owner does. The owner decides its work, keeps what the work earns,
## and has to feed and clothe it. Buying and selling is in SlaveTradeMechanic. See "slavery" in laws.json and "owned" in classes.json.

const STATE := -1   ## Pop.owner of people the state holds.


static func is_owned(state: GameState, pop: Pop) -> bool:
	return state.classes[pop.pop_class].get("owned", false)


static func is_allowed(state: GameState, country: String) -> bool:
	## Land without a state has no owners.
	return country != "" and state.laws.slavery[state.countries[country].slavery_law].allowed


static func may_own(state: GameState, country: Country, who: String) -> bool:
	## who: gentry or state.
	return is_allowed(state, country.id) and state.laws.slave_owners[country.slave_owners_law].owners.has(who)


static func is_allowed_in(state: GameState, province: Province) -> bool:
	## A state that allows slavery can still forbid it in single provinces.
	return not province.no_slavery and is_allowed(state, province.owner)


static func pull(state: GameState, province: Province) -> float:
	## 0 to 1, how much gentry would like to work this land with enslaved people. Fields for cash crops pull most.
	var worth := 0.0
	for job: String in state.jobs:
		if state.jobs[job].get("gang_work", 0.0) >= state.slave_trade.suited_above and (province.slots.get(job, 0) > 0 or FarmMechanic.grows(province, job)):
			worth = maxf(worth, SlaveTradeMechanic.gain_from(state, province, job))
	return clampf(worth / state.rules.slavery.ban_full_gain, 0.0, 1.0)


static func ban_anger(state: GameState, province: Province) -> float:
	## Points of militancy a ban here gives the gentry of this province.
	return lerpf(state.rules.slavery.ban_anger[0], state.rules.slavery.ban_anger[1], pull(state, province))


static func anger_over_bans(state: GameState, province: Province) -> float:
	## Gentry mind a ban where they live, and one next door a little, because that is where they would settle next.
	if not is_allowed(state, province.owner) or not may_own(state, state.countries[province.owner], "gentry"):
		return 0.0
	if province.no_slavery:
		return ban_anger(state, province)
	var most := 0.0
	for id in province.neighbours:
		var other: Province = state.provinces[id]
		if other.no_slavery and other.owner == province.owner:
			most = maxf(most, ban_anger(state, other))
	return most * state.rules.slavery.ban_next_door


static func ban_cost(state: GameState, province: Province) -> float:
	## Satisfaction the gentry of the whole country lose over a ban in this province.
	return lerpf(state.rules.slavery.ban_satisfaction[0], state.rules.slavery.ban_satisfaction[1], pull(state, province))


static func ban_points(state: GameState, country: Country) -> float:
	## What all bans together take from the satisfaction of the gentry. 0 or below.
	if not may_own(state, country, "gentry"):
		return 0.0
	var points := 0.0
	for province in country.provinces:
		if province.no_slavery:
			points += ban_cost(state, province)
	return -minf(points, state.rules.slavery.ban_satisfaction_most)


static func law_at(state: GameState, pop: Pop) -> Dictionary:
	## The slavery law where this pop lives. Empty on land without a state.
	var country: String = state.provinces[pop.province].owner
	return state.laws.slavery[state.countries[country].slavery_law] if country != "" else {}


static func people_of(state: GameState, owner: Pop) -> Array[Pop]:
	if owner.pop_class != "gentry":
		return []
	return state.provinces[owner.province].pops.filter(func(pop: Pop) -> bool: return pop.owner == owner.id)


static func run(state: GameState) -> void:
	## Frees people where the law does not allow slavery. Where an owner has died out, an heir takes over.
	for province: Province in state.provinces.values():
		var by_gentry := true
		var by_state := false
		if province.owner != "":
			by_gentry = may_own(state, state.countries[province.owner], "gentry")
			by_state = may_own(state, state.countries[province.owner], "state")
		var owners := {STATE: true} if by_state else {}
		for pop in province.pops:
			if pop.pop_class == "gentry":
				owners[pop.id] = true
		for pop: Pop in province.pops.duplicate():
			if not is_owned(state, pop):
				continue
			if not is_allowed_in(state, province):
				set_free(state, pop)
			elif by_state and not by_gentry and pop.owner != STATE:   ## Newly conquered land, for one.
				pop.owner = STATE
			elif not owners.has(pop.owner) and pop.revolt == 0:
				_find_heir(state, province, pop)
			else:
				_buy_freedom(state, province, pop)
		_free_children_grow_up(state, province)


static func set_free(state: GameState, pop: Pop) -> void:
	pop.owner = 0
	pop.pop_class = "farmers"
	pop.job = ""
	pop.freedom_fund = 0.0


static func free_everyone(state: GameState, country: String) -> void:
	var people := 0.0
	for province in state.provinces_of(country):
		for pop in province.pops:
			if is_owned(state, pop):
				people += pop.size
				set_free(state, pop)
	if people > 0.0:
		var news := "Slavery has ended. %d people are free." % roundi(people)
		state.log_event(country, news, "freedom")
		state.log_abroad(country, news)


static func compensation(state: GameState, country: String) -> float:
	## What it would cost to pay every owner. The state does not pay itself.
	var people := 0.0
	for province in state.provinces_of(country):
		for pop in province.pops:
			if pop.owner > 0:
				people += pop.size
	return people * state.rules.slavery.compensation_per_person


static func compensate(state: GameState, country: String) -> void:
	## Pays every owner. The people who were owned get nothing.
	state.countries[country].note_money("Paid to owners", -compensation(state, country))
	for province in state.provinces_of(country):
		for pop in province.pops:
			for held in people_of(state, pop):
				pop.savings += held.size * state.rules.slavery.compensation_per_person / pop.size


static func _buy_freedom(state: GameState, province: Province, pop: Pop) -> void:
	## Where the law lets people sell what they grow on their own plots, they save it and buy themselves free
	## a few at a time. The price goes to the owner.
	var own_earnings: float = law_at(state, pop).get("own_earnings", 0.0)
	if own_earnings <= 0.0 or pop.revolt != 0:
		return
	var rules: Dictionary = state.rules.slavery
	pop.freedom_fund += own_earnings * (0.5 + pop.consciousness / UnrestMechanic.MOST)
	var people := minf(rules.freedom_group, pop.size)
	people *= floorf(pop.freedom_fund * pop.size / (people * rules.price_of_freedom))
	if people <= 0.0:
		return
	people = minf(people, pop.size)
	var price: float = people * rules.price_of_freedom
	pop.freedom_fund -= price / pop.size
	redeem(state, province, pop, people)


static func redeem(state: GameState, province: Province, pop: Pop, people: float) -> void:
	## Frees some or all of a pop. The owner gets the price, which the caller has already taken from whoever pays it.
	people = minf(people, pop.size)
	if pop.owner == STATE:
		state.countries[province.owner].note_money("Freedom bought", people * state.rules.slavery.price_of_freedom)
	for other in province.pops:
		if other.id == pop.owner:
			other.savings += people * state.rules.slavery.price_of_freedom / other.size
	var freed := pop
	if people < pop.size:
		freed = state.add_pop(pop.culture, pop.genes, pop.pop_class, province.id, 0.0)
		pop.split_off(people, freed)
	set_free(state, freed)


static func _free_children_grow_up(state: GameState, province: Province) -> void:
	for culture: String in province.born_free.keys():
		if province.born_free[culture] >= state.rules.slavery.freedom_group:
			var faith := FaithMechanic.local_faith(state, province, culture)
			var pop := state.add_pop(culture, Genes.vary(state, state.cultures[culture].genes, state.cultures[culture].get("varies", {})), "farmers", province.id, province.born_free[culture])
			RecordsMechanic.note_change(state, province.owner, "Births", pop.size)
			pop.faith = faith
			pop.living_standard = 0.8
			pop.expected = ExpectationMechanic.from_living(state, pop.living_standard)
			province.born_free.erase(culture)


static func pass_on(state: GameState, from: Pop, to: Pop) -> void:
	for pop in people_of(state, from):
		pop.owner = to.id


static func divide(state: GameState, from: Pop, to: Pop, share: float) -> void:
	## When part of a gentry pop goes its own way, it takes its share of the property.
	for pop in people_of(state, from):
		var people := Portions.how_many(state, pop, share)
		if people > 0.0:
			Portions.take(state, pop, people).owner = to.id


static func _find_heir(state: GameState, province: Province, pop: Pop) -> void:
	## The gentry pop with the fewest people for its size, here if there is one and otherwise elsewhere in the country.
	var places: Array[Province] = [province]
	if not province.has_class("gentry"):
		places = state.provinces_of(province.owner).filter(func(place: Province) -> bool: return not place.no_slavery)
	var heir: Pop = null
	var fewest := INF
	for place in places:
		for other in place.pops:
			if other.pop_class == "gentry":
				var held := DriftMechanic.people_in(people_of(state, other)) / other.size
				if held < fewest:
					fewest = held
					heir = other
	if heir == null:
		set_free(state, pop)
		state.log_event(province.owner, "No owner is left to claim %d people in %s. They are free." % [roundi(pop.size), province.name])
		return
	pop.owner = heir.id
	if heir.province != province.id:
		MigrationMechanic.move(state, pop, province, state.provinces[heir.province])


# --- Work and money ---

static func best_job(state: GameState, province: Province, pop: Pop, people: float, free_places: Dictionary) -> String:
	## For this many of a pop. Owners send people wherever the work earns most, if gang work can do it at all.
	var best := pop.job
	var most := 0.0
	var crops := WorkMechanic.fields(state)
	if best != "":
		most = earns(state, province, best) * (1.0 + state.rules.work.switch_if_pay_better_by)
	for job: String in state.jobs:
		if job != pop.job and state.jobs[job].get("gang_work", 0.0) > 0.0 and _has_room(state, free_places, crops, pop, people, job):
			var earned := earns(state, province, job)
			if earned > most:
				most = earned
				best = job
	return best


static func _has_room(state: GameState, free: Dictionary, crops: Dictionary, pop: Pop, people: float, job: String) -> bool:
	## Whoever is in the fields already can sow something else there.
	var room: float = free[WorkMechanic.site(state, job)]
	if crops.has(job):
		room = minf(room, free[WorkMechanic.FIELDS] + (people if crops.has(pop.job) else 0.0))
	return room >= 0.5 * people


static func earns(state: GameState, province: Province, job: String) -> float:
	var entry: Dictionary = state.jobs[job]
	if not WorkMechanic.is_open(state, state.countries[province.owner], entry) or not WorkMechanic.suits(entry, province):
		return 0.0
	return WorkMechanic.made_by(state.countries[province.owner], entry) * (province.fertility * WaysMechanic.soil(state, province) * EstateBuildingMechanic.milled(state, province) if entry.makes == "grain" else 1.0) * MarketMechanic.price_for_makers(state, province, entry.makes) * entry.gang_work * (MineMechanic.workers_keep(state, province, job) if entry.building == "mine" else 1.0)


static func settle_estates(state: GameState, country: Country) -> void:
	## Until now each enslaved pop's income is what its work earned. The owner takes that and pays for its keep.
	## When a crop fails to cover the keep, the owner pays from other income and savings, as far as they go.
	for province in state.provinces_of(country.id):
		var held := {}   ## Owner id -> enslaved pops
		for pop in province.pops:
			if is_owned(state, pop) and pop.revolt != 0:
				pop.income = MarketMechanic.cost_at(state, province, state.classes[pop.pop_class].needs.food)   ## They eat what they seize.
			elif is_owned(state, pop) and pop.owner != STATE:
				held.get_or_add(pop.owner, []).append(pop)
		if held.is_empty():
			continue
		for owner in province.pops:
			if not held.has(owner.id):
				continue
			var earned := 0.0
			var keep := 0.0
			var overseers := 0.0
			for pop: Pop in held[owner.id]:
				earned += pop.income * pop.size
				keep += MarketMechanic.needs_at(state, province, pop.pop_class) * pop.size
				overseers += state.rules.slavery.overseers_per_person * pop.size
			var purse := (owner.income + owner.savings) * owner.size + earned
			var share := clampf(purse / maxf(keep, 0.001), 0.0, 1.0)
			for pop: Pop in held[owner.id]:
				pop.income = MarketMechanic.needs_at(state, province, pop.pop_class) * share
			owner.income += (earned - keep * share - overseers) / owner.size
			if owner.income < 0.0:
				owner.savings = maxf(0.0, owner.savings + owner.income)
				owner.income = 0.0
