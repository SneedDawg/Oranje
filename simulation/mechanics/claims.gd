class_name ClaimMechanic
extends RefCounted
## Nations claim land without a state, with settlers or soldiers. The people who live there decide how to take it.
## GameState.claims holds one claim for each nation at most:
## country id -> {province, terms, how, progress, gifts, orders, needed, idle, waiting}. The rules are in data/claims.json.
## Gifts and the price of land are jewelry: see ClaimGiftMechanic.


static func run(state: GameState) -> void:
	for id: String in state.claims.keys():
		if state.claims.has(id):   ## A rival may have finished first and ended this one.
			_advance(state, state.countries[id], state.claims[id])


# --- Whether a nation can claim ---

static func problem(state: GameState, country: Country, province: Province) -> String:
	## Why this nation cannot claim this province, or "".
	if province.owner != "":
		return "%s already belongs to %s." % [province.name, state.countries[province.owner].name]
	if state.claims.has(country.id):
		return "You can only work on one claim at a time. You are claiming %s." % state.provinces[state.claims[country.id].province].name
	var wait: int = int(province.refusals.get(country.id, -100000) + state.claims_rules.refused_years * 12) - PoliticsMechanic.months(state)
	if wait > 0:
		return "They refused you. They will not hear you again for %d months." % wait
	if not is_near(state, country, province):
		return "It must border your land, or be a coast your ships can reach."
	var control := expected_control(state, province, seats_of(state, country))
	if control < state.claims_rules.control_needed:
		return "You could hold only %d%% of it. A claim needs %d%%. A road or a nearer governor would help." % [roundi(control * 100.0), roundi(state.claims_rules.control_needed * 100.0)]
	return ""


static func is_near(state: GameState, country: Country, province: Province) -> bool:
	var provinces := state.provinces
	for neighbour in province.neighbours:
		if provinces[neighbour].owner == country.id:
			return true
	var grp := state.sea_group_of(province.id)
	if grp >= 0:
		for own in country.provinces:
			if state.sea_group_of(own.id) == grp:
				return true
	return false


static func seats_of(state: GameState, country: Country) -> Array[Dictionary]:
	## The capital and governors, with the days from each to the rest of the country. Work this out once for many provinces.
	var seats: Array[Dictionary] = []
	var sea := state.sea
	for seat in country.provinces:
		var strength := ControlMechanic.strength_of(state, country, seat)
		if strength > 0.0:
			var days := Travel.days_from(state, seat)
			var coasts: Array[String] = []
			for own: String in days:
				if sea.has(own):
					coasts.append(own)
			seats.append({"country": country.id, "strength": strength, "days": days, "coasts": coasts})
	return seats


static func expected_control(state: GameState, province: Province, seats: Array[Dictionary]) -> float:
	## The control a nation would come to have if the province were its own.
	var best: float = state.public_works.control.lowest
	var pid := province.id
	var coast := state.sea.has(pid)
	var to_tile := ""
	var to_tp := 0.0
	var to_load := 0.0
	var sea_to: Dictionary = {}
	if coast:
		to_tile = state.ports[pid]
		to_tp = float(state.sea_tiles[to_tile].coasts[pid])
		to_load = float(state.public_works.harbours[province.harbour].loading_days)
		sea_to = state.sea[pid]
	var provinces := state.provinces
	var ports := state.ports
	var sea_tiles := state.sea_tiles
	var sea_far := state.sea_far
	var harbours: Array = state.public_works.harbours
	for seat in seats:
		var seat_days: Dictionary = seat.days
		var days := INF
		for n in province.neighbours:
			if seat_days.has(n):
				days = minf(days, seat_days[n] + Travel.step_days(state, n, pid))
		if coast:
			var cid: String = seat.country
			var ship_speed := Routes.ship_speed(state, cid)
			var to_slow := PresenceMechanic.slowness(state, cid, to_tile)
			var to_weighted := to_tp * to_slow
			var coasts: Array = seat.get("coasts", seat_days.keys())
			for own: String in coasts:
				var dist_sea: Variant = sea_to.get(own)
				if dist_sea == null or dist_sea == INF:
					continue
				var from_tile: String = ports[own]
				var from_tp: float = float(sea_tiles[from_tile].coasts[own])
				var from_slow := PresenceMechanic.slowness(state, cid, from_tile)
				var easiest: Dictionary = PresenceMechanic._easiest_ways(state, cid, from_tile)
				var units: float = from_tp * from_slow + to_weighted + easiest.get(to_tile, INF)
				var by_tiles: float = from_tp + sea_far[from_tile].get(to_tile, INF) + to_tp
				var sail: float = units * minf(1.0, float(dist_sea) / maxf(by_tiles, 1.0)) / ship_speed
				var from_load: float = float(harbours[provinces[own].harbour].loading_days)
				days = minf(days, seat_days[own] + maxf(1.0, sail) + (from_load + to_load) * 0.5)
		if days < INF:
			best = maxf(best, seat.strength - ControlMechanic.loss(state, state.countries[seat.country], days))
	return best


