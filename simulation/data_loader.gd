class_name DataLoader
extends RefCounted
## Reads the files in res://data and builds a new game from them.
## Mistakes in the files are collected in "problems" in plain words.

const FOLDER := "res://data/"

const FEATURES := ["harbour", "canal"]   ## What a province can be known for besides goods.

var problems: Array[String] = []
var only_country := ""   ## For tests: leaves out all land that this country does not own.


func new_game() -> GameState:
	## Returns null if the data files have mistakes. See "problems".
	var state := GameState.new()
	state.goods = _section("goods.json", "goods")
	state.jobs = _section("jobs.json", "jobs")
	state.classes = _section("classes.json", "classes")
	state.cultures = _section("cultures.json", "cultures")
	state.families = _section("cultures.json", "families")
	state.distances = _section("cultures.json", "distance")
	state.caste_names = _section("castes.json", "names")
	state.rules = _read("rules.json")
	state.laws = _read("laws.json")
	state.unit_types = _section("units.json", "units")
	state.homeland = _read("homeland.json")
	state.market_rules = _read("markets.json")
	state.food_rules = _read("food.json")
	state.fuel_rules = _read("fuel.json")
	state.method_rules = _read("methods.json")
	state.deposit_rules = _read("deposits.json")
	state.fishing_rules = _read("fishing.json")
	state.arrivals = _read("arrivals.json").get("waves", [])
	state.docks_rules = _read("docks.json")
	state.slave_trade = _read("slave_trade.json")
	var sea := _read("sea.json")
	state.texts = _read("encyclopedia.json")
	state.histories = _section("histories.json", "nations")
	state.rulers = _section("rulers.json", "rulers")
	state.news = _section("news.json", "kinds")
	state.alert_rules = _read("alerts.json")
	_section("sounds.json", "sounds")   ## Only checked here. ui/sounds.gd reads it.
	state.public_works = _read("public_works.json")
	state.claims_rules = _read("claims.json")
	state.ways = _read("ways.json")
	state.mixing_rules = _read("mixing.json")
	state.standing = _read("standing.json")
	state.events = _read("events.json")
	state.decisions = _section("decisions.json", "decisions")
	state.customs = _read("customs.json")
	state.institution_rules = _read("institutions.json")
	state.research_rules = _read("research.json")
	state.mint_rules = _read("mint.json")
	state.war_rules = _read("war.json")
	state.diplomacy_rules = _read("diplomacy.json")
	state.client_rules = _read("clients.json")
	state.former_nations = _section("former_nations.json", "nations")
	state.nation_rules = _read("nations.json")
	state.estate_rules = _read("estates.json")
	state.land_rules = _read("land.json")
	state.water_rules = _read("water.json")
	state.rivers = _section("rivers.json", "rivers")
	state.lakes = _section("lakes.json", "lakes")
	state.settling_rules = _read("settling.json")
	state.assembly_rules = _read("assembly.json")
	state.faith_rules = _read("faiths.json")
	state.clergy_rules = _read("clergy.json")
	state.spending_rules = _read("spending.json")
	state.trade_policy_rules = _read("trade_policy.json")
	state.intoxicant_rules = _read("intoxicants.json")
	state.household_rules = _read("households.json")
	state.tribe_rules = _read("tribes.json")
	state.revolt_rules = _read("revolts.json")
	state.hospital_rules = _read("hospital.json")
	state.pattern_rules = _read("patterns.json")
	state.debt_rules = _read("debt.json")
	state.gene_slots = _read("portraits.json").get("slots", [])
	state.areas = _section("areas.json", "areas")
	state.regions = _section("regions.json", "regions")
	state.place_names = _section("province_names.json", "names")
	var sea_tiles := _section("sea_tiles.json", "tiles")
	var countries_file := _read("countries.json")
	var countries: Dictionary = countries_file.get("countries", {})
	var provinces := _section("provinces.json", "provinces")
	if only_country != "":
		_keep_only(provinces, only_country)
	var roads: Array = _read("roads.json").get("roads", [])
	if problems.is_empty():
		_check_links(state, countries, provinces, countries_file.get("player", ""))
		_check_trade(state, countries, sea)
		_check_roads(state, provinces, roads)
		if only_country == "":
			_check_place_names(state, provinces)
		_check_histories(state, countries)
		_check_promises(state, countries, countries_file.get("promises", []))
		_check_first_clients(state, countries, provinces, countries_file.get("clients", []))
		if only_country == "":
			for center: String in state.market_rules.get("centers", []):
				_need(provinces, center, "markets.json", "centers")
		_check_clients(state)
		_check_faiths(state, countries)
		_check_households(state)
		_check_institutions(state, countries)
		_check_techs(state, countries)
		if only_country == "":
			_check_rivers(state, provinces)
		_need(countries, state.hospital_rules.get("country", ""), "hospital.json", "country")
		_need(state.institution_rules.institutions, state.debt_rules.public_credit.institution, "debt.json", "public_credit")
	if not problems.is_empty():
		return null

	ClientMechanic.bring_in_types(state)
	BlendingMechanic.begin(state)
	state.player = countries_file.player
	var start: Dictionary = state.rules.start
	state.calendar.year = int(start.year)
	state.calendar.month = int(start.month)
	state.calendar.day = int(start.day)
	state.landed_last_year = float(state.slave_trade.normal_yearly)
	state.rng.seed = int(start.seed)
	_add_sea(state, provinces, sea)
	Seas.begin(state, sea_tiles)
	for id: String in countries:
		_add_country(state, id, countries[id])
	for id: String in provinces:
		_add_province(state, id, provinces[id])
	for road: Dictionary in roads:
		if provinces.has(road.from) and provinces.has(road.to):
			PublicWorksMechanic.set_road(state, road.from, road.to, int(road.level))
	TribeMechanic.begin(state)
	for id: String in state.provinces:
		LandMechanic.begin(state, state.provinces[id], state.land_rules.provinces[id])
		HeatingMechanic.measure(state, state.provinces[id])
		HeatingMechanic.find_gathered(state, state.provinces[id])
	TribeMechanic.feed(state)
	WaterMechanic.begin(state)
	DiplomacyMechanic.begin(state, countries_file.get("promises", []))
	InstitutionMechanic.begin(state)
	PresenceMechanic.settle(state)   ## Ships find their way sooner where their nation is at home.
	MarketAreaMechanic.begin(state)
	for market: Market in state.markets.values():
		for good: String in state.goods:
			market.stock[good] = state.goods[good].start_stock * market.size
		market.start_month()
	SlaveryMechanic.run(state)   ## Gives everyone enslaved at the start an owner.
	_thin_out(state)
	_fill_granaries_from_last_harvest(state)
	for id: String in countries:
		for post: String in countries[id].get("factors", []):
			if state.provinces.has(post):
				FactorMechanic.open(state, state.countries[id], state.provinces[post], true)
	ControlMechanic.settle(state)
	StandingMechanic.find_headmen(state)
	for country: Country in state.countries.values():
		WardshipMechanic.note_candidates(state, country)
	UnrestMechanic.begin(state)
	OwnersMechanic.begin(state)
	for province: Province in state.provinces.values():
		WorksOwnerMechanic.fill_in(state, province)
	EstateMechanic.begin(state)
	EstateBuildingMechanic.begin(state)
	HospitalMechanic.begin(state)
	DebtMechanic.begin(state)
	Chronicle.begin(state)
	InstitutionMechanic.begin_lessons(state)
	LiteracyMechanic.begin(state)
	HouseholdMechanic.begin(state)
	ResearchMechanic.begin(state)
	for client: Dictionary in countries_file.get("clients", []):
		if only_country == "":
			ClientMechanic.found_before_the_game(state, client)
	return state


