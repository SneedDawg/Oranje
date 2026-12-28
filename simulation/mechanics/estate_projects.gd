class_name EstateProjects
extends RefCounted
## Each estate saves for one thing at a time in a real place: a farm, a works, a road or bread for the hungry.
## It pays from its own purse and asks nobody. The ruler reads about it in the news.
## A project is a plain Dictionary: {type, province, to, job, people, cost, since}. Numbers are in data/estates.json.


static func run_country(state: GameState, country_id: String) -> void:
	## Runs after EstateMechanic, which keeps the purses.
	var country: Country = state.countries[country_id]
	for id: String in country.estates:
		_pay_instalment(country, country.estates[id])
		_think(state, country, id)


static func _think(state: GameState, country: Country, id: String) -> void:
	var rules: Dictionary = state.estate_rules.rules
	var estate: Dictionary = country.estates[id]
	var now := PoliticsMechanic.months(state)
	if estate.project.is_empty():
		if estate.next_project == 0:
			estate.next_project = now + state.rng.randi_range(rules.first_project_months[0], rules.first_project_months[1])
		if now >= estate.next_project and estate.get("owed", 0.0) <= 0.0:
			_choose(state, country, id)
		return
	var project: Dictionary = estate.project
	project.cost = cost_of(state, country, project)
	if not _is_possible(state, country, id, project) or now - project.since >= rules.gives_up_after_months:
		_rest(state, estate)
	elif estate.purse >= project.cost * paid_at_once(state, project):
		_begin(state, country, id)
		_rest(state, estate)


static func paid_at_once(state: GameState, project: Dictionary) -> float:
	## Part of the price an estate must have to begin. Better methods at home are paid for in instalments.
	return MethodMechanic.rules(state).paid_at_once if project.type == "method" and project.get("host", "") == "" else 1.0


static func _pay_instalment(country: Country, estate: Dictionary) -> void:
	## What its members gave goes to the builders until the price is paid. New projects wait for that.
	var coins: float = minf(estate.get("owed", 0.0), maxf(0.0, estate.purse))
	if coins > 0.0:
		estate.owed -= coins
		estate.purse -= coins
		country.building_money += coins


static func _rest(state: GameState, estate: Dictionary) -> void:
	var rules: Dictionary = state.estate_rules.rules
	estate.project = {}
	estate.next_project = PoliticsMechanic.months(state) + state.rng.randi_range(rules.next_project_months[0], rules.next_project_months[1])


# --- What an estate saves for ---

static func _choose(state: GameState, country: Country, id: String) -> void:
	for type: String in state.estate_rules.estates[id].projects:
		var project := {}
		match type:
			"short_fields":
				project = _best_clearing(state, country, id, true)
			"farm":
				project = _best_clearing(state, country, id)
			"crop":
				project = FarmMechanic.best(state, country, id)
			"manor", "mill":
				project = EstateBuildingMechanic.best(state, country, id, type)
			"works":
				project = _best_building(state, country, id)
			"abroad":
				project = _best_abroad(state, country)
			"method":
				project = MethodMechanic.best(state, country, id)
			"road":
				project = _best_road(state, country)
			"trade":
				project = _best_trade_work(state, country)
			"bread":
				project = _hungriest(state, country)
		if project.is_empty():
			continue
		project.merge({"type": type, "to": "", "job": "", "people": 0.0, "host": "", "since": PoliticsMechanic.months(state)})
		project.cost = cost_of(state, country, project)
		country.estates[id].project = project
		return
	_rest(state, country.estates[id])