# --- The people who live there ---

static func inhabitants(province: Province) -> Array[Pop]:
	return province.pops.filter(func(pop: Pop) -> bool: return pop.settles == "")


static func people_needed(state: GameState, province: Province, how: String) -> float:
	return maxf(50.0, RevoltMechanic.people_in(inhabitants(province)) * state.claims_rules.how[how].people_per_inhabitant)


static func people_present(state: GameState, country: String, claim: Dictionary) -> float:
	var people := 0.0
	if claim.how == "settlers":
		for pop: Pop in state.provinces[claim.province].pops:
			if pop.settles == country:
				people += pop.size
	else:
		for unit in soldiers_at(state, country, claim.province):
			people += unit.pop.size
	return people


static func soldiers_at(state: GameState, country: String, province: String) -> Array[ArmyUnit]:
	return state.units_in(province).filter(func(unit: ArmyUnit) -> bool:
		return unit.country == country and not unit.at_sea and unit.mustering == 0 and ArmyMechanic.holds_land(state, unit))


static func welcome_context(state: GameState, country: Country) -> Dictionary:
	## Country-wide pop summary used by welcome_reasons, computed once across many candidate provinces.
	var ours := {}
	var enslaved := {}
	var our_people := 0.0
	var our_living := 0.0
	for own in country.provinces:
		for pop in own.pops:
			if SlaveryMechanic.is_owned(state, pop):
				enslaved[pop.culture] = true
			else:
				ours[pop.culture] = true
				our_people += pop.size
				our_living += pop.living_standard * pop.size
	var rules: Dictionary = state.claims_rules.welcome
	var broken := {}
	var now := PoliticsMechanic.months(state)
	for place: String in country.broken_treaties:
		if now - country.broken_treaties[place] < rules.broken_treaty_years * 12:
			broken[place] = true
	return {"ours": ours, "enslaved": enslaved, "our_avg": our_living / maxf(our_people, 1.0), "broken": broken}


static func welcome_reasons(state: GameState, country: Country, province: Province, terms: String, how: String, gifts := 0, ctx := {}) -> Dictionary:
	## Reason -> points. The interface shows the same list.
	var rules: Dictionary = state.claims_rules.welcome
	var reasons := {"First contact": float(rules.start), state.claims_rules.terms[terms].name: float(state.claims_rules.terms[terms].welcome)}
	if ctx.is_empty():
		ctx = welcome_context(state, country)
	var ours: Dictionary = ctx.ours
	var enslaved: Dictionary = ctx.enslaved
	var people := 0.0
	var living := 0.0
	var kin := 0.0
	var held := 0.0
	for pop in province.pops:
		if pop.settles != "":
			continue
		people += pop.size
		living += pop.living_standard * pop.size
		if ours.has(pop.culture) or MigrationMechanic.is_kindred(state, country, pop.culture, rules.kin_within):
			kin += pop.size
		if enslaved.has(pop.culture):
			held += pop.size
	var inhabitants_total := maxf(people, 1.0)
	if kin > 0.0:
		reasons["Their people already live in your nation"] = rules.kin * kin / inhabitants_total
	var amended: float = rules.amends if province.amends.has(country.id) else 1.0
	var squatters: float = SettlingMechanic.settlers_from(province, country.id) / inhabitants_total
	if squatters > 0.0:
		reasons["Families from your nation already live there"] = rules.squatters * squatters
		reasons["They came without asking"] = rules.uninvited * minf(1.0, squatters / rules.uninvited_full_at) * amended
	if ctx.our_avg > living / inhabitants_total + rules.better_by:
		reasons["Your people live better"] = float(rules.better_living)
	if gifts > 0:
		reasons["Gifts"] = float(rules.gift * gifts)
	var units := soldiers_at(state, country.id, province.id)
	if how == "soldiers" or not units.is_empty():
		reasons["Your soldiers are there"] = float(rules.soldiers)
	if units.any(func(unit: ArmyUnit) -> bool: return unit.foraging):
		reasons["Your soldiers take their food"] = float(rules.foraging)
	if country.caste_law == "castes" or country.caste_law == "exclusion":
		reasons["%s law" % state.laws.castes[country.caste_law].name] = float(rules[country.caste_law])
	if held > 0.0:
		reasons["Their kin are enslaved in your nation"] = rules.enslaved * held / inhabitants_total
	if not ctx.broken.is_empty() and _broke_a_treaty_near_set(state, ctx.broken, province):
		reasons["You broke a treaty near here"] = float(rules.broken_treaty) * amended
	if BarterMechanic.partner(state, province) == country.id:
		reasons["They trade with you"] = float(state.market_rules.barter.welcome)
	reasons.merge(SettlingMechanic.welcome(state, country, province))
	return reasons