func _thin_out(state: GameState) -> void:
	## The provinces hold whole hundreds, which is too many for the rarest classes. The rest of them begin as farmers.
	for province: Province in state.provinces.values():
		if province.owner == "":
			continue
		for pop: Pop in province.pops.duplicate():
			var stay: float = state.rules.start.classes_kept.get(pop.pop_class, 1.0)
			if stay >= 1.0 or pop.governs or not SlaveryMechanic.people_of(state, pop).is_empty():
				continue
			var part := Portions.take(state, pop, pop.size * (1.0 - stay))
			ExpectationMechanic.change_class(state, part, "farmers")
			part.job = ""


func _add_country(state: GameState, id: String, entry: Dictionary) -> void:
	var country := Country.new()
	country.id = id
	country.name = entry.name
	country.map_name = entry.get("map_name", entry.name)
	country.style = entry.get("style", "colonizer")
	country.ruler = entry.ruler
	country.law_changed = state.calendar.year
	country.color = Color(entry.color)
	country.treasury = float(entry.treasury)
	for estate: String in state.estate_rules.estates:
		country.taxes[estate] = float(entry.get("taxes", {}).get(estate, entry.tax))
	country.peoples_law = entry.peoples_law
	country.marriage_law = entry.marriage_law
	country.caste_law = entry.caste_law
	country.slavery_law = entry.slavery_law
	country.immigration_law = entry.immigration_law
	country.slave_trade_law = entry.slave_trade_law
	country.slave_owners_law = entry.slave_owners_law
	country.wardship_law = entry.wardship_law
	for culture: String in entry.get("wards", []):
		country.wards[culture] = 0
	country.tariff = entry.tariff
	country.society = entry.get("society", "")
	for custom: String in entry.get("customs", []):
		country.customs.append(custom)
	CustomMechanic.add_effects(state, country, country.effects)   ## From the first day, before the estates are counted.
	country.land_law = entry.land_law
	SpendingMechanic.start(state, country, entry.get("learning", "few"))
	country.border_law = entry.border_law
	country.trust = float(state.laws.border[entry.border_law].trust)
	country.rank_law = entry.rank_law
	country.press_law = entry.press_law
	country.household_law = entry.household_law
	country.trade_law = entry.trade_law
	country.works_law = entry.works_law
	country.mining_law = entry.mining_law
	country.drink_law = entry.drink_law
	country.meeting_law = entry.meeting_law
	country.faith_law = entry.faith_law
	country.faith = state.faith_rules.states.get(id, {}).get("faith", "")
	if entry.has("assembly"):
		country.assembly_name = entry.assembly.name
		country.seats = entry.assembly.seats
		country.veto = entry.assembly.veto
	country.starting_privileges = entry.get("privileges", {}).duplicate(true)
	country.usual_immigration_law = entry.immigration_law
	country.usual_tariff = entry.tariff
	country.homeland = entry.get("homeland", false)
	country.usual_marriage_law = entry.marriage_law
	country.usual_caste_law = entry.caste_law
	country.first_people = entry.first_people
	country.capital = entry.capital
	country.beliefs = entry.get("beliefs", {})
	state.countries[id] = country


func _add_sea(state: GameState, provinces: Dictionary, sea: Dictionary) -> void:
	## Distances between the coasts of the provinces in this game.
	for i: int in sea.coasts.size():
		var id: String = sea.coasts[i]
		if not provinces.has(id):
			continue
		state.to_west_edge[id] = float(sea.to_west_edge[i])
		state.sea[id] = {}
		for j: int in sea.coasts.size():
			if j != i and provinces.has(sea.coasts[j]):
				state.sea[id][sea.coasts[j]] = float(sea.distance[i][j])