static func _best_building(state: GameState, country: Country, payer: String) -> Dictionary:
	## Where the payer would put money, the works that pay workers best, above all where people are idle. Merchants also ask
	## what they would earn themselves. As many levels as the idle can fill and the purse can pay for.
	var best := {}
	if WorksOwnerMechanic.problem(state, country, payer) != "":
		return best
	var normal: float = state.rules.pops.normal_size
	var rules := WorksOwnerMechanic.rules(state)
	var most := 0.0
	var earned := RulerMechanic.average_income(country)
	var merchants := payer == "merchants" or WorksOwnerMechanic.home_of(payer) != ""
	for province in WorksOwnerMechanic.reach(state, country, payer):
		for job: String in state.jobs:
			var entry: Dictionary = state.jobs[job]
			if not WorksOwnerMechanic.has_owners(state, job) or not WorksOwnerMechanic.pays_for(state, payer, job) or entry.get("state_only", false) or not Commands.can_build(state, province, job, payer) \
					or WorkMechanic.free_places(state, province, job) >= normal \
					or province.construction.any(func(other: Dictionary) -> bool: return other.job == job):
				continue
			var way := MethodMechanic.best_job(state, province, job, normal)
			var market := state.market_at(province)
			if not market.has_inputs(state.jobs[way].uses, normal * MethodMechanic.first_pace(state, job)):
				continue
			if PrudenceMechanic.gain(state, country, province, way, earned) < 1.0 + state.rules.rulers.pays_better_by:
				continue
			if (merchants or payer == "gentry") and WorksOwnerMechanic.pays_back(state, country, province, job, way, PrudenceMechanic.price_factor(state, market, entry.makes, normal * entry.amount * MethodMechanic.first_pace(state, job))) > rules.payback_months:
				continue
			var idle := WorkMechanic.jobless(state, province, entry["class"])
			var score := WorkMechanic.pay_for(state, province, way) * (1.0 + idle / normal)
			if score > most:
				most = score
				best = {"province": province.id, "job": job, "people": idle, "payer": payer}
	if best.is_empty():
		return best
	var place: Province = state.provinces[best.province]
	var purse: float = WorksOwnerMechanic.purse_of(state, country, payer).get("purse", 0.0)
	best.levels = clampi(mini(int(best.people / normal), int(purse / BuildingMechanic.cost(state, best.job, country, place))), 1, 1 if MineMechanic.is_mine(state, best.job) else Commands.most_levels(state, place, best.job, payer))
	var chosen := MethodMechanic.best_job(state, place, best.job, normal)
	while best.levels > 1 and (PrudenceMechanic.gain(state, country, place, chosen, earned, best.levels) < 1.0 + state.rules.rulers.pays_better_by \
			or not state.market_at(place).has_inputs(state.jobs[chosen].uses, normal * best.levels * MethodMechanic.first_pace(state, best.job))):
		best.levels -= 1
	return best


static func _best_abroad(state: GameState, country: Country) -> Dictionary:
	## What the merchants of this nation would pay for in another: a better method, or else more places.
	var payer := WorksOwnerMechanic.ABROAD + country.id
	var best := {}
	for host: Country in state.countries.values():
		if host == country or host.provinces.is_empty() or WorksOwnerMechanic.problem(state, host, payer) != "":
			continue
		var found := MethodMechanic.best(state, host, payer)
		if found.is_empty():
			found = _best_building(state, host, payer)
		## Methods first, then wherever most people are idle.
		if not found.is_empty() and (best.is_empty() or found.has("method") and not best.has("method") or found.has("method") == best.has("method") and found.people > best.people):
			best = found
			best.host = host.id
	if not best.is_empty():
		best.type = "method" if best.has("method") else "works"
	return best


static func _host(state: GameState, country: Country, project: Dictionary) -> Country:
	## Whose province it is: another nation's if merchants invest abroad.
	return state.countries[project.host] if project.get("host", "") != "" else country


static func _best_clearing(state: GameState, country: Country, id: String, only_if_short := false) -> Dictionary:
	## Where its own members live, land is short and there is still some to clear. The land will be theirs.
	## only_if_short: only where a whole pop of farmers has no fields.
	var best := {}
	var most := 0.0
	if not LandMechanic.may_pay(state, country):
		return best
	for province in country.provinces:
		if province.people_in(id) <= 0.0 or not _can_clear(state, province):
			continue
		var hands := LandMechanic.farm_hands(state, province)
		if only_if_short and hands.idle < state.rules.pops.normal_size:
			continue
		var score: float = province.fertility * (hands.working + hands.idle) / LandMechanic.room(state, province)
		if score > most:
			most = score
			best = {"type": "farm", "province": province.id, "people": hands.idle}
	return best


static func _can_clear(state: GameState, province: Province) -> bool:
	return LandMechanic.left_to_clear(state, province) * LandMechanic.per_share(state, province) >= state.land_rules.works.estate_places \
		and not province.construction.any(func(other: Dictionary) -> bool: return other.job == "clearing")


static func _best_road(state: GameState, country: Country) -> Dictionary:
	## The busiest pair of neighbours, worst roads first.
	var best := {}
	var most := 0.0
	for province in country.provinces:
		for to in province.neighbours:
			var other: Province = state.provinces[to]
			if other.owner != country.id or not province.public_work.is_empty() or PublicWorksMechanic.problem_with_road(state, province, to) != "":
				continue
			var level := Travel.road_level(state, province.id, to)
			var score := province.population() * other.population() / pow(4.0, level)
			if score > most:
				most = score
				best = {"province": province.id, "to": to, "people": province.population() + other.population()}
	return best