static func welcome(reasons: Dictionary) -> float:
	var sum := 0.0
	for reason: String in reasons:
		sum += reasons[reason]
	return clampf(sum, 0.0, 100.0)


static func answer(state: GameState, points: float) -> String:
	## willing, protest or refuse.
	if points >= state.claims_rules.answers.willing_from:
		return "willing"
	return "protest" if points >= state.claims_rules.answers.protest_from else "refuse"


static func _broke_a_treaty_near(state: GameState, country: Country, province: Province) -> bool:
	var rules: Dictionary = state.claims_rules.welcome
	var broken := {}
	for place: String in country.broken_treaties:
		if PoliticsMechanic.months(state) - country.broken_treaties[place] < rules.broken_treaty_years * 12:
			broken[place] = true
	return _broke_a_treaty_near_set(state, broken, province)


static func _broke_a_treaty_near_set(state: GameState, broken: Dictionary, province: Province) -> bool:
	if broken.is_empty():
		return false
	var near := {province.id: true}
	for i in int(state.claims_rules.welcome.broken_treaty_reach):
		for id: String in near.keys():
			for neighbour: String in state.provinces[id].neighbours:
				near[neighbour] = true
	for place: String in broken:
		if near.has(place):
			return true
	return false


# --- Beginning and working on a claim ---

static func willing_settlers(state: GameState, country: Country) -> Array[Pop]:
	## Free farmers and labourers, those who live worst first.
	var pops: Array[Pop] = []
	for province in country.provinces:
		if state.revolts.has(province.id):
			continue
		for pop in province.pops:
			if pop.pop_class in ["farmers", "labourers"] and not SlaveryMechanic.is_owned(state, pop):
				pops.append(pop)
	pops.sort_custom(func(a: Pop, b: Pop) -> bool: return a.living_standard < b.living_standard if a.living_standard != b.living_standard else a.id < b.id)
	return pops


static func settlers_problem(state: GameState, country: Country, province: Province) -> String:
	var rules: Dictionary = state.claims_rules.how.settlers
	if country.treasury < rules.outfit:
		return "You need %d coins to outfit the settlers." % rules.outfit
	var needed := people_needed(state, province, "settlers")
	var most: float = state.population_of(country.id) * rules.most_of_country
	if needed > most:
		return "This takes about %d settlers. Your nation can spare %d." % [ceili(needed), floori(most)]
	if RevoltMechanic.people_in(willing_settlers(state, country)) < needed:
		return "There are not enough free farmers and labourers to send."
	return ""


