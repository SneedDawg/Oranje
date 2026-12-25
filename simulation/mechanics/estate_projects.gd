class_name EstateProjects
extends RefCounted
## Each estate saves for one thing at a time in a real place: a farm, a works, a road or bread for the hungry.
## It pays from its own purse and asks nobody. The ruler reads about it in the news.
## A project is a plain Dictionary: {type, province, to, job, people, cost, since}. Numbers are in data/estates.json.


static func run(state: GameState) -> void:
	## Runs after EstateMechanic, which keeps the purses.
	for country: Country in state.countries.values():
		for id: String in country.estates:
			_think(state, country, id)


static func _think(state: GameState, country: Country, id: String) -> void:
	var rules: Dictionary = state.estate_rules.rules
	var estate: Dictionary = country.estates[id]
	var now := PoliticsMechanic.months(state)
	if estate.project.is_empty():
		if estate.next_project == 0:
			estate.next_project = now + state.rng.randi_range(rules.first_project_months[0], rules.first_project_months[1])
		if now >= estate.next_project:
			_choose(state, country, id)
		return
	var project: Dictionary = estate.project
	project.cost = cost_of(state, country, project)
	if not _is_possible(state, country, project) or now - project.since >= rules.gives_up_after_months:
		_rest(state, estate)
	elif estate.purse >= project.cost:
		_begin(state, country, id)
		_rest(state, estate)


static func _rest(state: GameState, estate: Dictionary) -> void:
	var rules: Dictionary = state.estate_rules.rules
	estate.project = {}
	estate.next_project = PoliticsMechanic.months(state) + state.rng.randi_range(rules.next_project_months[0], rules.next_project_months[1])


# --- What an estate saves for ---

static func _choose(state: GameState, country: Country, id: String) -> void:
	for type: String in state.estate_rules.estates[id].projects:
		var project := {}
		match type:
			"farm":
				project = _best_clearing(state, country, id)
			"works":
				project = _best_building(state, country, id, "works")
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
		project.merge({"type": type, "to": "", "job": "", "people": 0.0, "since": PoliticsMechanic.months(state)})
		project.cost = cost_of(state, country, project)
		country.estates[id].project = project
		return
	_rest(state, country.estates[id])


static func _best_building(state: GameState, country: Country, id: String, building: String) -> Dictionary:
	## Where its own members live, the work that pays best, above all where people are idle.
	var normal: float = state.rules.pops.normal_size
	var at_home := {}
	for province in country.provinces:
		if province.pops.any(func(pop: Pop) -> bool: return pop.pop_class == id):
			at_home[province.id] = true
	var best := {}
	var most := 0.0
	var earned := RulerMechanic.average_income(country)
	for province in country.provinces:
		if not at_home.has(province.id):
			continue
		for job: String in state.jobs:
			var entry: Dictionary = state.jobs[job]
			if entry.building != building or entry.has("shares") or entry.get("state_only", false) or not Commands.can_build(state, province, job) \
					or WorkMechanic.free_places(state, province, job) >= normal \
					or province.construction.any(func(other: Dictionary) -> bool: return other.job == job):
				continue
			var way := MethodMechanic.best_job(state, province, job, normal)
			if not state.market_at(province).has_inputs(state.jobs[way].uses, normal):
				continue
			if PrudenceMechanic.gain(state, country, province, way, earned) < 1.0 + state.rules.rulers.pays_better_by:
				continue
			var idle := WorkMechanic.jobless(state, province, entry["class"])
			var score := WorkMechanic.pay_for(state, province, way) * (1.0 + idle / normal)
			if score > most:
				most = score
				best = {"province": province.id, "job": job, "people": idle}
	return best


static func _best_clearing(state: GameState, country: Country, id: String) -> Dictionary:
	## Where its own members live, land is short and there is still some to clear. The land will be theirs.
	var best := {}
	var most := 0.0
	if not LandMechanic.may_pay(state, country):
		return best
	for province in country.provinces:
		if province.people_in(id) <= 0.0 or not _can_clear(state, province):
			continue
		var hands := LandMechanic.farm_hands(state, province)
		var score: float = province.fertility * (hands.working + hands.idle) / LandMechanic.room(state, province)
		if score > most:
			most = score
			best = {"province": province.id, "people": hands.idle}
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


static func _is_possible(state: GameState, country: Country, project: Dictionary) -> bool:
	## Whether it still makes sense. The world moves on while a group waits.
	var province: Province = state.provinces[project.province]
	if province.owner != country.id:
		return false
	match project.type:
		"method":
			return MethodMechanic.next(state, province, project.job) == project.method and MethodMechanic.problem(state, country, province, project.job, project.payer) == "" \
				and MethodMechanic.pays_back(state, country, province, project.job, project.payer) <= MethodMechanic.patience(state, project.payer)
		"farm":
			return _can_clear(state, province)
		"works":
			var normal: float = state.rules.pops.normal_size
			return not province.construction.any(func(other: Dictionary) -> bool: return other.job == project.job) \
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
	match project.type:
		"farm":
			return LandMechanic.price_per_place(state, province) * state.land_rules.works.estate_places
		"works":
			return BuildingMechanic.cost(state, project.job, country, province)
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
		"method":
			var works := MethodMechanic.building_name(state, project.job).to_lower()
			return "machines for the %s" % works if project.method == "machines" else "a %s for the %s" % [MethodMechanic.name_of(state, project.method).to_lower(), works]
		"works":
			var entry: Dictionary = state.jobs[project.job]
			return EstateMechanic.with_article(str(entry.get("building_name", entry.name)).to_lower())
		"road":
			return EstateMechanic.with_article(str(state.public_works.roads[Travel.road_level(state, project.province, project.to)].name).to_lower())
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
	estate.purse -= cost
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
		"works":
			BuildingMechanic.begin(state, country, province, project.job, id)
		"method":
			MethodMechanic.begin(state, country, province, project.job, id)
		"bread":
			var hungry := 0.0
			for pop in province.pops:
				hungry += pop.size * maxf(0.0, 1.0 - pop.food)
			for pop in province.pops:
				var share: float = (1.0 - pop.food) / hungry if hungry > 0.0 else 1.0 / province.population()
				pop.savings += cost * maxf(0.0, share)
	state.log_event(country.id, "The %s pay for %s with their own money." % [EstateMechanic.name_of(state, id), title(state, project)], "project", project.province)


static func stopped(state: GameState, country: Country, work: Dictionary) -> void:
	## The state gave up a road that an estate paid for. It pays the gift back and is not forgiven.
	if not country.estates.has(work.get("backer", "")):
		return
	var estate: Dictionary = country.estates[work.backer]
	var back := minf(work.gift, maxf(0.0, country.treasury))
	country.note_money("Gifts from estates", -back)
	estate.purse += back
	EstateMechanic.remember(state, estate, "You gave up the road to %s" % state.provinces[work.to].name if work.to != "" else "You gave up the %s" % String(PublicWorksMechanic.rules_of(state, work).name).to_lower(), state.estate_rules.rules.memories.road_stopped)