static func _best_trade_work(state: GameState, country: Country) -> Dictionary:
	## A market hall where cargoes stay behind for want of merchants, or else a warehouse at a busy center.
	var best := {}
	var most := 0.0
	for province in country.provinces:
		var merchants := province.people_in("merchants")
		if merchants <= 0.0 or not province.public_work.is_empty():
			continue
		var market := state.market_at(province)
		if market.missed_profit > market.merchant_income * 0.1 and merchants > most and TradeWorksMechanic.problem(state, country, province, "hall") == "":
			most = merchants
			best = {"province": province.id, "job": "hall", "people": merchants}
	if not best.is_empty():
		return best
	for province in country.provinces:
		var merchants := province.people_in("merchants")
		if state.markets.has(province.id) and merchants > most and province.public_work.is_empty() and TradeWorksMechanic.problem(state, country, province, "warehouse") == "":
			most = merchants
			best = {"province": province.id, "job": "warehouse", "people": merchants}
	return best


static func _hungriest(state: GameState, country: Country) -> Dictionary:
	var best := {}
	var most: float = state.rules.pops.normal_size
	for province in country.provinces:
		var hungry := 0.0
		for pop in province.pops:
			if pop.food < state.estate_rules.rules.hungry_below:
				hungry += pop.size
		if hungry > most:
			most = hungry
			best = {"province": province.id, "people": hungry}
	return best


static func _is_possible(state: GameState, country: Country, id: String, project: Dictionary) -> bool:
	## Whether it still makes sense. The world moves on while a group waits.
	var province: Province = state.provinces[project.province]
	country = _host(state, country, project)
	if province.owner != country.id:
		return false
	match project.type:
		"method":
			return MethodMechanic.next(state, province, project.job) == project.method and MethodMechanic.problem(state, country, province, project.job, project.payer) == "" \
				and MethodMechanic.pays_back(state, country, province, project.job, project.payer) <= MethodMechanic.patience(state, project.payer)
		"farm":
			return _can_clear(state, province)
		"crop":
			return FarmMechanic.problem(state, country, province, project.job) == "" and FarmMechanic.pays(state, country, province, project.job)
		"manor", "mill":
			return province.occupier == "" and not state.revolts.has(province.id) and not EstateBuildingMechanic.is_building(province, project.type) \
				and EstateBuildingMechanic.problem(state, country, province, project.type, id) == ""
		"works":
			var normal: float = state.rules.pops.normal_size
			return WorksOwnerMechanic.problem(state, country, project.get("payer", id)) == "" and Commands.can_build(state, province, project.job, project.get("payer", id)) and not province.construction.any(func(other: Dictionary) -> bool: return other.job == project.job) \
				and WorkMechanic.free_places(state, province, project.job) < normal \
				and PrudenceMechanic.gain(state, country, province, MethodMechanic.best_job(state, province, project.job, normal), RulerMechanic.average_income(country)) >= 1.0
		"trade":
			return province.public_work.is_empty() and TradeWorksMechanic.problem(state, country, province, project.job) == ""
		"road":
			return province.public_work.is_empty() and PublicWorksMechanic.problem_with_road(state, province, project.to) == "" \
				and state.provinces[project.to].owner == country.id
	return true


static func cost_of(state: GameState, country: Country, project: Dictionary) -> float:
	var province: Province = state.provinces[project.province]
	country = _host(state, country, project)
	match project.type:
		"farm":
			return LandMechanic.price_per_place(state, province) * state.land_rules.works.estate_places
		"crop":
			return FarmMechanic.price(state, province, project.job)
		"manor", "mill":
			return EstateBuildingMechanic.price(state, country, province, project.type)
		"works":
			return BuildingMechanic.total(state, project.job, country, province, int(project.get("levels", 1)))
		"method":
			return MethodMechanic.price(state, country, province, project.job, project.method)
		"trade":
			return PublicWorksMechanic.price(state, province, PublicWorksMechanic.plan(state, province, project.job))
		"road":
			var plan := PublicWorksMechanic.plan(state, province, "road", project.to)
			return PublicWorksMechanic.price(state, province, plan) if not plan.is_empty() else 0.0
	return project.people * state.estate_rules.rules.bread_per_person