static func begin(state: GameState, country: Country, province: Province, terms: String, how: String) -> void:
	var needed := people_needed(state, province, how)
	state.claims[country.id] = {"province": province.id, "terms": terms, "how": how, "progress": 0.0, "gifts": 0, "orders": [], "needed": needed, "idle": 0, "waiting": ""}
	if terms == "purchase":
		ClaimGiftMechanic.place_order(state, country, state.claims[country.id], "land")
	if how == "settlers":
		country.note_money("Claims", -state.claims_rules.how.settlers.outfit)
		var sent := 0.0
		for pop in willing_settlers(state, country):
			if sent >= needed:
				break
			var from: Province = state.provinces[pop.province]
			if sent + pop.size > needed + 25.0:   ## Only part of this group is needed.
				var staying := state.add_pop(pop.culture, pop.genes, pop.pop_class, from.id, 0.0)
				pop.split_off(pop.size - (needed - sent), staying)
			sent += pop.size
			MigrationMechanic.move(state, pop, from, province)
			pop.pop_class = "farmers"
			pop.settles = country.id
	if country.id == state.player:
		state.log_event(country.id, "%s has laid claim to %s, with %s." % [country.name, province.name, how])
	else:
		_tell(state, country, province, "%s has laid claim to %s, with %s." % [country.name, province.name, how])


static func _advance(state: GameState, country: Country, claim: Dictionary) -> void:
	var province: Province = state.provinces[claim.province]
	if province.owner != "":
		stop(state, country)
		return
	var rules: Dictionary = state.claims_rules.how[claim.how]
	if claim.how == "soldiers":
		claim.needed = people_needed(state, province, "soldiers")   ## Settlers were counted once, when they left.
	var step: float = minf(1.0, people_present(state, country.id, claim) / claim.needed) / rules.months
	claim.waiting = ""
	if step <= 0.0:
		claim.waiting = "Waiting for soldiers to arrive." if claim.how == "soldiers" else "No settlers are left."
	elif claim.how == "settlers":
		if country.treasury < rules.monthly_cost:
			claim.waiting = "Waiting for %d coins to supply the settlers." % rules.monthly_cost
			step = 0.0
		else:
			country.note_money("Claims", -rules.monthly_cost)
	claim.progress += step
	claim.idle = claim.idle + 1 if step <= 0.0 else 0
	if claim.progress >= 0.9999 and ClaimGiftMechanic.missing(claim, "land") > 0.0:   ## The land is theirs until it is paid for.
		claim.progress = 1.0
		claim.waiting = "Waiting for %d jewelry to pay for the land." % ceili(ClaimGiftMechanic.missing(claim, "land"))
	elif claim.progress >= 0.9999:
		_finish(state, country, province, claim)


# --- The answer ---

static func _finish(state: GameState, country: Country, province: Province, claim: Dictionary) -> void:
	var rules: Dictionary = state.claims_rules.answers
	var points := welcome(welcome_reasons(state, country, province, claim.terms, claim.how, claim.gifts))
	var said := answer(state, points)
	var people := {}
	for pop in inhabitants(province):
		people[pop.culture] = true
	if said == "refuse" and claim.how == "settlers":
		_drive_out(state, country, province)
		return
	var news := "The people of %s have joined %s." % [province.name, country.name]
	if said == "protest":
		news = "%s now belongs to %s, under protest." % [province.name, country.name]
		for pop in inhabitants(province):
			pop.militancy = maxf(pop.militancy, rules.protest_militancy)
	elif said == "refuse":
		var before := RevoltMechanic.people_in(inhabitants(province))
		var fled := _use_force(state, country, province, 1.0 - points / rules.protest_from)
		news = "%s has taken %s by force. %d people died and %d fled." % [country.name, province.name,
			roundi(before - RevoltMechanic.people_in(inhabitants(province)) - fled), roundi(fled)]
	var squatters: float = SettlingMechanic.settlers_from(province, country.id) / maxf(RevoltMechanic.people_in(inhabitants(province)), 1.0)
	for pop in inhabitants(province):
		if pop.came_from == "" and squatters > 0.0:   ## They saw the settlers come first and the flag second.
			UnrestMechanic.stir(pop, state.claims_rules.welcome.uninvited_anger * minf(1.0, squatters / state.claims_rules.welcome.uninvited_full_at))
	SettlingMechanic.forget(province)
	state.give_province(province, country.id)
	bring_food(state, country, province)
	if claim.terms == "treaty":
		TreatyMechanic.sign_treaty(state, province, people)
	if claim.terms == "seizure" or said == "refuse":
		TreatyMechanic.take_land(state, province, people)
	OwnersMechanic.join_nation(state, country, province, claim.terms == "purchase")
	LandMechanic.join_nation(state, province)
	_tell(state, country, province, news)
	for id: String in state.claims.keys():   ## Whoever finishes first gets it. Rival settlers stay on as subjects.
		if state.claims[id].province == province.id:
			if id != country.id:
				DiplomacyMechanic.remember(state, id, country.id, "Beaten to land", -state.diplomacy_rules.standing.beaten_to_land)
				state.log_event(id, "Your claim to %s has failed. %s was there first." % [province.name, country.name], "claim", province.id)
			stop(state, state.countries[id])