func _add_province(state: GameState, id: String, entry: Dictionary) -> void:
	var province := Province.new()
	province.id = id
	province.base_name = entry.name
	province.name = entry.name
	province.description = entry.description
	province.fertility = float(entry.fertility)
	for neighbour: String in entry.neighbours:
		province.neighbours.append(neighbour)
	province.area = entry.area
	province.number = int(entry.number)
	province.km2 = int(entry.km2)
	province.center = Vector2(entry.center[0], entry.center[1])
	province.worth = entry.worth
	province.ground = entry.ground
	for thing: String in entry.known_for:
		province.known_for.append(thing)
	province.harbour = int(entry.get("harbour", 2 if province.known_for.has("harbour") else 0))
	province.granary = int(entry.get("granary", 0))
	province.defences = int(entry.get("defences", 0))
	if entry.has("town_works"):
		province.trade_works.town = int(entry.town_works)
	for job: String in entry.slots:
		province.slots[job] = int(entry.slots[job])
	state.provinces[id] = province
	state.give_province(province, entry.owner)
	if entry.get("mint", false):
		province.trade_works.mint = 1
	var market := state.market_at(province)   ## The usual prices, because markets open later.
	for group: Dictionary in entry.pops:
		var culture := CasteMechanic.from_the_start(state, group.culture)
		for pop_class: String in state.classes:
			for i in int(group.get(pop_class, 0)):
				var genes := Genes.vary(state, state.cultures[culture].genes, state.cultures[culture].get("varies", {}))
				var pop := state.add_pop(culture, genes, pop_class, id,
					float(state.rules.pops.normal_size))
				pop.months_here = int(state.rules.assimilation.years_to_root * 12)
				if province.owner == "":
					pop.living_standard = state.rules.stateless.living_standard
					continue
				var needs := MarketMechanic.needs_cost(state, market, pop_class) + HeatingMechanic.usual_cost(state, province, pop_class)
				pop.usual_income = needs
				if not SlaveryMechanic.is_owned(state, pop):
					pop.savings = needs * state.rules.market.savings_months / 2.0


func _fill_granaries_from_last_harvest(state: GameState) -> void:
	## Works out what a normal harvest would have been and how much of it is left by the start date.
	for market: Market in state.markets.values():
		IntoxicantMechanic.find_mixes(state, market)
	WorkMechanic.assign_jobs(state)
	for market: Market in state.markets.values():
		NearbyMechanic.note(state, market)
	var months_since := posmod(state.calendar.month - int(state.rules.harvest.month), 12)
	for market: Market in state.markets.values():
		var amounts := {}
		for province in market.provinces:
			var workers: float = WorkMechanic.work_done(state, province).get("grain_farm", 0.0)
			amounts[province] = workers * 12.0 * state.jobs.grain_farm.amount * province.fertility * LandMechanic.soil(province)
			province.grain_labour = workers * months_since
		FoodMechanic.bring_in(state, market, amounts)
		market.made.grain = 0.0
		var people := MarketAreaMechanic.people_of(market)
		for province in market.provinces:   ## Each has eaten from its own store since.
			var eaten := minf(province.store, province.population() * months_since)
			province.store_own *= 1.0 - eaten / maxf(province.store, 1.0)
			province.store -= eaten
			people -= eaten / maxf(months_since, 1)
			province.bread_sales = province.population() * province.bread_grown * market.prices.grain
		market.stock.grain = maxf(0.0, market.stock.grain - people * months_since)
		market.grain_revenue = maxf(0.0, people) * market.prices.grain
		for province in market.provinces:   ## The towns have filled their stores.
			var short := minf(market.stock.grain, maxf(0.0, province.population() * state.food_rules.stores.town_months - province.store))
			province.store += short
			market.stock.grain -= short
	for province: Province in state.provinces.values():
		if province.owner != "" and province.granary > 0:
			province.state_grain = FoodMechanic.holds(state, province) * state.food_rules.stores.state_starts


static func _keep_only(provinces: Dictionary, country: String) -> void:
	for id: String in provinces.keys():
		if provinces[id].owner != country:
			provinces.erase(id)
	for id: String in provinces:
		provinces[id].neighbours = provinces[id].neighbours.filter(func(other: String) -> bool: return provinces.has(other))