static func _what(state: GameState, project: Dictionary) -> String:
	match project.type:
		"farm":
			return "new fields"
		"crop":
			return "new fields of %s" % FarmMechanic.crop_name(state, project.job)
		"manor", "mill":
			var place: Province = state.provinces[project.province]
			var called := EstateBuildingMechanic.name_of(state, state.countries[place.owner], project.type).to_lower()
			return "work on level %d of the %s" % [place.manor + 1, called] if project.type == "manor" and place.manor > 0 else EstateMechanic.with_article(called)
		"method":
			var works := MethodMechanic.building_name(state, project.job).to_lower()
			var called := MethodMechanic.name_of(state, project.method, project.job).to_lower()
			return "%s for the %s" % [called if called.ends_with("s") else EstateMechanic.with_article(called), works]
		"works":
			var called := MethodMechanic.building_name(state, project.job, state.provinces[project.province]).to_lower()
			return EstateMechanic.with_article(called) if project.get("levels", 1) == 1 else "%d levels of %s" % [project.levels, called]
		"road":
			return EstateMechanic.with_article(str(PublicWorksMechanic.rules_of(state, PublicWorksMechanic.plan(state, state.provinces[project.province], "road", project.to)).name).to_lower())
		"trade":
			return EstateMechanic.with_article(String(TradeWorksMechanic.next(state, state.provinces[project.province], project.job).name).to_lower())
	return "bread"


static func title(state: GameState, project: Dictionary) -> String:
	## Such as "a cloth works in Saltreach".
	var place: String = state.provinces[project.province].name
	match project.type:
		"road":
			return "%s from %s to %s" % [_what(state, project), place, state.provinces[project.to].name]
		"bread":
			return "bread for %d hungry people in %s" % [roundi(project.people), place]
	return "%s in %s" % [_what(state, project), place]


static func _begin(state: GameState, country: Country, id: String) -> void:
	var estate: Dictionary = country.estates[id]
	var project: Dictionary = estate.project
	var province: Province = state.provinces[project.province]
	var cost: float = project.cost
	var now := minf(cost, maxf(estate.purse, 0.0))   ## The rest follows, see _pay_instalment.
	estate.owed = estate.get("owed", 0.0) + cost - now
	estate.purse -= now
	if not project.type in ["trade", "road", "bread"]:   ## Those pass through the treasury, or go to the hungry.
		_host(state, country, project).building_money += now
	match project.type:
		"trade":
			country.note_money("Gifts from estates", cost)
			province.public_work = PublicWorksMechanic.plan(state, province, project.job)
			province.public_work.backer = id
			province.public_work.gift = cost
		"road":
			# Road crews are paid month by month from the treasury, so the estate hands over the money now.
			country.note_money("Gifts from estates", cost)
			province.public_work = PublicWorksMechanic.plan(state, province, "road", project.to)
			province.public_work.backer = id
			province.public_work.gift = cost
		"farm":
			province.construction.append({"job": "clearing", "days_left": int(state.land_rules.works.estate_days), "places": state.land_rules.works.estate_places, "estate": id})
		"crop":
			FarmMechanic.begin(state, province, project.job, 1, id)
		"manor", "mill":
			EstateBuildingMechanic.start(state, province, project.type, id)
		"works":
			BuildingMechanic.begin(state, _host(state, country, project), province, project.job, project.get("payer", id), int(project.get("levels", 1)))
		"method":
			MethodMechanic.begin(state, _host(state, country, project), province, project.job, project.get("payer", id))
		"bread":
			var hungry := 0.0
			for pop in province.pops:
				hungry += pop.size * maxf(0.0, 1.0 - pop.food)
			for pop in province.pops:
				var share: float = (1.0 - pop.food) / hungry if hungry > 0.0 else 1.0 / province.population()
				pop.savings += cost * maxf(0.0, share)
	state.log_event(country.id, "The %s pay for %s with their own money." % [EstateMechanic.name_of(state, id), title(state, project)], "project", project.province)
	if project.get("host", "") != "":
		state.log_event(project.host, "Merchants of %s pay for %s." % [country.map_name, title(state, project)], "project", project.province)


static func stopped(state: GameState, country: Country, work: Dictionary) -> void:
	## The state gave up a road that an estate paid for. It pays the gift back and is not forgiven.
	if not country.estates.has(work.get("backer", "")):
		return
	var estate: Dictionary = country.estates[work.backer]
	var back := minf(work.gift, maxf(0.0, country.treasury))
	country.note_money("Gifts from estates", -back)
	estate.purse += back
	EstateMechanic.remember(state, estate, "You gave up the road to %s" % state.provinces[work.to].name if work.to != "" else "You gave up the %s" % String(PublicWorksMechanic.rules_of(state, work).name).to_lower(), state.estate_rules.rules.memories.road_stopped)