static func bring_food(state: GameState, country: Country, province: Province) -> void:
	## They lived off the land until now, so they have their own food until the next harvest.
	var each := 0.0
	for tier: String in MarketMechanic.TIERS:
		each += state.classes.farmers.needs[tier].get("grain", 0.0)
	FoodMechanic.put(province, each * province.population() * (posmod(state.calendar.months_until(int(state.rules.harvest.month)), 12) + state.food_rules.stores.barn_months), true)


static func _use_force(state: GameState, country: Country, province: Province, anger: float) -> float:
	## Returns how many fled.
	var rules: Dictionary = state.claims_rules.answers
	for unit in soldiers_at(state, country.id, province.id):
		unit.pop.size *= 1.0 - rules.force_soldier_deaths
	var refuge: Province = null
	for id in province.neighbours:
		var place: Province = state.provinces[id]
		if place.owner == "" and (refuge == null or _room(state, place) > _room(state, refuge)):
			refuge = place
	var fled := 0.0
	for pop in inhabitants(province):
		pop.size *= 1.0 - rules.force_deaths
		pop.militancy = maxf(pop.militancy, rules.force_militancy)
		var leaving: float = pop.size * rules.most_flee * anger
		if refuge != null and leaving >= 1.0:
			var twin := state.add_pop(pop.culture, pop.genes, pop.pop_class, province.id, 0.0)
			pop.split_off(leaving, twin)
			MigrationMechanic.move(state, twin, province, refuge)
			fled += leaving
	return fled


static func _room(state: GameState, province: Province) -> float:
	return SubsistenceMechanic.feeds(state, province) - province.population()


static func _drive_out(state: GameState, country: Country, province: Province) -> void:
	var rules: Dictionary = state.claims_rules.how.settlers
	for pop in province.pops:
		if pop.settles == country.id:
			pop.size *= 1.0 - rules.deaths_if_refused
	country.note_money("Claims", rules.outfit * rules.refund_if_refused)
	province.refusals[country.id] = PoliticsMechanic.months(state)
	stop(state, country)
	_tell(state, country, province, "The people of %s have refused %s and driven its settlers out." % [province.name, country.name])


static func stop(state: GameState, country: Country) -> void:
	## Ends a claim, however it went. Settlers go home if the land is still without a state.
	var province: Province = state.provinces[state.claims[country.id].province]
	state.claims.erase(country.id)
	country.last_claim = PoliticsMechanic.months(state)
	var home: Province = state.provinces.get(country.capital)
	for id in province.neighbours:
		if state.provinces[id].owner == country.id:
			home = state.provinces[id]
	for pop: Pop in province.pops.duplicate():
		if pop.settles == country.id:
			pop.settles = ""
			if province.owner == "" and home != null:
				MigrationMechanic.move(state, pop, province, home)


static func break_treaty(state: GameState, country: Country, province: Province) -> void:
	var people: Dictionary = province.treaty.people
	province.treaty = {}
	TreatyMechanic.take_land(state, province, people)
	OwnersMechanic.keep_only(state, country, province, 0.0)
	country.broken_treaties[province.id] = PoliticsMechanic.months(state)
	for pop in province.pops:
		if people.has(pop.culture):
			UnrestMechanic.stir(pop, state.claims_rules.treaty.broken_militancy)
	_tell(state, country, province, "%s has broken its treaty with the people of %s." % [country.name, province.name])


static func _tell(state: GameState, country: Country, province: Province, text: String) -> void:
	state.log_event(country.id, text, "claim", province.id)
	if country.id != state.player:
		state.log_event(state.player, text, "rival_claim", province.id)