func _read(file: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(FOLDER + file)
	if text.is_empty():
		problems.append("%s is missing or empty." % file)
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		problems.append("%s has a typing mistake near line %d: %s. Look for a missing comma, quote or bracket."
			% [file, json.get_error_line() + 1, json.get_error_message()])
		return {}
	if not json.data is Dictionary:
		problems.append("%s should start with { and end with }." % file)
		return {}
	for problem in DataShapes.check_file(file, json.data):
		if not problem in problems:   ## Some files are read twice.
			problems.append(problem)
	return json.data


func _section(file: String, key: String) -> Dictionary:
	var data := _read(file)
	if data.is_empty() or DataShapes.ENTRIES.get(file, {}).has(key) and not data.get(key) is Dictionary:
		return {}   ## Already told.
	if not data.get(key) is Dictionary:
		problems.append("%s should contain a section called \"%s\"." % [file, key])
		return {}
	return data[key]


func _check_links(state: GameState, countries: Dictionary, provinces: Dictionary, player: String) -> void:
	for id: String in state.mint_rules.get("strikes", {}).get("places", {}):
		if only_country == "":
			_need(provinces, id, "mint.json", "strikes")
	_need(countries, player, "countries.json", "player")
	for country: String in countries:
		for kind: String in state.laws.get("menu", {}):
			_need(state.laws.get(kind, {}), countries[country].get(state.laws.menu[kind].field, ""), "countries.json", country)
		var society: String = countries[country].get("society", "")
		if society != "":
			_need(state.laws.get("societies", {}), society, "countries.json", country)
			var keeps: Dictionary = state.laws.get("societies", {}).get(society, {}).get("keeps", {})
			for kind: String in keeps:
				if countries[country].get(state.laws.menu[kind].field, "") != keeps[kind]:
					problems.append("countries.json: %s is a %s society, so its %s law must be \"%s\"." % [country, society, kind, keeps[kind]])
		for culture: String in countries[country].get("wards", []):
			_need(state.cultures, culture, "countries.json", country)
		for custom: String in countries[country].get("customs", []):
			_need(state.customs.get("customs", {}), custom, "countries.json", country)
		for kind: String in countries[country].get("beliefs", {}):
			_need(state.laws.get(kind, {}), countries[country].beliefs[kind], "countries.json", country)
		if countries[country].get("first_people", "") != "":
			_need(state.cultures, countries[country].first_people, "countries.json", country)
		_need(state.rulers, countries[country].get("ruler", ""), "countries.json", country)
		if countries[country].has("assembly"):
			_need(state.assembly_rules.get("seats", {}), countries[country].assembly.get("seats", ""), "countries.json", country)
		var capital: String = countries[country].get("capital", "")
		if only_country in ["", country]:
			_need(provinces, capital, "countries.json", country)
			if provinces.has(capital) and provinces[capital].owner != country:
				problems.append("countries.json: the capital of %s is %s, which belongs to someone else." % [country, capital])
	for province: String in provinces:
		_need(state.land_rules.get("provinces", {}), province, "land.json", "provinces")
		_need(state.areas, provinces[province].get("area", ""), "provinces.json", province)
	for area: String in state.areas:
		_need(state.regions, state.areas[area].get("region", ""), "areas.json", area)
	for estate: String in state.estate_rules.get("estates", {}):
		_need(state.classes, estate, "estates.json", "estates")
	for people: String in state.estate_rules.get("buildings", {}).get("manor", {}).get("names", {}):
		if not state.cultures.has(people) and not state.families.has(people):
			problems.append("estates.json: the names of the manor mention \"%s\", which is neither a people nor a family in cultures.json." % people)
	for estate: String in state.estate_rules.get("buildings", {}).get("mill", {}).get("tolls", {}):
		_need(state.estate_rules.get("estates", {}), estate, "estates.json", "tolls")
	for country: String in countries:
		_need(state.clergy_rules.get("learning", {}), countries[country].get("learning", "few"), "countries.json", country)
	for kind: String in state.laws.get("views", {}):
		for group: String in state.laws.views[kind]:
			for law: String in state.laws.views[kind][group]:
				_need(state.laws.get(kind, {}), law, "laws.json", "views of %s" % group)
	for pair: String in state.distances:
		if pair != "_help":
			for culture in pair.split("+"):
				_need(state.cultures, culture, "cultures.json", "distance")
	for pair: String in state.caste_names:
		for culture in pair.split("+"):
			_need(state.cultures, culture, "castes.json", pair)
			_need(state.caste_names[pair], culture, "castes.json", pair)
		_need(state.caste_names[pair], "middle", "castes.json", pair)
	for family: String in state.families:
		if state.families[family].has("within"):
			_need(state.families, state.families[family].within, "cultures.json", family)
	for culture: String in state.cultures:
		var parents: Array = state.cultures[culture].get("parents", [])
		if state.cultures[culture].has("family"):
			_need(state.families, state.cultures[culture].family, "cultures.json", culture)
		elif parents.size() != 2 or str(parents[0]) >= str(parents[1]):
			problems.append("cultures.json: %s needs a family, or two parents in alphabetical order." % culture)
		for parent: String in parents:
			_need(state.cultures, parent, "cultures.json", culture)
		_check_varies(state, culture)
		var problem := Genes.problem_with(state.gene_slots, state.cultures[culture].genes)
		if problem != "":
			problems.append("cultures.json: the genes of %s have a mistake. %s." % [culture, problem])
		for trait_name: String in state.cultures[culture].get("prizes", {}):
			if Genes.slot_index(state, trait_name) < 0:
				problems.append("cultures.json: %s prizes \"%s\", which is not a trait in portraits.json." % [culture, trait_name])
			elif Genes.problem_with(state.gene_slots, Genes.with_letter(state.cultures[culture].genes, Genes.slot_index(state, trait_name), state.cultures[culture].prizes[trait_name])) != "":
				problems.append("cultures.json: %s prizes a %s that portraits.json does not list." % [culture, trait_name])
	var ways: Dictionary = state.ways.get("ways", {})
	for way: String in ways:
		for pop_class: String in ways[way].classes:
			_need(state.classes, pop_class, "ways.json", way)
		for job: String in ways[way].get("work", {}):
			_need(state.jobs, job, "ways.json", way)
	_check_mixing(state, ways)
	for culture: String in state.cultures:
		if state.cultures[culture].has("way"):
			_need(ways, state.cultures[culture].way, "cultures.json", culture)
		_need(state.goods, state.cultures[culture].get("favourite", ""), "cultures.json", culture)
	for good: String in state.intoxicant_rules.rules.goods + state.intoxicant_rules.rules.drinks:
		_need(state.goods, good, "intoxicants.json", "rules")
	for culture: String in state.intoxicant_rules.peoples:
		_need(state.cultures, culture, "intoxicants.json", "peoples")
	for culture: String in state.cultures:
		if state.cultures[culture].has("family") and not state.intoxicant_rules.peoples.has(culture):
			problems.append("intoxicants.json: \"%s\" has no habits." % culture)
		elif state.intoxicant_rules.peoples.has(culture):
			var habits := 0.0
			for good: String in state.intoxicant_rules.rules.goods:
				habits += state.intoxicant_rules.peoples[culture].get(good, 0.0)
			if absf(habits - 1.0) > 0.001:
				problems.append("intoxicants.json: the habits of \"%s\" add up to %.2f. They must add up to 1." % [culture, habits])
	_check_happenings(state, ways)
	for kind: String in state.settling_rules.get("kinds", {}):
		for pop_class: String in state.settling_rules.kinds[kind].classes:
			_need(state.classes, pop_class, "settling.json", kind)
	for way: String in state.settling_rules.get("ways", {}):
		_need(ways, way, "settling.json", "ways")
	for law: String in state.laws.get("border", {}):
		_need(state.settling_rules.get("answers", {}), state.laws.border[law].answer, "laws.json", law)
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		if entry.has("needs_way"):
			_need(ways, entry.needs_way, "jobs.json", job)
		_need(state.goods, entry.makes, "jobs.json", job)
		_need(state.classes, entry["class"], "jobs.json", job)
		if entry.has("institution"):
			_need(state.institution_rules.get("institutions", {}), entry.institution, "jobs.json", job)
		if entry.has("shares"):
			_need(state.jobs, entry.shares, "jobs.json", job)
		if entry.building == "mine":
			_need(state.deposit_rules.get("jobs", {}), job, "deposits.json", "jobs")
		if entry.has("opened_by") and not state.research_rules.get("techs", {}).values().any(func(tech: Dictionary) -> bool: return entry.opened_by in tech.get("opens", [])):
			problems.append("jobs.json: no tech in research.json opens \"%s\", which \"%s\" needs." % [entry.opened_by, job])
		if entry.has("closed_by") and not state.research_rules.get("techs", {}).values().any(func(tech: Dictionary) -> bool: return entry.closed_by in tech.get("opens", [])):
			problems.append("jobs.json: no tech in research.json opens \"%s\", which would end \"%s\"." % [entry.closed_by, job])
		for good: String in entry.uses.merged(entry.get("extras", {})):
			_need(state.goods, good, "jobs.json", job)
	_check_methods(state)
	for job: String in state.deposit_rules.get("jobs", {}):
		var deposit: Dictionary = state.deposit_rules.jobs[job]
		_need(state.jobs, job, "deposits.json", "jobs")
		_need(state.deposit_rules.kinds, deposit.usual, "deposits.json", job)
		for id: String in deposit.provinces:
			_need(state.deposit_rules.kinds, deposit.provinces[id], "deposits.json", id)
			if only_country == "":
				_need(provinces, id, "deposits.json", job)
	for tech: String in state.deposit_rules.rules.cheaper.keys() + [state.deposit_rules.rules.shaft_tech]:
		_need(state.research_rules.get("techs", {}), tech, "deposits.json", "rules")
	for pop_class: String in state.classes:
		var entry: Dictionary = state.classes[pop_class]
		for other: String in entry.can_become:
			_need(state.classes, other, "classes.json", pop_class)
		for tier: String in entry.needs:
			for good: String in entry.needs[tier]:
				if good != IntoxicantMechanic.NEED:
					_need(state.goods, good, "classes.json", pop_class)
		var shares := 0.0
		for good: String in entry.get("comforts", {}):
			if good != IntoxicantMechanic.NEED:
				_need(state.goods, good, "classes.json", pop_class)
			shares += entry.comforts[good]
		if entry.has("comforts") and absf(shares - 1.0) > 0.001:
			problems.append("classes.json: the comforts of \"%s\" add up to %.2f. They must add up to 1." % [pop_class, shares])
	for ruler: String in state.rulers:
		var taste: Dictionary = state.rulers[ruler].get("claims", {})
		if not taste.is_empty():
			_need(state.claims_rules.get("terms", {}), taste.get("terms", ""), "rulers.json", ruler)
			_need(state.claims_rules.get("how", {}), taste.get("how", ""), "rulers.json", ruler)
	for road: Dictionary in state.public_works.get("roads", []) + state.public_works.get("harbours", []) + state.public_works.get("defences", []) + state.public_works.get("granaries", []) + [state.public_works.get("governor", {"goods": {}})] + _trade_levels(state):
		for good: String in road.goods.merged(road.get("relay", {}).get("goods", {})):
			_need(state.goods, good, "public_works.json", road.name)
	for pop_class: String in state.public_works.get("crews", {}).get("classes", []):
		_need(state.classes, pop_class, "public_works.json", "crews")
	for pop_class: String in state.fuel_rules.get("gather", {}).get("classes", []):
		_need(state.classes, pop_class, "fuel.json", "gather")
	var numbers := {}   ## number -> province
	for id: String in provinces:
		var entry: Dictionary = provinces[id]
		if entry.owner != "":
			_need(countries, entry.owner, "provinces.json", id)
		if entry.number < 0 or entry.number > 32510:
			problems.append("provinces.json: the number of %s must be 0 to 32510." % id)
		if numbers.has(entry.number):
			problems.append("provinces.json: %s and %s have the same number." % [id, numbers[entry.number]])
		numbers[entry.number] = id
		for neighbour: String in entry.neighbours:
			_need(provinces, neighbour, "provinces.json", id)
			if provinces.has(neighbour) and not id in provinces[neighbour].neighbours:
				problems.append("provinces.json: %s lists %s as a neighbour, but not the other way round." % [id, neighbour])
		_need(state.public_works.get("travel", {}).get("ground", {}), entry.get("ground", ""), "provinces.json", id)
		for thing: String in entry.known_for:
			if not thing in FEATURES:
				_need(state.goods, thing, "provinces.json", id)
		for job: String in entry.slots:
			_need(state.jobs, job, "provinces.json", id)
		for group: Dictionary in entry.pops:
			if ":" in group.culture:
				_check_caste(state, group.culture, id)
			else:
				_need(state.cultures, group.culture, "provinces.json", id)
			for key: String in group:
				if key != "culture":
					_need(state.classes, key, "provinces.json", id)
				if state.classes.get(key, {}).get("owned", false) and not entry.pops.any(func(other: Dictionary) -> bool: return other.has("gentry")):
					problems.append("provinces.json: %s has enslaved people but no gentry to own them." % id)


func _check_caste(state: GameState, caste: String, province: String) -> void:
	## A caste is written as two distant peoples and a band, such as "castaran+nahuri:middle".
	var pair := caste.get_slice(":", 0).split("+")
	if pair.size() != 2 or pair[0] >= pair[1] or not caste.get_slice(":", 1) in CasteMechanic.BANDS:
		problems.append("provinces.json: \"%s\" in %s should be two peoples in alphabetical order and first, middle or second, such as \"castaran+nahuri:middle\"." % [caste, province])
		return
	for people in pair:
		_need(state.cultures, people, "provinces.json", province)


func _check_roads(state: GameState, provinces: Dictionary, roads: Array) -> void:
	for road: Dictionary in roads:
		var from: String = road.get("from", "")
		var to: String = road.get("to", "")
		if only_country == "":
			_need(provinces, from, "roads.json", "from")
			_need(provinces, to, "roads.json", "to")
		if provinces.has(from) and provinces.has(to) and not to in provinces[from].neighbours:
			problems.append("roads.json: %s and %s are not neighbours." % [from, to])
		if road.get("level", 0) < 1 or road.get("level", 0) > state.public_works.get("roads", []).size():
			problems.append("roads.json: the road from %s to %s has a level that public_works.json does not list." % [from, to])


func _check_rivers(state: GameState, provinces: Dictionary) -> void:
	for river: String in state.rivers:
		for id: String in state.rivers[river].provinces:
			_need(provinces, id, "rivers.json", river)
		for link: Array in state.rivers[river].links:
			for id: String in link:
				_need(state.rivers[river].provinces, id, "rivers.json", river)
	for lake: String in state.lakes:
		for id: String in state.lakes[lake].provinces:
			_need(provinces, id, "lakes.json", lake)
	for payer: String in state.water_rules.get("payers", {}):
		for kind: String in state.water_rules.payers[payer].kinds:
			_need(state.water_rules.projects, kind, "water.json", payer)


func _check_place_names(state: GameState, provinces: Dictionary) -> void:
	var used := {}   ## name -> the province that has it
	for id: String in provinces:
		used[provinces[id].name] = id
	for id: String in state.place_names:
		_need(provinces, id, "province_names.json", "names")
		for people: String in state.place_names[id]:
			if not state.cultures.has(people) and not state.families.has(people):
				problems.append("province_names.json: \"%s\" mentions \"%s\", which is neither a people nor a family in cultures.json." % [id, people])
			var name: String = state.place_names[id][people]
			if used.get_or_add(name, id) != id:
				problems.append("province_names.json: %s and %s would both be called \"%s\"." % [used[name], id, name])


func _check_varies(state: GameState, culture: String) -> void:
	var varies: Dictionary = state.cultures[culture].get("varies", {})
	for trait_name: String in varies:
		var slot := Genes.slot_index(state, trait_name)
		if slot < 0 or state.gene_slots[slot].part != "body":
			problems.append("cultures.json: %s varies in \"%s\", which is not a body trait in portraits.json." % [culture, trait_name])
			continue
		for letter: String in varies[trait_name]:
			var problem := Genes.problem_with(state.gene_slots, Genes.with_letter(state.cultures[culture].genes, slot, letter))
			if problem != "":
				problems.append("cultures.json: %s varies in %s. %s." % [culture, trait_name, problem])


func _check_trade(state: GameState, countries: Dictionary, sea: Dictionary) -> void:
	for country: String in countries:
		_need(state.rules.get("tariffs", {}), countries[country].get("tariff", ""), "countries.json", country)
	for side: String in ["buys", "sells"]:
		for good: String in state.homeland.get(side, {}):
			_need(state.goods, good, "homeland.json", side)
	for type: String in state.unit_types:
		for good: String in state.unit_types[type].get("carries", {}):
			_need(state.goods, good, "units.json", type)
	for people: String in state.tribe_rules.get("peoples", []):
		_need(state.cultures, people, "tribes.json", "peoples")
	for ground: String in state.tribe_rules.get("trade", {}):
		for good: String in state.tribe_rules.trade[ground]:
			_need(state.goods, good, "tribes.json", ground)
	for wave: Dictionary in state.arrivals:
		_need(state.cultures, wave.get("culture", ""), "arrivals.json", "waves")
		for country: String in wave.get("to", []) + wave.get("never", []):
			_need(countries, country, "arrivals.json", wave.get("culture", ""))
		for pop_class: String in wave.get("classes", {}):
			_need(state.classes, pop_class, "arrivals.json", wave.get("culture", ""))
	var companies: Dictionary = state.docks_rules.get("companies", {})
	for kind: String in companies:
		for pop_class: String in companies[kind].get("classes", {}):
			_need(state.classes, pop_class, "docks.json", kind)
		for estate: String in companies[kind].get("estates", {}):
			_need(state.estate_rules.get("estates", {}), estate, "docks.json", kind)
		if not (companies[kind].has("price") or companies[kind].has("fare") or companies[kind].has("crop")):
			problems.append("docks.json: \"%s\" needs a \"price\", a \"fare\" or a \"crop\"." % kind)
	for year: String in state.docks_rules.get("years", {}):
		var entry: Dictionary = state.docks_rules.years[year]
		for kind: String in entry.get("price", {}).keys() + entry.get("people", {}).keys() + ([entry.always] if entry.has("always") else []):
			_need(companies, kind, "docks.json", year)
	for culture: String in state.slave_trade.get("peoples", {}):
		_need(state.cultures, culture, "slave_trade.json", "peoples")
	for good: String in state.goods:
		if not state.goods[good].has("bulk"):
			problems.append("goods.json: %s has no bulk." % good)
	for list: String in ["to_west_edge", "distance"]:
		if sea.get(list, []).size() != sea.get("coasts", []).size():
			problems.append("sea.json: %s should have one entry for each coast." % list)


func _check_promises(state: GameState, countries: Dictionary, promises: Array) -> void:
	for promise: Dictionary in promises:
		_need(state.diplomacy_rules.pacts, promise.get("kind", ""), "countries.json", "promises")
		for country: String in promise.get("between", []):
			_need(countries, country, "countries.json", "promises")


func _check_first_clients(state: GameState, countries: Dictionary, provinces: Dictionary, clients: Array) -> void:
	for country: String in countries:
		for post: String in countries[country].get("factors", []):
			if only_country in ["", country]:
				_need(provinces, post, "countries.json", "factors")
	for client: Dictionary in clients:
		_need(countries, client.get("by", ""), "countries.json", "clients")
		_need(state.client_rules.types, client.get("type", ""), "countries.json", "clients")
		for id: String in client.get("provinces", []):
			if only_country == "":
				_need(provinces, id, "countries.json", "clients")
			if provinces.get(id, {}).get("owner", client.get("by", "")) != client.get("by", ""):
				problems.append("countries.json: %s cannot make a client of %s, which belongs to someone else." % [client.by, id])


func _check_histories(state: GameState, countries: Dictionary) -> void:
	for country: String in state.histories:
		_need(countries, country, "histories.json", "nations")
		var history: Dictionary = state.histories[country]
		for other: String in history.get("neighbours", {}):
			_need(countries, other, "histories.json", country)
		var before := -INF
		for event: Dictionary in history.get("timeline", []):
			if event.year < before or event.year >= state.rules.start.year:
				problems.append("histories.json: %s has %d in the wrong place. Years go from oldest to newest and end before %d." % [country, int(event.year), int(state.rules.start.year)])
			before = event.year


func _check_clients(state: GameState) -> void:
	for id: String in state.former_nations:
		_need(state.cultures, state.former_nations[id].people, "former_nations.json", id)
		for area: String in state.former_nations[id].areas:
			_need(state.areas, area, "former_nations.json", id)
	var types: Dictionary = state.client_rules.types
	for type: String in types:
		if state.diplomacy_rules.pacts.has(type):
			problems.append("clients.json: \"%s\" is the name of an agreement in diplomacy.json. Choose another." % type)
		_need(state.rulers, types[type].ruler, "clients.json", type)
		if types[type].has("becomes"):
			_need(types, types[type].becomes, "clients.json", type)
		if types[type].has("grows_from"):
			_need(types, types[type].grows_from.type, "clients.json", type)
		if types[type].has("seats"):
			_need(state.assembly_rules.seats, types[type].seats, "clients.json", type)
		if types[type].has("tariffs"):
			_need(state.rules.tariffs, types[type].tariffs, "clients.json", type)
		if types[type].has("learning"):
			_need(state.clergy_rules.learning, types[type].learning, "clients.json", type)
		if types[type].where.has("institution"):
			_need(state.institution_rules.institutions, types[type].where.institution, "clients.json", type)
		if types[type].where.has("class"):
			_need(state.classes, types[type].where["class"], "clients.json", type)
		for kind: String in types[type].get("laws", {}):
			_need(state.laws.menu, kind, "clients.json", type)
			_need(state.laws.get(kind, {}), types[type].laws[kind], "clients.json", type)
		for effect: String in types[type].get("effects", {}):
			_need(state.estate_rules.effect_words, effect, "clients.json", type)
		for list: String in ["grudges", "taking_back"]:
			for estate: String in types[type].get(list, {}):
				_need(state.estate_rules.estates, estate, "clients.json", type)
		for estate: String in types[type].estates:
			_need(state.estate_rules.estates, estate, "clients.json", type)
	for ruler: String in state.rulers:
		for type: String in state.rulers[ruler].get("client", []):
			_need(types, type, "rulers.json", ruler)
	for type: String in state.client_rules.rulers.otherwise + state.war_rules.demands.client.types:
		_need(types, type, "clients.json", "rulers")
	var alone: Dictionary = state.nation_rules.confederation
	for kind: String in alone.laws:
		_need(state.laws.menu, kind, "nations.json", "confederation")
		_need(state.laws.get(kind, {}), alone.laws[kind], "nations.json", "confederation")
	_need(state.laws.societies, alone.society, "nations.json", "confederation")
	for effect: String in state.nation_rules.breakaway.effects.keys() + alone.effects.keys():
		_need(state.estate_rules.effect_words, effect, "nations.json", "effects")
	for part: Dictionary in [state.nation_rules.breakaway, alone]:
		_need(state.assembly_rules.seats, part.seats, "nations.json", "seats")
	for ruler: String in state.nation_rules.breakaway.ruler.values() + [alone.ruler]:
		_need(state.rulers, ruler, "nations.json", "ruler")


func _check_faiths(state: GameState, countries: Dictionary) -> void:
	var faiths: Dictionary = state.faith_rules.get("faiths", {})
	for faith: String in faiths:
		for other: String in faiths[faith].related:
			_need(faiths, other, "faiths.json", faith)
	for list: String in ["by_people", "by_family"]:
		var followers: Dictionary = state.faith_rules.followers[list]
		for who: String in followers:
			_need(state.cultures if list == "by_people" else state.families, who, "faiths.json", list)
			for faith: String in followers[who] if followers[who] is Dictionary else [followers[who]]:
				_need(faiths, faith, "faiths.json", who)
	for country: String in state.faith_rules.states:
		_need(countries, country, "faiths.json", "states")
		_need(faiths, state.faith_rules.states[country].faith, "faiths.json", country)
	for kind: String in state.laws.menu:
		_need(state.revolt_rules.get("kinds", {}), state.laws.menu[kind].get("cause", "rights"), "laws.json", kind)


func _check_households(state: GameState) -> void:
	var rules: Dictionary = state.household_rules
	var known := {"by_people": state.cultures, "by_faith": state.faith_rules.faiths, "by_family": state.families}
	for list: String in known:
		for who: String in rules.customs[list]:
			_need(known[list], who, "households.json", list)
			_need(state.laws.household, rules.customs[list][who], "households.json", who)
	_need(state.laws.household, rules.customs.otherwise, "households.json", "otherwise")
	for law: String in state.laws.household:
		_need(rules.leaders.times, law, "households.json", "times")
		_need(rules.anger, law, "households.json", "anger")
	for id: String in rules.reasons:
		for pop_class: String in rules.reasons[id].get("classes", []):
			_need(state.classes, pop_class, "households.json", id)
		for custom: String in rules.reasons[id].get("customs", []):
			_need(state.laws.household, custom, "households.json", id)
		for faith: String in rules.reasons[id].get("faiths", []):
			_need(state.faith_rules.faiths, faith, "households.json", id)


func _check_institutions(state: GameState, countries: Dictionary) -> void:
	var institutions: Dictionary = state.institution_rules.institutions
	for id: String in institutions:
		var entry: Dictionary = institutions[id]
		for country: String in entry.get("starts_in", []):
			_need(countries, country, "institutions.json", id)
		for other: String in entry.get("needs", {}).get("holds", []) + entry.get("after", []):
			_need(institutions, other, "institutions.json", id)
		if entry.has("objects"):
			_need(state.estate_rules.estates, entry.objects, "institutions.json", id)
		for effect: String in entry.effects:
			_need(state.estate_rules.effect_words, effect, "institutions.json", id)
		if not entry.feeds.what in ["posts", "state_posts", "garrisons", "works", "harbours", "consciousness"]:
			for pop_class: String in String(entry.feeds.what).split("+"):
				_need(state.classes, pop_class, "institutions.json", id)
	for place: String in state.institution_rules.places:
		for id: String in state.institution_rules.places[place].holds:
			_need(institutions, id, "institutions.json", place)
	_need(institutions, state.rules.market.made_cheaper_with, "rules.json", "market")
	for kind: String in state.laws.menu:
		if state.laws.menu[kind].has("needs_institution"):
			_need(institutions, state.laws.menu[kind].needs_institution, "laws.json", kind)
		for law: String in state.laws[kind]:
			if state.laws[kind][law].has("needs_institution"):
				_need(institutions, state.laws[kind][law].needs_institution, "laws.json", law)
			for effect: String in state.laws[kind][law].get("effects", {}):
				_need(state.estate_rules.effect_words, effect, "laws.json", law)


func _check_mixing(state: GameState, ways: Dictionary) -> void:
	var rules := state.mixing_rules
	if not rules.has("origins") or not rules.has("suits") or not rules.has("marriages"):
		return   ## Already told.
	for origin: String in rules.origins:
		if rules.origins[origin].has("way"):
			_need(ways, rules.origins[origin].way, "mixing.json", origin)
	for culture: String in rules.get("peoples", {}):
		_need(state.cultures, culture, "mixing.json", "peoples")
		_need(rules.get("apart", {}).get("customs", {}), str(rules.peoples[culture]), "mixing.json", culture)
	for list: String in ["traders", "town", "country"]:
		for pop_class: String in rules.marriages[list]:
			_need(state.classes, pop_class, "mixing.json", list)
	for custom: String in ["table", "homes"]:
		for letter: String in state.gene_slots[Genes.slot_index(state, custom)].letters:
			_need(rules.suits.get(custom, {}), letter, "mixing.json", "suits, %s" % custom)


func _check_happenings(state: GameState, ways: Dictionary) -> void:
	## Events and decisions share their conditions and effects.
	var events: Dictionary = state.events.get("events", {})
	for id: String in events:
		var event: Dictionary = events[id]
		if event.about.has("way"):
			_need(ways, event.about.way, "events.json", id)
		_need(event.answers, event.otherwise, "events.json", id)
		for culture: String in event.get("wordings", {}):
			_need(state.cultures, culture, "events.json", id)
		for standing: String in event.when.get("standing_in", []):
			_need(state.standing.standings, standing, "events.json", id)
		if event.has("at_once"):
			_check_effects(state, event.at_once, "events.json", id)
			continue
		if event.answers.size() < 2:
			problems.append("events.json: %s needs at least two answers." % id)
		for choice: String in event.answers:
			_check_effects(state, event.answers[choice].effects, "events.json", id)
	for custom: String in state.customs.get("customs", {}):
		_need(state.estate_rules.get("estates", {}), state.customs.customs[custom].estate, "customs.json", custom)
		for effect: String in state.customs.customs[custom].effects:
			_need(state.customs.get("words", {}), effect, "customs.json", custom)
	for id: String in state.decisions:
		if state.decisions[id].has("news"):
			_need(state.news, state.decisions[id].news, "decisions.json", id)
		for standing: String in state.decisions[id].shown.get("standing_in", []) + state.decisions[id].needs.get("standing_in", []):
			_need(state.standing.standings, standing, "decisions.json", id)
		_check_effects(state, state.decisions[id].effects, "decisions.json", id)


func _check_effects(state: GameState, effects: Array, file: String, id: String) -> void:
	if effects.is_empty():
		problems.append("%s: %s has an answer without an effect." % [file, id])
	for effect: Dictionary in effects:
		if effect.has("old"):
			_need(state.standing.standings, effect.old, file, id)
		if effect.type == "quarrel":
			_need(state.settling_rules.get("answers", {}), effect.answer, file, id)
		for estate: String in effect.get("estates", []):
			_need(state.estate_rules.estates, estate, file, id)


func _need(known: Dictionary, key: String, file: String, where: String) -> void:
	if not known.has(key):
		problems.append("%s: \"%s\" mentions \"%s\", which does not exist." % [file, where, key])


func _trade_levels(state: GameState) -> Array:
	## Every level of every trade building in markets.json.
	var result := []
	for levels: Array in state.market_rules.get("works", {}).values():
		result += levels
	return result


func _check_methods(state: GameState) -> void:
	var opened := []
	for tech: Dictionary in state.research_rules.get("techs", {}).values():
		opened.append_array(tech.get("opens", []))
	for site: String in state.method_rules.get("trades", {}):
		var trade: Dictionary = state.method_rules.trades[site]
		_need(state.jobs, site, "methods.json", "trades")
		for job: String in trade.get("output", {}):
			_need(state.jobs, job, "methods.json", site)
		if trade.has("starts"):
			_need(state.method_rules.get("methods", {}), trade.starts, "methods.json", site)
		if trade.has("machines") and not trade.machines in opened:
			problems.append("methods.json: no tech in research.json opens \"%s\", which \"%s\" needs." % [trade.machines, site])
	_need(state.institution_rules.institutions, state.method_rules.owners.abroad_needs, "methods.json", "owners")
	for method: String in state.method_rules.get("methods", {}):
		for good: String in state.method_rules.methods[method].upkeep.merged(state.method_rules.methods[method].get("goods", {})):
			_need(state.goods, good, "methods.json", method)


func _check_techs(state: GameState, countries: Dictionary) -> void:
	var techs: Dictionary = state.research_rules.get("techs", {})
	for tech: String in techs:
		if techs[tech].has("institution") and not techs[tech].has("waits_for"):
			_need(state.institution_rules.get("institutions", {}), techs[tech].institution, "research.json", tech)
		for before: String in techs[tech].get("after", []):
			_need(techs, before, "research.json", tech)
		for effect: String in techs[tech].get("effects", {}):
			_need(state.estate_rules.get("effect_words", {}), effect, "research.json", tech)
		for country: String in techs[tech].get("starts_in", []):
			_need(countries, country, "research.json", tech)
	var placed := []
	for branch: Dictionary in state.research_rules.get("branches", []):
		for row: Array in branch.rows:
			for tech: String in row:
				_need(techs, tech, "research.json", branch.name)
			placed.append_array(row)
	for tech: String in techs:
		if placed.count(tech) != 1:
			problems.append("research.json: \"%s\" must stand in one row under branches, so that the Techs window can show it." % tech)
	for type: String in state.unit_types:
		if state.unit_types[type].has("tech"):
			_need(techs, state.unit_types[type].tech, "units.json", type)
		for good: String in state.unit_types[type].get("keeps", {}):
			_need(state.goods, good, "units.json", type)
	for pattern: String in state.pattern_rules.get("patterns", {}):
		var entry: Dictionary = state.pattern_rules.patterns[pattern]
		if entry.has("tech"):
			_need(techs, entry.tech, "patterns.json", pattern)
		if entry.has("until"):
			_need(techs, entry.until, "patterns.json", pattern)
		for good: String in entry.needs:
			_need(state.goods, good, "patterns.json", pattern)
	for country: String in state.research_rules.get("literacy", {}).get("starts", {}):
		if country != "other":
			_need(countries, country, "research.json", "starts")
