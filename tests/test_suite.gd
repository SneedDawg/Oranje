class_name TestSuite
extends RefCounted
## Checks that the rules do what they should. Every function starting with "test_" is run.

var results: Array[Dictionary] = []   ## Each: {name, passed, detail}
var _failures: Array[String] = []


func run() -> bool:
	## Returns true if everything passed.
	var all_passed := true
	for method: Dictionary in get_method_list():
		if not method.name.begins_with("test_"):
			continue
		_failures.clear()
		call(method.name)
		var passed := _failures.is_empty()
		all_passed = all_passed and passed
		results.append({"name": method.name.trim_prefix("test_").replace("_", " "), "passed": passed,
			"detail": "; ".join(_failures)})
	return all_passed


func _check(condition: bool, detail: String) -> void:
	if not condition:
		_failures.append(detail)


func _close(value: float, expected: float, what: String, tolerance := 0.001) -> void:
	_check(absf(value - expected) <= tolerance, "%s was %f, expected %f" % [what, value, expected])


func _new_game() -> GameState:
	## Merrow on its own, so that each rule can be checked quickly and without neighbours.
	return _load("merrow")


func _touching(state: GameState) -> GameState:
	## Lets five provinces of Merrow border on each other and on nothing else, for tests of marches and roads.
	var links := {"port_merrow": ["aldermoor", "saltreach", "wendlow"], "aldermoor": ["port_merrow", "highfell", "wendlow"],
		"highfell": ["aldermoor", "wendlow"], "saltreach": ["port_merrow", "wendlow"], "wendlow": ["port_merrow", "aldermoor", "highfell", "saltreach"]}
	for id: String in links:
		state.provinces[id].neighbours.assign(links[id])
	state.revolt_rules.scale.regional_provinces = 2
	state.revolt_rules.scale.regional_share = 0.1
	return state


func _whole_world() -> GameState:
	return _load("")


func _load(only_country: String) -> GameState:
	var loader := DataLoader.new()
	loader.only_country = only_country
	var state := loader.new_game()
	_check(state != null, "data files have problems: " + ", ".join(loader.problems))
	return state


func _player(state: GameState) -> Country:
	return state.countries[state.player]


func _first_pop(state: GameState, province: String, pop_class: String) -> Pop:
	for pop: Pop in state.provinces[province].pops:
		if pop.pop_class == pop_class:
			return pop
	return null


# --- Data files ---

func test_data_files_load() -> void:
	var state := _new_game()
	_check(state.provinces.size() >= 2, "expected at least two provinces")
	_check(state.total_population() > 0.0, "nobody lives here")


func test_the_files_are_in_order() -> void:
	_check(FileCheck.run().is_empty(), "run tests/check_files.gd to see what is wrong")


func test_mistakes_in_data_are_told() -> void:
	var goods: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/goods.json"))
	goods.goods.wool.erase("base_price")
	goods.goods.salt.bulk = "heavy"
	goods.goods.fish["spoilige"] = 0.1
	var told := "\n".join(DataShapes.check_file("goods.json", goods))
	for what: String in ["\"wool\" has no \"base_price\"", "\"bulk\" of \"salt\"", "Did you mean \"spoilage\""]:
		_check(told.contains(what), "did not say: " + what)
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	rules.harvest.erase("rolls")
	_check(not DataShapes.check_file("rules.json", rules).is_empty(), "did not miss a setting")
	_check(FileCheck.repeated_keys('{"a": {"x": 1, "x": 2}, "b": {"x": 3}}').size() == 1, "did not see a name that stands twice")


func test_every_condition_and_effect_is_known() -> void:
	var help: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events.json"))
	for what: String in DataShapes.CONDITIONS:
		_check(help.when_help.contains(what), what + " is not explained in events.json")
	for what: String in DataShapes.EFFECTS:
		_check((help.effects_help + _decisions_help()).contains(what), what + " is not explained")


func _decisions_help() -> String:
	return FileAccess.get_file_as_string("res://data/decisions.json")


func test_cloth_works_share_their_places() -> void:
	var state := _new_game()
	var home: Province = state.provinces.port_merrow
	home.pops.clear()
	_people_of(state, home.id, "tamrin", "labourers", 3)
	home.pops[0].job = "cloth_works"
	home.pops[1].job = "linen_works"
	home.pops[2].job = "cotton_works"
	home.slots.cloth_works = 4
	for job in ["cloth_works", "linen_works", "cotton_works"]:
		_check(is_equal_approx(WorkMechanic.free_places(state, home, job), 100.0), "%s has the wrong free places" % job)
	state.countries.merrow.treasury = 100000.0
	_check(Commands.build(state, "merrow", home.id, "cotton_works") == "", "could not build")
	_check(home.construction[0].job == "cloth_works", "built something other than cloth works")


func test_a_manufactory_makes_more_and_pays_its_owner() -> void:
	var state := _new_game()
	var home: Province = state.provinces.port_merrow
	var country: Country = state.countries.merrow
	country.treasury = 100000.0
	home.pops.clear()
	_people_of(state, home.id, "tamrin", "labourers", 5)
	for pop in home.pops:
		pop.job = "cloth_works"
	home.slots.cloth_works = 5
	var before := MethodMechanic.output(state, home, "cloth_works")
	_check(Commands.improve_works(state, "merrow", home.id, "cloth_works") == "", "could not pay for a manufactory")
	home.construction[0].days_left = 1
	BuildingMechanic.run_day(state)
	_close(MethodMechanic.output(state, home, "cloth_works"), before * 1.25, "output of a manufactory")
	home.trades.cloth_works.owned = {"state": 100.0}
	home.trades.cloth_works.costs = 50.0
	_close(MethodMechanic.owners_take(state, home, "cloth_works", 1050.0, 1.0), 800.0, "what the workers keep")
	WorksOwnerMechanic.pay(state, country)
	_close(country.budget["State works"], 200.0, "what the state receives")
	_check(Commands.improve_works(state, "merrow", home.id, "cloth_works") != "", "machines came without the factory system")
	_check(Commands.set_material(state, "merrow", home.id, "cloth_works", "linen_works") == "", "could not fix the material")
	_check(home.workers_in("linen_works") == 500.0 and MethodMechanic.is_barred(state, home, "cotton_works"), "the choice of material did nothing")


func test_works_have_owners_who_can_change() -> void:
	var state := _new_game()
	var home: Province = state.provinces.port_merrow
	var country: Country = state.countries.merrow
	country.treasury = 100000.0
	home.slots.cloth_works = 3
	home.trades.cloth_works.owned = {"merchants": 8400.0}
	home.trades.cloth_works.usual = 70.0
	_check(Commands.build(state, "merrow", home.id, "cloth_works", 2) == "", "could not build")
	home.construction[0].days_left = 1
	BuildingMechanic.run_day(state)
	_check(home.slots.cloth_works == 5, "two levels were not added")
	_close(WorksOwnerMechanic.stakes(home, "cloth_works").merchants, 0.6, "stake of the merchants")
	_close(MethodMechanic.size_gain(state, home, "cloth_works"), 1.08, "gain from size")
	country.estates.merchants.purse = 1000000.0
	_check(Commands.sell_works(state, "merrow", home.id, "cloth_works") == "", "could not sell")
	_check(WorksOwnerMechanic.stakes(home, "cloth_works").keys() == ["merchants"], "the state still owns a part")
	home.trades.cloth_works.owned["abroad verhaven"] = 5600.0
	var purse: float = country.estates.merchants.purse
	_check(Commands.buy_out_works(state, "merrow", home.id, "cloth_works", "merchants") == "" and country.estates.merchants.purse > purse, "could not buy out")
	_check(Commands.seize_works(state, "merrow", home.id, "cloth_works", "abroad verhaven") == "", "could not seize")
	_check(WarMechanic.cause(state, "verhaven", "merrow", "payment", "") != "", "seizing gave no cause for war")
	_check(WorksOwnerMechanic.problem(state, country, "merchants") != "", "merchants still build after a seizure")


func test_foreign_merchants_build_and_take_their_profit_home() -> void:
	var state := _whole_world()
	var home: Province = state.provinces.port_merrow
	var merrow: Country = state.countries.merrow
	var verhaven: Country = state.countries.verhaven
	var payer := "abroad verhaven"
	_check(WorksOwnerMechanic.problem(state, merrow, payer) != "", "the law did not stop them")
	merrow.works_law = "foreign"
	_check(WorksOwnerMechanic.problem(state, merrow, payer) == "", WorksOwnerMechanic.problem(state, merrow, payer))
	_check(home in WorksOwnerMechanic.reach(state, merrow, payer), "they do not reach Port Merrow")
	verhaven.estates.merchants.purse = 50000.0
	verhaven.estates.merchants.project = {"type": "works", "province": home.id, "host": "merrow", "job": "cloth_works", "levels": 2, "payer": payer, "to": "", "people": 0.0, "since": 0, "cost": 5600.0}
	EstateProjects._begin(state, verhaven, "merchants")
	home.construction[-1].days_left = 1
	BuildingMechanic.run_day(state)
	home.trades.cloth_works.earned = 700.0
	var before := _merchants_income(verhaven)
	WorksOwnerMechanic.pay(state, merrow)
	_check(home.slots.cloth_works == 7 and WorksOwnerMechanic.stakes(home, "cloth_works").has(payer), "they own nothing")
	_check(_merchants_income(verhaven) > before + 150.0, "their profit did not come home")


func _merchants_income(country: Country) -> float:
	var total := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if pop.pop_class == "merchants":
				total += pop.income * pop.size
	return total


func test_weavers_choose_the_best_paid_material() -> void:
	var state := _new_game()
	var home: Province = state.provinces.port_merrow
	home.pops.clear()
	home.slots.cloth_works = 5
	home.slots.salt_pan = 0
	home.slots.fishery = 0
	home.slots.distillery = 0
	home.slots.sugar_works = 0
	_people_of(state, home.id, "tamrin", "labourers", 5)
	var market := state.market_at(home)
	for good in ["wool", "fiber", "cotton"]:
		market.spare[good] = 100000.0
	market.prices.wool = 3.0
	market.prices.fiber = 3.0
	WorkMechanic.assign_jobs(state)
	_check(home.workers_in("cotton_works") == 500.0, "weavers ignored cheap cotton")


func test_every_good_has_a_source_and_a_use() -> void:
	var state := _new_game()
	var made := {}
	var used := {}
	for job: Dictionary in state.jobs.values():
		made[job.makes] = true
		for good: String in job.uses:
			used[good] = true
	for pop_class: Dictionary in state.classes.values():
		for tier: Dictionary in pop_class.needs.values():
			for good: String in tier:
				used[good] = true
	for good: String in state.intoxicant_rules.rules.goods:
		used[good] = true
	used["weapons"] = true
	used["gunpowder"] = true
	for good: String in ["horses", "cannon", "uniforms"]:   ## Only soldiers use them.
		used[good] = true
	for good: String in state.goods:
		_check(made.has(good), good + " is never made")
		_check(used.has(good), good + " is never used")


# --- Population ---

func test_births_match_the_rules() -> void:
	var state := _new_game()
	var pop: Pop = state.provinces.values()[0].pops[0]
	pop.living_standard = 1.0
	pop.expected = 1.0
	_close(PopulationMechanic.birth_rate(state, pop), state.rules.births_and_deaths.births_yearly / 12.0, "birth rate", 1e-6)


func test_better_life_means_more_births() -> void:
	var state := _new_game()
	var pop: Pop = state.provinces.values()[0].pops[0]
	pop.living_standard = 0.6
	var poor := PopulationMechanic.birth_rate(state, pop)
	pop.living_standard = 1.4
	_check(PopulationMechanic.birth_rate(state, pop) > poor, "births did not rise")


func test_wealthy_people_have_more_children_even_when_used_to_it() -> void:
	var state := _new_game()
	var pop: Pop = state.provinces.values()[0].pops[0]
	var births := {}
	for life: Array in [[1.0, 0.9], [1.5, 1.125], [1.0, 1.125], [0.7, 2.0]]:
		pop.living_standard = life[0]
		pop.expected = life[1]
		births[life] = PopulationMechanic.birth_rate(state, pop) * 12.0
	_check(births[[1.5, 1.125]] > births[[1.0, 0.9]] + 0.01, "wealth hardly pays")
	_check(births[[1.0, 1.125]] < births[[1.0, 0.9]], "nobody minds a fall")
	_close(births[[0.7, 2.0]], state.rules.births_and_deaths.births_yearly - 0.03 * 0.5 * 0.3 - state.rules.births_and_deaths.births_lost_to_expectations_most, "births of a fallen pop", 1e-5)


func test_each_people_has_a_favourite_comfort() -> void:
	var state := _new_game()
	var usual := MarketMechanic.comfort_shares(state, state.home_market(state.countries.merrow), "farmers")
	var liked := MarketMechanic.comfort_shares(state, state.home_market(state.countries.merrow), "farmers", "tobacco")
	_check(liked.tobacco > usual.tobacco * 1.5 and liked.clothes < usual.clothes, "the favourite does not count for more")
	_check(MarketMechanic.comfort_shares(state, state.home_market(state.countries.merrow), "gentry", "tobacco").has("tobacco"), "gentry do not share the taste of their people")
	var total := 0.0
	for good: String in liked:
		total += liked[good]
	_close(total, 1.0, "shares")
	state.cultures["tamrin+haverin"] = {"parents": ["tamrin", "haverin"], "mixed": true}
	_check(MarketMechanic.favourite_of(state, "tamrin+haverin") == state.cultures.tamrin.favourite, "mixed families have no taste")


func test_fed_pops_grow_and_starving_pops_shrink() -> void:
	var state := _new_game()
	var pop: Pop = state.provinces.values()[0].pops[0]
	pop.living_standard = 1.0
	pop.food = 1.0
	_check(PopulationMechanic.birth_rate(state, pop) > PopulationMechanic.death_rate(state, pop), "a fed pop should grow")
	pop.food = 0.0
	_check(PopulationMechanic.birth_rate(state, pop) < PopulationMechanic.death_rate(state, pop), "a starving pop should shrink")


func test_population_change_equals_births_minus_deaths() -> void:
	var state := _new_game()
	for rule: String in ["chance_yearly", "extra_chance_when_crowded", "spread_chance_monthly", "chance_per_1000", "spread_per_1000", "sea_chance_monthly"]:
		state.rules.disease[rule] = 0.0
	var expected := 0.0
	for province: Province in state.provinces.values():
		for pop in province.pops:
			expected += pop.size * (1.0 + PopulationMechanic.birth_rate(state, pop) - PopulationMechanic.death_rate(state, pop))
	PopulationMechanic.run(state)
	_close(state.total_population(), expected, "population", 0.01)


func test_an_outbreak_kills() -> void:
	var state := _new_game()
	state.rules.disease.chance_yearly = 12.0
	var before := state.total_population()
	PopulationMechanic.run(state)
	_check(state.total_population() < before * 0.995, "an outbreak should kill")


func test_merging_keeps_everyone() -> void:
	var state := _new_game()
	var pops: Array[Pop] = state.provinces.values()[0].pops
	pops[0].size = 400.0
	pops[1].size = 20.0
	var before := state.total_population()
	PopulationMechanic.tidy_pops(state)
	_close(state.total_population(), before, "population", 0.01)
	for pop in pops:
		_check(pops.filter(func(other: Pop) -> bool: return other.culture == pop.culture and other.pop_class == pop.pop_class and other.faith == pop.faith and other.job == pop.job).size() == 1, "matching pops did not merge")


func test_a_small_group_keeps_its_looks_when_it_joins() -> void:
	var state := _new_game()
	var province := _empty_province(state)
	var pops := _people_of(state, "wendlow", "tamrin", "farmers", 2)
	pops[0].size = 900.0
	pops[0].genes = Genes.with_letter(pops[0].genes, 1, "2")
	pops[1].genes = Genes.with_letter(pops[1].genes, 1, "6")
	PopulationMechanic.tidy_pops(state)
	_check(province.pops.size() == 1, "they did not merge")
	var pop := province.pops[0]
	_check(pop.genes[1] == "2", "a small group changed the look of everyone")
	_close(Looks.share(pop, 1, "6"), 0.1, "share of copper hair")
	var more := _people_of(state, "wendlow", "tamrin", "farmers", 1)
	more[0].size = 990.0
	more[0].genes = Genes.with_letter(pops[1].genes, 1, "6")
	PopulationMechanic.tidy_pops(state)
	_check(province.pops[0].genes[1] == "6", "the most common look does not show")


func test_portions_keep_the_pace_and_lose_nobody() -> void:
	var state := _new_game()
	var province := _empty_province(state)
	var pop := _people_of(state, "wendlow", "tamrin", "farmers", 1)[0]
	pop.size = 500.0
	var total := 0.0
	for i in 4000:
		var people := Portions.how_many(state, pop, 0.01)
		_check(people == 0.0 or people >= 20.0, "%f people acted alone" % people)
		total += people
	_close(total / 4000.0, 5.0, "people a month", 1.0)
	Portions.take(state, pop, 40.0, true)
	_close(province.population(), 500.0, "people after a part left")
	_check(province.pops.size() == 2 and province.pops[1].size == 40.0, "no part was taken")


func test_moving_and_mixing_keeps_everyone() -> void:
	var state := _new_game()
	state.rules.migration.chance_yearly = 50.0
	state.rules.migration.max_chance_yearly = 12.0
	var before := state.total_population()
	var home := (state.provinces.port_merrow as Province).population()
	Simulation.new(state).advance_months(1)
	before = state.total_population()
	home = (state.provinces.port_merrow as Province).population()
	MigrationMechanic.run(state)
	ClassMechanic.run(state)
	AssimilationMechanic.run(state)
	_close(state.total_population(), before, "population", 0.01)
	_check((state.provinces.port_merrow as Province).population() != home, "nobody moved")


# --- Culture ---

func _people_of(state: GameState, province: String, culture: String, pop_class: String, count: int) -> Array[Pop]:
	## Adds newly settled pops of 100.
	var added: Array[Pop] = []
	for i in count:
		added.append(state.add_pop(culture, state.cultures[culture].genes, pop_class, province, 100.0))
	return added


func _empty_province(state: GameState) -> Province:
	var province: Province = state.provinces.wendlow
	province.pops.clear()
	return province


func _chance(state: GameState, pop: Pop) -> float:
	var pull := AssimilationMechanic.strongest_pull(state, pop, AssimilationMechanic.pulls_on(state, pop.pop_class, AssimilationMechanic.count_people(state.provinces[pop.province].pops)))
	return AssimilationMechanic.monthly_chance(state, pop, pull.lead, pull.closeness)


func test_assimilation_needs_a_majority() -> void:
	var state := _new_game()
	_empty_province(state)
	var pop := _people_of(state, "wendlow", "tamrin", "farmers", 5)[0]
	_people_of(state, "wendlow", "ostren", "farmers", 5)
	_close(_chance(state, pop), 0.0, "chance between equals")
	_people_of(state, "wendlow", "ostren", "farmers", 2)
	var small_lead := _chance(state, pop)
	_people_of(state, "wendlow", "ostren", "farmers", 20)
	_check(small_lead > 0.0 and _chance(state, pop) > small_lead, "a bigger lead should assimilate faster")


func test_foreign_gentry_hardly_assimilate_to_farmers() -> void:
	var state := _new_game()
	_empty_province(state)
	var farmer := _people_of(state, "wendlow", "tamrin", "farmers", 1)[0]
	var gentry := _people_of(state, "wendlow", "tamrin", "gentry", 1)[0]
	_people_of(state, "wendlow", "ostren", "farmers", 40)
	_check(_chance(state, gentry) < _chance(state, farmer) * 0.1, "gentry assimilated too easily")
	_check(_chance(state, gentry) > 0.0, "a tiny elite should still change in the end")


func test_merchants_look_up_to_the_gentry() -> void:
	var state := _new_game()
	_empty_province(state)
	var merchant := _people_of(state, "wendlow", "ostren", "merchants", 1)[0]
	_people_of(state, "wendlow", "ostren", "farmers", 6)
	_people_of(state, "wendlow", "tamrin", "gentry", 3)
	var pull := AssimilationMechanic.strongest_pull(state, merchant, AssimilationMechanic.pulls_on(state, "merchants", AssimilationMechanic.count_people(state.provinces.wendlow.pops)))
	_check(pull.culture == "tamrin", "the merchant ignored the ruling gentry")


func test_work_roots_and_service_change_the_pace() -> void:
	var state := _new_game()
	var pop := Pop.new()
	pop.pop_class = "farmers"
	pop.job = "grain_farm"
	var on_farm := ContactMechanic.pace(state, pop)
	pop.pop_class = "labourers"
	pop.job = "cloth_works"
	_check(ContactMechanic.pace(state, pop) > on_farm, "works should mix people faster than farms")
	pop.job = ""
	pop.unit = 1
	_check(ContactMechanic.pace(state, pop) > 1.0, "garrisons should mix faster")
	pop.unit = 0
	pop.veteran = true
	_check(ContactMechanic.pace(state, pop) > 1.0, "disbanded soldiers should mix faster")
	var newcomer := AssimilationMechanic.roots(state, pop)
	pop.months_here = 1200
	_check(newcomer > AssimilationMechanic.roots(state, pop), "newcomers should change faster than old communities")


func test_assimilation_changes_customs_but_not_the_body() -> void:
	var state := _new_game()
	_empty_province(state)
	state.rules.assimilation.chance_yearly = 100000.0
	var pop := _people_of(state, "wendlow", "tamrin", "farmers", 1)[0]
	_people_of(state, "wendlow", "ostren", "farmers", 5)
	AssimilationMechanic.run(state)
	_check(pop.culture == "ostren", "the pop did not assimilate")
	_check(pop.genes == state.cultures.tamrin.genes.substr(0, 5) + state.cultures.ostren.genes.substr(5, 5) + state.cultures.tamrin.genes.substr(10, 3) + state.cultures.ostren.genes.substr(13), "unexpected genes: " + pop.genes)


# --- Blending ---

func _blend_for(state: GameState, months: int) -> void:
	for i in months:
		state.calendar.month += 1
		if state.calendar.month > 12:
			state.calendar.month = 1
			state.calendar.year += 1
		BlendingMechanic.run(state)
		PopulationMechanic.tidy_pops(state)


func _two_peoples(state: GameState) -> Province:
	var province := _empty_province(state)
	_people_of(state, "wendlow", "tamrin", "farmers", 50)
	_people_of(state, "wendlow", "veshari", "farmers", 50)
	return province


func test_blending_mixes_evenly_and_loses_nobody() -> void:
	var state := _new_game()
	var province := _two_peoples(state)
	_blend_for(state, 300)
	var people := province.people_by("culture")
	_close(province.population(), 10000.0, "people", 0.1)
	_check(people.size() == 3, "expected two peoples and one mixed group")
	_close(people.tamrin, people.veshari, "Tamrin and Veshari left", 1.0)
	_check(people.tamrin < 5000.0, "nobody married")


func test_separation_stops_blending() -> void:
	var state := _new_game()
	var province := _two_peoples(state)
	Commands.set_marriage_law(state, state.player, "separation")
	_blend_for(state, 300)
	_check(province.people_by("culture").size() == 2, "families mixed under Separation")


func test_encouragement_blends_faster() -> void:
	var left := {}
	for law: String in ["tolerance", "encouraged"]:
		var state := _new_game()
		var province := _two_peoples(state)
		Commands.set_marriage_law(state, state.player, law)
		_blend_for(state, 240)
		left[law] = province.people_by("culture").tamrin
	_check(left.encouraged < left.tolerance, "the law made no difference")


func test_classes_rarely_marry_across_ranks() -> void:
	var mixed := {}
	for pop_class: String in ["farmers", "gentry"]:
		var state := _new_game()
		_empty_province(state)
		_people_of(state, "wendlow", "tamrin", pop_class, 20)
		_people_of(state, "wendlow", "veshari", "farmers", 20)
		_blend_for(state, 400)
		mixed[pop_class] = 4000.0
		var people: Dictionary = state.provinces.wendlow.people_by("culture")
		mixed[pop_class] -= people.tamrin + people.veshari
	_check(mixed.farmers > 0.0 and mixed.gentry < mixed.farmers * 0.2, "gentry mixed %d, farmers %d" % [mixed.gentry, mixed.farmers])


func test_mixed_families_become_a_people() -> void:
	var state := _new_game()
	var province := _two_peoples(state)
	_blend_for(state, 720)
	var born := ""
	for culture: String in province.people_by("culture"):
		if state.cultures[culture].has("born"):
			born = culture
	_check(born != "", "no new culture")
	if born == "":
		return
	var name: String = state.cultures[born].name
	state.cultures[born].name = ""
	_check(name != "" and not PeopleNames.too_close(state, name), "%s sounds like another people" % name)
	var customs := {}
	for pop in province.pops:
		if pop.culture == born:
			customs[pop.genes.substr(5, 5)] = true
	_check(customs.size() == 1, "the new people do not share their customs")
	_check(Commands.rename_culture(state, born, "Greens") == "" and state.cultures[born].name == "Greens", "could not rename")
	_check(Commands.rename_culture(state, born, "Tamrin") != "", "two cultures got the same name")


func test_how_families_met_decides_their_people() -> void:
	var state := _new_game()
	var province := _empty_province(state)
	_people_of(state, "wendlow", "tamrin", "merchants", 6)
	_people_of(state, "wendlow", "veshari", "farmers", 44)
	_blend_for(state, 240)
	_check(OriginMechanic.of(province, ["tamrin", "veshari"]) == "trade", "merchants far from home did not found a people of traders")
	_check(OriginMechanic.kind_of(state, "enslaved", "merchants") == "bondage" and OriginMechanic.kind_of(state, "artisans", "labourers") == "town", "wrong kinds of marriage")
	for origin: String in ["trade", "bondage"]:
		var letters := {}
		for i in 200:
			var customs := OriginMechanic.settle_customs(state, province, ["tamrin", "veshari"], state.cultures.tamrin.genes, origin)
			for custom: String in ["garment", "table"]:
				var slot := Genes.slot_index(state, custom)
				letters[custom] = letters.get(custom, 0) + int(customs.genes[slot] == state.cultures.tamrin.genes[slot])
		if origin == "trade":
			_close(letters.garment / 200.0, 0.8, "share that dress like the traders", 0.12)
			_close(letters.table / 200.0, 0.2, "share that eat like the traders", 0.12)


func test_faith_custom_and_law_keep_peoples_apart() -> void:
	var state := _new_game()
	var province := _empty_province(state)
	_people_of(state, "wendlow", "tamrin", "farmers", 30)
	_people_of(state, "wendlow", "halmric", "farmers", 30)
	var rate := func(a: String, b: String) -> float:
		var pops := state.everyone_in(province)
		return BondsMechanic.times(BondsMechanic.marriage(state, province, a, b, AssimilationMechanic.count_people(pops), BondsMechanic.faiths_of(pops)))
	var before: float = rate.call("tamrin", "halmric")
	_check(before < 0.05, "a closed people married out at %f" % before)
	var country: Country = state.countries[province.owner]
	country.exceptions["halmric"] = "tolerated"
	state.known_standings.clear()
	var tolerated: float = rate.call("tamrin", "halmric")
	country.exceptions["halmric"] = "outlawed"
	state.known_standings.clear()
	_close(rate.call("tamrin", "halmric"), tolerated * 0.2, "marriages of the outlawed", 0.001)
	country.exceptions["halmric"] = "tolerated"
	state.known_standings.clear()
	country.charters["halmric"] = {"rights": ["own_courts"]}
	_close(rate.call("tamrin", "halmric"), tolerated * 0.4, "marriages of a people with its own courts", 0.001)
	country.charters.clear()
	country.marriage_law = "decreed"
	_check(rate.call("tamrin", "halmric") > tolerated * 5.0, "the decree did not break their custom")
	_check(not BondsMechanic.militancy(state, country, "halmric").is_empty(), "a closed people did not mind")
	country.treasury = 1000.0
	_close(BondsMechanic.rate_of_law(state, country.id), 3.0, "marriages under the decree")
	BondsMechanic.pay_bounty(state, country.id, 10.0)
	_close(country.treasury, 940.0, "the treasury after ten marriages")
	country.treasury = 0.0
	_close(BondsMechanic.rate_of_law(state, country.id), 2.0, "marriages without a bounty")
	_check(BondsMechanic.bad_blood(state, province, "halmric", "tamrin", {}) == "", "they quarrel over nothing")
	for pop in province.pops:
		pop.militancy = 8.0
	_check(BondsMechanic.bad_blood(state, province, "halmric", "tamrin", {}) != "", "angry peoples grew familiar")


func test_mixed_genes_lie_between_the_parents() -> void:
	var state := _new_game()
	_check(Genes.blend(state, "32aabAbbaa4baaaa", "70ccaEcacb4baaaa", false)[5] == "C", "blue and yellow should give green")
	for i in 50:
		var child := Genes.blend(state, state.cultures.tamrin.genes, state.cultures.veshari.genes)
		_check(Genes.problem_with(state.gene_slots, child) == "", "broken code " + child)
		_check(int(child[0]) >= 3 and int(child[0]) <= 5, "skin outside the parents' range: " + child)


func test_mixed_pops_often_have_one_parents_hair() -> void:
	var state := _new_game()
	var dark := 0
	var light := 0
	for i in 400:
		var hair := int(Genes.blend(state, "32aabAbbaa4baaaa", "38aabAbbaa4baaaa")[1])
		dark += int(hair == 2)
		light += int(hair == 8)
	_check(dark > 100 and light > 100, "%d dark and %d light of 400" % [dark, light])
	_check(dark + light < 400, "nobody had a middle tone")


# --- Ancestry and castes ---

func test_ancestry_adds_up_and_steps_toward_a_parent() -> void:
	var state := _new_game()
	var half := Ancestry.average([{"tamrin": 8}, {"veshari": 8}])
	_check(half == {"tamrin": 4, "veshari": 4}, "half and half was %s" % half)
	var quarter := Ancestry.average([half, {"tamrin": 8}])
	_check(quarter == {"tamrin": 6, "veshari": 2}, "the next step was %s" % quarter)
	var three := Ancestry.average([half, {"ostren": 8}, {"tamrin": 7, "veshari": 1}])
	var total := 0
	for origin: String in three:
		total += three[origin]
	_check(total == 8, "eighths added up to %d" % total)
	_close(Ancestry.distance(state, half, {"tamrin": 8}), 0.5, "a half-Tamrin's distance to the Tamrin")
	_close(Ancestry.distance(state, {"ostren": 8}, {"tamrin": 8}), 0.2, "Ostren to Tamrin")
	_close(Ancestry.lean(state, quarter, "tamrin", "veshari"), 6.0, "lean")


func test_castes_come_in_three_bands() -> void:
	var state := _new_game()
	var province: Province = state.provinces.wendlow
	Commands.set_caste_law(state, state.player, "castes")
	var expected := {7: "Tamrin", 6: "Shorekin", 5: "Saltborn", 4: "Saltborn", 3: "Saltborn", 2: "Reedkin", 1: "Veshari"}
	for part: int in expected:
		var group := CasteMechanic.group_for(state, province, ["tamrin", "veshari"], {"tamrin": part, "veshari": 8 - part})
		_check(state.cultures[group].name == expected[part], "%d/8 Tamrin became %s" % [part, state.cultures[group].name])
	_check(CasteMechanic.rank(state, "merrow", "ostren") == 4, "close kin should share the top rank")
	_check(CasteMechanic.rank(state, "merrow", "veshari") == 0, "strangers should be at the bottom")
	_check(CasteMechanic.rank(state, "merrow", "tamrin+veshari:first") == 3, "Shorekin rank")
	_check(CasteMechanic.rank(state, "merrow", "tamrin+veshari:middle") == 2, "Saltborn rank")
	_check(CasteMechanic.rank(state, "merrow", "tamrin+veshari:second") == 1, "Reedkin rank")


func test_caste_marriages_reach_every_band() -> void:
	var state := _new_game()
	var province := _two_peoples(state)
	Commands.set_caste_law(state, state.player, "castes")
	Commands.set_marriage_law(state, state.player, "encouraged")
	state.rules.blending.culture_people = 1000000
	_blend_for(state, 1800)
	var people := province.people_by("culture")
	for band: String in ["first", "middle", "second"]:
		_check(people.has("tamrin+veshari:" + band), "nobody in the %s band" % band)
	_close(province.population(), 10000.0, "people", 0.1)


func test_close_peoples_have_no_castes() -> void:
	var state := _new_game()
	var province := _empty_province(state)
	_people_of(state, "wendlow", "tamrin", "farmers", 50)
	_people_of(state, "wendlow", "ostren", "farmers", 50)
	Commands.set_caste_law(state, state.player, "castes")
	_blend_for(state, 400)
	_check(province.people_by("culture").size() == 3, "expected one mixed group, found %s" % [province.people_by("culture").keys()])
	_check(CasteMechanic.rank(state, "merrow", "ostren+tamrin") == 4, "children of close kin lost rank")


func test_new_peoples_never_sound_like_old_ones() -> void:
	var state := _whole_world()
	_check(PeopleNames.letters_apart("havrin", "haverin") == 1, "letters are counted wrongly")
	_check(PeopleNames.too_close(state, "Havrin"), "Havrin was allowed beside Haverin")
	var peoples := state.cultures.keys()
	for i in 300:   ## Many peoples in one world, so that good names run short.
		var a: String = peoples[state.rng.randi_range(0, peoples.size() - 1)]
		var b: String = peoples[state.rng.randi_range(0, peoples.size() - 1)]
		var province: Province = state.provinces.values()[state.rng.randi_range(0, state.provinces.size() - 1)]
		var parts := PeopleNames.choose(state, province, a, b)
		var name: String = parts.start + parts.end
		_check(not BlendingMechanic.name_taken(state, name), "%s was used twice" % name)
		state.cultures["new%d" % i] = {"name": name, "name_start": parts.start, "name_end": parts.end}


func test_exclusion_counts_mixed_families_as_the_lower_people() -> void:
	var state := _new_game()
	var province := _two_peoples(state)
	Commands.set_caste_law(state, state.player, "exclusion")
	_blend_for(state, 1200)
	var people := province.people_by("culture")
	_check(people.size() == 2 and people.veshari > people.tamrin, "unexpected groups %s" % people)
	_check(province.pops.any(func(pop: Pop) -> bool: return pop.culture == "veshari" and pop.ancestry.has("tamrin")), "their true ancestry was forgotten")


func test_repealing_castes_reopens_the_families() -> void:
	var state := _new_game()
	var province := _empty_province(state)
	Commands.set_caste_law(state, state.player, "castes")
	var caste := CasteMechanic.group_for(state, province, ["tamrin", "veshari"], {"tamrin": 6, "veshari": 2})
	var pop := _people_of(state, "wendlow", caste, "farmers", 1)[0]
	CasteMechanic.run(state)
	_check(pop.culture == caste, "the caste did not hold")
	Commands.set_caste_law(state, state.player, "open")
	CasteMechanic.run(state)
	_check(pop.culture == "tamrin+veshari", "still in " + pop.culture)
	_check(pop.ancestry == {"tamrin": 6, "veshari": 2}, "ancestry changed")


func test_an_old_caste_survives_repeal() -> void:
	var state := _new_game()
	var province := _empty_province(state)
	Commands.set_caste_law(state, state.player, "castes")
	var caste := CasteMechanic.group_for(state, province, ["tamrin", "veshari"], {"tamrin": 4, "veshari": 4})
	var pops := _people_of(state, "wendlow", caste, "farmers", 10)
	_blend_for(state, 12 * int(state.mixing_rules.origins.neighbours.years) + 2)
	var people := pops[0].culture
	_check(people != caste and state.cultures[people].name == "Saltborn", "the caste did not become a people")
	_check(state.cultures[people].get("origins", "").contains("legal caste"), "the encyclopedia does not mention the caste")
	Commands.set_caste_law(state, state.player, "open")
	CasteMechanic.run(state)
	_check(pops[0].culture == people, "the people vanished with the law")


func test_rank_limits_rising_but_not_what_people_have() -> void:
	var state := _new_game()
	_check(not CasteMechanic.may_enter(state, "merrow", "veshari", "merchants", "gentry"), "the Disfavoured became gentry")
	Commands.set_caste_law(state, state.player, "castes")
	_check(CasteMechanic.may_enter(state, "merrow", "veshari", "farmers", "artisans"), "the law on mixed families held back a whole people")
	Commands.set_peoples_law(state, state.player, "one_people")
	_check(not CasteMechanic.may_enter(state, "merrow", "veshari", "farmers", "artisans"), "the Outlawed rose to artisans")
	_check(CasteMechanic.may_enter(state, "merrow", "veshari", "gentry", "merchants"), "moving down should be allowed")
	_check(CasteMechanic.may_enter(state, "merrow", "ostren", "merchants", "gentry"), "Ostren should rise freely")
	_check(CasteMechanic.marriage(state, "merrow", "tamrin", "veshari") < CasteMechanic.marriage(state, "merrow", "tamrin", "ostren"), "rank did not slow marriage")


func test_distant_peoples_hardly_assimilate() -> void:
	var state := _new_game()
	_empty_province(state)
	var far := _people_of(state, "wendlow", "veshari", "farmers", 1)[0]
	var near := _people_of(state, "wendlow", "ostren", "farmers", 1)[0]
	_people_of(state, "wendlow", "tamrin", "farmers", 20)
	_check(_chance(state, far) < _chance(state, near) * 0.2, "distance made too little difference")


# --- Culture families ---

func test_closer_families_mean_shorter_distances() -> void:
	var state := _new_game()
	var steps := ["haverin", "ostren", "castaran", "veshari"]
	for i in range(1, steps.size()):
		_check(Ancestry.between(state, "tamrin", steps[i - 1]) < Ancestry.between(state, "tamrin", steps[i]),
			"%s should be closer to the Tamrin than %s" % [steps[i - 1], steps[i]])
	_close(Ancestry.between(state, "ummari", "pelao"), 1.0, "two peoples without kin")
	_check(Ancestry.families_of(state, "tamrin") == (["low_coast", "northsea", "old_world"] as Array[String]), "unexpected families")


func test_peoples_vary_only_within_their_own_looks() -> void:
	var state := _new_game()
	for culture: String in state.cultures:
		var entry: Dictionary = state.cultures[culture]
		for i in 20:
			var genes := Genes.vary(state, entry.genes, entry.varies)
			for slot in state.gene_slots.size():
				var allowed: String = entry.genes[slot] + entry.varies.get(state.gene_slots[slot].name, "")
				_check(genes[slot] in allowed, "%s had %s for %s" % [entry.name, genes[slot], state.gene_slots[slot].name])


func test_silver_hair_needs_a_silver_haired_parent() -> void:
	var state := _new_game()
	var from_silver := 0
	for i in 200:
		_check(Genes.blend(state, "18adbAbdaa4baaaa", "18adbAbdaa4baaaa")[1] != "9", "silver hair from two blond parents")
		from_silver += int(Genes.blend(state, "49acaLiebg4baaaa", "13adbAbdaa4baaaa")[1] == "9")
	_check(from_silver > 40, "silver hair was hardly ever passed on")


func test_native_dress_brings_native_headwear() -> void:
	_check(not PortraitTests.same(Portraits.draw("60cbcDfebd4baaaa", "gentry"), Portraits.draw("60cbcDfbbd4baaaa", "gentry")), "the garment made no difference")
	for letter in ["a", "e", "f", "g", "h"]:
		for hat in ["farmers", "labourers", "artisans", "merchants", "gentry", "soldier"]:
			_check(Portraits.has_picture("outfit_native_" + hat), "no native outfit for " + hat)
	_check(PortraitTests.own_clothes_come_first(_whole_world()), "a people does not wear its own clothes first")


# --- Drift, famous traits and the encyclopedia ---

func _drift_for(state: GameState, years: int) -> void:
	for i in years:
		state.calendar.year += 1
		for province: Province in state.provinces.values():
			for pop in province.pops:
				pop.months_here += 12
		DriftMechanic.run(state)


func _only_people(state: GameState, count: int) -> Array[Pop]:
	## Leaves one people in Wendlow and nobody of theirs elsewhere.
	_empty_province(state)
	for province: Province in state.provinces.values():
		province.pops = province.pops.filter(func(pop: Pop) -> bool: return pop.culture != "ostren")
	return _people_of(state, "wendlow", "ostren", "farmers", count)


func test_a_small_isolated_people_grows_alike_and_famous() -> void:
	var state := _new_game()
	state.cultures.ostren.prizes = {}
	var pops := _only_people(state, 10)
	for i in 10:
		pops[i].genes = Genes.with_letter(pops[i].genes, 1, "5" if i % 2 == 0 else "0")
		pops[i].months_here = 100
	var body := pops[0].genes.substr(5, 5)
	state.cultures.ostren.famous = {}
	_drift_for(state, 1500)
	_check(DriftMechanic.most_common_trait(pops, 1).share >= 0.8, "hair is still mixed")
	_check(pops[0].genes.substr(5, 5) == body, "drift changed the customs")
	_check(state.cultures.ostren.famous.has("hair/") or DriftMechanic.most_common_trait(pops, 1).letter == "0", "auburn hair did not become famous")
	_check(not state.cultures.ostren.get("history", []).is_empty(), "nothing was recorded")


func test_a_trait_everyone_shares_is_not_famous() -> void:
	var state := _new_game()
	_only_people(state, 10)
	for province: Province in state.provinces.values():
		for pop in province.pops:
			pop.genes = Genes.with_letter(pop.genes, 1, "5")
	DriftMechanic.update_fame(state, true)
	_check(not state.cultures.ostren.famous.has("hair/"), "a common trait became famous")


func test_only_distinctive_skin_and_noses_become_famous() -> void:
	var state := _new_game()
	_only_people(state, 10)
	for look: Array in [["3", "c", true], ["7", "a", false]]:
		for province: Province in state.provinces.values():
			for pop in province.pops:
				var mine := pop.culture == "ostren"
				pop.genes = Genes.with_letter(pop.genes, 0, look[0] if mine else "1")
				pop.genes = Genes.with_letter(pop.genes, 4, look[1] if mine else "b")
		state.cultures.ostren.famous = {}
		DriftMechanic.update_fame(state, true)
		var famous: Dictionary = state.cultures.ostren.famous
		_check(famous.has("skin/") == look[2] and famous.has("nose/") == look[2], "skin %s and nose %s gave %s" % [look[0], look[1], famous])
	_check(DriftMechanic.trait_words(state, 0, "3") == "olive skin", "unexpected words")


func test_prized_traits_usually_win() -> void:
	var wins := 0
	for attempt in 20:
		var state := _new_game()
		state.rng.seed = attempt
		var pops := _only_people(state, 20)
		for i in 20:
			pops[i].genes = Genes.with_letter(pops[i].genes, 1, "7" if i % 2 == 0 else "2")
		state.rules.drift.copy_chance_yearly = 1.0
		_drift_for(state, 150)
		wins += int(DriftMechanic.share_with(pops, 1, "7") > 0.5)
	_check(wins >= 13, "golden hair won only %d of 20" % wins)


func test_a_cut_off_community_becomes_a_people() -> void:
	var state := _new_game()
	_empty_province(state)
	state.provinces.wendlow.neighbours.erase("port_merrow")
	state.provinces.port_merrow.neighbours.erase("wendlow")
	for neighbour in state.provinces.wendlow.neighbours:
		var place: Province = state.provinces[neighbour]
		place.pops = place.pops.filter(func(pop: Pop) -> bool: return pop.culture != "tamrin")
	var pops := _people_of(state, "wendlow", "tamrin", "farmers", 8)
	_drift_for(state, int(state.rules.drift.apart_years) + 2)
	_check(pops[0].culture == "tamrin@wendlow", "still " + pops[0].culture)
	if pops[0].culture == "tamrin":
		return
	_check(state.cultures[pops[0].culture].name == "Wendlow Tamrin", "unexpected name")
	_check(pops[0].genes.substr(5, 5) != state.cultures.tamrin.genes.substr(5, 5), "customs did not change")
	_check(state.cultures[pops[0].culture].origins.contains("Wendlow") and not state.cultures[pops[0].culture].origins.contains("{"), "bad origin text")


func test_newcomers_keep_a_community_connected() -> void:
	var state := _new_game()
	_empty_province(state)
	state.provinces.wendlow.neighbours.erase("port_merrow")
	state.provinces.port_merrow.neighbours.erase("wendlow")
	for neighbour in state.provinces.wendlow.neighbours:
		var place: Province = state.provinces[neighbour]
		place.pops = place.pops.filter(func(pop: Pop) -> bool: return pop.culture != "tamrin")
	var pops := _people_of(state, "wendlow", "tamrin", "farmers", 8)
	for i in 100:
		_drift_for(state, 1)
		pops[i % 8].months_here = -6
	_check(pops[0].culture == "tamrin", "split despite newcomers")


func test_food_and_comfort_change_height() -> void:
	var state := _new_game()
	_empty_province(state)
	var pop := _people_of(state, "wendlow", "tamrin", "farmers", 1)[0]
	state.calendar.month = 1
	var born := BodyMechanic.height(state, pop)
	for well: bool in [true, false]:
		for i in 40:
			pop.living_standard = 1.6 if well else 0.5
			pop.food = 1.0 if well else 0.8
			BodyMechanic.run(state)
		_check((BodyMechanic.height(state, pop) > born) == well, "height went from %.1f to %.1f" % [born, BodyMechanic.height(state, pop)])


func test_beauty_follows_hunger_and_the_high_born() -> void:
	var state := _new_game()
	_empty_province(state)
	for pop in _people_of(state, "wendlow", "tamrin", "farmers", 8):
		pop.food = 0.5
	for province: Province in state.provinces.values():
		for pop in province.pops:
			pop.food = 0.5
	BeautyMechanic.change(state, "tamrin")
	_check(state.cultures.tamrin.prizes.get("build", "") == "e", "the hungry did not admire full builds")
	for province: Province in state.provinces.values():
		for pop in province.pops:
			pop.food = 1.0
	for i in 20:
		BeautyMechanic.change(state, "tamrin")
	_check(state.cultures.tamrin.prizes.size() <= 3, "too many ideals")
	_check(BeautyMechanic.describe(state, "tamrin").contains("since"), "no reason is given")
	var both := BeautyMechanic.of_both(state, "ostren", "veshari")
	_check(both.size() == 2, "a child people took %s" % both)


func test_every_people_has_an_encyclopedia_entry() -> void:
	var state := _new_game()
	_two_peoples(state)
	_blend_for(state, 720)
	Chronicle.run(state)
	for culture: String in state.cultures:
		if AssimilationMechanic.is_mixed(state, culture):
			continue
		var entry: Dictionary = state.cultures[culture]
		for part: String in ["origins", "character", "reasons"]:
			var text: String = entry.get(part, "")
			_check(text != "" and not text.contains("{"), "%s has a bad %s text: %s" % [entry.name, part, text])
		if entry.has("born"):
			_check(not entry.history.is_empty(), entry.name + " has no history")


# --- Economy ---

func test_a_workshop_stops_without_inputs() -> void:
	var state := _new_game()
	var market := state.home_market(_player(state))
	market.start_month()
	market.stock.sugar_cane = 0.0
	market.stock.grain = 0.0
	market.stock.wine = 0.0
	state.classes.farmers.erase("home_goods")   ## Farmers brew at home.
	for province: Province in state.provinces.values():
		for pop in province.pops:
			if pop.job == "cane_field":
				pop.job = "pasture"
	state.rules.work.monthly_switch_chance = 0.0
	for province: Province in state.provinces.values():
		province.slots.erase("cane_field")
	WorkMechanic.run(state)
	_close(market.made.spirits, 0.0, "spirits made without cane")


func test_a_worker_leaves_when_the_job_is_gone() -> void:
	var state := _new_game()
	var home: Province = state.provinces.port_merrow
	home.slots.grain_farm = 0
	WorkMechanic.assign_jobs(state)
	_close(home.workers_in("grain_farm"), 0.0, "grain farmers without land")


func test_an_idle_trade_restarts_when_its_product_is_dear() -> void:
	var state := _new_game()
	var market := state.home_market(_player(state))
	market.stock.gunpowder = 0.0
	market.stock.saltpetre = 0.0
	var sim := Simulation.new(state)
	var made := 0.0
	for i in 60:
		sim.advance_months(1)
		made += market.made.gunpowder
	_check(made > 0.0, "nobody made gunpowder in five years")


func test_scarcity_raises_prices() -> void:
	var state := _new_game()
	var market := state.home_market(_player(state))
	var before: float = market.prices.salt
	market.stock.salt = 0.0
	MarketMechanic.shop(state)
	MarketMechanic.move_prices(state)
	_check(market.prices.salt > before, "the price of missing salt did not rise")


func test_harvest_comes_once_a_year() -> void:
	var state := _new_game()
	var sim := Simulation.new(state)
	var harvests := 0
	for i in 12:
		sim.advance_months(1)
		if state.home_market(_player(state)).made.grain > 0.0:
			harvests += 1
			_check(state.calendar.month == int(state.rules.harvest.month), "harvest in the wrong month")
	_check(harvests == 1, "expected 1 harvest, saw %d" % harvests)


func _tax_all(state: GameState, rate: float) -> void:
	for estate: String in state.estate_rules.estates:
		_player(state).taxes[estate] = rate


func test_higher_taxes_bring_in_more_and_leave_less() -> void:
	var low := _new_game()
	var high := _new_game()
	_tax_all(low, 0.07)
	_tax_all(high, 0.15)
	Simulation.new(low).advance_months(1)
	Simulation.new(high).advance_months(1)
	_check(_player(high).budget.Taxes > _player(low).budget.Taxes, "high taxes raised less")


func test_granary_feeds_the_hungry() -> void:
	var state := _new_game()
	var country := _player(state)
	country.granary_open = true
	state.provinces.port_merrow.granary = 1
	state.provinces.port_merrow.state_grain = 100000.0
	var pop: Pop = state.provinces.port_merrow.pops[0]
	pop.food = 0.3
	FoodMechanic.run(state)
	_close(pop.food, 1.0, "food")


func test_buildings_take_time_and_add_places() -> void:
	var state := _new_game()
	var country := _player(state)
	country.treasury = 100000.0
	var home: Province = state.provinces.port_merrow
	var before: int = home.slots.cloth_works
	_check(Commands.build(state, country.id, home.id, "cloth_works") == "", "could not build")
	for i in BuildingMechanic.days(state, "cloth_works") - 1:
		BuildingMechanic.run_day(state)
	_check(home.slots.cloth_works == before, "finished too early")
	BuildingMechanic.run_day(state)
	_check(home.slots.cloth_works == before + 1, "did not finish")
	country.treasury = 0.0
	_check(Commands.build(state, country.id, home.id, "cloth_works") != "", "built without money")


# --- Armies ---

func test_a_unit_is_one_pop_of_100_taken_from_work() -> void:
	var state := _new_game()
	_player(state).treasury = 100000.0
	var pop := _first_pop(state, "aldermoor", "farmers")
	pop.size = 130.0
	var home: Province = state.provinces.aldermoor
	var civilians := home.population()
	var everyone := state.total_population()
	_check(Commands.raise_unit(state, state.player, pop.id) == "", "could not raise a unit")
	_close(pop.size, state.rules.armies.men, "men")
	_close(home.population(), civilians - state.rules.armies.men, "civilians left")
	_close(state.total_population(), everyone, "total population")
	_check(not home.pops.has(pop) and pop.job == "", "the pop is still at work")


func test_small_pops_combine_to_fill_a_unit() -> void:
	var state := _new_game()
	_player(state).treasury = 100000.0
	var pop := _first_pop(state, "aldermoor", "farmers")
	pop.size = 60.0
	var everyone := state.total_population()
	_check(Commands.raise_unit(state, state.player, pop.id) == "", "could not raise a unit")
	_close(pop.size, state.rules.armies.men, "men")
	_close(state.total_population(), everyone, "total population")


func test_gentry_do_not_serve() -> void:
	var state := _new_game()
	_check(Commands.raise_unit(state, state.player, _first_pop(state, "aldermoor", "gentry").id) != "", "gentry were raised")


func test_units_march_day_by_day_and_settle() -> void:
	var state := _touching(_new_game())
	_player(state).treasury = 100000.0
	var pop := _first_pop(state, "port_merrow", "farmers")
	Commands.raise_unit(state, state.player, pop.id)
	state.units[pop.unit].mustering = 0
	_check(Commands.move_unit(state, state.player, pop.unit, "highfell") == "", "could not move")
	for i in MarchingMechanic.days_between(state, "port_merrow", "aldermoor"):
		ArmyMechanic.run_day(state)
	_check(pop.province == "aldermoor", "should be in Aldermoor, is in " + pop.province)
	for i in MarchingMechanic.days_between(state, "aldermoor", "highfell"):
		ArmyMechanic.run_day(state)
	_check(pop.province == "highfell", "should be in Highfell, is in " + pop.province)
	Commands.disband_unit(state, state.player, pop.unit)
	_check(state.provinces.highfell.pops.has(pop) and state.units.is_empty(), "did not settle")


func test_a_small_army_can_be_kept_supplied() -> void:
	var state := _new_game()
	var country := _player(state)
	var sim := Simulation.new(state)
	sim.advance_months(12)
	country.treasury = 100000.0
	for pop: Pop in state.provinces.aldermoor.pops.slice(0, 5):
		Commands.raise_unit(state, country.id, pop.id)
	_check(state.units.size() == 5, "expected 5 units, got %d" % state.units.size())
	sim.advance_months(60)
	for unit in state.units_of(country.id):
		_check(unit.pop.size > 75.0, "%s fell to %d men" % [unit.name, unit.pop.size])


func test_unpaid_units_shrink() -> void:
	var state := _new_game()
	_player(state).treasury = 100000.0
	var pop := _first_pop(state, "port_merrow", "farmers")
	Commands.raise_unit(state, state.player, pop.id)
	_player(state).treasury = 0.0
	ArmyMechanic.pay(state)
	ArmyMechanic.apply_losses(state)
	_check(pop.size < state.rules.armies.men * 0.98, "losses were too small")


func _company(state: GameState, province := "port_merrow", type := "company") -> ArmyUnit:
	## A new unit that has finished mustering.
	_player(state).treasury = 100000.0
	state.home_market(_player(state)).stock.weapons = 1000.0
	var pop := _first_pop(state, province, "farmers")
	_check(Commands.raise_unit(state, state.player, pop.id, type) == "", "could not raise a unit")
	state.units[pop.unit].mustering = 0
	return state.units[pop.unit]


func _supply_month(state: GameState) -> void:
	for step: Callable in [ArmyMechanic.pay, SupplyMechanic.run, MarketMechanic.shop, SupplyMechanic.feed]:
		step.call(state)


func _no_ships(state: GameState) -> void:
	## Leaves only the supply lines overland.
	state.ports.clear()


func _far_from_home(state: GameState, steps: int) -> Province:
	## A stateless province about this many ordinary marches from Merrow. Ground and roads make real ones uneven.
	var reach := SupplyMechanic.supply_lines(state, "merrow")
	var rules: Dictionary = state.rules.armies
	for id: String in reach:
		var expected := clampf(1.0 - (steps - rules.full_supply_within) * rules.supply_lost_per_province, 0.0, 1.0)
		var uneven: float = rules.supply_lost_per_province / 2.0 if expected > 0.0 and expected < 1.0 else 0.0
		if absf(reach[id] - expected) <= uneven + 0.0001 and state.provinces[id].owner == "" and state.provinces[id].population() > 300.0:
			return state.provinces[id]
	_check(false, "no province %d marches away" % steps)
	return null


func test_units_take_time_to_muster_and_then_rally() -> void:
	var state := _new_game()
	var unit := _company(state)
	unit.mustering = int(state.rules.armies.muster_days)
	_check(Commands.set_rally_point(state, "merrow", "aldermoor", true) == "", "could not set a rally point")
	for i in int(state.rules.armies.muster_days) - 1:
		ArmyMechanic.run_day(state)
	_check(unit.mustering == 1 and unit.route.is_empty(), "it was ready too soon")
	ArmyMechanic.run_day(state)
	_check(unit.route.back() == "aldermoor", "it did not set off to the rally point")
	for i in int(state.rules.armies.days_per_march):
		ArmyMechanic.run_day(state)
	_check(unit.province() == "aldermoor", "it did not arrive")


func test_units_go_to_the_nearest_rally_point() -> void:
	var state := _new_game()
	var unit := _company(state, "highfell")
	Commands.set_rally_point(state, "merrow", "saltreach", true)
	Commands.set_rally_point(state, "merrow", "aldermoor", true)
	_check(Commands.rally_everyone(state, "merrow") == "" and unit.route.back() == "aldermoor", "went to a rally point further away")
	Commands.set_rally_point(state, "merrow", "aldermoor", false)
	Commands.rally_everyone(state, "merrow")
	_check(unit.route.back() == "saltreach", "still went to a rally point that was removed")
	_check(Commands.set_rally_point(_whole_world(), "merrow", "veshkar", true) != "", "set a rally point abroad")


func test_marching_eats_more() -> void:
	var state := _new_game()
	var unit := _company(state)
	_close(SupplyMechanic.food_needed(state, unit), 100.0, "food at rest")
	unit.days_marched = 30
	_close(SupplyMechanic.food_needed(state, unit), 100.0 * (1.0 + state.rules.armies.marching_food), "food on the march")
	var before := _player(state).treasury
	SupplyMechanic.run(state)
	_check(unit.extra_food > 0.0 and _player(state).treasury < before, "the state did not pay for it")


func test_other_nations_land_is_closed_but_stateless_land_is_not() -> void:
	var state := _whole_world()
	var unit := _company(state)
	_check(Commands.move_unit(state, "merrow", unit.id, "veshkar") != "", "marched into Vesh")
	_check(Commands.move_unit(state, "merrow", unit.id, "otanotic") == "", "could not enter stateless land")
	unit.pop.province = "otanotic"
	unit.route.clear()
	_check(Commands.disband_unit(state, "merrow", unit.id) != "", "disbanded abroad")


func test_ships_carry_units_for_a_fare() -> void:
	var state := _whole_world()
	var unit := _company(state)
	var island := ""
	for id: String in state.sea.port_merrow:
		var place: Province = state.provinces[id]
		if place.owner == "" and place.neighbours.is_empty():
			island = id
	_check(island != "", "no stateless island found")
	_check(Commands.move_unit(state, "merrow", unit.id, island) == "", "could not sail")
	unit.pop.province = "port_merrow"
	unit.route = [island] as Array[String]
	var before := _player(state).treasury
	ArmyMechanic.run_day(state)
	_check(not unit.at_sea and unit.boarding > 0 and _player(state).treasury <= before - state.rules.armies.shipping_cost, "it did not pay and wait for its ships")
	for i in int(state.rules.armies.gather_ships_days):
		ArmyMechanic.run_day(state)
	_check(unit.at_sea, "it did not board")
	_close(unit.rations, maxf(state.rules.armies.ship_carries_months, unit.voyage_days / 30.0), "months of food aboard")
	_check(unit.tile == Seas.port(state, "port_merrow"), "it is not in the tile of its harbour")
	for i in Routes.sailing_days(state, "port_merrow", island):
		ArmyMechanic.run_day(state)
	_check(unit.province() == island and not unit.at_sea, "it did not land")


func test_a_coast_without_a_harbour_loads_one_unit_a_month() -> void:
	var state := _whole_world()
	var units: Array[ArmyUnit] = [_company(state, "saltreach"), _company(state, "saltreach")]
	var island: String = state.sea.saltreach.keys().filter(func(id: String) -> bool: return state.provinces[id].owner == "" and not state.provinces.saltreach.neighbours.has(id))[0]
	for unit in units:
		unit.route = [island] as Array[String]
	ArmyMechanic.run_day(state)
	_check(units[0].boarding > 0 and units[1].boarding == 0 and units[1].waiting != "", "both hired ships, or neither did")
	SupplyMechanic.run(state)
	ArmyMechanic.run_day(state)
	_check(units[1].boarding > 0, "the second did not hire a ship the next month")


func test_supply_fades_far_from_home() -> void:
	var state := _whole_world()
	_no_ships(state)
	var unit := _company(state)
	unit.pop.province = _far_from_home(state, 2).id
	_supply_month(state)
	_check(unit.pop.food > 0.99, "hungry within reach of home")
	unit.pop.province = _far_from_home(state, 5).id
	_supply_month(state)
	var arrives: float = SupplyMechanic.supply_lines(state, "merrow")[unit.pop.province]
	_check(arrives > 0.0 and arrives < 0.6, "supply did not fade")
	_close(unit.pop.food, arrives, "food five marches out", 0.01)


func test_supply_units_feed_an_army_far_away() -> void:
	var state := _whole_world()
	var company := _company(state, "aldermoor")
	var porters := _company(state, "aldermoor", "porters")
	_no_ships(state)
	for i in 3:
		_supply_month(state)
	var full: float = porters.stores.grain
	_check(full > 400.0 and porters.stores.weapons > 0.0 and porters.stores.gunpowder > 0.0, "the stores did not fill")
	var far := _far_from_home(state, 7)
	company.pop.province = far.id
	porters.pop.province = far.id
	_supply_month(state)
	_close(company.pop.food, 1.0, "food beside the porters")
	_close(company.gunpowder, 1.0, "gunpowder beside the porters")
	_close(full - porters.stores.grain, company.pop.size + porters.pop.size, "grain used", 1.0)
	for i in 6:
		_supply_month(state)
	_check(company.pop.food < 0.1, "the stores never ran out")


func test_foraging_feeds_the_army_and_starves_the_province() -> void:
	var state := _whole_world()
	var unit := _company(state)
	_no_ships(state)
	var far := _far_from_home(state, 7)
	unit.pop.province = far.id
	SubsistenceMechanic.run(state)
	_supply_month(state)
	_check(unit.pop.food < 0.1 and far.pops[0].food > 0.99, "food appeared without foraging")
	_check(Commands.set_foraging(state, "merrow", unit.id, true) == "", "could not order foraging")
	var people := far.population()
	SubsistenceMechanic.run(state)
	_supply_month(state)
	_close(unit.pop.food, 1.0, "food while foraging")
	_close(far.pops[0].food, 1.0 - 100.0 / people, "food left for the people", 0.02)
	for i in 60:
		SubsistenceMechanic.run(state)
		_supply_month(state)
	_check(unit.pop.food < 0.95, "the land never ran out")
	_check(SupplyMechanic.larder(state, far) < 0.3 * people, "the province was not drained")
	Commands.set_foraging(state, "merrow", unit.id, false)
	for i in 13:
		SupplyMechanic.run(state)
	_check(far.plundered < 0.01, "the province did not recover")


func _grain_of(state: GameState) -> float:
	var total := 0.0
	for market: Market in state.markets.values():
		total += MarketMechanic.grain_held(market)
	return total


func test_the_harvest_fills_barns_first_and_loses_no_grain() -> void:
	var state := _new_game()
	var market := state.home_market(_player(state))
	var before := _grain_of(state)
	var amounts := {}
	for place in market.provinces:
		amounts[place] = place.population() * (30.0 if place.id == "aldermoor" else 6.0)
		before += amounts[place]
	FoodMechanic.bring_in(state, market, amounts)
	_close(_grain_of(state), before, "grain after the harvest", 1.0)
	var rich: Province = state.provinces.aldermoor
	_check(FoodMechanic.months_stored(state, rich) >= 13.0 and rich.grain_sent > 0.0, "a rich province kept too little or sold nothing")
	var shares := 0.0
	for place in market.provinces:
		_check(place.store_own <= place.store + 0.001, "%s owns more grain than it holds" % place.id)
		shares += place.harvest_share
	_close(shares, 1.0, "shares of the sales")


func test_people_eat_from_their_store_and_starve_when_cut_off() -> void:
	var state := _new_game()
	var town: Province = state.provinces.port_merrow
	var market := state.market_at(town)
	market.stock.grain = 1000000.0
	for pop in town.pops:
		pop.savings = 100.0
	town.store = town.population() * 1.5
	town.store_own = 0.0
	town.granary = 0
	town.state_grain = 0.0
	town.siege_by = "vesh"
	MarketMechanic.shop(state)
	_close(town.pops[0].food, 1.0, "food with a store")
	FoodMechanic.run(state)
	_check(town.store < town.population() * 0.6, "grain came through a siege")
	MarketMechanic.shop(state)
	_check(town.pops[0].food < 0.8 and town.pops[0].food > 0.2, "half a month of food went too far or not at all")
	town.siege_by = ""
	FoodMechanic.run(state)
	_close(FoodMechanic.months_stored(state, town), state.food_rules.stores.town_months, "months in store after the siege", 0.01)
	MarketMechanic.shop(state)
	_close(town.pops[0].food, 1.0, "food after the siege")


func test_stores_and_hunger_change_births() -> void:
	var state := _new_game()
	var pop := _first_pop(state, "port_merrow", "labourers")
	var town: Province = state.provinces.port_merrow
	pop.living_standard = 1.0
	pop.food = 1.0
	var births := {}
	for months: float in [0.0, 2.0, 4.0]:
		town.stored_lately = PackedFloat32Array([12.0, months, 9.0])
		births[months] = PopulationMechanic.birth_rate(state, pop) * 12.0
	_close(births[4.0] - births[2.0], 0.003, "births with a full store", 1e-5)
	_close(births[2.0] - births[0.0], 0.003, "births with an empty store", 1e-5)
	pop.food = 0.9
	town.stored_lately = PackedFloat32Array([2.0])
	_close(PopulationMechanic.birth_rate(state, pop) * 12.0, births[2.0] * 0.8, "births when a tenth of the food is missing", 1e-5)


func test_a_subsidy_costs_the_state_and_feeds_the_poor() -> void:
	var state := _new_game()
	var country := _player(state)
	var poor := _first_pop(state, "port_merrow", "labourers")
	var fed := {}
	for level: String in ["none", "all"]:
		_check(Commands.set_food_subsidy(state, "merrow", level) == "", "the order failed")
		country.treasury = 100000.0
		poor.savings = 0.0
		poor.income = 0.3 * MarketMechanic.food_cost(state, state.provinces.port_merrow)
		MarketMechanic.shop(state)
		fed[level] = poor.food
	_close(fed.all, fed.none * 2.0, "food at half price", 0.05)
	_check(country.food_aid > 0.0 and country.treasury < 100000.0, "nobody paid for it")
	_check(FoodMechanic.militancy(state, country, poor).is_empty(), "they complain of a subsidy")
	Commands.set_food_subsidy(state, "merrow", "none")
	_check(FoodMechanic.militancy(state, country, poor).has("Food subsidy was cut"), "nobody minds losing it")
	Commands.set_food_subsidy(state, "merrow", "all")
	country.treasury = 0.0
	MarketMechanic.shop(state)
	_check(country.treasury >= 0.0 and FoodMechanic.militancy(state, country, poor).has("Food subsidy is not paid"), "an empty treasury paid")


func test_a_granary_feeds_its_whole_area() -> void:
	var state := _new_game()
	var country := _player(state)
	var town: Province = state.provinces.port_merrow
	var village: Province = state.provinces.winterlow
	country.treasury = 1000000.0
	_check(town.granary == 1, "the capital has no granary")
	_check(Commands.build_granary(state, "merrow", "winterlow") != "", "an area got two granaries")
	_check(Commands.build_granary(state, "merrow", "port_merrow") == "", "could not enlarge the granary")
	town.public_work.goods = {}
	town.public_work.labour = 0.0
	PublicWorksMechanic.pay_crews(state)
	_check(town.granary == 2, "it was never finished")
	town.state_grain = FoodMechanic.holds(state, town)
	_close(FoodMechanic.months_in_granary(state, village), 4.0, "months in the granary", 0.01)
	var before := town.state_grain
	village.pops[0].food = 0.0
	country.granary_open = false
	FoodMechanic._feed_the_hungry(state, country)
	_close(village.pops[0].food, 0.0, "food that was not given")
	country.granary_open = true
	FoodMechanic._feed_the_hungry(state, country)
	_close(village.pops[0].food, 1.0, "food of the hungry")
	_close(before - town.state_grain, village.pops[0].size, "grain given", 0.01)
	town.siege_by = "vesh"
	_close(FoodMechanic.months_in_granary(state, village), 0.0, "months from a besieged granary")


func test_state_granaries_buy_cheap_and_sell_dear() -> void:
	var state := _new_game()
	var country := _player(state)
	var town: Province = state.provinces.port_merrow
	var market := state.market_at(town)
	country.treasury = 1000000.0
	market.stock.grain = 10000000.0
	town.state_grain = 0.0
	market.prices.grain = state.goods.grain.base_price * 1.2
	FoodMechanic._keep_granaries(state, country)
	_close(town.state_grain, 0.0, "grain bought while expensive")
	market.prices.grain = state.goods.grain.base_price
	FoodMechanic._keep_granaries(state, country)
	_check(town.state_grain > 0.0 and country.treasury < 1000000.0, "bought nothing while cheap")
	var coins := country.treasury
	var had := town.state_grain
	_check(FoodMechanic._from_granary(state, state.provinces.winterlow, 50.0, true) == 50.0, "sold nothing")
	_close(town.state_grain, had - 50.0, "grain left")
	_check(country.treasury > coins, "nobody paid the state")


func test_state_buildings_serve_an_area() -> void:
	var state := _new_game()
	var country := _player(state)
	var town: Province = state.provinces.port_merrow
	var village: Province = state.provinces.winterlow
	country.treasury = 1000000.0
	country.embraced.erase("print_culture")
	_check(Commands.build_trade_work(state, "merrow", "port_merrow", "school") != "", "a school without print culture")
	_close(StateWorksMechanic.musters(state, village), 1.0, "time to muster")
	for kind in StateWorksMechanic.KINDS:
		town.trade_works[kind] = 1
	_check(Commands.build_trade_work(state, "merrow", "winterlow", "barracks") != "", "an area got two barracks")
	_close(StateWorksMechanic.musters(state, village), 0.6667, "time to muster with barracks", 0.001)
	_close(StateWorksMechanic.refills(state, village), 2.0, "recruits")
	town.learned = {"people": 1000.0, "filled": 1.0, "paid": {"state": 1.0}}
	_close(StateWorksMechanic.staffed(state, country), 1.0, "staff")
	_close(StateWorksMechanic.converts(state, village), 2.0, "conversion")
	_check(StateWorksMechanic.schools(state, country).get("port_merrow", 0.0) > 0.0, "the school teaches nobody")
	var targets := {}
	for province in country.provinces:
		targets[province.id] = 0.4
	StateWorksMechanic.hold(state, country, targets)
	_close(targets.winterlow, 0.55, "control near a courthouse")
	_close(targets.aldermoor, 0.4, "control elsewhere")


# --- Trade ---

func _trade_pair(state: GameState) -> Array[Country]:
	## Merrow and Vesh, with a glut of cloth in one and a shortage in the other, and nobody else trading.
	for country: Country in state.countries.values():
		for other: String in state.countries:
			if other != country.id and not (country.id in ["merrow", "vesh"] and other in ["merrow", "vesh"]):
				country.embargoes[other] = true
	var pair: Array[Country] = [state.countries.vesh, state.countries.merrow]
	for country in pair:
		for good: String in state.goods:
			state.home_market(country).demand[good] = 100.0
			state.home_market(country).stock[good] = MarketMechanic.stock_wanted(state, state.home_market(country), good)
	state.home_market(pair[0]).stock.cloth += 1000.0
	state.home_market(pair[0]).prices.cloth = 0.5
	state.home_market(pair[1]).stock.cloth = 0.0
	state.home_market(pair[1]).prices.cloth = 2.0
	return pair


func test_goods_flow_from_cheap_to_dear() -> void:
	var state := _whole_world()
	var pair := _trade_pair(state)
	var before: float = state.home_market(pair[0]).stock.cloth
	TradeMechanic.run(state)
	var sold: float = state.home_market(pair[0]).exported.cloth
	_check(sold > 0.0, "nothing was sold")
	_close(state.home_market(pair[1]).imported.cloth, sold, "bought")
	_close(state.home_market(pair[0]).stock.cloth, before - sold, "left in stock")
	_check(state.home_market(pair[0]).merchant_income > 0.0, "the merchants earned nothing")
	_check(pair[1].budget.Tariffs > 0.0, "no tariff was paid")
	_check(pair[0].partners.merrow[0] > 0.0, "the sale was not recorded")


func test_embargoes_and_export_bans_stop_trade() -> void:
	for order: Callable in [
			func(state: GameState) -> String: return Commands.set_embargo(state, "merrow", "vesh", true),
			func(state: GameState) -> String: return Commands.set_embargo(state, "vesh", "merrow", true),
			func(state: GameState) -> String: return Commands.set_export_ban(state, "vesh", "cloth", true)]:
		var state := _whole_world()
		var pair := _trade_pair(state)
		_check(order.call(state) == "", "the order failed")
		TradeMechanic.run(state)
		_close(state.home_market(pair[0]).exported.cloth, 0.0, "cloth sold")


func test_a_high_tariff_stops_a_thin_trade() -> void:
	var state := _whole_world()
	var pair := _trade_pair(state)
	state.home_market(pair[1]).prices.cloth = (0.5 * (1.0 + state.market_rules.dues) + Routes.freight(state, "veshkar", "port_merrow") * state.goods.cloth.bulk) / (1.0 - state.market_rules.dues) + 0.05
	Commands.set_tariff(state, "merrow", "none")
	TradeMechanic.run(state)
	_check(state.home_market(pair[1]).imported.cloth > 0.0, "a small gain was ignored")
	state.home_market(pair[1]).imported.cloth = 0.0
	state.home_market(pair[1]).stock.cloth = 0.0
	Commands.set_tariff(state, "merrow", "high")
	TradeMechanic.run(state)
	_close(state.home_market(pair[1]).imported.cloth, 0.0, "bought at a loss")


func test_merchants_limit_trade() -> void:
	var state := _whole_world()
	var pair := _trade_pair(state)
	for province: Province in state.provinces.values():   ## Any merchant in the two markets could carry it.
		province.pops = province.pops.filter(func(pop: Pop) -> bool: return pop.pop_class != "merchants")
	TradeMechanic.run(state)
	_close(state.home_market(pair[0]).exported.cloth, 0.0, "sold without merchants")
	_check(state.home_market(pair[0]).missed_trade > 0.0, "nobody noticed the chance")


func test_provinces_use_the_market_that_is_easiest_to_reach() -> void:
	var state := _whole_world()
	for province: Province in state.provinces.values():
		_check((province.market == "") == (province.owner == ""), "%s has the wrong kind of market" % province.id)
		if province.market != "":
			var market := state.market_at(province)
			_check(market.provinces.has(province), "%s is missing from its market" % province.id)
			for other: Market in state.markets.values():
				_check(MarketAreaMechanic.days_to(other, province) >= MarketAreaMechanic.days_to(market, province), "%s goes past %s" % [province.id, other.center])
	_check(state.provinces_of("concord").all(func(place: Province) -> bool: return place.market != ""), "a nation without a center has no market")


func test_an_embargo_moves_provinces_to_another_market() -> void:
	var state := _whole_world()
	var moved := state.provinces_of("verhaven").filter(func(place: Province) -> bool: return place.market == "port_merrow")
	_check(not moved.is_empty(), "nobody there uses Port Merrow")
	var grain := 0.0
	for market: Market in state.markets.values():
		grain += market.stock.grain
	Commands.set_embargo(state, "merrow", "verhaven", true)
	MarketAreaMechanic.start_month(state)
	for place: Province in moved:
		_check(place.market != "port_merrow", "%s still uses Port Merrow" % place.id)
	for market: Market in state.markets.values():
		grain -= market.stock.grain
		var shares := 0.0
		for place in market.provinces:
			shares += place.harvest_share
		_close(shares, 1.0, "shares of the harvest at %s" % market.center)
	_close(grain, 0.0, "grain lost on the way", 1.0)


func test_people_shut_out_of_every_market_open_their_own() -> void:
	var state := _whole_world()
	for other: String in state.countries:
		if other != "concord":
			state.countries[other].embargoes.concord = true
	MarketAreaMechanic.start_month(state)
	var centers := {}
	for place in state.provinces_of("concord"):
		centers[place.market] = true
	for id: String in centers:
		_check(state.markets[id].local and state.provinces[id].owner == "concord", "%s is no local market of theirs" % id)
	_check(centers.size() < state.provinces_of("concord").size(), "neighbours do not share a market")
	for other: String in state.countries:
		state.countries[other].embargoes.erase("concord")
	for i in 14:
		state.calendar.month = i % 12 + 1
		state.calendar.year += int(i == 12)
		MarketAreaMechanic.start_month(state)
		MarketAreaMechanic.run(state)
	_check(not state.markets.values().any(func(market: Market) -> bool: return market.local), "a local market stayed open")


func test_dues_go_to_the_owners_of_both_centers() -> void:
	var state := _whole_world()
	var pair := _trade_pair(state)
	TradeMechanic.run(state)
	_check(pair[0].budget.get("Market dues", 0.0) > 0.0 and pair[1].budget.get("Market dues", 0.0) > 0.0, "a center took no dues")
	_check(TradeMechanic.dues(state, "merrow", "merrow") == 0.0, "a nation pays dues to itself")


func test_the_homeland_pays_less_for_more_and_grows() -> void:
	var state := _new_game()
	var country := _player(state)
	country.homeland_trade.tobacco = TradeMechanic.homeland_normal(state, "tobacco")
	_close(TradeMechanic.homeland_level(state, country, "tobacco"), 1.0, "price at the normal amount")
	country.homeland_trade.tobacco *= 4.0
	_close(TradeMechanic.homeland_level(state, country, "tobacco"), 0.5, "price at four times that")
	country.homeland_trade.tobacco *= 100.0
	_close(TradeMechanic.homeland_level(state, country, "tobacco"), state.homeland.buys_price_range[0], "lowest price")
	var now := TradeMechanic.homeland_normal(state, "tobacco")
	state.calendar.year += 50
	_close(TradeMechanic.homeland_normal(state, "tobacco") / now, 1.645, "growth in 50 years", 0.01)
	country.homeland_trade.tools = TradeMechanic.homeland_normal(state, "tools") * 4.0
	_close(TradeMechanic.homeland_level(state, country, "tools"), 2.0, "price of tools when many are ordered")


func test_the_homeland_takes_only_part_of_the_merchants() -> void:
	var state := _new_game()
	var market := state.home_market(_player(state))
	for good: String in state.homeland.buys:
		market.stock[good] += 100000.0
	TradeMechanic.run(state)
	var merchants := 0.0
	for province in state.provinces_of("merrow"):
		merchants += province.people_by("pop_class").get("merchants", 0.0)
	_close(_player(state).partners.homeland[0], merchants * state.rules.merchants.trade_value_per_person * state.homeland.share_of_merchants, "value sold to the homeland", 0.1)


# --- Migration between nations ---

func test_immigration_laws_decide_who_may_settle() -> void:
	var state := _whole_world()
	var merrow := _player(state)
	var here := {"tamrin": true, "veshari": true}
	for entry: Array in [["closed", "ostren", false], ["kindred", "ostren", true], ["kindred", "veshari", true], ["kindred", "nahuri", false], ["open", "nahuri", true]]:
		merrow.immigration_law = entry[0]
		_check(MigrationMechanic.may_settle(state, merrow, entry[1], here) == entry[2], "%s under %s is wrong" % [entry[1], entry[0]])


func test_owners_do_not_take_people_where_slavery_is_forbidden() -> void:
	var state := _whole_world()
	var pops := _estate(state, 1)
	var living_here := {"concord": MigrationMechanic.peoples_in(state.countries.concord)}
	_close(MigrationMechanic.ease_of_entry(state, pops[0], "merrow", "concord", living_here), 0.0, "ease of entry for an owner")


func test_people_cross_borders_and_nobody_is_lost() -> void:
	var state := _whole_world()
	state.rules.migration.chance_yearly = 6.0
	state.rules.migration.max_chance_yearly = 6.0
	for province in _player(state).provinces:   ## Life is bad all over the nation, so the nearest better place is abroad.
		for pop in province.pops:
			pop.living_standard = 0.1
	var before := state.total_population()
	for i in 6:
		MigrationMechanic.run(state)
	_close(state.total_population(), before, "people", 0.01)
	var left := 0.0
	for people: float in _player(state).movement.left.values():
		left += people
	_check(left > 0.0, "nobody left Merrow")
	for province: Province in state.provinces.values():
		for pop in province.pops:
			_check(pop.province == province.id, "a pop is in two places")


func test_ships_bring_people_from_the_old_world() -> void:
	var state := _new_game()
	var before := state.total_population()
	state.calendar.month = 2   ## January would clear the count.
	state.arrivals = [{"culture": "tamrin", "to": ["merrow"], "yearly": 1200, "sponsored": true, "classes": {"farmers": 1}}]
	for i in 12:
		ArrivalsMechanic.run(state)
	var came: float = _player(state).movement.by_ship.tamrin
	_check(came >= 500.0 and came <= 1900.0, "%d people came" % came)
	_close(state.total_population(), before + came, "people")
	Commands.set_immigration_law(state, "merrow", "closed")
	ArrivalsMechanic.run(state)
	_close(state.total_population(), before + came, "people after closing the border")


func test_a_colony_can_call_settlers() -> void:
	var state := _new_game()
	var merrow := _player(state)
	DocksMechanic.run(state)
	_check(merrow.docks.waiting.size() == int(state.docks_rules.rules.waiting), "the docks should be full")
	merrow.docks.waiting = [{"kind": "families", "culture": "tamrin", "people": 300.0, "leaves": 1 << 30, "crop": ""}]
	merrow.treasury = 0.0
	_check(Commands.call_company(state, "merrow", 0, "oakton") != "", "called settlers without money")
	merrow.treasury = 50000.0
	var price := DocksMechanic.price(state, merrow, merrow.docks.waiting[0])
	var before := state.total_population()
	_check(Commands.call_company(state, "merrow", 0, "oakton") == "", "the call should work")
	_close(merrow.treasury, 50000.0 - price, "treasury after the call")
	merrow.docks.waiting = [{"kind": "convicts", "culture": "tamrin", "people": 200.0, "leaves": 1 << 30, "crop": ""}]
	_check(Commands.call_company(state, "merrow", 0, "oakton") != "", "two fleets at once")
	_close(DocksMechanic.dearer(state, merrow), 1.0 + state.docks_rules.rules.dearer_per_call, "price after one call")
	state.calendar.year += 1
	merrow.docks.until = 1 << 30
	DocksMechanic.run(state)
	_check(merrow.docks.fleet.is_empty(), "the fleet should have landed")
	_close(state.total_population(), before + 300.0 * (1.0 - state.docks_rules.companies.families.lost), "people after landing", 0.01)


func test_companies_name_no_people_or_nation() -> void:
	var state := _new_game()
	for kind: String in state.docks_rules.companies:
		var words: String = state.docks_rules.companies[kind].name + " " + state.docks_rules.companies[kind].text
		for culture: Dictionary in state.cultures.values():
			_check(not words.contains(culture.name), "%s names the %s" % [kind, culture.name])


# --- Many countries ---

func test_a_second_country_runs_on_its_own() -> void:
	var state := _new_game()
	var other := Country.new()
	other.id = "rival"
	other.name = "Rival"
	state.countries.rival = other
	state.give_province(state.provinces.wendlow, "rival")
	var everyone := state.total_population()
	_check(everyone > state.population_of(state.player), "the rival has no people")
	Simulation.new(state).advance_months(24)
	_check(state.population_of("rival") > 0.0, "the rival died out")
	_check(other.budget.has("Taxes"), "the rival collected no taxes")
	_check(Commands.build(state, state.player, "wendlow", "cloth_works") != "", "built in another country")
	_check(MarchingMechanic.route_to(MarchingMechanic.ways_from(state, state.player, "saltreach"), "wendlow").is_empty(), "marched into another country")


# --- The whole world ---

func test_the_map_picture_matches_the_provinces() -> void:
	var state := _whole_world()
	var picture := (load("res://map/provinces.png") as Texture2D).get_image()
	var scale := picture.get_width() / MapView.MAP_SIZE.x
	for province: Province in state.provinces.values():
		var dot := picture.get_pixelv(Vector2i(province.center * scale))
		_check(dot.r8 + 256 * dot.g8 == province.number, province.name + " is not where the picture says")
		for thing in province.known_for:
			_check(ResourceLoader.exists("res://map/goods/%s.png" % thing), "no picture for " + thing)


func test_stateless_people_live_off_their_land() -> void:
	var state := _whole_world()
	var land: Province = state.provinces.values().filter(func(place: Province) -> bool: return place.owner == "")[0]
	SubsistenceMechanic.run(state)
	_close(land.pops[0].food, 1.0, "food where there is room")
	_check(not PopulationMechanic.is_jobless(state, land.pops[0]), "they count as jobless")
	land.pops[0].size = SubsistenceMechanic.feeds(state, land) * 2.0
	SubsistenceMechanic.run(state)
	_check(land.pops[0].food < 0.6, "crowded land fed everyone")
	_check(Commands.build(state, state.player, land.id, "grain_farm") != "", "built on land without a state")


func test_the_world_survives_ten_years() -> void:
	var state := _whole_world()
	var start := state.total_population()
	var before := {}
	for id: String in state.countries:
		before[id] = state.population_of(id)
	Simulation.new(state).advance_months(120)
	_check(state.total_population() > start * 0.9 and state.total_population() < start * 1.3, "the world went from %d to %d people" % [start, state.total_population()])
	var built := 0
	for id: String in before:   ## Without the nations made since.
		_check(state.population_of(id) > before[id] * 0.7, "%s fell from %d to %d" % [id, before[id], state.population_of(id)])
		for event: Dictionary in state.countries[id].events:
			built += int(id != state.player and event.text.contains("finished in"))
	_check(built > 5, "computer-run countries built only %d things" % built)
	var player := _player(state)
	_check(player.assembly.yours.is_empty() and player.tariff == player.usual_tariff or player.assembly.held.has("tariff"), "the computer gave the player's orders")


func test_the_monthly_turn_can_be_spread_out() -> void:
	var whole := _new_game()
	var parts := _new_game()
	Simulation.new(whole).advance_months(6)
	var sim := Simulation.new(parts)
	while parts.calendar.month != 7 or sim.is_busy():
		if sim.is_busy():
			sim.run_step()
		else:
			sim.begin_day()
	sim.finish_month()
	_close(parts.total_population(), whole.total_population(), "population", 0.0001)
	_close(_player(parts).treasury, _player(whole).treasury, "treasury", 0.0001)


func test_first_merchants_can_appear() -> void:
	var state := _new_game()
	var market := state.home_market(_player(state))
	market.merchant_income = 0.0
	market.missed_trade = 100000.0
	market.missed_profit = 50000.0
	var place: Province = state.provinces.port_merrow
	for province: Province in state.provinces.values():
		province.pops = province.pops.filter(func(pop: Pop) -> bool: return pop.pop_class != "merchants")
	_check(MigrationMechanic.prospects(state, place, WorkMechanic.offers(state, state.countries[place.owner], market)).merchants > 0.0, "nobody would become the first merchant")
	market.missed_trade = 0.0
	market.missed_profit = 0.0
	market.earned.clear()
	_close(MigrationMechanic.prospects(state, place, WorkMechanic.offers(state, state.countries[place.owner], market)).merchants, 0.0, "prospects with nothing to sell")


# --- Trade laws, buildings and new centers ---

func test_mercantilism_brings_provinces_home() -> void:
	var state := _whole_world()
	var country: Country = state.countries.verhaven
	var abroad := func() -> int: return country.provinces.filter(func(place: Province) -> bool: return MarketAreaMechanic.owner_of(state, state.markets[place.market]) != country.id).size()
	country.trade_law = "free"
	var before: int = abroad.call()
	country.trade_law = "mercantilism"
	for month in 12:
		state.calendar.month = month + 1
		MarketAreaMechanic.run(state)
	_check(abroad.call() < before, "no province came home, %d were abroad" % before)


func test_a_founded_center_opens_a_market() -> void:
	var state := _new_game()
	var country := _player(state)
	var place: Province = state.provinces.aldermoor
	country.treasury = 100000.0
	_check(Commands.build_trade_work(state, country.id, place.id, "center") == "", "the center could not be begun")
	_check(country.treasury <= 80000.0, "the fee was not paid")
	TradeWorksMechanic.open_center(state, country, place)
	_check(state.markets.has(place.id) and place.market == place.id, "no market opened")


func test_unowned_land_barters() -> void:
	var state := _whole_world()
	BarterMechanic.run(state)
	_check(state.provinces.values().any(func(place: Province) -> bool: return place.owner == "" and not place.barter.is_empty()), "nobody barters")
	_check(state.provinces.values().all(func(place: Province) -> bool: return place.owner == "" or place.barter.is_empty()), "owned land barters")


# --- Computer rulers ---

func _ruled_state(ruler: String) -> GameState:
	## Merrow, as if the computer ran it, after one ordinary month.
	var state := _new_game()
	_player(state).ruler = ruler
	Simulation.new(state).advance_months(1)
	return state


func test_rulers_tax_more_when_poor_and_less_when_rich() -> void:
	var state := _ruled_state("careful_council")
	var country := _player(state)
	var ruler: Dictionary = state.rulers.careful_council
	_tax_all(state, 0.07)
	country.seats = ""   ## A ruler without an assembly.
	country.treasury = 0.0
	country.budget = {"Taxes": 100.0, "Administration": -500.0}
	RulerMechanic.review_taxes(state, country, ruler)
	_check(is_equal_approx(country.tax_on("farmers"), 0.1), "an empty treasury did not raise taxes")
	for i in 2:   ## With an empty treasury the limit of this ruler, 10%, is 3 points higher.
		RulerMechanic.review_taxes(state, country, ruler)
		_check(is_equal_approx(country.tax_on("farmers"), 0.13), "taxes are not at what this ruler allows with an empty treasury")
	country.treasury = 1000000.0
	for id: String in country.estates:
		country.estates[id].satisfaction = 80.0
	country.estates.labourers.satisfaction = 20.0
	RulerMechanic.review_taxes(state, country, ruler)
	_check(is_equal_approx(country.tax_on("labourers"), 0.1) and is_equal_approx(country.tax_on("gentry"), 0.13), "the cut did not go to the unhappy estate")


func test_rulers_build_only_with_savings_to_spare() -> void:
	var state := _ruled_state("careful_council")
	var country := _player(state)
	var projects := func() -> int:
		var total := 0
		for province in country.provinces:
			total += province.construction.size() + int(not province.public_work.is_empty())   ## Clearing land counts too.
		return total
	for province in country.provinces:   ## Leave no room in the fields, so that more would pay.
		province.slots.grain_farm = 0
	state.home_market(country).prices.grain = 2.0
	country.treasury = 1000.0
	RulerMechanic.build(state, country, state.rulers.careful_council)
	_check(projects.call() == 0, "built with no money")
	country.treasury = 200000.0
	RulerMechanic.build(state, country, state.rulers.careful_council)
	_check(projects.call() == 1, "a rich ruler built nothing")
	_check(country.treasury < 200000.0, "the building was free")


func test_rulers_follow_their_granary_policy() -> void:
	var state := _ruled_state("careful_council")
	var country := _player(state)
	country.treasury = 1000000.0
	for case: Array in [["old_kingdom", true], ["trading_company", false], ["patient_builder", true]]:
		RulerMechanic.review_granary(state, country, state.rulers[case[0]])
		_check(country.granary_open == case[1], "%s got the granary wrong" % case[0])


func test_an_outnumbered_ruler_tightens_the_law_and_later_relents() -> void:
	var state := _ruled_state("proud_crown")
	var country := _player(state)
	country.seats = ""   ## A ruler without an assembly.
	country.law_changed = 1600
	country.treasury = 1000000.0
	for province in country.provinces:
		for pop in province.pops:
			pop.culture = "veshari"
	RulerMechanic.review_laws(state, country, state.rulers.trading_company)
	_check(country.marriage_law == "tolerance", "a ruler who ignores strangers changed the law")
	RulerMechanic.review_laws(state, country, state.rulers.proud_crown)
	_check(country.marriage_law == "separation", "the law did not tighten")
	RulerMechanic.review_laws(state, country, state.rulers.proud_crown)
	_check(country.caste_law == "open", "two laws changed within a few years")
	for province in country.provinces:
		for pop in province.pops:
			pop.culture = "tamrin"
	for i in 3:
		country.law_changed = 1600
		RulerMechanic.review_laws(state, country, state.rulers.proud_crown)
	_check(country.marriage_law == "tolerance" and country.caste_law == "open", "it did not go back to its usual laws, but to %s and %s" % [country.marriage_law, country.caste_law])


# --- The whole game ---

func test_same_seed_gives_the_same_history() -> void:
	var first := _new_game()
	var second := _new_game()
	Simulation.new(first).advance_months(36)
	Simulation.new(second).advance_months(36)
	_close(first.total_population(), second.total_population(), "population", 0.0001)
	_close(_player(first).treasury, _player(second).treasury, "treasury", 0.0001)


func test_twenty_years_stay_sensible() -> void:
	var state := _new_game()
	var start := state.total_population()
	var sim := Simulation.new(state)
	var growth: Array[float] = []
	var before := start
	for year in 20:
		sim.advance_months(12)
		growth.append(state.total_population() - before)
		before = state.total_population()
	_check(before > start * 0.6 and before < start * 1.8, "population went from %d to %d" % [start, before])
	_check(growth.min() < growth.max() * 0.4, "no year was harder than another: %s" % [growth])
	for province: Province in state.provinces.values():
		for pop in province.pops:
			_check(is_finite(pop.size) and pop.size > 0.0, "a pop has an impossible size")
			_check(pop.province == province.id, "a pop is in two places")
	for good: String in state.goods:
		var price: float = state.home_market(_player(state)).prices[good]
		_check(is_finite(price) and price > 0.0, good + " has an impossible price")
		_check(state.home_market(_player(state)).stock[good] >= -0.001, good + " has negative stock")


# --- Portraits ---

func test_every_culture_has_a_working_gene_code() -> void:
	var problems := PortraitTests.problems_with_codes(_new_game())
	_check(problems.is_empty(), ", ".join(problems))


func test_no_portrait_pictures_are_missing() -> void:
	var missing := PortraitTests.missing_pictures(_new_game())
	_check(missing.is_empty(), "missing: " + ", ".join(missing))


func test_genes_and_class_change_the_portrait() -> void:
	var farmer := Portraits.draw("32aabAbbaa4baaaa", "farmers")
	_check(PortraitTests.same(farmer, Portraits.draw("32aabAbbaa4baaaa", "farmers")), "the same code gave two pictures")
	_check(not PortraitTests.same(farmer, Portraits.draw("72aabAbbaa4baaaa", "farmers")), "skin made no difference")
	_check(not PortraitTests.same(farmer, Portraits.draw("32aabCbbaa4baaaa", "farmers")), "dye made no difference")
	_check(not PortraitTests.same(farmer, Portraits.draw("32aabAbbaa4baaaa", "gentry")), "class made no difference")
	_check(not PortraitTests.same(farmer, Portraits.draw("32aabAbbaa4baaaa", "farmers", true)), "the man and the woman look the same")


func test_a_mistyped_gene_code_is_reported() -> void:
	_check(Portraits.problem_with("32aab") != "", "a short code was accepted")
	_check(Portraits.problem_with("32zabAbbaa") != "", "an unknown letter was accepted")
	_check(Portraits.problem_with("32aabAbbaa4baaaa") == "", "a good code was refused")


# --- Slavery ---

func _estate(state: GameState, people: int, province := "wendlow") -> Array[Pop]:
	## An empty province with one gentry pop, first in the list, that owns the rest.
	var place: Province = state.provinces[province]
	place.pops.clear()
	var pops := _people_of(state, province, "tamrin", "gentry", 1)
	pops.append_array(_people_of(state, province, "kassenka", "enslaved", people))
	for i in range(1, pops.size()):
		pops[i].owner = pops[0].id
	return pops


func test_every_enslaved_pop_has_an_owner_beside_it() -> void:
	var state := _whole_world()
	var simulation := Simulation.new(state)
	var enslaved := 0
	for month in 37:
		if month > 0:
			simulation.advance_months(1)
		if month % 12 > 0:
			continue
		for province: Province in state.provinces.values():
			var gentry := province.pops.filter(func(pop: Pop) -> bool: return pop.pop_class == "gentry").map(func(pop: Pop) -> int: return pop.id)
			for pop in province.pops:
				if SlaveryMechanic.is_owned(state, pop):
					enslaved += 1
					_check(pop.owner in gentry, "an enslaved pop in %s has no owner there" % province.name)
				else:
					_check(pop.owner == 0, "a free pop in %s has an owner" % province.name)
	_check(enslaved > 0, "nobody is enslaved, so this tested nothing")


func test_enslaved_people_move_only_with_their_owner() -> void:
	var state := _new_game()
	var pops := _estate(state, 3)
	var stranger := _people_of(state, "wendlow", "kassenka", "enslaved", 1)[0]
	var other := _people_of(state, "wendlow", "tamrin", "gentry", 1)[0]
	stranger.owner = other.id
	state.rules.migration.chance_yearly = 100000.0
	state.rules.migration.max_chance_yearly = 12.0
	for pop in state.provinces.wendlow.pops:
		pop.living_standard = 50.0 if pop.pop_class == "gentry" else 0.01
	MigrationMechanic.run(state)
	for pop in pops:
		_check(pop.province == "wendlow", "an enslaved pop moved by itself")
	MigrationMechanic.move(state, pops[0], state.provinces.wendlow, state.provinces.saltreach)
	for pop in pops:
		_check(pop.province == "saltreach" and pop in state.provinces.saltreach.pops, "the estate did not move together")
	_check(stranger.province == "wendlow", "another owner's people moved too")


func test_property_passes_on_when_gentry_change() -> void:
	var state := _new_game()
	var pops := _estate(state, 4)
	pops[0].size = 200.0
	var part := Portions.take(state, pops[0], 100.0)
	var gentry: Array = [pops[0], part]
	for pop: Pop in gentry:
		_close(DriftMechanic.people_in(SlaveryMechanic.people_of(state, pop)), 200.0, "people owned by half of the gentry")
	PopulationMechanic.tidy_pops(state)
	gentry = state.provinces.wendlow.pops.filter(func(pop: Pop) -> bool: return pop.pop_class == "gentry")
	_check(gentry.size() == 1 and gentry[0].size == 200.0, "the gentry did not merge")
	_close(DriftMechanic.people_in(SlaveryMechanic.people_of(state, gentry[0])), 400.0, "people owned after the merger")
	pops = state.provinces.wendlow.pops.duplicate()
	pops.erase(gentry[0])
	pops.push_front(gentry[0])
	state.provinces.wendlow.pops.erase(gentry[0])
	SlaveryMechanic.run(state)
	for i in range(1, pops.size()):
		var heir: Array = state.provinces[pops[i].province].pops.filter(func(pop: Pop) -> bool: return pop.id == pops[i].owner)
		_check(heir.size() == 1 and heir[0].pop_class == "gentry", "nobody inherited")


func test_owners_take_the_earnings_and_pay_the_keep() -> void:
	var state := _new_game()
	var pops := _estate(state, 2, "saltreach")
	WorkMechanic.run(state)
	var keep := MarketMechanic.needs_at(state, state.provinces.saltreach, "enslaved")
	for i in [1, 2]:
		_check(pops[i].job != "" and state.jobs[pops[i].job].gang_work > 0.8, "sent to %s" % pops[i].job)
		_check(is_equal_approx(pops[i].income, keep), "an enslaved pop kept %s, not its keep" % pops[i].income)
	_check(pops[0].income > state.rules.work.odd_jobs_pay, "the owner gained nothing")
	var tax_before: float = state.countries.merrow.treasury
	for province in state.provinces_of("merrow"):
		if province.id != "saltreach":
			province.pops.clear()
	GovernmentMechanic.collect_taxes(state)
	_check(is_equal_approx(pops[1].income, keep), "an enslaved pop was taxed")
	_check(state.countries.merrow.treasury > tax_before, "the owner was not taxed")


func test_a_ruined_owner_cannot_feed_everyone() -> void:
	var state := _new_game()
	var pops := _estate(state, 5)
	state.provinces.wendlow.slots.clear()
	pops[0].savings = 0.0
	WorkMechanic.run(state)
	_check(pops[1].income < MarketMechanic.needs_at(state, state.provinces.wendlow, "enslaved"), "food came from nowhere")


func test_forced_work_suits_some_crops_only() -> void:
	var state := _new_game()
	var place: Province = state.provinces.wendlow
	_estate(state, 1)
	var pop: Pop = place.pops[1]
	pop.job = "grain_farm"
	_check(WorkMechanic.work_done(state, place).grain_farm < 100.0, "gangs grow grain as well as free farmers")
	pop.job = "cane_field"
	_check(is_equal_approx(WorkMechanic.work_done(state, place).cane_field, 100.0), "gangs should match free farmers on cane")
	for job: String in state.jobs:
		if not state.jobs[job].building in ["land", "mine"] and state.jobs[job].makes != "fish":
			_check(not state.jobs[job].has("gang_work"), "%s should not take enslaved workers yet" % job)


func test_only_free_farmers_make_goods_at_home() -> void:
	var made := []
	for pop_class in ["farmers", "enslaved"]:
		var state := _new_game()
		for province in state.provinces_of("merrow"):
			province.pops.clear()
		_estate(state, 0)
		var pop := _people_of(state, "wendlow", "tamrin", pop_class, 1)[0]
		pop.owner = state.provinces.wendlow.pops[0].id if pop_class == "enslaved" else 0
		WorkMechanic.run(state)
		made.append(state.home_market(state.countries.merrow).made.clothes)
	_check(made[0] > 0.0, "free farmers made no clothes at home")
	_check(made[1] == 0.0, "enslaved people made goods for sale at home")


func test_ending_slavery_frees_everyone() -> void:
	var state := _new_game()
	var pops := _estate(state, 3)
	var before := state.total_population()
	_check(Commands.set_slavery_law(state, "merrow", "forbidden") == "", "the law did not change")
	for i in range(1, pops.size()):
		_check(pops[i].pop_class == "farmers" and pops[i].owner == 0 and pops[i].culture == "kassenka", "not free, or lost its people")
	_check(is_equal_approx(before, state.total_population()), "people were lost")
	Commands.set_slavery_law(state, "merrow", "property")
	SlaveryMechanic.run(state)
	_check(pops[1].owner == 0, "changing the law back enslaved someone")


func test_the_state_can_own_people() -> void:
	var state := _new_game()
	var pops := _estate(state, 3)
	var player := _player(state)
	Commands.set_slave_owners_law(state, "merrow", "state")
	_check(range(1, pops.size()).all(func(i: int) -> bool: return pops[i].owner == SlaveryMechanic.STATE), "the state did not take them")
	SlaveryMechanic.run(state)
	_check(StateSlaveryMechanic.held(player) >= 300.0, "the state lost people")
	_check(SlaveryMechanic.compensation(state, "merrow") == 0.0, "the state would pay itself")
	WorkMechanic.run(state)
	_check(player.budget.get("Keep of enslaved people", 0.0) < 0.0, "the treasury does not feed them")
	Commands.set_slave_owners_law(state, "merrow", "gentry")
	_check(StateSlaveryMechanic.held(player) == 0.0 and pops[1].owner > 0, "they were not sold back")


func test_forbidden_ground_frees_people_who_reach_it() -> void:
	var state := _whole_world()
	var pops := _estate(state, 1)
	MigrationMechanic.move(state, pops[0], state.provinces.wendlow, state.provinces.new_accord)
	_check(pops[1].province == "new_accord" and pops[1].owner == 0 and pops[1].pop_class == "farmers", "still enslaved in Concord")


func test_cheap_goods_sell_more_and_make_life_better() -> void:
	var state := _new_game()
	var town: Province = state.provinces.port_merrow
	var market := state.market_at(town)
	state.calendar.year += 10   ## The habit of buying comforts has grown.
	var pop: Pop = town.pops.filter(func(one: Pop) -> bool: return one.pop_class == "labourers")[0]
	var needed := MarketMechanic.needs_at(state, town, "labourers")
	pop.usual_income = needed * 2.0
	var before := MarketMechanic.comforts_for_a_coin(state, town, "labourers")
	var living := MarketMechanic.living(2.0, MarketMechanic.dearness_of_comforts(state, market, "labourers"))
	_close(MarketMechanic.money_for_comforts(state, pop, needed, needed), needed * 0.8, "money for comforts")
	market.prices.clothes *= 0.5
	_check(MarketMechanic.comforts_for_a_coin(state, town, "labourers").goods.clothes > before.goods.clothes * 1.9, "half the price did not sell twice as much")
	_check(MarketMechanic.living(2.0, MarketMechanic.dearness_of_comforts(state, market, "labourers")) > living, "cheap clothes did not make life better")
	market.prices.clothes = state.goods.clothes.base_price * 2.0
	_check(not MarketMechanic.comforts_for_a_coin(state, town, "labourers").goods.has("clothes"), "people bought expensive clothes as a comfort")
	pop.usual_income = needed * 0.8
	_close(MarketMechanic.money_for_comforts(state, pop, needed, needed), 0.0, "comforts of a poor pop")


func test_people_get_half_used_to_a_good_life() -> void:
	var state := _new_game()
	var country := _player(state)
	country.estates.clear()   ## Nobody to compare with.
	var pop: Pop = state.provinces.aldermoor.pops.filter(func(one: Pop) -> bool: return one.pop_class == "farmers")[0]
	pop.living_standard = 1.4
	pop.expected = 0.9
	_check(ExpectationMechanic.militancy(state, pop) < -1.4, "a better life calms nobody")
	for month in 240:
		ExpectationMechanic.run_pop(state, country, pop)
	_close(pop.expected, 1.08, "expected after 20 good years", 0.01)
	_check(ExpectationMechanic.militancy(state, pop) < -0.8, "wealth lost all of its calm")
	pop.living_standard = 1.0
	_check(ExpectationMechanic.militancy(state, pop) > 0.3 and ExpectationMechanic.keenness(state, pop) > 1.1, "nobody minds the loss")
	for month in 120:
		ExpectationMechanic.run_pop(state, country, pop)
	_check(ExpectationMechanic.militancy(state, pop) < 0.0, "still angry after ten years")
	pop.pop_class = "gentry"
	pop.living_standard = 0.9
	pop.expected = 0.9
	ExpectationMechanic.change_class(state, pop, "merchants")
	_check(pop.expected > 1.8 and pop.expected < 2.3, "a fallen gentleman expects %.2f" % pop.expected)


func test_factories_let_made_goods_get_cheaper() -> void:
	var state := _new_game()
	var market := state.market_at(state.provinces.port_merrow)
	var owner: Country = state.countries[state.provinces[market.center].owner]
	var usual: float = state.goods.clothes.base_price
	for knows: bool in [false, true]:
		if knows:
			owner.embraced["factory_system"] = 0
		for month in 60:
			market.stock.clothes = 10000000.0
			MarketMechanic.move_prices(state)
		_close(market.prices.clothes, usual * (state.rules.market.lowest_price_made if knows else state.rules.market.lowest_price), "price of clothes nobody needs", 0.01)


func test_living_standard_is_measured_against_a_free_farmer() -> void:
	var state := _new_game()
	var pops := _estate(state, 1, "saltreach")
	Simulation.new(state).advance_months(3)
	_check(pops[1].living_standard < 0.9, "enslaved people seem to live as well as free farmers: %.2f" % pops[1].living_standard)


func test_enslaved_people_stay_a_part_of_their_people() -> void:
	## They marry far less with the gentry who own them than with other working people.
	var state := _new_game()
	_check(ContactMechanic.closeness(state, "enslaved", "gentry") < ContactMechanic.closeness(state, "enslaved", "farmers"), "too close to the gentry")
	_check(not state.classes.enslaved.can_serve and state.classes.enslaved.can_become.is_empty(), "enslaved people can leave their class by themselves")


# --- Laws, consciousness and militancy ---

func _plantation(state: GameState) -> Province:
	## A province with one gentry pop, first in its list, that owns two enslaved pops.
	_estate(state, 2)
	return state.provinces.wendlow


func test_slavery_can_be_forbidden_in_one_province() -> void:
	var state := _new_game()
	var country := _player(state)
	var place := _plantation(state)
	var held := place.pops.filter(func(pop: Pop) -> bool: return pop.owner != 0)
	var home: Province = state.provinces.port_merrow
	if not home.has_class("gentry"):
		_people_of(state, home.id, "tamrin", "gentry", 1)
	_check(Commands.forbid_slavery_in(state, "nobody", place.id, true) != "", "another country gave the order")
	_check(Commands.forbid_slavery_in(state, country.id, place.id, true) == "", "the ban was refused")
	for pop: Pop in held:
		_check(pop.province != place.id and pop.owner != 0 and pop.pop_class == "enslaved", "they should be sold to another province")
	_check(SlaveTradeMechanic.opening(state, place, 50.0).is_empty(), "gentry can still buy people here")
	_check(not country.estates.gentry.memories.is_empty(), "the gentry forgot the forced sale")
	SlaveryMechanic.run(state)
	_check(not place.has_class("enslaved"), "someone is held where it is forbidden")
	state.give_province(place, "")
	_check(not place.no_slavery, "the ban outlived the state's rule")


func test_gentry_mind_a_ban_most_where_cash_crops_pay() -> void:
	var state := _new_game()
	var country := _player(state)
	var place := _plantation(state)
	var context := PoliticsMechanic.context(state, country.id)
	place.no_slavery = true
	place.slots = {}
	var poor := SlaveryMechanic.anger_over_bans(state, place)
	place.slots = {"tobacco_field": 5}
	state.home_market(country).prices.tobacco *= 10.0
	var rich := SlaveryMechanic.anger_over_bans(state, place)
	_close(poor, state.rules.slavery.ban_anger[0], "anger on poor land", 0.001)
	_close(rich, state.rules.slavery.ban_anger[1], "anger on rich land", 0.001)
	_close(SlaveryMechanic.ban_points(state, country), -state.rules.slavery.ban_satisfaction[1], "satisfaction lost over rich land", 0.001)
	_close(UnrestMechanic.causes(state, context, place.pops[0]).get("Slavery forbidden here", 0.0), rich, "anger of the gentry there", 0.001)


func test_computer_states_forbid_slavery_where_they_are_weak() -> void:
	var state := _new_game()
	var country := _player(state)
	var place: Province = state.provinces.wendlow
	_people_of(state, place.id, "tamrin", "farmers", 1)
	place.pops = place.pops.filter(func(pop: Pop) -> bool: return pop.pop_class == "farmers").slice(0, 1)
	place.control = 0.2
	RulerMechanic.review_slavery(state, country)
	_check(place.no_slavery, "a weak province without soldiers should be closed to slavery")
	place.control = 0.9
	RulerMechanic.review_slavery(state, country)
	_check(not place.no_slavery, "a firmly held province should be open again")


func test_every_law_in_the_menu_can_be_changed() -> void:
	var state := _new_game()
	var country := _player(state)
	for kind: String in state.laws.menu:
		for law: String in PoliticsMechanic.choices(state, country, kind):
			if law == PoliticsMechanic.current(state, country, kind):
				continue
			if not PoliticsMechanic.is_by_order(state, kind):
				_check(Commands.change_law(state, country.id, kind, law) != "", "%s changed without a vote" % kind)
			_check(Commands.decree_law(state, country.id, kind, law) == "", "%s did not change to %s" % [kind, law])
			_check(PoliticsMechanic.current(state, country, kind) == law, "%s is not %s" % [kind, law])


# --- The assembly ---

func _sitting(state: GameState) -> Country:
	## Merrow with its Council in session and nothing raised.
	Simulation.new(state).advance_months(1)
	var country := _player(state)
	country.assembly.issues = []
	country.assembly.opened = true
	country.assembly.until = PoliticsMechanic.months(state) + 4
	return country


func test_a_higher_tax_needs_a_vote() -> void:
	var state := _new_game()
	var country := _sitting(state)
	_check(Commands.set_tax(state, "merrow", "labourers", 0.12) != "", "it rose without a vote")
	_check(Commands.set_tax(state, "merrow", "labourers", 0.09) == "", "a cut needed a vote")
	_check(Commands.bring_issue(state, "merrow", {"asks": "rise", "rates": {"labourers": 0.12}}) == "", "it could not be brought")
	for estate: Dictionary in country.estates.values():
		estate.satisfaction = 90.0   ## They trust the ruler, and labourers have no seats.
	_check(AssemblyMechanic.passes(AssemblyMechanic.tally(state, country, country.assembly.yours)), "it would fail")
	AssemblyMechanic._vote(state, country)
	_close(country.tax_on("labourers"), 0.12, "the tax after the vote")
	_check(not country.assembly.opened and country.assembly.yours.is_empty() and country.assembly.next > PoliticsMechanic.months(state), "the meeting did not end")


func test_deals_and_vetoes_change_a_vote() -> void:
	var state := _new_game()
	var country := _sitting(state)
	country.treasury = 1000000.0
	country.assembly.issues.append(AssemblyMechanic.with_votes({"asks": "privilege", "estate": "gentry", "privilege": "undivided_estates", "by": "gentry"}, 0))
	_check(Commands.make_deal(state, "merrow", 0, "farmers", "coins") != "", "a deal without a side")
	Commands.take_side(state, "merrow", 0, 1)
	var before: float = AssemblyMechanic.tally(state, country, country.assembly.issues[0]).yes
	_check(Commands.make_deal(state, "merrow", 0, "farmers", "coins") == "", "no deal")
	_check(AssemblyMechanic.tally(state, country, country.assembly.issues[0]).yes > before, "the deal won no votes")
	country.assembly.issues[0].veto = true
	AssemblyMechanic._vote(state, country)
	_check(not country.estates.gentry.privileges.has("undivided_estates"), "the veto did nothing")


func test_dissolving_costs_trust_and_stops_tax_rises() -> void:
	var state := _new_game()
	var country := _sitting(state)
	country.assembly.issues.append(AssemblyMechanic.with_votes({"asks": "privilege", "estate": "gentry", "privilege": "undivided_estates", "by": "gentry"}, 0))
	var effects := AssemblyMechanic.if_dissolved(state, country)
	_check(effects.chance > 0.0 and "gentry" in effects.backers, "no danger")
	_check(Commands.dissolve_assembly(state, "merrow") == "", "it would not go")
	_close(country.estates.gentry.satisfaction, effects.satisfaction.gentry[1], "satisfaction of the backers")
	_check(country.assembly.no_rises and not country.assembly.opened, "it is still there")
	AssemblyMechanic._rebel(state, country)
	_check(state.revolts.size() == 1, "nobody rebelled")


func test_freeing_people_angers_owners_and_calms_the_freed() -> void:
	var anger := {}
	for pay: bool in [false, true]:
		var state := _new_game()
		var home := _plantation(state)
		var owner: Pop = home.pops[0]
		var held: Pop = home.pops[1]
		owner.militancy = 3.0
		held.militancy = 7.0
		_player(state).treasury = 1000000.0
		var savings := owner.savings
		_check(Commands.decree_law(state, "merrow", "slavery", "forbidden", pay) == "", "the law did not change")
		_check(held.owner == 0 and held.militancy < 7.0, "the freed were not calmer")
		_check((owner.savings > savings) == pay, "compensation went wrong")
		anger[pay] = owner.militancy
	_check(anger[false] > anger[true] and anger[true] > 3.0, "compensation did not soften the owners")


func test_hunger_and_bondage_make_people_angry() -> void:
	var state := _new_game()
	var home := _plantation(state)
	var context := PoliticsMechanic.context(state, "merrow")
	var free := state.add_pop("tamrin", state.cultures.tamrin.genes, "farmers", home.id, 100.0)
	var calm := UnrestMechanic.total(UnrestMechanic.causes(state, context, free))
	free.food = 0.5
	_check(UnrestMechanic.total(UnrestMechanic.causes(state, context, free)) > calm + 2.0, "hunger did not matter")
	free.food = 1.0
	free.job = "grain_farm"
	calm = UnrestMechanic.total(UnrestMechanic.causes(state, context, free))
	_check(UnrestMechanic.total(UnrestMechanic.causes(state, context, home.pops[1])) > calm + 3.0, "bondage did not matter")


func test_better_laws_leave_enslaved_people_less_angry() -> void:
	var state := _new_game()
	var home := _plantation(state)
	home.pops[1].job = "cane_field"
	var last := INF
	for law in ["property", "regulated", "free_births"]:
		Commands.set_slavery_law(state, "merrow", law)
		var level := UnrestMechanic.total(UnrestMechanic.causes(state, PoliticsMechanic.context(state, "merrow"), home.pops[1]))
		_check(level < last, "%s was no better" % law)
		last = level


func test_militancy_moves_slowly_and_stays_in_range() -> void:
	var state := _new_game()
	Simulation.new(state).advance_months(24)
	for province: Province in state.provinces.values():
		for pop in province.pops:
			_check(pop.militancy >= 0.0 and pop.militancy <= 10.0 and pop.consciousness >= 0.0 and pop.consciousness <= 10.0, "out of range")


func test_angry_people_work_less_and_angry_gentry_pay_less() -> void:
	var state := _new_game()
	var home := _plantation(state)
	var pop: Pop = home.pops[1]
	pop.job = "cane_field"
	pop.militancy = 3.0
	var calm := WorkMechanic.output_share(state, pop)
	pop.militancy = 10.0
	_close(WorkMechanic.output_share(state, pop), calm * (1.0 - state.rules.unrest.slow_work_most), "slow work")
	var taxes := {}
	for militancy: float in [0.0, 10.0]:
		home.pops[0].income = 10.0
		home.pops[0].militancy = militancy
		_player(state).budget = {}
		GovernmentMechanic.collect_taxes(state)
		taxes[militancy] = _player(state).budget.Taxes
	_check(taxes[10.0] < taxes[0.0], "angry gentry paid in full")


func test_towns_make_people_more_aware() -> void:
	var state := _new_game()
	var pop := _first_pop(state, "port_merrow", "farmers")
	_check(UnrestMechanic.awareness(state, pop, 0.8, false) > UnrestMechanic.awareness(state, pop, 0.0, false), "towns did not matter")


func test_petitions_are_written_and_answers_matter() -> void:
	var results := {}
	for yes: bool in [true, false]:
		var state := _new_game()
		var country := _player(state)
		_tax_all(state, 0.15)
		country.seats = ""   ## Where there is an assembly, nobody writes petitions.
		Commands.set_land_law(state, "merrow", "clears")   ## Or they would ask for land first.
		for province in country.provinces:
			for pop in province.pops:
				if pop.owner == 0:
					pop.consciousness = 6.0
					pop.militancy = 4.0
					pop.living_standard = 0.7
		PoliticsMechanic._write_petition(state, country)
		_check(country.petition.get("asks", "") == "taxes", "they asked for %s" % country.petition.get("asks", "nothing"))
		var angry := PoliticsMechanic.backers(state, PoliticsMechanic.context(state, country.id), country.petition)
		_check(Commands.answer_petition(state, country.id, yes) == "", "could not answer")
		results[yes] = angry[0].militancy
		_check((country.taxes.values().min() < 0.149) == yes, "the wrong tax")
		_check(country.petition.is_empty(), "the petition is still there")
	_check(results[true] < 4.0 and results[false] > 4.0, "the answer changed nobody's mood")


# --- Buying freedom, flight and revolt ---

func test_people_buy_their_freedom_where_the_law_allows_it() -> void:
	for law in ["property", "regulated"]:
		var state := _new_game()
		var home := _plantation(state)
		Commands.set_slavery_law(state, "merrow", law)
		var people := home.population()
		var enslaved: float = home.people_by("pop_class").enslaved
		for i in 240:
			SlaveryMechanic.run(state)
		_check((home.people_by("pop_class").enslaved < enslaved) == (law == "regulated"), "wrong under %s" % law)
		_close(home.population(), people, "the population", 0.01)


func test_children_born_free_ends_slavery_in_time() -> void:
	var state := _new_game()
	var home := _plantation(state)
	Commands.set_slavery_law(state, "merrow", "free_births")
	var pop: Pop = home.pops[1]
	for i in 120:
		PopulationMechanic.run(state)
		SlaveryMechanic._free_children_grow_up(state, home)
	_check(pop.size < 90.0, "enslaved people still grow by births")
	_check(home.pops.any(func(other: Pop) -> bool: return other.culture == pop.culture and other.owner == 0), "no free children")


func test_angry_people_flee_to_free_land_and_are_free_there() -> void:
	var state := _whole_world()
	var home: Province = state.provinces.saltreach
	var refuge := UnrestMechanic.find_refuge(state, home)
	_check(refuge != null and not SlaveryMechanic.is_allowed(state, refuge.owner), "no refuge")
	var pop := _first_pop(state, "saltreach", "enslaved")
	var people := state.total_population()
	UnrestMechanic.escape(state, pop, 20.0, home, refuge)
	_close(state.total_population(), people, "the population", 0.01)
	var runaways: Pop = refuge.pops[-1]
	_check(runaways.culture == pop.culture and runaways.owner == 0 and runaways.pop_class == "farmers", "they are not free")


func _rising(state: GameState) -> Province:
	## Two hundred enslaved people in revolt, and calm everywhere else.
	var home := _plantation(state)
	for province: Province in state.provinces.values():
		for pop in province.pops:
			if pop.owner != 0:
				pop.militancy = 3.0
	for pop in home.pops:
		if pop.owner != 0:
			pop.militancy = 9.0
	RevoltMechanic.begin(state, home, "slave")
	return home


func test_a_rising_stops_work_and_soldiers_put_it_down() -> void:
	var state := _new_game()
	var home := _rising(state)
	_check(state.revolts.has(home.id), "nobody rose")
	home.pops[1].job = "cane_field"
	_check(WorkMechanic.output_share(state, home.pops[1]) == 0.0, "rebels are still working")
	var weak: float = RevoltMechanic.strength(state, home).defenders
	var unit := ArmyUnit.new()
	unit.id = state.new_unit_id()
	unit.country = "merrow"
	unit.pop = state.add_pop("tamrin", state.cultures.tamrin.genes, "farmers", home.id, 200.0)
	home.pops.erase(unit.pop)
	unit.pop.unit = unit.id
	state.units[unit.id] = unit
	_check(RevoltMechanic.strength(state, home).defenders > weak, "soldiers did not help")
	var people := state.total_population()
	for i in 40:
		BattleMechanic.run_day(state)
	_check(not state.revolts.has(home.id), "the rising never ended")
	_check(state.total_population() < people and state.units.size() == 1, "nobody fell, or rebels are still in arms")
	_check(home.pops[1].owner != 0 and home.pops[1].revolt == 0, "they won against soldiers")


func test_a_slave_revolt_always_does_damage_and_its_defeat_calms_the_enslaved() -> void:
	var state := _new_game()
	var home := _plantation(state)
	home.slots["sugar_works"] = 3
	var room := LandMechanic.room(state, home)
	for province: Province in state.provinces.values():
		for pop in province.pops:
			if pop.owner != 0:
				pop.militancy = 9.0 if province == home else 5.0
	RevoltMechanic.begin(state, home, "slave")
	_check(home.slots.sugar_works < 3 and LandMechanic.room(state, home) < room, "nothing burned")
	_check(state.revolts[home.id].damage.coins > 0.0, "the damage was not counted")
	RevoltMechanic._crush(state, home)
	for province in _player(state).provinces:
		for pop in province.pops:
			_check(pop.owner == 0 or pop.militancy == 0.0, "still angry in %s" % province.name)
	var country := _player(state)
	_check(country.event.get("id", "") == "slave_revolt_over", "no event")
	_check(not "{" in EventMechanic.text(state, country) and "coins" in EventMechanic.text(state, country), EventMechanic.text(state, country))
	_check(Commands.answer_event(state, country.id, "on") == "" and country.event.is_empty(), "the card stays")


func test_headmen_calm_any_people_that_fills_a_province_of_another() -> void:
	var state := _whole_world()
	var found := 0
	for province: Province in state.provinces.values():
		if province.headmen == "":
			continue
		found += 1
		var country: Country = state.countries[province.owner]
		_check(province.headmen != country.first_people, "the first people has headmen")
		var pop: Pop = province.pops.filter(func(other: Pop) -> bool: return other.culture == province.headmen and other.owner == 0)[0]
		if country.faith != "" and pop.faith != country.faith and FaithMechanic.law_of(state, country).has("push"):
			continue   ## A state that pushes its own faith does not listen to them.
		country.taxes[pop.pop_class] = 0.1
		_check(UnrestMechanic.causes(state, PoliticsMechanic.context(state, country.id), pop).has("Led by their own headmen"), "no calm in %s" % province.name)
		country.taxes[pop.pop_class] = 0.3
		_check(not UnrestMechanic.causes(state, PoliticsMechanic.context(state, country.id), pop).has("Led by their own headmen"), "a high tax did not end it")
	_check(found > 0, "nobody has headmen")


func test_a_rising_nobody_resists_wins_freedom() -> void:
	var state := _new_game()
	var home := _rising(state)
	home.pops[0].size = 1.0
	for i in 60:
		if state.revolts.has(home.id):
			RevoltMechanic._fight(state, home)
	_check(not state.revolts.has(home.id), "the rising never ended")
	_check(not home.pops.any(func(pop: Pop) -> bool: return pop.owner != 0), "they are still enslaved")


func test_terms_end_a_rising() -> void:
	var state := _new_game()
	var home := _rising(state)
	var before: float = home.pops[0].militancy
	_check(Commands.offer_terms(state, "merrow", home.id) == "", "no terms")
	_check(not state.revolts.has(home.id) and home.pops[1].owner == 0, "they are not free")
	_check(home.pops[0].militancy > before, "the owners did not mind")


func test_a_rising_gives_warning_and_soldiers_prevent_it() -> void:
	for guarded: bool in [false, true]:
		var state := _new_game()
		var home := _plantation(state)
		for pop in home.pops:
			if pop.owner != 0:
				pop.militancy = 9.0
		var people := state.total_population()
		var revolt := RevoltMechanic.gather(state, home, "slave")
		_check(state.units.is_empty() and home.pops.all(func(pop: Pop) -> bool: return pop.revolt == 0), "they did not wait")
		if guarded:
			var unit := ArmyUnit.new()
			unit.id = state.new_unit_id()
			unit.country = "merrow"
			unit.pop = state.add_pop("tamrin", state.cultures.tamrin.genes, "farmers", home.id, 200.0)
			home.pops.erase(unit.pop)
			state.units[unit.id] = unit
			people += 200.0
		for i in int(state.rules.revolts.warning_days):
			RevoltMechanic.run_day(state)
		_check(state.revolts.has(home.id) != guarded, "wrong with soldiers: %s" % guarded)
		_check((RevoltMechanic.men_in_arms(state, revolt) > 0.0) != guarded, "wrong rebel army with soldiers: %s" % guarded)
		_close(state.total_population(), people, "the population", 0.01)


func test_a_faith_law_angers_the_people_it_burdens() -> void:
	var state := _new_game()
	var country := _player(state)
	var pop := _first_pop(state, "aldermoor", "farmers")
	pop.faith = "tide_songs"
	var points := {}
	for law: String in ["one", "taxed", "free"]:
		country.faith_law = law
		var context := PoliticsMechanic.context(state, "merrow")
		points[law] = UnrestMechanic.by_kind(state, context, UnrestMechanic.causes(state, context, pop)).get("religious", 0.0)
	_check(points.one > points.taxed and points.taxed > points.free and points.free == 0.0, "wrong order: %s" % points)
	country.faith_law = "taxed"
	_check(FaithMechanic.extra_tax(state, country, pop) > 0.0, "no extra tax")
	pop.faith = country.faith
	_check(FaithMechanic.extra_tax(state, country, pop) == 0.0, "the state's own faith pays more")


func test_people_take_up_the_faith_around_them() -> void:
	var state := _new_game()
	var home: Province = state.provinces.aldermoor
	home.pops.clear()
	_people_of(state, home.id, "tamrin", "farmers", 9)
	home.pops[0].faith = "gathered"
	_player(state).faith_law = "one"
	var people := home.population()
	var before: float = home.people_by("faith").gathered
	for i in 900:
		FaithMechanic.run(state)
	_check(home.people_by("faith").get("gathered", 0.0) < before, "nobody converted")
	_close(home.population(), people, "the population", 0.01)


func test_the_largest_cause_picks_the_kind_of_revolt() -> void:
	var state := _new_game()
	var country := _player(state)
	var home: Province = state.provinces.aldermoor
	country.faith_law = "one"
	for pop in home.pops:
		pop.faith = "tide_songs"
		pop.militancy = 9.0
		pop.food = 1.0
		pop.living_standard = 1.0
		pop.expected = 0.9
	_check(RevoltMechanic.main_cause(state, PoliticsMechanic.context(state, "merrow"), home) == "religious", "faith did not weigh most")
	var revolt := RevoltMechanic.begin(state, home, "religious")
	_check(revolt.demand.get("law", "") == "free", "they want %s" % revolt.demand)
	RevoltMechanic.settle(state, home, true, "regional")
	_check(country.faith_law == "free", "the law did not change")


func test_a_state_can_take_the_faith_of_its_majority() -> void:
	var state := _new_game()
	var country := _player(state)
	for province in country.provinces:
		for pop in province.pops:
			pop.faith = "tide_songs"
	var about := DecisionMechanic.listed(state, country).filter(func(scope: Dictionary) -> bool: return scope.id == "change_faith")
	_check(about.size() == 1, "listed %d times" % about.size())
	_check(DecisionMechanic.problem_with(state, country, about[0]) == "" and DecisionMechanic.effect_lines(state, country, about[0]).size() >= 2, "cannot be taken")
	DecisionMechanic.take(state, country, about[0])
	_check(country.faith == "tide_songs", "the state follows %s" % country.faith)


func test_a_national_revolt_takes_its_province_away() -> void:
	var state := _whole_world()
	for pair: Array in [["new_armance", "vesh"], ["tolum", ""]]:
		var country: Country = state.countries[pair[0]]
		var home: Province = null
		for province in country.provinces:
			if province.id != country.capital:
				home = province
		for pop in home.pops:
			pop.militancy = 9.0
			if pop.owner == 0:
				pop.culture = "veshari" if pair[1] != "" else "ummari"
		var people := state.total_population()
		var revolt := RevoltMechanic.begin(state, home, "national")
		_check(revolt.demand.asks == "leave", "they want %s" % revolt.demand)
		revolt.demand.to = pair[1]
		RevoltMechanic.settle(state, home, true, "regional")
		_check(home.owner == pair[1] and not home in country.provinces, "it belongs to %s" % home.owner)
		_close(state.total_population(), people, "the population", 0.01)


func test_the_losers_of_a_revolt_can_restore_the_old_order() -> void:
	var state := _new_game()
	var country := _player(state)
	var home: Province = state.provinces.aldermoor
	var before := country.seats
	RevoltMechanic.begin(state, home, "rights", {"asks": "seats", "seats": "householders"})
	RevoltMechanic.settle(state, home, true, "regional")
	_check(country.seats == "householders" and AssemblyMechanic.has_seat(state, country, "labourers"), "they have no seats")
	_check(not country.old_order.is_empty() and "gentry" in country.old_order.lost_by, "nobody minded")
	RevoltMechanic.begin(state, home, "restoration", {}, ["gentry"])
	RevoltMechanic.settle(state, home, true, "regional")
	_check(country.seats == before and country.old_order.is_empty(), "the seats are %s" % country.seats)


func _held(state: GameState, province: String, kind: String, demand: Dictionary) -> Province:
	var home: Province = state.provinces[province]
	for pop in home.pops:
		pop.militancy = 9.0
	RevoltMechanic.begin(state, home, kind, demand)
	RevoltMechanic._win(state, home)
	return home


func test_rebels_in_one_province_win_only_local_liberties() -> void:
	var state := _new_game()
	var country := _player(state)
	var before := country.seats
	var home := _held(state, "saltreach", "rights", {"asks": "seats", "seats": "householders"})
	_check(RebellionMechanic.is_held(state, home.id) and country.seats == before, "a province changed the state")
	ControlMechanic.run(state)
	_check(home.control == 0.0 and Commands.build(state, "merrow", home.id, "cloth_works") != "", "the state still rules there")
	var party := RebellionMechanic.party_of(state, home)
	_check(party.scale == "local" and RebellionMechanic.months_left(state, party) in range(4, 13), "%s, %d months" % [party.scale, RebellionMechanic.months_left(state, party)])
	state.calendar.year += 1
	RebellionMechanic.run(state)
	_check(not state.revolts.has(home.id) and state.units.is_empty() and country.seats == before, "the revolt did not end at home")
	_check(home.liberties.get("kinds", []) == ["rights"] and RebellionMechanic.tax_share(state, home) == 0.5, "no liberties: %s" % home.liberties)
	_check(ControlMechanic.targets_of(state, country)[home.id] <= 0.5, "too much control")
	_check(Commands.end_liberties(state, "merrow", home.id) == "" and home.liberties.is_empty() and country.sparks.has("rights"), "they did not end")


func test_war_shortens_the_time_rebels_must_hold_on() -> void:
	var state := _new_game()
	var country := _player(state)
	var home := _held(state, "saltreach", "rights", {"asks": "seats", "seats": "householders"})
	var party := RebellionMechanic.party_of(state, home)
	var calm := RebellionMechanic.months_needed(state, party, "local")
	home.looted = 1.0
	country.fallen = country.provinces.reduce(func(sum: float, place: Province) -> float: return sum + place.population(), 0.0)
	var worn := RebellionMechanic.months_needed(state, party, "local")
	_check(worn < calm and worn >= int(state.revolt_rules.sooner.months), "%d months, before %d" % [worn, calm])
	state.calendar.year += 1
	_check(RebellionMechanic.months_left(state, party) == 0, "a full year is not enough")


func test_connected_rebels_win_what_a_region_is_worth() -> void:
	var state := _touching(_new_game())
	var country := _player(state)
	var demand := {"asks": "seats", "seats": "householders"}
	_held(state, "aldermoor", "rights", demand)
	state.calendar.month += 3
	var second := _held(state, "port_merrow", "rights", demand)
	var party := RebellionMechanic.party_of(state, second)
	_check(party.provinces.size() == 2 and party.scale == "regional", "%d provinces, %s" % [party.provinces.size(), party.scale])
	_check(RebellionMechanic.months_left(state, party) == RebellionMechanic.months_needed(state, party, "regional") and state.revolts.port_merrow.group == state.revolts.aldermoor.id, "no clock of its own")
	state.calendar.year += 1
	RebellionMechanic.run(state)
	_check(country.seats == "householders" and state.revolts.is_empty(), "the seats are %s" % country.seats)


func test_a_revolt_spreads_where_its_cause_has_support() -> void:
	var state := _touching(_new_game())
	var country := _player(state)
	for province in country.provinces:
		for pop in province.pops:
			if pop.owner == 0:
				pop.culture = "veshari" if province.id in ["aldermoor", "highfell", "wendlow"] else country.first_people
				pop.militancy = 9.0
	var home := _held(state, "aldermoor", "national", {"asks": "leave", "to": "", "culture": "veshari"})
	var area := SympathyMechanic.area(state, country, RebellionMechanic.party_of(state, home))
	_check(area.has("highfell") and area.has("wendlow") and not area.has("port_merrow"), "support in %s" % area)
	var context := PoliticsMechanic.context(state, "merrow")
	_check(SympathyMechanic.calling(state, context, state.provinces.highfell).get("revolt") == state.revolts.aldermoor, "Highfell does not follow")
	_check(SympathyMechanic.calling(state, context, state.provinces.port_merrow).is_empty(), "Port Merrow follows strangers")


func _march(state: GameState) -> Revolt:
	## Rebels who hold Aldermoor, want seats and have an army, on their way to the capital.
	var home := _held(state, "aldermoor", "rights", {"asks": "seats", "seats": "householders"})
	for unit in RevoltMechanic.bands(state, state.revolts.aldermoor):
		unit.pop.size = 200.0
	for pop in state.provinces.port_merrow.pops:
		pop.militancy = 7.0 if pop.pop_class == "labourers" else 5.5
		if pop.pop_class == "gentry":
			pop.size = 20.0
	RebelMarchMechanic.run(state)
	return state.revolts[home.id]


func _days(state: GameState, days: int) -> void:
	for day in days:
		ArmyMechanic.run_day(state)
		BattleMechanic.run_day(state)
		RevoltMechanic.run_day(state)


func test_rebels_march_on_the_capital_and_take_it() -> void:
	var state := _touching(_new_game())
	var revolt := _march(state)
	_check(revolt.target == "port_merrow" and revolt.leaving == 30, "they march on '%s' in %d days" % [revolt.target, revolt.leaving])
	_check(RebelMarchMechanic.text(state, revolt).contains("They leave in 30 days"), RebelMarchMechanic.text(state, revolt))
	_days(state, 70)
	_check(FortMechanic.men_in(RevoltMechanic.bands_at_home(state, revolt)) > 100.0, "nobody stayed home")
	for month in 5:
		RebelMarchMechanic.run(state)
	_check(RebellionMechanic.is_held(state, "port_merrow"), "they did not take it: %.2f" % revolt.advance)
	var party := RebellionMechanic.party_of(state, state.provinces.port_merrow)
	_check(party.scale == "regional" and revolt.target == "", "%s, target '%s'" % [party.scale, revolt.target])
	RevoltMechanic.settle(state, state.provinces.port_merrow)
	_check(state.revolts.is_empty() and state.units.is_empty(), "something is left of them")


func test_rebels_beaten_on_the_road_go_home() -> void:
	var state := _touching(_new_game())
	var revolt := _march(state)
	_days(state, 31)
	var pop: Pop = state.provinces.wendlow.pops[0]
	for i in 12:
		var unit := ArmyUnit.new()
		unit.id = state.new_unit_id()
		unit.country = "merrow"
		unit.name = "Company"
		unit.pop = state.add_pop(pop.culture, pop.genes, "farmers", "port_merrow", 0.0)
		state.provinces.port_merrow.pops.erase(unit.pop)
		unit.pop.size = 100.0
		unit.pop.unit = unit.id
		state.units[unit.id] = unit
	_days(state, 80)
	_check(revolt.target == "" and revolt.rests_until >= PoliticsMechanic.months(state) + 12 and RebellionMechanic.is_held(state, "aldermoor"), "target '%s'" % revolt.target)
	_check(RevoltMechanic.bands(state, revolt).all(func(unit: ArmyUnit) -> bool: return unit.province() == "aldermoor"), "some did not come home")


func test_an_army_that_loses_its_home_fights_on_and_melts_away() -> void:
	var state := _touching(_new_game())
	var revolt := _march(state)
	_days(state, 70)
	RevoltMechanic._crush(state, state.provinces.aldermoor)
	var next: Revolt = state.revolts.get("port_merrow")
	_check(next != null and not state.revolts.has("aldermoor") and not next.held, "the army is gone")
	var before := RevoltMechanic.men_in_arms(state, next)
	RebelMarchMechanic.run(state)
	_check(RevoltMechanic.men_in_arms(state, next) < before * 0.95, "%.0f of %.0f men" % [RevoltMechanic.men_in_arms(state, next), before])


func test_rebels_who_want_food_stay_home() -> void:
	var state := _new_game()
	var home := _held(state, "aldermoor", "hunger", {"asks": "bread"})
	for unit in RevoltMechanic.bands(state, state.revolts[home.id]):
		unit.pop.size = 1000.0
	RebelMarchMechanic.run(state)
	_check(state.revolts[home.id].target == "", "they marched")


func test_only_the_capital_and_half_the_people_overthrow_a_state() -> void:
	var state := _whole_world()
	var country: Country = state.countries.new_armance
	var demand := {"asks": "primary", "culture": "veshari", "province": "port_royan"}
	var touching: Array[String] = ["port_royan"]
	var at := 0
	while at < touching.size():
		for id in state.provinces[touching[at]].neighbours:
			if state.provinces[id].owner == "new_armance" and not id in touching:
				touching.append(id)
		at += 1
	for id in touching:
		_held(state, id, "national", demand)
	var party := RebellionMechanic.party_of(state, state.provinces.port_royan)
	var share := RebellionMechanic.share_held(country, party)
	_check(party.scale == ("overthrow" if touching.size() >= 3 and share > 0.5 else "regional"), "%s with %d provinces and %.2f" % [party.scale, touching.size(), share])
	var before := StandingMechanic.of(state, "new_armance", "veshari")
	RevoltMechanic.settle(state, state.provinces.port_royan, true, "regional")
	_check(country.first_people == "armancel" and StandingMechanic.of(state, "new_armance", "veshari") != before, "their standing did not rise")
	_held(state, "port_royan", "national", demand)
	RevoltMechanic.settle(state, state.provinces.port_royan, true, "overthrow")
	_check(country.event.get("id", "") == "rebels_lead", "they did not take the state: %s" % country.event)


func test_rebels_cannot_be_raised_as_soldiers() -> void:
	var state := _new_game()
	var pop := _first_pop(state, "aldermoor", "farmers")
	pop.revolt = 1
	_check(Commands.raise_unit(state, "merrow", pop.id) != "", "rebels joined the army")


func test_soldiers_make_open_action_less_likely() -> void:
	var state := _new_game()
	var home: Province = state.provinces.aldermoor
	_close(UnrestMechanic.restraint(state, home, 200.0), 1.0, "restraint without soldiers")
	var unit := ArmyUnit.new()
	unit.id = state.new_unit_id()
	unit.country = "merrow"
	unit.pop = home.pops.pop_back()
	state.units[unit.id] = unit
	_check(UnrestMechanic.restraint(state, home, 200.0) < 0.6, "soldiers did not matter")


# --- Roads, control and governors ---

func _road_fund(state: GameState) -> void:
	## Coins and goods enough for anything.
	var country := _player(state)
	country.treasury = 1000000.0
	for good: String in state.goods:
		state.home_market(country).stock[good] = 1000000.0


func _finish_work(state: GameState, province: Province, most_months := 60) -> int:
	## Runs only the public works until the project is done. Returns the months it took.
	var months := 0
	while not province.public_work.is_empty() and months < most_months:
		PublicWorksMechanic.call_up(state)
		PublicWorksMechanic.pay_crews(state)
		months += 1
	return months


func test_control_fades_with_distance() -> void:
	var state := _new_game()
	var country := _player(state)
	_close(state.provinces[country.capital].control, 1.0, "control of the capital")
	for province in country.provinces:
		var days: float = ControlMechanic.nearest_seat(state, province).days
		_close(province.control, clampf(1.0 - ControlMechanic.loss(state, state.countries[province.owner], days), state.public_works.control.lowest, 1.0), "control of " + province.name)
	_check(state.provinces.highfell.control < state.provinces.aldermoor.control, "the far hills are held as well as the near fields")


func test_every_province_can_be_governed_from_its_capital() -> void:
	var state := _whole_world()
	for country: Country in state.countries.values():
		var days := Travel.days_from(state, state.provinces[country.capital])
		for province in country.provinces:
			_check(days.has(province.id), "%s cannot be reached from %s" % [province.name, country.capital])


func test_roads_shorten_the_way_and_raise_control() -> void:
	var state := _touching(_new_game())
	var country := _player(state)
	var days := Travel.step_days(state, "aldermoor", "highfell")
	var before := ControlMechanic.targets_of(state, country)
	PublicWorksMechanic.set_road(state, "highfell", "aldermoor", 2)
	_check(Travel.step_days(state, "aldermoor", "highfell") < days, "the road saved no time")
	_close(Travel.step_days(state, "aldermoor", "highfell"), Travel.step_days(state, "highfell", "aldermoor"), "the way back")
	_check(ControlMechanic.targets_of(state, country).highfell > before.highfell, "the road did not help control")


func test_a_road_joins_only_its_two_ends() -> void:
	var state := _touching(_whole_world())
	var other_way := Travel.step_days(state, "highfell", "wendlow")
	PublicWorksMechanic.set_road(state, "highfell", "aldermoor", 1)
	_close(Travel.step_days(state, "highfell", "wendlow"), other_way, "a way without a road")
	PublicWorksMechanic.set_road(state, "highfell", "wendlow", 2)
	_check(Travel.road_level(state, "highfell", "aldermoor") == 1 and Travel.road_level(state, "wendlow", "highfell") == 2, "two roads from one province")
	_road_fund(state)
	_check(Commands.build_road(state, state.player, "wendlow", "port_royan") != "", "a road to a province far away")
	_check(Commands.build_road(state, state.player, "wendlow", "highfell") == "", "a road could not be improved from its other end")
	_check(Commands.build_road(state, state.player, "highfell", "wendlow") != "", "both ends build the same road")


func test_older_saves_keep_their_roads() -> void:
	var state := _touching(_new_game())
	var saved := SaveGame.pack(state)
	saved.world.erase("roads")
	saved.provinces.port_merrow.province.road = 1
	saved.provinces.aldermoor.province.road = 2
	saved.provinces.highfell.province.road = 1
	saved.provinces.wendlow.province.public_work = PublicWorksMechanic.plan(state, state.provinces.wendlow, "governor")
	saved.provinces.wendlow.province.public_work.merge({"kind": "road", "level": 1}, true)
	saved.provinces.wendlow.province.public_work.erase("to")
	var loaded := _touching(_new_game())
	_check(SaveGame.unpack(saved, loaded) == "", "the save could not be used")
	_check(Travel.road_level(loaded, "port_merrow", "aldermoor") == 2, "the road to the capital is lost")
	_check(Travel.road_level(loaded, "highfell", "aldermoor") == 1, "the road to the hills is lost")
	_check(loaded.provinces.wendlow.public_work.to != "", "the unfinished road leads nowhere")


func test_control_moves_slowly() -> void:
	var state := _new_game()
	var far: Province = state.provinces.highfell
	far.control = 0.2
	ControlMechanic.run(state)
	_close(far.control, 0.2 + state.public_works.control.monthly_change, "control after a month")


func test_new_land_starts_without_control() -> void:
	var state := _whole_world()
	var land: Province = state.provinces.miswin
	state.give_province(land, state.player)
	_close(land.control, 0.0, "control of new land")
	ControlMechanic.run(state)
	_check(land.control > 0.0 and land.control_target > land.control, "control does not grow")


func test_weak_control_loses_tax_to_the_people() -> void:
	var state := _new_game()
	var country := _player(state)
	country.faith_law = "free"   ## Nobody pays extra for a faith.
	Commands.set_peoples_law(state, country.id, "toleration")
	for province in country.provinces:
		province.headmen = ""
		province.control = 0.5
		for pop in province.pops:
			pop.income = 1.0
	var rate := country.tax_on("farmers")
	var free := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if not SlaveryMechanic.is_owned(state, pop):
				free += pop.size
	GovernmentMechanic.collect_taxes(state)
	_close(country.budget.Taxes, free * rate * 0.5, "tax at half control", 0.1)
	_close(country.untaxed, free * rate * 0.5, "tax lost", 0.1)
	_close(_first_pop(state, "aldermoor", "farmers").income, 1.0 - rate * 0.5, "income after tax")


func test_crowded_odd_jobs_pay_less() -> void:
	var state := _new_game()
	var place: Province = state.provinces.aldermoor
	for pop in place.pops:
		pop.income = 5.0
	var poor := _first_pop(state, "aldermoor", "farmers")
	poor.income = 0.0
	WorkMechanic._add_odd_jobs(state, _player(state))
	_close(poor.income, state.rules.work.odd_jobs_pay, "pay when few need odd jobs")
	for pop in place.pops:
		pop.income = 0.0
	WorkMechanic._add_odd_jobs(state, _player(state))
	_check(poor.income > 0.0 and poor.income < state.rules.work.odd_jobs_pay * 0.5, "crowding did not lower the pay")


func test_unpaid_officials_weaken_control_and_tax() -> void:
	var state := _new_game()
	var country := _player(state)
	var held: float = ControlMechanic.targets_of(state, country)[country.capital]
	for month in 12:
		country.treasury = 0.0
		GovernmentMechanic.spend(state)
	_close(country.officials_paid, 0.0, "officials' pay")
	_check(ControlMechanic.targets_of(state, country)[country.capital] < held, "control did not weaken")
	for pop in country.provinces[0].pops:
		pop.income = 1.0
	GovernmentMechanic.collect_taxes(state)
	_check(country.pocketed > 0.0, "nobody pocketed any tax")
	for month in 12:
		country.treasury = 100000.0
		GovernmentMechanic.spend(state)
	_close(ControlMechanic.targets_of(state, country)[country.capital], held, "control once paid again")


func test_a_road_takes_goods_coins_and_labour() -> void:
	var state := _touching(_new_game())
	_road_fund(state)
	var place: Province = state.provinces.wendlow
	var country := _player(state)
	var coins := country.treasury
	var timber: float = state.home_market(country).stock.timber
	var plan := PublicWorksMechanic.plan(state, place, "road", "aldermoor")
	_check(Commands.build_road(state, state.player, place.id, "aldermoor") == "", "could not begin")
	_check(Commands.build_road(state, state.player, place.id, "saltreach") != "", "two projects at once")
	PublicWorksMechanic.call_up(state)
	var called := 0.0
	for pop in place.pops:
		called += pop.size * pop.crew_share
		_check(pop.crew_share == 0.0 or pop.pop_class in state.public_works.crews.classes, "%s were called up" % pop.pop_class)
	_check(called > 0.0, "nobody works on the road")
	PublicWorksMechanic.pay_crews(state)
	_close(place.public_work.labour, plan.labour - called, "labour left", 0.1)
	_check(_finish_work(state, place) < 60 and Travel.road_level(state, place.id, "aldermoor") == 1, "the track was never finished")
	_close(timber - state.home_market(country).stock.timber, plan.goods.timber, "timber used", 0.1)
	_check(coins - country.treasury > plan.labour * state.public_works.crews.wage, "the crews were not paid")


func test_no_road_without_materials() -> void:
	var state := _touching(_new_game())
	_road_fund(state)
	state.home_market(_player(state)).stock.tools = 0.0
	Commands.build_road(state, state.player, "wendlow", "aldermoor")
	_finish_work(state, state.provinces.wendlow, 12)
	var project: Dictionary = state.provinces.wendlow.public_work
	_check(not project.is_empty() and is_equal_approx(project.labour, project.labour_total), "work went ahead without tools")


func test_road_crews_make_less_of_everything_else() -> void:
	var state := _new_game()
	var pop := _first_pop(state, "aldermoor", "farmers")
	pop.job = "grain_farm"
	var before: float = WorkMechanic.work_done(state, state.provinces.aldermoor).grain_farm
	pop.crew_share = 0.2
	_close(WorkMechanic.work_done(state, state.provinces.aldermoor).grain_farm, before - pop.size * 0.2, "farm work")


func test_neglected_roads_decay() -> void:
	var state := _new_game()
	_player(state).treasury = 0.0
	for i in int(state.public_works.neglect_months):
		_check(Travel.road_level(state, "port_merrow", "fairlow") == 1, "the road fell apart too soon")
		PublicWorksMechanic.pay_upkeep(state)
	_check(Travel.road_level(state, "port_merrow", "fairlow") == 0, "the road needs no upkeep")


func test_governors_are_limited() -> void:
	var state := _new_game()
	_road_fund(state)
	var country := _player(state)
	_check(Commands.found_governor(state, state.player, country.capital) != "", "a governor in the capital")
	_check(Commands.found_governor(state, state.player, "aldermoor") != "", "a governor next to the capital")
	_check(Commands.found_governor(state, state.player, "highfell") == "", "the first governor was refused")
	state.public_works.governor.days_apart = 0
	_check(Commands.found_governor(state, state.player, "saltreach") != "", "more governors than the gentry can supply")
	state = _new_game()
	_check(Commands.found_governor(state, state.player, "highfell") != "", "a governor without the money")


func test_a_governor_takes_gentry_and_spreads_control() -> void:
	var state := _new_game()
	_road_fund(state)
	var country := _player(state)
	var seat: Province = state.provinces.highfell
	var gentry := GovernorMechanic.gentry_of(country)
	Commands.found_governor(state, state.player, seat.id)
	_finish_work(state, seat)
	_check(seat.has_seat, "the seat was never finished")
	var governor := GovernorMechanic.household(seat)
	_check(governor != null and governor.pop_class == "gentry", "no gentry pop governs")
	_close(GovernorMechanic.gentry_of(country), gentry, "gentry in the country", 0.1)
	_close(ControlMechanic.targets_of(state, country).highfell, state.public_works.governor.control, "control at the seat")
	GovernorMechanic.run(state)
	_close(governor.income * governor.size, state.public_works.governor.salary, "salary", 0.1)
	var income := governor.income
	OwnersMechanic.pay_rents(state, country, {seat: 1000.0})
	_close(governor.income, income, "income of a governor after rents")
	governor.governs = false
	_check(ControlMechanic.targets_of(state, country).highfell < state.public_works.governor.control, "an empty seat still governs")


func test_an_unpaid_governor_governs_nothing() -> void:
	var state := _new_game()
	var country := _player(state)
	state.provinces.highfell.has_seat = true
	GovernorMechanic.run(state)
	_check(ControlMechanic.strength_of(state, country, state.provinces.highfell) > 0.0, "a paid governor is powerless")
	country.treasury = 0.0
	GovernorMechanic.run(state)
	_close(ControlMechanic.strength_of(state, country, state.provinces.highfell), 0.0, "an unpaid governor's hold")


func test_soldiers_need_control() -> void:
	var state := _new_game()
	_road_fund(state)
	state.provinces.aldermoor.control = 0.1
	_check(Commands.raise_unit(state, state.player, _first_pop(state, "aldermoor", "farmers").id) != "", "raised where the state is not obeyed")


func test_a_lost_capital_is_replaced() -> void:
	var state := _whole_world()
	var country := _player(state)
	state.give_province(state.provinces[country.capital], "verhaven")
	ControlMechanic.run(state)
	_check(state.provinces[country.capital].owner == country.id, "the capital is in another country")


func test_rulers_build_roads_that_pay() -> void:
	var state := _new_game()
	var country := _player(state)
	_road_fund(state)
	state.rules.rulers.loosely_held_below = 0.0   ## Governors for their own sake have their own test.
	country.budget = {"Administration": -1000.0}
	for province in country.provinces:
		province.taxable = 20000.0
	RulerMechanic.build_public_work(state, country, state.rulers.careful_council)
	_check(country.provinces.any(func(place: Province) -> bool: return not place.public_work.is_empty()), "a rich ruler built nothing")
	for province in country.provinces:
		province.public_work = {}
		province.taxable = 0.0
	RulerMechanic.build_public_work(state, country, state.rulers.careful_council)
	_check(not country.provinces.any(func(place: Province) -> bool: return place.public_work.get("kind", "") == "road"), "built a road that brings in nothing")


func test_a_rich_ruler_seats_a_governor() -> void:
	var state := _whole_world()
	var country: Country = state.countries.vesh
	country.treasury = 1000000.0
	for good: String in state.goods:
		state.home_market(country).stock[good] = 1000000.0
	RulerMechanic.build_public_work(state, country, state.rulers.old_kingdom)
	_check(GovernorMechanic.count(country) == 1, "no governor was seated")
	country.treasury = 0.0
	for province in country.provinces:
		province.public_work = {}
	RulerMechanic.build_public_work(state, country, state.rulers.old_kingdom)
	_check(GovernorMechanic.count(country) == 0, "a poor ruler seated a governor")


# --- Buying and selling people ---

func _rich_buyer(state: GameState) -> Pop:
	## A gentry pop on an estate with open cane fields that pay well.
	var pops := _estate(state, 0)
	var home: Province = state.provinces.wendlow
	home.slots = {"cane_field": 6}
	state.market_at(home).prices.sugar_cane = 1.0
	pops[0].savings = 30.0
	pops[0].usual_income = 5.0
	return pops[0]


func _only_buyer(state: GameState) -> Pop:
	for province in state.provinces_of("merrow"):
		province.pops = province.pops.filter(func(pop: Pop) -> bool: return pop.pop_class != "gentry" and pop.owner == 0)
	return _rich_buyer(state)


func test_gentry_buy_captives_on_credit() -> void:
	var state := _new_game()
	var buyer := _only_buyer(state)
	var price := SlaveTradeMechanic.price_in(state, _player(state))
	var before := state.total_population()
	SlaveTradeMechanic.run(state)
	var held := SlaveryMechanic.people_of(state, buyer)
	_check(held.size() == 1 and is_equal_approx(held[0].size, 50.0), "expected one group of 50")
	if held.is_empty():
		return
	_check(held[0].culture in state.slave_trade.peoples and held[0].province == buyer.province and held[0].job == "cane_field", "not working on the buyer's estate")
	_close(state.total_population(), before + 50.0, "people")
	_check(buyer.debt > 0.0 and buyer.savings < 30.0, "nothing was paid or owed")
	_close((30.0 - buyer.savings + buyer.debt) * buyer.size, price * 11.0 / 12.0 * 50.0, "paid and owed together", 1.0)
	var moves: Dictionary = _player(state).movement
	var died: float = moves.died_crossing[held[0].culture]
	_check(died >= 50.0 * 0.07 and died <= 50.0 * 0.27, "%.1f died on the crossing" % died)
	_check(SlaveTradeMechanic.overseas_price(state) > price * 11.0 / 12.0, "buying did not raise the price")


func test_nobody_buys_without_law_work_money_or_profit() -> void:
	for reason: String in ["law", "work", "money", "profit", "debt", "governor"]:
		var state := _new_game()
		var buyer := _only_buyer(state)
		match reason:
			"law": _player(state).slavery_law = "forbidden"
			"work": state.provinces.wendlow.slots = {"grain_farm": 6}
			"money": buyer.savings = 1.0
			"profit": state.market_at(state.provinces.wendlow).prices.sugar_cane = 0.4
			"debt": buyer.debt = 1000.0
			"governor": buyer.governs = true
		SlaveTradeMechanic.run(state)
		_check(SlaveryMechanic.people_of(state, buyer).is_empty(), "bought people in spite of the %s" % reason)


func test_import_laws_tax_and_limit_the_trade() -> void:
	var landed := {}
	for law: String in ["open", "taxed", "banned"]:
		var state := _new_game()
		_player(state).slave_trade_law = law
		var buyer := _only_buyer(state)
		var duty := 0.0
		for i in 60:
			buyer.savings = 100.0
			buyer.debt = 0.0
			state.provinces.wendlow.slots.cane_field = 1000
			state.provinces.wendlow.land.size = 100000.0   ## Land enough for everyone who is brought in.
			state.landed_last_year = 200.0
			_player(state).budget = {}
			SlaveTradeMechanic.run(state)
			duty += _player(state).budget.get("Duty on captives", 0.0)
		landed[law] = 0.0
		for pop in SlaveryMechanic.people_of(state, buyer):
			landed[law] += pop.size
		_close(duty, landed[law] * 10.0 if law == "taxed" else 0.0, "duty under %s" % law, 1.0)
	_check(landed.open == 3000.0 and landed.taxed > 0.0, "open or taxed trade stopped")
	_check(landed.banned > 500.0 and landed.banned < 1500.0, "a ban let in %d of 3000" % landed.banned)


func test_debts_are_repaid_or_the_people_are_sold() -> void:
	var state := _new_game()
	var pops := _estate(state, 2)
	var debtor := pops[0]
	var buyer := state.add_pop("tamrin", state.cultures.tamrin.genes, "gentry", "saltreach", 100.0)
	debtor.debt = 12.0
	debtor.debt_payment = 1.0
	debtor.income = 5.0
	SlaveTradeMechanic.collect_debts(state)
	_close(debtor.debt, 11.0, "debt after a payment")
	_close(debtor.income, 4.0, "income after a payment")
	debtor.income = 0.0
	debtor.savings = 0.0
	for i in 12:
		SlaveTradeMechanic.collect_debts(state)
	_check(debtor.months_behind == 12, "missed payments were not counted")
	for province in state.provinces_of("merrow"):
		province.pops = province.pops.filter(func(pop: Pop) -> bool: return pop.pop_class != "gentry" or pop == debtor or pop == buyer)
	state.provinces.saltreach.slots.cane_field = 50
	state.market_at(state.provinces.saltreach).prices.sugar_cane = 1.0
	buyer.savings = 100.0
	buyer.usual_income = 20.0
	var before := state.total_population()
	SlaveTradeMechanic._sell_up(state, _player(state), {})
	var sold := SlaveryMechanic.people_of(state, buyer)
	_check(not sold.is_empty(), "the lenders sold nobody")
	for pop in sold:
		_check(pop.province == "saltreach" and pop in state.provinces.saltreach.pops, "they did not move with the sale")
	_close(state.total_population(), before, "people")
	_check(debtor.debt == 0.0 and debtor.months_behind == 0, "the debt was not settled")


func test_a_ruined_owner_with_nobody_left_loses_the_debt() -> void:
	var state := _new_game()
	var debtor := _estate(state, 0)[0]
	debtor.debt = 12.0
	debtor.months_behind = 12
	SlaveTradeMechanic._sell_up(state, _player(state), {})
	_check(debtor.debt == 0.0, "the debt outlived the estate")


func test_debt_is_shared_when_gentry_split_and_join() -> void:
	var state := _new_game()
	var pop := _estate(state, 0)[0]
	pop.debt = 6.0
	pop.debt_payment = 0.1
	var twin := state.add_pop("tamrin", pop.genes, "gentry", "wendlow", 0.0)
	pop.split_off(40.0, twin)
	_close(pop.debt * pop.size + twin.debt * twin.size, 600.0, "debt after a split")
	pop.absorb(twin, twin.size)
	_close(pop.debt * pop.size, 600.0, "debt after joining")


func test_the_import_law_is_silent_where_slavery_is_forbidden() -> void:
	var state := _whole_world()
	_check(PoliticsMechanic.matters(state, state.countries.merrow, "slave_trade"), "hidden in Merrow")
	_check(not PoliticsMechanic.matters(state, state.countries.concord, "slave_trade"), "shown in Concord")


func test_a_saved_game_goes_on_exactly_as_before() -> void:
	var state := _new_game()
	Simulation.new(state).advance_months(3)
	Commands.raise_unit(state, state.player, state.provinces_of(state.player)[0].pops[0].id)
	var loaded := _new_game()
	var problem := SaveGame.unpack(bytes_to_var(var_to_bytes(SaveGame.pack(state))), loaded)
	_check(problem == "", "the save could not be used: " + problem)
	for world: GameState in [state, loaded]:
		Simulation.new(world).advance_months(6)
	_check(var_to_bytes(SaveGame.pack(state)) == var_to_bytes(SaveGame.pack(loaded)), "the loaded game went another way")


func test_provinces_take_the_names_of_their_owners_people() -> void:
	var state := _whole_world()
	var place: Province = state.provinces.kongshavn
	state.place_names = {"kongshavn": {"tamrin": "Kingshaven", "sunward": "Puerto Real", "old_world": "Havn"}}
	var usual := place.base_name
	for case: Array in [["merrow", "Kingshaven"], ["new_armance", "Puerto Real"], ["verhaven", "Havn"], ["vesh", usual], ["", usual], ["merrow", "Kingshaven"]]:
		state.give_province(place, case[0])
		_check(place.name == case[1], "owned by \"%s\" it was called %s" % [case[0], place.name])
	StandingMechanic.make_primary(state, state.countries.merrow, "haverin")
	_check(place.name == "Havn", "a new primary people kept the old name")
	var loaded := _whole_world()
	loaded.place_names = state.place_names
	_check(SaveGame.unpack(bytes_to_var(var_to_bytes(SaveGame.pack(state))), loaded) == "", "the save could not be used")
	_check(loaded.provinces.kongshavn.name == "Havn", "the name was lost in the save")


# --- Claims on land without a state ---

func _claim(state: GameState, terms: String, how: String) -> Dictionary:
	state.countries.merrow.treasury = 50000.0
	_check(Commands.claim_land(state, "merrow", "otanotic", terms, how) == "", "the claim was turned down")
	return state.claims.get("merrow", {})


func test_settlers_leave_home_and_a_treaty_binds() -> void:
	var state := _whole_world()
	var before := state.total_population()
	var claim := _claim(state, "treaty", "settlers")
	_close(state.total_population(), before, "people", 0.01)
	_check(ClaimMechanic.people_present(state, "merrow", claim) >= claim.needed - 0.1, "too few settlers went")
	claim.progress = 1.0
	claim.gifts = 2
	ClaimMechanic.run(state)
	var place: Province = state.provinces.otanotic
	_check(place.owner == "merrow" and not place.treaty.is_empty(), "the treaty was not signed")
	_check(TreatyMechanic.tax_free_months(state, place) > 0, "they were taxed")
	_check(not state.claims.has("merrow"), "the claim did not end")
	var free := {WorkMechanic.FIELDS: LandMechanic.room(state, place)}
	_check(TreatyMechanic.open_to_newcomers(state, place, free)[WorkMechanic.FIELDS] < free[WorkMechanic.FIELDS], "newcomers could take kept land")
	Commands.break_treaty(state, "merrow", "otanotic")
	_check(place.treaty.is_empty() and TreatyMechanic.grievance(state, place, ClaimMechanic.inhabitants(place)[0]) > 0.0, "breaking the treaty was forgotten")


func test_refused_settlers_come_home() -> void:
	var state := _whole_world()
	_claim(state, "seizure", "settlers").progress = 1.0
	ClaimMechanic.run(state)
	var place: Province = state.provinces.otanotic
	_check(place.owner == "", "they were taken anyway")
	_check(place.pops.all(func(pop: Pop) -> bool: return pop.culture in ["wennatok", "arrazti"] and pop.settles == ""), "settlers stayed")
	_check(Commands.claim_land(state, "merrow", "otanotic", "treaty", "settlers") != "", "they were asked again at once")


func test_soldiers_can_take_land_by_force() -> void:
	var state := _whole_world()
	var claim := _claim(state, "seizure", "soldiers")
	ClaimMechanic.run(state)
	_check(claim.progress == 0.0, "it went ahead without soldiers")
	claim.progress = 1.0
	var before := state.provinces.otanotic.population() as float
	ClaimMechanic.run(state)
	var place: Province = state.provinces.otanotic
	_check(place.owner == "merrow" and place.population() < before, "it was not taken by force")
	_check(not place.lost_land.is_empty() and place.pops[0].militancy >= 8.0, "nobody minded")


func test_the_first_to_finish_gets_the_land() -> void:
	var state := _whole_world()
	_claim(state, "treaty", "settlers").progress = 1.0
	state.claims["concord"] = {"province": "otanotic", "terms": "treaty", "how": "settlers", "progress": 0.5, "gifts": 0, "needed": 300.0, "idle": 0, "waiting": ""}
	state.claims.merrow.gifts = 2
	ClaimMechanic.run(state)
	_check(state.provinces.otanotic.owner == "merrow" and state.claims.is_empty(), "the rival claim went on")


# --- The mint, gold and jewelry ---

func test_a_mint_takes_its_fifth_and_falls_with_the_capital() -> void:
	var state := _whole_world()
	var country: Country = state.countries.merrow
	var seat: Province = state.provinces[country.capital]
	WorkMechanic.run(state)
	MintMechanic.run(state)
	_check(country.minted.dug.silver > 0.0 and not country.budget.has("Coined silver"), "coins without a mint")
	seat.trade_works.mint = 1
	WorkMechanic.run(state)
	MintMechanic.run(state)
	_close(country.budget.get("Coined silver", 0.0), country.minted.dug.silver * 0.2 * 9.0, "coins from the fifth", 0.01)
	Commands.coin_silver(state, "merrow", false)
	WorkMechanic.run(state)
	MintMechanic.run(state)
	_check(country.budget.get("Silver sold", 0.0) > 0.0 and country.minted.dear == 0.0, "raw silver brought nothing, or caused inflation")
	var mine: Province = country.provinces.filter(func(place: Province) -> bool: return place.workers_in("silver_mine") > 0.0)[0]
	_close(MineMechanic.workers_keep(state, mine, "silver_mine"), 0.7, "pay after the owners and the fifth")
	state.give_province(seat, "concord")
	_check(not seat.trade_works.has("mint"), "the conqueror got a mint")


func test_gold_is_found_and_stays_known() -> void:
	var state := _whole_world()
	var place: Province = state.provinces.shanee
	_check(WorkMechanic.places(state, place, "gold_mine") == 0.0, "gold was there from the start")
	state.give_province(place, "merrow")
	MintMechanic.strike(state, place)
	_check(WorkMechanic.places(state, place, "gold_mine") > 0.0 and place.known_for.has("gold"), "no mine was opened")
	_check(not Commands.can_build(state, place, "gold_mine"), "more places could be built")


func test_land_is_bought_with_jewelry() -> void:
	var state := _whole_world()
	var market := state.home_market(state.countries.merrow)
	market.stock.jewelry = 0.0
	var claim := _claim(state, "purchase", "settlers")
	claim.progress = 1.0
	claim.gifts = 2
	ClaimMechanic.run(state)
	_check(state.provinces.otanotic.owner == "" and claim.waiting != "", "the land was handed over unpaid")
	market.stock.jewelry = 10000.0
	_check(Commands.give_gifts(state, "merrow", "amends") == "", "amends were turned down")
	_check(ClaimGiftMechanic.missing(claim) == 0.0 and state.provinces.otanotic.amends.has("merrow"), "the jewelry was not bought")
	ClaimMechanic.run(state)
	var place: Province = state.provinces.otanotic
	_check(place.owner == "merrow" and place.treaty.is_empty() and place.lost_land.is_empty(), "the land was not bought")
	var before := market.stock.jewelry as float
	_check(Commands.send_jewelry(state, "merrow", "nahuri") == "" and market.stock.jewelry < before, "the jewelry was not sent")


# --- Estates ---

func test_estates_cover_all_free_people_and_share_power_with_the_state() -> void:
	var state := _new_game()
	var country := _player(state)
	var free := 0.0
	for province in country.provinces:
		for pop in province.pops:
			free += 0.0 if SlaveryMechanic.is_owned(state, pop) else pop.size
	var people := 0.0
	var power := EstateMechanic.state_power(country)
	_check(power > 0.05, "the state has no power")
	for id: String in country.estates:
		people += country.estates[id].people
		power += country.estates[id].power
	_close(people, free, "people in estates")
	_close(power, 1.0, "all power")


func test_each_estate_pays_its_own_tax() -> void:
	var state := _new_game()
	var country := _player(state)
	Commands.set_tax(state, "merrow", "gentry", 0.0)
	_player(state).taxes.farmers = 0.2
	var gentry := _first_pop(state, "port_merrow", "gentry")
	var farmer := _first_pop(state, "port_merrow", "farmers")
	gentry.income = 10.0
	farmer.income = 10.0
	GovernmentMechanic.collect_taxes(state)
	_close(gentry.income, 10.0, "untaxed gentry")
	_close(farmer.income, 10.0 * (1.0 - 0.2 * state.provinces.port_merrow.control), "farmers at 20%")
	_check(Commands.set_tax(state, "merrow", "gentry", 0.9) != "", "a tax of 90% was allowed")


func test_the_tax_preview_comes_true() -> void:
	var state := _new_game()
	var country := _player(state)
	var preview := EstateMechanic.if_taxed(state, country, "gentry", 0.15)
	var change: Array = preview.satisfaction.gentry
	_check(change[0] - change[1] > 18.0 and change[0] - change[1] < 26.0, "5 more points cost %.1f" % (change[0] - change[1]))
	var before := EstateMechanic.heading_for(country.estates.gentry)
	_close(before, change[0], "satisfaction now", 0.1)
	_player(state).taxes.gentry = 0.15
	for province in country.provinces:
		for pop in province.pops:
			if pop.pop_class == "gentry":
				var fall := (1.0 - 0.15 * province.control) / (1.0 - 0.1 * province.control)
				pop.living_standard *= fall
				pop.usual_income *= fall
	EstateMechanic.run_country(state, "merrow")
	_close(EstateMechanic.heading_for(country.estates.gentry), change[1], "satisfaction after", 0.5)


func test_dues_move_from_members_to_purses() -> void:
	var state := _new_game()
	var country := _player(state)
	var before := 0.0
	var purses := 0.0
	for province in country.provinces:
		for pop in province.pops:
			pop.income = 1.0
			before += pop.size
	for id: String in country.estates:
		purses -= country.estates[id].purse
	EstateMechanic.collect_dues(state)
	for province in country.provinces:
		for pop in province.pops:
			before -= pop.income * pop.size
	for id: String in country.estates:
		purses += country.estates[id].purse
	_check(purses > 0.0, "nobody paid")
	_close(purses, before, "the purses", 0.1)


func test_a_new_law_moves_the_estates() -> void:
	var state := _new_game()
	var gentry: Dictionary = _player(state).estates.gentry
	gentry.satisfaction = 60.0
	_check(Commands.decree_law(state, "merrow", "slavery", "forbidden") == "", "the law did not change")
	_check(gentry.satisfaction < 60.0, "the losing side lost nothing")


func test_estates_punish_broken_promises_and_enjoy_privileges() -> void:
	var state := _new_game()
	var country := _player(state)
	var estate: Dictionary = country.estates.gentry
	estate.purse = 1000.0
	var before := country.treasury
	_check(Commands.strike_bargain(state, "merrow", "gentry") == "", "no bargain")
	_check(country.treasury > before and estate.purse < 1000.0, "they did not pay")
	estate.promise.until = 0
	var satisfaction: float = estate.satisfaction
	EstateDeals.run(state)
	_check(estate.promise.is_empty() and estate.satisfaction < satisfaction, "a broken promise cost nothing")
	_check(country.effect("control") < 1.0, "their threat had no effect")
	EstateDeals.end_privilege(state, country, "gentry", "manor_courts")   ## They begin with it.
	_check(Commands.give_privilege(state, "merrow", "gentry", "manor_courts") == "", "no privilege")
	EstateMechanic.run_country(state, "merrow")
	_close(estate.causes["Privilege: Manor courts"], state.estate_rules.rules.privilege_first, "gratitude")
	estate.privileges.manor_courts -= 240
	_check(not EstateMechanic.causes(state, country, "gentry").has("Privilege: Manor courts"), "gratitude never faded")
	estate.power = 0.6
	_check(Commands.take_privilege(state, "merrow", "gentry", "manor_courts") != "", "an estate that runs the country gave in")
	estate.power = 0.3
	satisfaction = estate.satisfaction
	_check(Commands.take_privilege(state, "merrow", "gentry", "manor_courts") == "" and estate.satisfaction <= satisfaction, "taking it back pleased them")
	country.estates.merchants.satisfaction = 70.0


func test_states_borrow_pay_and_refuse() -> void:
	var state := _whole_world()
	var country := _player(state)
	_check(Commands.borrow(state, "merrow", 100.0) != "", "lent before anyone saw the income")
	Simulation.new(state).advance_months(1)
	country.estates.merchants.satisfaction = 70.0
	country.estates.merchants.purse = 1000.0
	var before := country.treasury
	var bank := DebtMechanic.bank_worth(state, "verhaven")
	_check(Commands.borrow(state, "merrow", 100000.0) == "", "no loan")
	_close(country.treasury - before, DebtMechanic.owed(country), "coins and debt", 0.1)
	_check(country.debts.has("bank verhaven") and country.debts.has("hospital") and country.debts.has("merchants"), "not everyone lent")
	_check(DebtMechanic.owed(country) <= DebtMechanic.most(state, country) + 1.0, "more than lenders allow")
	_close(DebtMechanic.bank_worth(state, "verhaven"), bank, "what the bank owns after lending", 0.1)
	country.treasury = 0.0
	for i in 6:
		DebtMechanic.pay(state)
		state.calendar.month += 1
	_check(country.event.get("id", "") == "cannot_pay", "no lenders at the door")
	_check(not EventMechanic.effect_lines(state, country, country.event, "refuse").is_empty(), "nothing to read")
	EventMechanic.answer(state, country, "refuse")
	_check(country.debts.is_empty() and Commands.borrow(state, "merrow", 100.0) != "", "refusing changed nothing")
	_check(WarMechanic.cause(state, "verhaven", "merrow", "payment", "") != "", "no just cause")


func test_native_nations_need_institutions_for_western_loans() -> void:
	var state := _whole_world()
	Simulation.new(state).advance_months(1)
	var vesh: Country = state.countries.vesh
	vesh.debts = {}
	var western := func() -> bool:
		var offers := DebtMechanic.offers(state, vesh)
		return offers.has("bank verhaven") or offers.has("hospital")
	_check(not western.call(), "lent to a nation without institutions")
	vesh.embraced.print_culture = 0
	_check(not western.call() and DebtMechanic.shut_out(state, vesh).contains("Joint-stock"), "one institution was enough")
	vesh.embraced.joint_stock = 0
	_check(western.call() and DebtMechanic.shut_out(state, vesh) == "", "both institutions were not enough")
	_check(DebtMechanic.shut_out(state, state.countries.merrow) == "", "a colonizer is shut out")


func test_a_promise_has_to_last() -> void:
	var state := _new_game()
	var country := _player(state)
	var estate: Dictionary = country.estates.gentry
	estate.purse = 1000.0
	estate.promise = {"asks": "taxes", "estate": "gentry", "from": 0.15, "rate": 0.12, "until": PoliticsMechanic.months(state) + 60, "coins": 500.0}
	EstateDeals.run(state)
	_check(not estate.promise.is_empty(), "one month was enough")
	_player(state).taxes.gentry = 0.15
	var before := country.treasury
	EstateDeals.run(state)
	_check(estate.promise.is_empty() and estate.purse > 1400.0 and country.treasury < before, "going back on it was free")
	_check(estate.memories.size() == 1 and estate.memories[0].points < 0.0, "they forgot")


func test_estates_pay_for_their_own_projects() -> void:
	var state := _new_game()
	var country := _player(state)
	Simulation.new(state).advance_months(1)
	var estate: Dictionary = country.estates.farmers
	estate.purse = 100000.0
	EstateProjects._choose(state, country, "farmers")
	_check(not estate.project.is_empty(), "nobody wants anything")
	var before := country.treasury
	EstateProjects._think(state, country, "farmers")
	_check(estate.project.is_empty() and estate.purse < 100000.0, "they did not pay")
	_check(is_equal_approx(country.treasury, before), "the state paid")


# --- Land and owners ---

func test_people_clear_land_and_shares_add_up() -> void:
	var state := _new_game()
	var place: Province = state.provinces.wendlow
	var before := LandMechanic.room(state, place)
	Simulation.new(state).advance_months(12)
	_check(LandMechanic.room(state, place) > before, "nobody cleared anything")
	for province in _player(state).provinces:
		var total := 0.0
		for share: float in province.owners.values():
			total += share
		_close(total, 1.0, "shares of the owners in %s" % province.name)


func test_paid_clearing_takes_coins_now_and_gives_room_later() -> void:
	var state := _new_game()
	var place: Province = state.provinces.wendlow
	_player(state).treasury = 0.0
	_check(Commands.clear_land(state, state.player, "wendlow") != "", "it was free")
	_player(state).treasury = 100000.0
	var plan := LandMechanic.plan(state, place)
	var before := LandMechanic.room(state, place)
	_check(Commands.clear_land(state, state.player, "wendlow") == "", "it could not begin")
	_close(_player(state).treasury, 100000.0 - plan.coins, "coins left", 0.1)
	_check(Commands.clear_land(state, state.player, "wendlow") != "", "two works at once in one province")
	LandMechanic.finish_work(state, _player(state), place, plan.places)
	_close(LandMechanic.room(state, place), before + plan.places, "room afterwards", 1.0)


func test_land_without_upkeep_goes_back() -> void:
	var state := _new_game()
	var place: Province = state.provinces.aldermoor
	var improved: float = place.land.improved
	for i in 60:
		place.land.unpaid = 1.0
		LandMechanic._go_wild(state, place, LandMechanic.farm_hands(state, place))
	_check(place.land.improved < improved, "improved land lasted without upkeep")


func test_wards_serve_until_their_standing_rises() -> void:
	var state := _whole_world()
	var country: Country = state.countries.espera
	_check(country.wards.has("nahuri"), "Espera begins without wards")
	var ward: Pop = null
	for province in country.provinces:
		for pop in province.pops:
			if WardshipMechanic.is_ward(state, pop):
				ward = pop
				province.control = 1.0
	_check(ward != null, "nobody serves")
	ward.income = 10.0
	WardshipMechanic.settle(state, country)
	_check(is_equal_approx(ward.income, 7.0), "a ward kept %s of 10 coins" % ward.income)
	_check(not CasteMechanic.may_enter(state, "espera", "nahuri", "farmers", "artisans"), "a ward could rise")
	StandingMechanic.set_exception(state, country, "nahuri", "tolerated")
	_check(country.wards.is_empty(), "a Tolerated people is still held")


func test_land_law_is_the_privilege_of_an_estate() -> void:
	var state := _new_game()
	var country := _player(state)
	_check(country.estates.gentry.privileges.has(state.laws.land.grants.privilege), "the gentry of Merrow have no land grants")
	Commands.set_land_law(state, state.player, "clears")
	_check(not country.estates.gentry.privileges.has(state.laws.land.grants.privilege), "the gentry kept the grants")
	_check(country.estates.farmers.privileges.has(state.laws.land.clears.privilege), "the farmers got nothing")


func test_tribal_societies_keep_traditional_land_uses() -> void:
	var state := _whole_world()
	var tribal := 0
	for country: Country in state.countries.values():
		if country.society != "tribal":
			_check(not "traditional" in PoliticsMechanic.choices(state, country, "land"), "%s can take up custom" % country.id)
			continue
		tribal += 1
		_check(country.land_law == "traditional", "%s begins with another land law" % country.id)
		Commands.decree_law(state, country.id, "land", "sale")
		_check(country.land_law == "traditional", "%s left its custom" % country.id)
		_check(PoliticsMechanic.next_settings(state, country, "land").is_empty(), "people ask for what cannot be")
		_check(Commands.clear_land(state, country.id, country.capital) != "", "someone paid for clearing")
		_check(OwnersMechanic.new_land_goes_to(state, country, country.provinces[0]) == {"farmers": 1.0}, "new land left the villages")
		country.land_law = "none"   ## As in a game saved before this law.
		PoliticsMechanic.hold_to_custom(state, country)
		_check(country.land_law == "traditional", "an old save lost its custom")
		country.society = ""   ## What a reform will do.
		Commands.decree_law(state, country.id, "land", "towns")
		_check(country.land_law == "towns", "a reformed country cannot change its law")
	_check(tribal > 0, "there are no tribal societies")


# --- The hospital ---

func test_passing_ships_pay_the_light() -> void:
	var state := _whole_world()
	_check(HospitalMechanic.guides(state, "port_merrow", "sahvar"), "ships to the isthmus miss the light")
	_check(not HospitalMechanic.guides(state, "port_merrow", "nieuw_verhaven"), "ships across the Narrows pay the light")
	var paid := 0.0
	var simulation := Simulation.new(state)
	for i in 4:
		simulation.advance_months(1)
		paid += state.countries.lantern.budget.get("Light dues", 0.0)
	_check(paid > 0.0, "nobody paid")


func test_an_unpaid_light_goes_out_and_a_gift_relights_it() -> void:
	var state := _whole_world()
	var usual := Routes.freight(state, "port_merrow", "sahvar")
	state.hospital_rules.gifts_yearly = 0.0
	state.hospital_rules.rescue.chance = 0.0
	for i in 6:
		state.countries.lantern.treasury = 0.0
		HospitalMechanic.pay_staff(state)
	_check(not state.hospital.lit, "the light burns for nothing")
	_check(Routes.freight(state, "port_merrow", "sahvar") > usual, "the dark costs nothing")
	state.countries.merrow.treasury = 10000.0
	for i in 6:
		_check(Commands.give_to_hospital(state, "merrow") == "", "the gift was refused")
		HospitalMechanic.pay_staff(state)
	_check(state.hospital.lit, "the light stayed out")
	_close(Routes.freight(state, "port_merrow", "sahvar"), usual, "freight")


func test_physicians_shorten_outbreaks() -> void:
	var state := _whole_world()
	state.hospital_rules.physicians.chance = 1.0
	var port: Province = state.provinces.port_merrow
	port.sick_months = int(state.rules.disease.months)
	port.outbreak_severity = 0.02
	HospitalMechanic.visit_the_sick(state)
	_check(port.sick_months < int(state.rules.disease.months), "the sickness is as long as ever")
	_close(port.outbreak_severity, 0.01, "severity")


func test_town_works_make_a_town_healthier() -> void:
	var state := _whole_world()
	var port: Province = state.provinces.port_merrow
	var foul := HealthMechanic.foul(state, port)
	_check(foul > 0.0 and foul <= state.rules.disease.foul_most, "Port Merrow is not foul within the limit")
	_close(HealthMechanic.foul(state, state.provinces.winterlow), 0.0, "foulness of a village")
	var risk := HealthMechanic.chance_yearly(state, port)
	port.trade_works.town = 2
	_close(HealthMechanic.foul(state, port), foul * 0.2, "foulness with an aqueduct", 0.00001)
	_check(HealthMechanic.chance_yearly(state, port) < risk, "an aqueduct does not lower the risk")
	_close(HealthMechanic.draws(state, port), 1.25, "newcomers")


func test_hospitals_save_the_sick_with_learned_staff() -> void:
	var state := _whole_world()
	var country: Country = state.countries.merrow
	var port: Province = state.provinces.port_merrow
	var capital: Province = state.provinces[country.capital]
	capital.learned = {"people": 100.0, "wage": 1.0, "offered": 100.0, "filled": 1.0, "paid": {"state": 100.0}}
	for province in country.provinces:
		if province != capital:
			province.learned = {}
	_close(HealthMechanic.deaths_left(state, port), 1.0, "deaths without a hospital")
	port.trade_works.hospital = 1
	_close(HealthMechanic.scholars(state, country), 50.0, "scholars who are left")
	_close(HealthMechanic.deaths_left(state, port), 0.75, "deaths at the hospital")
	_check(country.provinces.any(func(province: Province) -> bool: return province != port and HealthMechanic.deaths_left(state, province) < 1.0), "it serves nobody else")
	_check(country.provinces.any(func(province: Province) -> bool: return HealthMechanic.deaths_left(state, province) == 1.0), "it serves everyone")
	capital.learned.people = 25.0
	_close(HealthMechanic.deaths_left(state, port), 0.875, "deaths with half the staff")
	capital.learned.people = 100.0
	country.techs.germ_theory = 0
	_close(HealthMechanic.deaths_left(state, port), 0.5, "deaths with germ theory")


func test_quarantine_and_closing_hold_sickness_in() -> void:
	var state := _whole_world()
	var port: Province = state.provinces.port_merrow
	var other: Province = state.provinces.tolum
	var usual := HealthMechanic.by_sea(state, other, port)
	var freight := Routes.freight(state, "port_merrow", "nieuw_verhaven")
	port.trade_works.quarantine = 1
	_check(usual > 0.0, "sickness does not cross the sea")
	_close(HealthMechanic.by_sea(state, other, port), usual * 0.4, "sickness by sea", 0.00001)
	_check(Routes.freight(state, "port_merrow", "nieuw_verhaven") > freight, "ships do not wait")
	port.sick_months = 3
	EventMechanic.fire(state, state.countries.merrow, "town_sick", port.largest_culture(), port.id)
	_check(EventMechanic.effect_lines(state, state.countries.merrow, state.countries.merrow.event, "close").size() == 3, "the card is silent")
	EventMechanic.answer(state, state.countries.merrow, "close")
	_check(port.closed, "the town stayed open")
	_check(Routes.is_closed(state, "port_merrow", "tolum", HealthMechanic.closed_towns(state)), "cargoes still pass")
	state.rules.disease.chance_yearly = 0.0
	for i in 3:
		HealthMechanic.run(state)
	_check(not port.closed and port.sick_months == 0, "the town never opened again")
	port.immune_months = 1000
	port.sick_months = 1
	EventMechanic.fire(state, state.countries.merrow, "town_sick", port.largest_culture(), port.id)
	HealthMechanic.run(state)
	_check(state.countries.merrow.event.get("province", "") != port.id, "the choice outlived the sickness")


# --- Seas and war ---

func test_docks_raise_presence_and_only_enemies_cut_it() -> void:
	var state := _whole_world()
	var tile := Seas.port(state, "port_merrow")
	var strengths := PresenceMechanic.strengths_of_all(state)
	var before: float = PresenceMechanic.targets_of(state, "merrow", strengths)[tile]
	state.provinces.zoutmonde.harbour = 3
	_close(PresenceMechanic.targets_of(state, "merrow", PresenceMechanic.strengths_of_all(state))[tile], before, "presence in peace")
	_war(state)
	_check(PresenceMechanic.targets_of(state, "merrow", PresenceMechanic.strengths_of_all(state))[tile] < before, "an enemy's harbour did not cut presence")
	before = PresenceMechanic.targets_of(state, "merrow", PresenceMechanic.strengths_of_all(state))[tile]
	state.provinces.port_merrow.harbour = 3
	_check(PresenceMechanic.targets_of(state, "merrow", PresenceMechanic.strengths_of_all(state))[tile] > before, "a naval yard did not raise presence")


func test_strange_waters_slow_control() -> void:
	var state := _whole_world()
	var slow := Travel.sea_days(state, "merrow", "port_merrow", "zoutmonde")
	for tile: String in state.sea_tiles:
		state.presence.merrow[tile] = 1.0
	state.sea_days.clear()
	_check(Travel.sea_days(state, "merrow", "port_merrow", "zoutmonde") < slow, "presence saved no time")


func _war(state: GameState) -> Dictionary:
	_check(Commands.declare_war(state, "merrow", "verhaven", "province", "zoutmonde") == "", "could not declare war")
	return WarMechanic.between(state, "merrow", "verhaven")


func test_a_war_leaves_a_record_with_its_loot() -> void:
	var state := _whole_world()
	var war := _war(state)
	_check(Commands.set_conduct(state, "merrow", war.id, "loot") == "", "the order was refused")
	_check(Commands.set_conduct(state, "concord", war.id, "loot") != "", "an outsider gave orders")
	var unit := _company(state)
	unit.pop.province = "zoutmonde"
	unit.pop.size = 1000.0
	var place: Province = state.provinces.zoutmonde
	var before := place.population()
	var coins: float = state.countries.merrow.treasury
	for i in 30:
		BattleMechanic.run_day(state)
	PeaceMechanic.end(state, war, PeaceMechanic.even())
	_check(state.wars.is_empty() and state.war_history.size() == 1, "the war was not recorded")
	var record := WarRecordMechanic.find(state, war.id)
	_check(record.losses.verhaven.get("looters", 0.0) > 0.0 and place.population() < before, "nobody died of the looting")
	_check(state.countries.merrow.treasury > coins and place.looted > 0.9, "there was no loot")
	_check(DiplomacyMechanic.standing_parts(state, "verhaven", "merrow").has("Infamy"), "the victims do not mind")


func test_infamy_follows_kinship_and_the_end_of_slavery() -> void:
	var state := _whole_world()
	var natives := {"ikarran/": 1.0}
	_check(LootingMechanic.care(state, "karsholm", "ikarra", natives, "loot") < 0.1, "settlers mind what happens to strangers")
	_check(LootingMechanic.care(state, "karsholm", "ikarra", {"tamrin/": 1.0}, "loot") > 0.4, "settlers do not mind what happens to their own kind")
	_check(LootingMechanic.care(state, "nahuri", "ikarra", natives, "loot") > LootingMechanic.care(state, "karsholm", "ikarra", natives, "loot"), "natives mind no more than settlers")
	_check(LootingMechanic.care(state, "concord", "ikarra", natives, "captives") == 1.0, "a nation without slavery accepts slave raids")
	state.countries.karsholm.peoples_law = "equal"
	_check(LootingMechanic.care(state, "karsholm", "ikarra", natives, "loot") == 1.0, "equal standing changes nothing")


func test_an_army_takes_a_province_and_wins_it() -> void:
	var state := _whole_world()
	_check(not MarchingMechanic.may_enter(state, "merrow", "zoutmonde"), "their land is open in peace")
	var war := _war(state)
	_check(MarchingMechanic.may_enter(state, "merrow", "zoutmonde"), "their land is closed in war")
	_check(TradeMechanic.may_trade(state, state.countries.merrow, state.countries.verhaven), "war alone stopped trade")
	var unit := _company(state)
	unit.pop.province = "zoutmonde"
	for i in 120:
		BattleMechanic.run_day(state)
	_check(state.provinces.zoutmonde.occupier == "merrow" and state.provinces.zoutmonde.control == 0.0, "it was not occupied")
	war.tally.merrow = 40.0
	war.held = 1
	var aim := {"winner": "merrow", "demands": [{"kind": "province", "from": "verhaven", "province": "zoutmonde", "to": "merrow"}]}
	_check(not PeaceMechanic.can_impose(state, war, "merrow", aim), "it was won before it was held long enough")
	war.held = 12
	_check(Commands.offer_peace(state, "merrow", war.id, aim) == "", "peace was refused")
	_check(state.provinces.zoutmonde.owner == "merrow" and state.provinces.zoutmonde.occupier == "" and state.wars.is_empty(), "it did not change hands")
	_check(Commands.declare_war(state, "verhaven", "merrow", "payment") != "", "the truce does not hold")
	_check(WarMechanic.truce_months(state, "merrow", "verhaven") > 60, "taking land did not lengthen the truce")


func test_demands_cannot_pass_the_war_score() -> void:
	var state := _whole_world()
	var war := _war(state)
	war.held = 12
	state.provinces.zoutmonde.occupier = "merrow"
	war.tally.merrow = 40.0
	var demands: Array = []
	for province in state.countries.verhaven.provinces:
		demands.append({"kind": "province", "from": "verhaven", "province": province.id, "to": "merrow"})
	_check(Commands.offer_peace(state, "merrow", war.id, {"winner": "merrow", "demands": demands}) != "", "everything was taken in one war")
	var chosen := PeaceMechanic.choose(state, war, "merrow")
	_check(PeaceMechanic.total(state, war, chosen) <= WarMechanic.score(state, war, "merrow"), "the computer overspent")
	_check(PeaceMechanic.demand_text(state, chosen.demands[0], "merrow").contains("Zoutmonde"), "the aim did not come first")
	var price := func(id: String) -> float: return PeaceMechanic.province_cost(state, {}, "", state.provinces[id])
	_check(price.call("aldermoor") > price.call("wendlow"), "a poor province costs as much as a rich one")
	for province: Province in state.provinces.values():
		_check(province.owner == "" or price.call(province.id) >= 11.0, "ten provinces fit in one war")
	var before: float = price.call("wendlow")
	state.provinces.wendlow.harbour = 3
	_check(price.call("wendlow") > before, "new buildings do not raise the price")


func test_allies_defend_and_abandoning_them_costs_trust() -> void:
	var state := _whole_world()
	DiplomacyMechanic.sign_pact(state, "alliance", "verhaven", "concord")
	DiplomacyMechanic.sign_pact(state, "alliance", "verhaven", "tolum")
	state.countries.concord.treasury = 0.0
	DiplomacyMechanic.remember(state, "tolum", "verhaven", "Test", 100.0)
	DiplomacyMechanic.remember(state, "concord", "verhaven", "Test", -100.0)
	_check(WarRulerMechanic.power(state, "tolum") <= DiplomacyMechanic.help_expected(state, "verhaven", "merrow"), "no help is expected")
	var war := _war(state)
	_check("tolum" in war.defenders, "a willing ally stayed out")
	_check(WarMechanic.at_war(state, "merrow", "tolum") and not WarMechanic.at_war(state, "verhaven", "tolum"), "the sides are wrong")
	_check(MarchingMechanic.may_enter(state, "tolum", "zoutmonde"), "an ally's land is closed")
	if not "concord" in war.defenders:
		_check(state.trust.concord < 50.0 and DiplomacyMechanic.allies(state, "concord").is_empty(), "breaking a promise cost nothing")
	WarMechanic.note_losses(state, "merrow", ["verhaven", "tolum"], 10.0)
	_close(war.tally.verhaven + war.tally.tolum, 10.0, "points shared by allies")
	_check(Commands.leave_war(state, "tolum", war.id) == "", "an ally could not leave")
	_check(WarMechanic.truce_months(state, "tolum", "merrow") > 0 and not WarMechanic.at_war(state, "merrow", "tolum"), "leaving brought no truce")


func test_the_player_answers_a_call_to_war() -> void:
	var state := _whole_world()
	DiplomacyMechanic.sign_pact(state, "alliance", "merrow", "concord")
	Commands.declare_war(state, "verhaven", "concord", "payment")
	_check(state.calls.size() == 1, "the player was not called")
	for i in int(state.diplomacy_rules.calls.months):
		state.calendar.month += 1
		DiplomacyMechanic.run(state)
	_check(state.calls.is_empty() and state.trust.merrow < 30.0, "silence cost nothing")


func test_a_truce_can_be_broken_at_a_price() -> void:
	var state := _whole_world()
	state.truces[WarMechanic.pair("merrow", "verhaven")] = PoliticsMechanic.months(state) + 60
	_check(Commands.declare_war(state, "merrow", "verhaven", "payment") != "", "the truce was ignored")
	_check(Commands.declare_war(state, "merrow", "verhaven", "payment", "", true) == "", "the truce could not be broken")
	_close(state.trust.merrow, 10.0, "trust after breaking a truce")
	_close(WarMechanic.anger(state, "merrow")["An unjust war"], 2.0, "anger at home")


func test_grievances_give_reasons_for_war() -> void:
	var state := _whole_world()
	var vesh: Country = state.countries.vesh
	var before := WarRulerMechanic._weigh_payment(state, vesh, "new_armance")
	_check(before == -INF, "a war for coins without a grievance")
	var standing := DiplomacyMechanic.standing(state, "vesh", "new_armance")
	state.rivals.vesh = "new_armance"
	state.countries.new_armance.embargoes["vesh"] = true
	state.trust.new_armance = 10.0
	_check(DiplomacyMechanic.standing(state, "vesh", "new_armance") < standing, "rivals think no worse of each other")
	var parts := WarRulerMechanic._grievances(state, vesh, "new_armance")
	for part: String in ["Their rival", "Trade dispute", "Broken promises", "Bad blood"]:
		_check(parts.get(part, 0.0) > 0.0, "%s is no reason for war" % part)


func _saltreach(state: GameState) -> Array:
	return state.area_provinces.saltreach.filter(func(id: String) -> bool: return state.provinces[id].owner == "merrow")


func test_a_former_nation_is_restored_and_saved() -> void:
	var state := _whole_world()
	var merrow: Country = state.countries.merrow
	merrow.treasury = 50000.0
	merrow.assembly = AssemblyMechanic.new_assembly(state)
	var plan := {"provinces": _saltreach(state), "type": "vassal"}
	_check(ClientMechanic.problem(state, "merrow", plan) == "", ClientMechanic.problem(state, "merrow", plan))
	_check(ClientMechanic.identity(state, "merrow", plan).former == "saltreach", "Saltreach is not remembered")
	_check(Commands.create_client(state, "merrow", plan) == "" and merrow.assembly.yours.get("asks", "") == "client", "the Council was not asked")
	var people := state.total_population()
	var here := ClientMechanic.people_in(ClientMechanic.places(state, plan.provinces))
	var coins: float = merrow.treasury
	AssemblyMechanic._enact(state, merrow, merrow.assembly.yours)
	var id := "saltreach"
	var client: Country = state.countries.get(id)
	_check(client != null and client.first_people == "veshari" and client.provinces.size() == plan.provinces.size(), "it is not Saltreach")
	_close(state.total_population(), people, "people")
	_close(merrow.treasury + client.treasury, coins - here / 2.0, "coins", 0.1)
	_check(SubjectMechanic.bond(state, id).get("kind", "") == "vassal" and WarMechanic.problem(state, id, "vesh") != "", "it is no vassal")
	_check(SubjectMechanic.liberty_parts(state, SubjectMechanic.bond(state, id)).get("It ruled this land once", 0.0) == 10.0, "it forgot its past")
	Simulation.new(state).advance_months(2)
	_check(client.budget.get("Tribute paid", 0.0) < 0.0, "no tribute")
	var loaded := _whole_world()
	_check(SaveGame.unpack(SaveGame.pack(state), loaded) == "", "the save is refused")
	var again: Country = loaded.countries.get(id)
	_check(again != null and again.name == client.name and again.color == client.color and again.ruler == client.ruler and again.provinces.size() == client.provinces.size(), "it was not saved whole")


func test_clients_change_type_and_come_home() -> void:
	var state := _whole_world()
	state.countries.new_armance.treasury = 50000.0
	var land: Province = null
	for province: Province in state.countries.new_armance.provinces:
		if province.id != state.countries.new_armance.capital and province.population() > 300.0:
			land = province
	var plan := {"provinces": [land.id], "type": "military", "origin": "unit"}
	_check(Commands.create_client(state, "new_armance", plan) == "", "a crown needs no vote")
	var client: Country = state.countries[land.owner]
	var pact := SubjectMechanic.bond(state, client.id)
	_check(client.founding.origin == "unit" and client.seats == "" and client.rank_law == "martial", "no officer rules")
	_check(Commands.change_client(state, "new_armance", pact.id, "march") != "", "it changed type at once")
	pact.type_since = PoliticsMechanic.months(state) - 120
	pact.since -= 400
	pact.liberty = 10.0
	SubjectMechanic.run(state)
	_check(pact.kind == "vassal" and client.name.begins_with("Lordship"), "it did not become a vassal after ten years")
	pact.liberty = 60.0
	_check(Commands.take_back_client(state, "new_armance", pact.id) != "", "a restless client was taken back in peace")
	pact.liberty = 10.0
	_check(Commands.take_back_client(state, "new_armance", pact.id) == "" and land.owner == "new_armance" and state.pacts.get(pact.id) == null, "it did not come home")
	Simulation.new(state).advance_months(1)
	_check(ClientMechanic.formers(state).has(client.id), "it cannot be restored")


func test_who_may_become_a_client() -> void:
	var state := _whole_world()
	_check(ClientMechanic.problem_with_land(state, "merrow", [state.countries.merrow.capital]) != "", "the capital was given away")
	_check(ClientMechanic.problem_with_land(state, "merrow", [state.countries.vesh.capital]) != "", "foreign land was given away")
	_check(ClientMechanic.problem_with_type(state, "merrow", _saltreach(state), "colony") != "", "a colony next door")
	_check(DiplomacyMechanic.problem(state, "merrow", "vesh", "march") != "", "a nation was offered to become a march")


func _client(state: GameState, country: String, type: String, ids := []) -> Country:
	## Makes a client of this type out of the first land that can be one. Null where there is none.
	var owner: Country = state.countries[country]
	owner.treasury += 50000.0
	owner.estates.gentry.purse += 50000.0
	if ids.is_empty():
		for province in owner.provinces:
			if ClientMechanic.problem(state, country, {"provinces": [province.id], "type": type}) == "":
				ids = [province.id]
				break
	var plan := {"provinces": ids, "type": type}
	var problem := ClientMechanic.problem(state, country, plan) if not ids.is_empty() else "no land fits"
	_check(problem == "", "%s: %s" % [type, problem])
	return state.countries[ClientMechanic.found(state, country, plan)] if problem == "" else null


func test_a_company_pays_from_its_trade_and_can_go_bankrupt() -> void:
	var state := _whole_world()
	_check(ClientMechanic.problem_with_type(state, "new_armance", ["val_remy"], "company").contains("embrace"), "a company before joint stock")
	state.countries.new_armance.embraced.joint_stock = 0
	Simulation.new(state).advance_months(1)
	var company := _client(state, "new_armance", "company")
	if company == null:
		return
	var kept := ClientTypeMechanic.trade_share(state, company, 100.0)
	_close(kept, 50.0, "what the merchants keep")
	var pact := SubjectMechanic.bond(state, company.id)
	pact.liberty = 0.0
	_close(SubjectMechanic.tribute(state, pact), 25.0, "tribute from trade")
	company.treasury = 0.0
	company.founding.broke = 11
	var land: Province = company.provinces[0]
	ClientTypeMechanic.run(state, pact)
	_check(land.owner == "new_armance" and SubjectMechanic.bond(state, company.id).is_empty(), "a bankrupt company went on")


func test_clients_that_choose_their_wars() -> void:
	var state := _whole_world()
	Simulation.new(state).advance_months(1)
	var city := _client(state, "merrow", "free_city", ["aldermoor"])
	if city == null:
		return
	var pact := SubjectMechanic.bond(state, city.id)
	_check(city.tariff == "none" and AssemblyMechanic.exists(city) and city.provinces[0].owners.get("gentry", 0.0) < 0.001, "it is no free city")
	_check(pact.sum > 0.0, "it pays nothing")
	pact.liberty = 0.0
	_check(SubjectMechanic.loyal(state, "merrow", "karsholm") == [city.id] and SubjectMechanic.loyal(state, "merrow", "karsholm", true).is_empty(), "it follows the wrong wars")
	pact.kind = "order"
	city.faith = state.countries.vesh.faith
	_check(SubjectMechanic.loyal(state, "merrow", "vesh").is_empty(), "an order fought its own faith")


func test_runaways_are_recognised() -> void:
	var state := _whole_world()
	Simulation.new(state).advance_months(1)
	var refuge: Province = null
	for province: Province in state.provinces.values():
		if province.owner == "" and province.population() >= 150.0 and ClaimMechanic.is_near(state, state.countries.merrow, province):
			refuge = province
			break
	_check(ClientMechanic.problem_with_province(state, "merrow", refuge.id) != "", "any stateless land can be a client")
	refuge.freed = 150.0
	_check(ClientMechanic.problem_with_type(state, "merrow", [refuge.id], "march") != "", "a march on such land")
	var people := state.total_population()
	var free := _client(state, "merrow", "freedmen", [refuge.id])
	if free == null:
		return
	_check(refuge.owner == free.id and free.slavery_law == "forbidden" and free.first_people == refuge.largest_culture(), "they are not free")
	_check(SubjectMechanic.loyal(state, "merrow", "vesh").is_empty(), "they went to war")
	_close(state.total_population(), people, "people")
	Simulation.new(state).advance_months(2)
	_check(refuge.owner == free.id, "it did not last")


func test_colonies_grow_into_dominions() -> void:
	var state := _whole_world()
	_check(ClientMechanic.problem_with_type(state, "merrow", ["aldermoor"], "dominion") != "", "a dominion from nothing")
	Simulation.new(state).advance_months(1)
	state.client_rules.types.colony.where = {}
	var colony := _client(state, "merrow", "colony", ["highfell"])
	if colony == null:
		return
	var pact := SubjectMechanic.bond(state, colony.id)
	_check(Commands.change_client(state, "merrow", pact.id, "dominion") != "", "a dominion too soon")
	pact.since -= 600
	pact.type_since = pact.since
	var before := SubjectMechanic.target(state, pact)
	_check(Commands.change_client(state, "merrow", pact.id, "dominion") == "", "no dominion after 50 years")
	_check(SubjectMechanic.target(state, pact) < before, "it is no calmer")
	pact.liberty = 0.0
	_check(Commands.take_back_client(state, "merrow", pact.id) != "" and ClientMechanic.problem_with_change(state, pact, "colony") != "", "a dominion was undone")


func test_peace_can_free_a_nation_as_your_client() -> void:
	var state := _whole_world()
	Simulation.new(state).advance_months(1)
	WarMechanic.begin(state, "vesh", "merrow", "payment", "")
	var war := WarMechanic.between(state, "vesh", "merrow")
	for id: String in _saltreach(state):
		state.provinces[id].occupier = "vesh"
	var asked := PeaceMechanic.client_options(state, war, "vesh").filter(func(demand: Dictionary) -> bool: return demand.former == "saltreach")
	_check(asked.size() == 1, "Saltreach cannot be asked for")
	if asked.is_empty():
		return
	var land: Array = asked[0].provinces
	var alone := 0
	for id: String in land:
		alone += PeaceMechanic.cost(state, war, "vesh", {"kind": "province", "from": "merrow", "province": id, "to": "vesh"})
	_check(PeaceMechanic.cost(state, war, "vesh", asked[0]) < alone, "it costs more than taking the land")
	var twice := {"winner": "vesh", "demands": [asked[0], {"kind": "province", "from": "merrow", "province": land[0], "to": "vesh"}]}
	_check(PeaceMechanic.problem(state, war, twice, true).contains("twice"), "land was asked for twice")
	var coins: float = state.countries.vesh.treasury
	PeaceMechanic.end(state, war, {"winner": "vesh", "demands": asked})
	_check(SubjectMechanic.bond(state, "saltreach").get("a", "") == "vesh", "it is not the winner's client")
	_check(land.all(func(id: String) -> bool: return state.provinces[id].owner == "saltreach" and state.provinces[id].lost_by.has("merrow")), "Merrow forgot its loss")
	_close(state.countries.vesh.treasury, coins, "the winner's coins")
	Simulation.new(state).advance_months(2)


func test_subjects_pay_follow_and_break_free() -> void:
	var state := _whole_world()
	state.diplomacy_rules.pacts.protectorate.needs = -1000
	state.diplomacy_rules.pacts.protectorate.stronger = 0.0
	_check(Commands.offer_agreement(state, "merrow", "concord", "protectorate") == "", "no protectorate could be made")
	var pact := SubjectMechanic.bond(state, "concord")
	_check(WarMechanic.problem(state, "concord", "vesh") != "", "a protectorate starts its own wars")
	_check(Commands.end_agreement(state, "concord", pact.id, true) != "", "a protectorate leaves by giving notice")
	state.countries.concord.budget["Taxes"] = 100.0
	var before: float = state.countries.merrow.treasury
	pact.liberty = 20.0
	SubjectMechanic.run(state)
	_close(state.countries.merrow.treasury - before, 5.0, "tribute")
	Commands.declare_war(state, "merrow", "karsholm", "payment")
	_check(WarMechanic.at_war(state, "concord", "karsholm"), "a protectorate did not follow its overlord")
	state.wars.clear()
	pact.liberty = 80.0
	SubjectMechanic.run(state)
	_check(pact.has("demand"), "no demand for freedom")
	Commands.answer_freedom(state, "merrow", pact.id, false)
	_check(WarMechanic.at_war(state, "concord", "merrow") and SubjectMechanic.bond(state, "concord").is_empty(), "refusing did not bring a war")
	var war: Dictionary = state.wars.values()[0]
	PeaceMechanic.end(state, war, {"winner": "merrow", "demands": [{"kind": "tributary", "from": "concord"}]})
	_check(SubjectMechanic.bond(state, "concord").get("kind", "") == "tributary", "peace made no tributary")
	Commands.demand_freedom(state, "concord")
	_check(SubjectMechanic.bond(state, "concord").is_empty() and WarMechanic.cause(state, "merrow", "concord", "payment", "") != "", "stopped tribute is no cause for war")


func test_treaties_change_tariffs_and_sales() -> void:
	var state := _whole_world()
	var merrow: Country = state.countries.merrow
	var concord: Country = state.countries.concord
	merrow.tariff = "normal"
	DiplomacyMechanic.sign_pact(state, "commercial", "merrow", "concord")
	_close(TradeMechanic.tariff(state, merrow, concord), 0.05, "the treaty tariff")
	_close(TradeMechanic.tariff(state, merrow, state.countries.vesh), 0.1, "the ordinary tariff")
	DiplomacyMechanic.sign_pact(state, "alliance", "merrow", "concord")
	concord.tariff = "high"
	DiplomacyMechanic.sign_pact(state, "customs_union", "merrow", "concord")
	_close(TradeMechanic.tariff(state, merrow, concord), 0.0, "the tariff inside a union")
	_close(TradeMechanic.tariff(state, merrow, state.countries.vesh), 0.25, "the union's outer tariff")
	DiplomacyMechanic.sign_pact(state, "sole_buyer", "merrow", "vesh", "grain")
	_check(TradeMechanic.sole_buyers(state, "vesh") == {"grain": "merrow"}, "the sole buyer is not known")
	DiplomacyMechanic.sign_pact(state, "joint_embargo", "merrow", "concord", "", "vesh")
	_check(not TradeMechanic.may_trade(state, concord, state.countries.vesh), "the embargo is not kept")
	TradeMechanic.run(state)


func test_the_weaker_side_loses_the_battle() -> void:
	var state := _whole_world()
	_war(state)
	var ours: Array[ArmyUnit] = [_company(state), _company(state), _company(state)]
	for unit in ours:
		unit.pop.province = "zoutmonde"
	for pop: Pop in state.provinces.zoutmonde.pops:
		if pop.pop_class == "farmers" and pop.owner == 0:
			state.provinces.zoutmonde.control = 1.0
			if Commands.raise_unit(state, "verhaven", pop.id) == "":
				break
	var theirs := state.units_of("verhaven")[0]
	theirs.mustering = 0
	for i in 60:
		BattleMechanic.run_day(state)
		if theirs.retreating or not state.units.has(theirs.id):
			break
	_check(theirs.retreating or not state.units.has(theirs.id), "one company held against three")
	_check(ours.all(func(unit: ArmyUnit) -> bool: return not unit.retreating), "the stronger side fell back")


func _besieged_fort(state: GameState, outside: int) -> Array[ArmyUnit]:
	## A company of Merrow in a fort at Port Merrow, and companies of Verhaven around it. The garrison comes first.
	_war(state)
	state.provinces.port_merrow.defences = FortMechanic.fort_level(state)
	state.provinces.port_merrow.granary = 0   ## Its grain would keep the garrison longer.
	var units: Array[ArmyUnit] = [_company(state)]
	units[0].pop.province = "port_merrow"
	_check(Commands.set_garrison(state, "merrow", units[0].id, true) == "", "the fort cannot be manned")
	for i in outside:
		var unit := _company(state)
		unit.country = "verhaven"
		unit.pop.province = "port_merrow"
		units.append(unit)
	return units


func test_a_fort_holds_until_its_food_runs_out() -> void:
	var state := _whole_world()
	var units := _besieged_fort(state, 2)
	var home: Province = state.provinces.port_merrow
	for i in 170:
		BattleMechanic.run_day(state)
	_check(home.siege_by == "verhaven" and home.siege == 0.0 and home.occupier == "", "the province fell with its fort intact")
	_check(Commands.move_unit(state, "merrow", units[0].id, "aldermoor") != "", "the garrison walked out through the enemy")
	for i in 15:
		BattleMechanic.run_day(state)
	_check(not state.units.has(units[0].id), "the garrison held without food")
	for i in 60:
		BattleMechanic.run_day(state)
	_check(home.occupier == "verhaven", "an empty fort still kept them out")


func test_few_men_cannot_surround_a_fort() -> void:
	var state := _whole_world()
	_besieged_fort(state, 1)
	for i in 60:
		BattleMechanic.run_day(state)
	_check(state.provinces.port_merrow.siege_by == "" and state.provinces.port_merrow.fort_food == 1.0, "as many men outside as inside surrounded it")


func test_storming_a_fort_takes_many_men() -> void:
	for outside: int in [2, 8]:
		var state := _whole_world()
		var units := _besieged_fort(state, outside)
		BattleMechanic.run_day(state)
		_check(Commands.storm_fort(state, "verhaven", "port_merrow") == "", "the fort cannot be stormed")
		for i in 40:
			BattleMechanic.run_day(state)
		_check(state.units.has(units[0].id) == (outside == 2), "%d companies against one behind walls" % outside)
		_check(state.provinces.port_merrow.storm_by == "" and state.battles.is_empty(), "the storm never ended")
		_check(not units[1].retreating, "the besiegers left the province")


func test_relief_ends_a_siege() -> void:
	var state := _whole_world()
	var units := _besieged_fort(state, 2)
	for i in 30:
		BattleMechanic.run_day(state)
	for i in 5:
		_company(state).pop.province = "port_merrow"
	for i in 60:
		BattleMechanic.run_day(state)
	_check(state.provinces.port_merrow.siege_by == "" and units[0].garrison, "the siege went on")
	_check(units[1].retreating or not state.units.has(units[1].id), "the besiegers stood their ground")


func test_defences_are_built_in_steps() -> void:
	var state := _whole_world()
	var home: Province = state.provinces.port_merrow
	var before := BattleMechanic.days_to_take(state, home)
	_check(Commands.build_defences(state, "merrow", "port_merrow") == "", "no stockade can be built")
	home.public_work.labour = 0.0
	PublicWorksMechanic._finish(state, state.countries.merrow, home)
	_check(home.defences == 1 and BattleMechanic.days_to_take(state, home) == before + 7.0, "a stockade does not help")


func test_allies_share_the_enemys_blows() -> void:
	## Three armies of one company fight as well as one army of three.
	var left: Array[float] = []
	for allied: bool in [false, true]:
		var state := _whole_world()
		_war(state)
		state.war_rules.land.luck = 0.0
		var war := WarMechanic.between(state, "merrow", "verhaven")
		var side := WarMechanic.side_of(war, "merrow")
		if allied:
			war[side].append_array(["concord", "karsholm"])
			war.tally.concord = 0.0
			war.tally.karsholm = 0.0
		var ours := 0.0
		var units: Array[ArmyUnit] = [_company(state), _company(state), _company(state)]
		for i in 3:
			units[i].pop.province = "otanotic"
			if allied:
				units[i].country = ["merrow", "concord", "karsholm"][i]
		for i in 2:
			var foe := _company(state)
			foe.country = "verhaven"
			foe.pop.province = "otanotic"
		for i in 5:
			BattleMechanic.run_day(state)
		for unit in units:
			ours += unit.pop.size
		left.append(ours)
	_close(left[1], left[0], "men left to three allies")


func test_a_patrol_blockades_and_sinks_troopships() -> void:
	var state := _whole_world()
	_war(state)
	var frigate := _company(state)
	frigate.type = "frigate"
	NavyMechanic.launch(state, frigate)
	frigate.tile = Seas.port(state, "nieuw_verhaven")
	NavyMechanic.run(state)
	_check(NavyMechanic.blockaded_share(state, "verhaven") > 0.0, "their harbour is open")
	_check(NavyMechanic.blockaded_share(state, "merrow") == 0.0, "our own harbour is shut")
	var transport := _company(state)
	transport.country = "verhaven"
	transport.at_sea = true
	transport.tile = frigate.tile
	transport.route = ["zoutmonde"] as Array[String]
	for i in 200:
		NavyMechanic.fight_one_day(state)
	_check(not state.units.has(transport.id), "a troopship slipped past for 200 days")


func _overseas(state: GameState, companies: int) -> Array[ArmyUnit]:
	## An army of Merrow on the beach of Suikerbaai, in a war with Verhaven.
	_war(state)
	state.countries.merrow.treasury = 100000.0
	DevTools.raise_units(state, state.countries.merrow, state.provinces.suikerbaai, "company", companies)
	NavyMechanic.run(state)
	return state.units_in("suikerbaai").filter(func(unit: ArmyUnit) -> bool: return unit.country == "merrow")


func test_a_beach_feeds_few_men_and_a_fleet_or_a_harbour_feeds_more() -> void:
	var state := _whole_world()
	var units := _overseas(state, 10)
	SupplyMechanic.run(state)
	_check(units[0].coast != "", "no lane was opened")
	var beach := units[0].line
	_check(beach > 0.0 and beach <= 0.21, "a beach fed %d%% of 1,000 men" % roundi(beach * 100.0))
	var frigate := _company(state)
	frigate.type = "frigate"
	NavyMechanic.launch(state, frigate)
	frigate.tile = Seas.port(state, "suikerbaai")
	NavyMechanic.run(state)
	SupplyMechanic.run(state)
	_close(units[0].line, 0.4, "with a frigate offshore", 0.02)
	state.provinces.suikerbaai.occupier = "merrow"
	SupplyMechanic.run(state)
	_check(units[0].line > 0.99, "a Wharf fed only %d%%" % roundi(units[0].line * 100.0))


func test_raiders_take_supplies_unless_escorts_stop_them() -> void:
	var state := _whole_world()
	_war(state)
	var tiles := Seas.voyage(state, "port_merrow", "suikerbaai")
	var raider := _company(state)
	raider.country = "verhaven"
	raider.type = "frigate"
	NavyMechanic.launch(state, raider)
	raider.tile = tiles[0]
	var alone := SeaLaneMechanic.raiders_on(state, "merrow", tiles, SeaLaneMechanic.patrols_of(state))
	_close(alone.raided, 0.15, "taken by one frigate", 0.01)
	_check(SeaLaneMechanic.raiders_on(state, "verhaven", tiles, SeaLaneMechanic.patrols_of(state)).raided == 0.0, "it robbed its own nation")
	var escort := _company(state)
	escort.type = "frigate"
	NavyMechanic.launch(state, escort)
	escort.tile = tiles[0]
	_check(SeaLaneMechanic.raiders_on(state, "merrow", tiles, SeaLaneMechanic.patrols_of(state)).raided < 0.01, "an escort did not help")


func test_hunger_breaks_an_army_up_and_lowers_morale() -> void:
	var state := _whole_world()
	var unit := _company(state)
	var home: Province = state.provinces[unit.province()]
	var before := home.population()
	unit.pop.food = 0.0
	unit.raised_in = ""   ## No recruits.
	ArmyMechanic.apply_losses(state)
	_check(unit.pop.size < 86.0 and unit.pop.size > 83.0, "%d of 100 men were left" % roundi(unit.pop.size))
	_close(home.population() - before, 10.0, "deserters at home", 0.2)
	for i in 60:
		BattleMechanic._rest(state, {})
	_close(unit.morale, 0.3, "morale without food")
	unit.pop.food = 1.0
	unit.gunpowder = 0.0
	var men := unit.pop.size
	ArmyMechanic.apply_losses(state)
	_check(unit.pop.size > men * 0.995, "men died for want of gunpowder")


func test_ships_in_port_are_safe_and_mothballed_ones_cost_little() -> void:
	var state := _whole_world()
	_war(state)
	var ours := _company(state)
	var home: Province = state.provinces[ours.province()]
	home.harbour = 2
	home.occupier = ""
	ours.type = "frigate"
	NavyMechanic.launch(state, ours)
	var enemy := _company(state)
	enemy.type = "frigate"
	enemy.country = "verhaven"
	enemy.at_sea = true
	enemy.tile = ours.tile
	_check(Commands.mothball(state, ours.country, ours.id) != "", "mothballed a ship on patrol")
	ours.patrol = false
	for i in 5:
		NavyMechanic.fight_one_day(state)
	_close(ours.hull, 1.0, "hull in port")
	ours.hull = 0.5
	NavyMechanic.sail_one_day(state, ours)
	_close(ours.hull, 0.5 + NavyMechanic.repairs_daily(state, home.id), "hull after a day of repairs")
	var crew := ours.pop.size
	var people := home.population()
	_check(Commands.mothball(state, ours.country, ours.id) == "", "could not mothball in port")
	_close(ours.pop.size, crew * 0.1, "the watch")
	_close(home.population(), people + crew * 0.9, "people of the port")
	ArmyMechanic.apply_losses(state)
	_check(state.units.has(ours.id), "the watch broke up")
	_check(Commands.sail(state, ours.country, ours.id, ours.tile) != "", "a mothballed ship sailed")
	state.countries[ours.country].treasury = 100000.0
	for good: String in state.market_at(home).stock:
		state.market_at(home).stock[good] = 100000.0
	state.add_pop(ours.pop.culture, ours.pop.genes, "farmers", home.id, 1000.0)
	_check(Commands.return_to_service(state, ours.country, ours.id) == "", "could not return to service")
	_close(ours.pop.size, 100.0, "the new crew")
	_check(ours.mustering == 24, "fitting out took %d days" % ours.mustering)
	for i in 24:
		ArmyMechanic.run_day(state)
	_check(not ours.laid_up and NavyMechanic.in_port(state, ours), "it is not back in port")
	_check(Commands.sail(state, ours.country, ours.id, ours.tile) == "", "it could not go on patrol")
	NavyMechanic.fight_one_day(state)
	_check(ours.hull < 1.0, "the enemy outside did not fight it")
	Commands.go_into_port(state, ours.country, ours.id)
	_check(Commands.mothball(state, ours.country, ours.id) == "", "could not mothball again")
	BattleMechanic._take(state, home, "verhaven")
	_check(not state.units.has(ours.id), "the enemy did not burn it")


func test_warships_need_their_tech() -> void:
	var state := _whole_world()
	var vesh: Country = state.countries.vesh
	vesh.treasury = 1000000.0
	var home: Province = state.provinces[vesh.capital]
	home.harbour = 3
	home.control = 1.0
	var market := state.market_at(home)
	for good: String in market.stock:
		market.stock[good] = 100000.0
	var pop := state.add_pop(vesh.first_people, state.cultures[vesh.first_people].genes, "farmers", home.id, 1000.0)
	_check(Commands.raise_unit(state, "vesh", pop.id, "frigate") != "", "Vesh built a frigate without the tech")
	_check(Commands.raise_unit(state, "vesh", pop.id, "war_boats") == "", "Vesh could not build war boats")
	var boats: ArmyUnit = state.units[pop.unit]
	boats.mustering = 0
	NavyMechanic.launch(state, boats)
	var far := ""
	for tile: String in state.sea_tiles:
		if tile != boats.tile and not state.sea_tiles[tile].neighbours.has(boats.tile):
			far = tile
	_check(Commands.sail(state, "vesh", boats.id, far) != "", "war boats left their home waters")
	vesh.techs = {"frigates": 0, "line_of_battle": 0}
	var crew := state.add_pop(vesh.first_people, state.cultures[vesh.first_people].genes, "farmers", home.id, 1000.0)
	_check(Commands.raise_unit(state, "vesh", crew.id, "ship_of_the_line") == "", "Vesh could not build a ship of the line")
	_close(crew.size, 300.0, "crew")
	_close(NavyMechanic.guns(state, state.units[crew.unit]), 3.0, "strength in frigates")


func test_foreign_shipwrights_bring_naval_thought() -> void:
	var state := _whole_world()
	var merrow: Country = state.countries.merrow
	var vesh: Country = state.countries.vesh
	_check(merrow.embraced.has("naval_thought") and merrow.techs.has("frigates"), "Merrow does not know the sea")
	_check(InstitutionMechanic.share(vesh, "naval_thought") == 0.0 and not vesh.techs.has("frigates"), "Vesh knows it already")
	vesh.treasury = 1000000.0
	vesh.contacts = ["merrow"] as Array[String]
	_check(Commands.hire_masters(state, "vesh", "frigates") == "", "no shipwrights came: " + ResearchMechanic.problem_with_masters(state, vesh, "frigates"))
	for month in 120:
		ResearchMechanic._learn_from_masters(state, vesh)
	InstitutionMechanic.count(state, vesh)
	_check(InstitutionMechanic.share(vesh, "naval_thought") > 0.05, "they did not spread it")
	_close(vesh.research.get("frigates", 0.0), 0.5, "share of the tech")
	_check(vesh.masters.is_empty() and Commands.hire_masters(state, "vesh", "frigates") != "", "they came twice")


# --- Ways of living ---

func _with_way(state: GameState, province: String, way: String, pop_class: String, pops: int) -> Array[Pop]:
	var result: Array[Pop] = []
	for i in pops:
		var pop := state.add_pop("tamrin", state.cultures.tamrin.genes, pop_class, province, 100.0)
		pop.way = way
		result.append(pop)
	return result


func test_a_common_purse_shares_income_and_refuses_weapons() -> void:
	var state := _new_game()
	var people := _with_way(state, "aldermoor", "common_purse", "farmers", 2)
	people[0].income = 3.0
	people[1].income = 1.0
	WaysMechanic.pool_purses(state)
	_close(people[0].income, 2.0, "the shared income")
	_check(Commands.raise_unit(state, state.player, people[0].id).contains("weapons"), "they took up weapons")
	_check(not WaysMechanic.may_enter(state, people[0], "merchants"), "one of them became a merchant")
	var place: Province = state.provinces.aldermoor
	for pop in place.pops:
		if pop.pop_class == "farmers":
			pop.way = "common_purse"
	var held: float = place.owners.farmers
	OwnersMechanic._trade(state, state.countries.merrow, place)
	_check(place.owners.farmers >= held, "village land was sold")


func test_ash_farmers_burn_woods_and_tire_the_soil() -> void:
	var state := _new_game()
	var place: Province = state.provinces.highfell
	_with_way(state, "highfell", "ash_farming", "farmers", 1)
	place.land.soil = 1.0
	var fields: float = place.land.fields
	var trees: float = place.land.trees
	WaysMechanic._burn(state, place)
	var burned: float = place.land.fields - fields
	_check(burned > 0.0, "nothing was burned")
	_close(place.land.trees, trees - burned, "woods after the fire")
	_close(place.owners.values().reduce(func(sum: float, share: float) -> float: return sum + share), 1.0, "shares of the land")
	WaysMechanic._burn(state, place)   ## One field is enough for so few.
	_close(place.land.fields, fields + burned, "fields after a second try")
	_check(WaysMechanic.soil(state, place) > 1.0, "fresh ash gave no more grain")
	state.calendar.year += 10
	_check(WaysMechanic.soil(state, place) < 1.0, "the soil never tired")
	state.calendar.year += 20
	WaysMechanic._regrow(state, place)
	_close(place.land.trees, trees, "woods in the end")


func test_whaling_needs_whalers() -> void:
	var state := _new_game()
	var place: Province = state.provinces.port_merrow
	_close(WorkMechanic.places(state, place, "whaling_station"), 200.0, "places for whalers")
	for pop in place.pops:
		pop.way = ""
	_close(WorkMechanic.places(state, place, "whaling_station"), 0.0, "places without whalers")
	_check(not Commands.can_build(state, place, "whaling_station"), "a station without whalers")


func test_whaling_stays_on_the_coast() -> void:
	var state := _new_game()
	var inland: Province = state.provinces.values().filter(func(place: Province) -> bool: return place.owner != "" and not Routes.is_coast(state, place.id))[0]
	_with_way(state, inland.id, "shore_whaling", "farmers", 30)
	_close(WaysMechanic.people_with(state, inland, "shore_whaling"), 0.0, "whalers inland")
	var carrying := func() -> float: return inland.pops.reduce(func(sum: float, pop: Pop) -> float: return sum + (pop.size if pop.way == "shore_whaling" else 0.0), 0.0)
	var before: float = carrying.call()
	for month in 120:
		WaysMechanic.run(state)
	_check(carrying.call() < before, "nobody inland forgot whaling")


func test_squatters_settle_and_sway_a_claim() -> void:
	var state := _whole_world()
	var home: Province = state.provinces.wendlow
	var place: Province = state.provinces.kinoke
	for pop in home.pops.duplicate():
		if pop.culture == "wendlower":
			SettlingMechanic.go(state, state.countries.merrow, pop, home, place)
	_check(SettlingMechanic.settlers_from(place, "merrow") > 100.0, "nobody was counted as a settler")
	var reasons := ClaimMechanic.welcome_reasons(state, state.countries.merrow, place, "treaty", "settlers")
	_check(reasons.has("They came without asking") and reasons.has("Families from your nation already live there"), "reasons %s" % reasons)


func test_every_people_has_a_way_that_helps_only_its_own_work() -> void:
	var state := _new_game()
	for culture: String in state.cultures:
		_check(state.cultures[culture].has("way"), "%s has no way" % culture)
	var miner := _with_way(state, "highfell", "sworn_crews", "labourers", 1)[0]
	miner.job = "iron_mine"
	_close(WaysMechanic.work(state, miner), 1.1, "work in a mine")
	miner.job = "forest"
	_close(WaysMechanic.work(state, miner), 1.0, "work in the woods")
	var flat: Province = state.provinces.values().filter(func(place: Province) -> bool: return place.ground == "grassland")[0]
	var farmer := _with_way(state, flat.id, "terrace_farming", "farmers", 1)[0]
	farmer.job = "grain_farm"
	_close(WaysMechanic.work(state, farmer), 1.0, "terraces on the plain")


func test_ways_are_learned_from_neighbours() -> void:
	var state := _new_game()
	var place: Province = state.provinces.aldermoor
	_with_way(state, "aldermoor", "ash_farming", "farmers", 30)
	var before := WaysMechanic.people_with(state, place, "ash_farming")
	for month in 240:
		WaysMechanic._pass_on(state, place, WaysMechanic.shares_in(state, place))
	_check(WaysMechanic.people_with(state, place, "ash_farming") > before, "nobody learned")


# --- Events, decisions and the standing of peoples ---

func _with_event(state: GameState, country: String, id: String, who: Dictionary, culture: String, province: String) -> Country:
	var owner: Country = state.countries[country]
	owner.event = EventMechanic._scope(state, owner, id, who, culture, province)
	return owner


func _joining(state: GameState, province: String, culture: String, count: int) -> void:
	## Many newcomers of one people, all farmers.
	for i in count:
		state.add_pop(culture, state.cultures[culture].genes, "farmers", province, 100.0)


func test_every_answer_can_be_described_and_given() -> void:
	var probe := _whole_world()
	for id: String in probe.events.events:
		var event: Dictionary = probe.events.events[id]
		if event.has("at_once"):   ## News with nothing to choose.
			continue
		for choice: String in event.answers:
			var state := _whole_world()
			state.countries.merrow.treasury = 100000.0
			_joining(state, "port_merrow", "arrazti", 25)
			state.countries.merrow.assembly = AssemblyMechanic.new_assembly(state)
			StandingMechanic.set_exception(state, state.countries.merrow, "arrazti", "tolerated")
			var who := {"way": event.about.way} if event.about.has("way") else {"culture": "arrazti"}
			if id == "river_low":   ## It is about works on one river.
				for kind: String in ["banks", "boats", "mills"]:
					WaterMechanic._finish(state, state.countries.merrow, {"kind": kind, "river": "port_merrow", "area": "" if kind == "boats" else state.provinces.port_merrow.area,
						"provinces": ["port_merrow"], "water": 1, "price": 3000.0, "payer": "state", "by": "merrow", "begun": 0, "neglect": 0, "works": true, "drained": {}})
				state.low_rivers.port_merrow = {}
			var country := _with_event(state, "merrow", id, who, "arrazti" if who.has("culture") else "wendlower", "port_merrow")
			if id == "union_offered":
				DiplomacyMechanic.sign_pact(state, "alliance", "merrow", "concord")
				for pact in DiplomacyMechanic.pacts_between(state, "merrow", "concord"):
					pact.since = -100000
			if id in ["nation_splits", "union_offered"]:   ## The rule that sets it off names the other nation.
				country.event.merge({"nation": "concord", "left": 30})
			if id == "river_low":
				country.event.merge({"river": "port_merrow", "river_name": state.rivers.port_merrow.name})
			var said := EventMechanic.text(state, country) + EventMechanic.label(state, country, country.event, choice) + "".join(EventMechanic.effect_lines(state, country, country.event, choice))
			_check(not "{" in said and not EventMechanic.effect_lines(state, country, country.event, choice).is_empty(), "%s %s says %s" % [id, choice, said])
			var key := EventMechanic.key_of(country.event)
			var problem := Commands.answer_event(state, "merrow", choice)
			_check(problem == "" and country.event.is_empty(), "%s %s: %s" % [id, choice, problem])
			_check(country.first_people == "arrazti" or country.answers.get(key, {}).get("answer", "") == choice, "%s %s was not kept" % [id, choice])


func test_standing_follows_kinship_to_the_primary_people() -> void:
	var state := _whole_world()
	_check(StandingMechanic.of(state, "merrow", "tamrin") == "primary", "the first people")
	_check(StandingMechanic.of(state, "merrow", "ostren") == "accepted", "kin")
	_check(StandingMechanic.of(state, "merrow", "arrazti") == "disfavoured", "strangers")
	var pop: Pop = state.provinces.port_merrow.pops.filter(func(other: Pop) -> bool: return other.culture == "arrazti")[0]
	_check(UnrestMechanic.causes(state, PoliticsMechanic.context(state, "merrow"), pop).has("Standing: Disfavoured"), "no grievance")
	_close(StandingMechanic.tax_share(state, state.countries.merrow, pop) * state.countries.merrow.tax_on(pop.pop_class), state.countries.merrow.tax_on(pop.pop_class) + 0.03, "their tax")
	Commands.set_peoples_law(state, "merrow", "equal")
	_check(StandingMechanic.of(state, "merrow", "arrazti") == "accepted" and state.countries.merrow.raised >= 0, "equal standing")
	Commands.set_peoples_law(state, "merrow", "one_people")
	_check(not MigrationMechanic.may_settle(state, state.countries.merrow, "arrazti", {"arrazti": true}), "outlaws came in")


func test_a_refused_majority_wakes_a_little_each_month() -> void:
	var state := _whole_world()
	var country: Country = state.countries.new_armance
	country.last_events["asks_for_charter veshari"] = PoliticsMechanic.months(state)
	country.next_event = 1
	EventMechanic._ready(state, country)
	_check(not country.holding.has("majority_asks veshari"), "villagers asked for the state")
	for province in country.provinces:
		for pop in province.pops:
			pop.consciousness = maxf(pop.consciousness, 5.5)
	EventMechanic._ready(state, country)
	_check(country.holding.has("majority_asks veshari"), "their share is not noticed: %s" % country.holding)
	country.holding["majority_asks veshari"] -= 61
	for i in 400:
		if country.event.is_empty():
			EventMechanic._next(state, country)
	_check(country.event.get("id", "") == "majority_asks", "nobody asked: %s" % country.event)
	EventMechanic.answer(state, country, "refuse")
	_close(EffectMechanic.active(state, country, "consciousness")[0].effect.monthly, 0.01, "the monthly gain")
	var pop: Pop = country.provinces[0].pops.filter(func(other: Pop) -> bool: return other.culture == "veshari" and other.owner == 0)[0]
	UnrestMechanic.run_country(state, "new_armance")
	var with_it := pop.consciousness
	state.calendar.year += 10
	var waking := EffectMechanic.consciousness(state, {"country": country}, pop)
	_close(waking.level, 1.2, "after ten years")
	_check(with_it > 0.0, "no consciousness")
	StandingMechanic.make_primary(state, country, "veshari", "accepted")
	_check(country.first_people == "veshari" and EffectMechanic.active(state, country, "consciousness").is_empty(), "the refusal outlived its cause")
	_check(StandingMechanic.of(state, "new_armance", "armancel") == "accepted", "the old people")


func test_charters_bind_both_sides() -> void:
	var state := _whole_world()
	_joining(state, "port_merrow", "arrazti", 25)
	var country: Country = state.countries.merrow
	_check(Commands.grant_charter(state, "merrow", "arrazti", "port_merrow", ["half_tax"], "payment") != "", "the disfavoured hold no charter")
	StandingMechanic.set_exception(state, country, "arrazti", "tolerated")
	_check(Commands.grant_charter(state, "merrow", "arrazti", "port_merrow", ["half_tax"], "") != "", "a charter without a duty")
	_check(Commands.grant_charter(state, "merrow", "arrazti", "port_merrow", ["protected_land", "half_tax"], "payment") == "", "a fair charter")
	var pop: Pop = state.provinces.port_merrow.pops.filter(func(other: Pop) -> bool: return other.culture == "arrazti")[0]
	_close(CharterMechanic.tax_share(state, country, pop), 0.5, "taxes under the charter")
	_check(EffectMechanic.ships(state, country, "arrazti") > 1.0, "no more ships")
	var barred := CharterMechanic.bars(state, state.provinces.port_merrow)
	_close(CharterMechanic.open_to(state, barred, "tamrin", {"fields": 500.0, "fishery": 300.0}).fishery, 0.0, "protected places for others")
	_close(CharterMechanic.open_to(state, barred, "arrazti", {"fields": 500.0, "fishery": 300.0}).fishery, 300.0, "their own places")
	var land := CharterMechanic.land_of(state, "merrow", state.provinces.port_merrow.area)
	_check(land.size() > 1 and land.all(func(place: Province) -> bool: return not CharterMechanic.bars(state, place).is_empty()), "the charter does not cover its area")
	var rest: Province = land.filter(func(place: Province) -> bool: return place.id != "port_merrow")[0]
	_joining(state, rest.id, "arrazti", 25)
	state.provinces.port_merrow.owner = "concord"
	CharterMechanic.check(state, country)
	_check(country.charters.has("arrazti") and country.charters.arrazti.province == rest.id, "the charter ended with one province")
	state.provinces.port_merrow.owner = "merrow"
	var few: Dictionary = StandingMechanic.shares(state, country).arrazti.duplicate()
	few.people = 400.0
	few.majority = "port_merrow"
	_check(not StandingMechanic.can_be_named(state, few, "arrazti"), "400 people were named")
	var before := EffectMechanic.people(state, country, {"who": {"culture": "arrazti"}})
	Commands.break_charter(state, "merrow", "arrazti")
	_check(EffectMechanic.people(state, country, {"who": {"culture": "arrazti"}}) < before * 0.75, "nobody left")
	_check(EffectMechanic.ships(state, country, "arrazti") == 0.0, "ships still came")
	_check(UnrestMechanic.causes(state, PoliticsMechanic.context(state, "merrow"), pop).has("You broke their charter"), "forgotten")


func test_a_charter_can_give_a_people_a_new_home() -> void:
	var state := _whole_world()
	var country: Country = state.countries.merrow
	_joining(state, "port_merrow", "arrazti", 25)
	country.treasury = 50000.0
	StandingMechanic.set_exception(state, country, "arrazti", "tolerated")
	_check(Commands.grant_charter(state, "merrow", "arrazti", "port_merrow", ["no_service"], "soldiers") != "", "free from service and owing soldiers")
	var home := ""
	for place in country.provinces:
		if not CharterMechanic.lives_in(state, place, "arrazti") and ResettleMechanic.room(state, country, place, "arrazti") >= 1500.0:
			home = place.id
	_check(home != "", "no room anywhere")
	var problem := Commands.grant_charter(state, "merrow", "arrazti", home, ["protected_land", "half_tax"], "soldiers")
	_check(problem == "", problem)
	CharterMechanic.check(state, country)
	_check(country.charters.has("arrazti") and country.resettling.has("arrazti"), "no time to settle")
	for i in 24:
		ResettleMechanic.run(state)
		state.calendar.month = state.calendar.month % 12 + 1
	_check(state.provinces[home].people_by("culture").get("arrazti", 0.0) >= 200.0, "nobody went: %s" % ResettleMechanic.room(state, country, state.provinces[home], "arrazti"))
	var one := CharterMechanic.service(state, {"rights": ["half_tax"]})
	_check(CharterMechanic.service(state, {"rights": ["half_tax", "own_courts", "protected_land"]}) > one, "more rights, no more service")
	_check(Commands.declare_war(state, "merrow", "new_armance", "payment") == "" or not WarMechanic.wars_of(state, "merrow").is_empty(), "no war")
	CharterMechanic.run(state)
	_check(CharterMechanic.serving(state, country, "arrazti", "soldiers").size() == 1, "no company came")
	StandingMechanic.set_exception(state, country, "arrazti", "disfavoured")
	_check(country.broken_charters.has("arrazti"), "taking their standing away did not break the charter")


func test_people_moved_by_force_remember_it() -> void:
	var state := _whole_world()
	var country: Country = state.countries.merrow
	country.treasury = 50000.0
	var home := ""
	for place in country.provinces:
		if ResettleMechanic.stopped_by(state, country, "veshari", place.id) == "":
			home = place.id
	StandingMechanic.set_exception(state, country, "veshari", "tolerated")
	_check(Commands.send_people(state, "merrow", "veshari", home, 300, true) != "", "a tolerated people was moved by force")
	StandingMechanic.set_exception(state, country, "veshari", "disfavoured")
	var before: float = state.provinces[home].people_by("culture").get("veshari", 0.0)
	var problem := Commands.send_people(state, "merrow", "veshari", home, 300, true)
	_check(problem == "", problem)
	for i in 3:
		ResettleMechanic.run(state)
	_check(state.provinces[home].people_by("culture").get("veshari", 0.0) > before, "nobody was moved")
	var pop: Pop = state.provinces[home].pops.filter(func(other: Pop) -> bool: return other.culture == "veshari" and other.owner == 0)[0]
	_close(UnrestMechanic.causes(state, PoliticsMechanic.context(state, "merrow"), pop).get("Moved by force", 0.0), 3.0, "their anger")
	_check(ResettleMechanic.is_held(state, pop), "they walked home")


func test_a_decision_goes_to_the_assembly_where_there_is_one() -> void:
	var state := _whole_world()
	var country: Country = state.countries.new_armance
	var needs: Array = DecisionMechanic.listed(state, country).filter(func(scope: Dictionary) -> bool: return scope.id == "change_primary" and scope.culture == "veshari")
	_check(needs.size() == 1, "the decision is not listed")
	if AssemblyMechanic.exists(country) and country.assembly.is_empty():
		country.assembly = AssemblyMechanic.new_assembly(state)
	_check(Commands.take_decision(state, "new_armance", "change_primary", "veshari") == "", "it could not be taken")
	_check(country.assembly.yours.asks == "primary" if AssemblyMechanic.exists(country) else country.first_people == "veshari", "nothing came of it")
	_check(Commands.take_decision(state, "merrow", "change_primary", "ostren") != "", "a minority took the state")


func test_old_customs_hold_a_country_back_until_they_end() -> void:
	var state := _whole_world()
	var vesh: Country = state.countries.vesh
	_close(vesh.effect("fights"), 0.75, "lords' levies")
	_close(vesh.effect("institutions"), 0.1, "closed quays")
	_close(state.countries.merrow.effect("fights"), 1.0, "no custom")
	vesh.treasury = 100000.0
	var pleased: float = vesh.estates.gentry.satisfaction
	for scope in DecisionMechanic.listed(state, vesh):
		_check(not DecisionMechanic.effect_lines(state, vesh, scope).is_empty(), "%s says nothing" % scope.id)
	_check(Commands.take_decision(state, "vesh", "end_custom", "lords_levies") == "", "it could not be ended")
	_close(vesh.effect("fights"), 1.0, "after it ended")
	_check(vesh.customs == ["closed_quays", "common_fields"] and vesh.treasury < 100000.0 and vesh.estates.gentry.satisfaction < pleased, "it cost nothing")
	_check(Commands.take_decision(state, "vesh", "end_custom", "common_fields") != "", "two ended at once")
	vesh.custom_ended -= 120
	_check(Commands.take_decision(state, "vesh", "end_custom", "common_fields") == "", "it could not be ended ten years later")


func test_separate_cities_shorten_the_reach_of_the_state() -> void:
	var state := _whole_world()
	_close(ControlMechanic.loss(state, state.countries.sembol, 20.0), 0.6, "separate cities")
	_close(ControlMechanic.loss(state, state.countries.merrow, 20.0), 0.3, "one state")


func test_burning_can_be_kept_out_of_the_timber() -> void:
	var state := _new_game()
	var country := _with_event(state, "merrow", "smoke", {"way": "ash_farming"}, "tamrin", "wendlow")
	Commands.answer_event(state, "merrow", "divide")
	_check(EffectMechanic.may_burn(state, country, false) and not EffectMechanic.may_burn(state, country, true), "the wrong woods")
	country.answers.smoke.answer = "forbid"
	_check(not EffectMechanic.may_burn(state, country, false), "still burning")


func _settle_kinoke(state: GameState, law: String) -> Province:
	var place: Province = state.provinces.kinoke
	for pop: Pop in state.provinces.wendlow.pops.duplicate():
		if pop.culture in ["wendlower", "ostren"]:
			SettlingMechanic.go(state, state.countries.merrow, pop, state.provinces.wendlow, place)
	state.countries.merrow.border_law = law
	return place


func test_settlers_left_alone_write_their_own_laws() -> void:
	var state := _whole_world()
	var place := _settle_kinoke(state, "tolerated")
	SettlingMechanic._live_side_by_side(state, place)
	_check(place.left_alone.has("merrow") and SettlingMechanic.settlers_from(place, "merrow") > 0.0, "too soon")
	state.calendar.year += 11
	SettlingMechanic._live_side_by_side(state, place)
	_check(SettlingMechanic.settlers_from(place, "merrow") == 0.0, "they still count as ours")
	_check(SettlingMechanic.welcome(state, state.countries.merrow, place).size() == 1, "nothing changed for a claim")


func test_the_border_law_changes_at_any_time_and_shapes_claims() -> void:
	var state := _whole_world()
	var country: Country = state.countries.merrow
	var place := _settle_kinoke(state, "tolerated")
	_check(Commands.change_law(state, "merrow", "border", "protected") == "" and country.border_law == "protected", "the law did not change")
	_check(SettlingMechanic.welcome(state, country, place).has("You protect the settlers there"), "settlers do not help a claim")
	Commands.change_law(state, "merrow", "border", "forbidden")
	_close(SettlingMechanic.share_turned_back(state, country), state.settling_rules.forbidden.without_soldiers, "turned back without soldiers")
	for month in 120:
		SettlingMechanic.run_country(state, "merrow")
	_close(country.trust, state.laws.border.forbidden.trust, "trust in the end")


func test_quarrels_end_as_the_answer_says() -> void:
	for answer: String in ["protect", "home", "leave"]:
		var state := _whole_world()
		var place := _settle_kinoke(state, "tolerated")
		var settlers := SettlingMechanic.settlers_from(place, "merrow")
		var rules: Dictionary = state.settling_rules.answers[answer]
		_check(SettlingMechanic.answer_lines(state, state.countries.merrow, place, answer).size() >= 2, "no effects shown for %s" % answer)
		var before := float(state.countries.merrow.treasury)
		SettlingMechanic.settle_quarrel(state, state.countries.merrow, place, answer)
		_close(SettlingMechanic.settlers_from(place, "merrow"), settlers * (1.0 - rules.settlers_die) * (1.0 - rules.go_home), "settlers left after %s" % answer, 1.0)
		_close(before - state.countries.merrow.treasury, rules.price, "coins for %s" % answer)


func test_a_quarrel_over_the_border_asks_the_player() -> void:
	var state := _whole_world()
	var place := _settle_kinoke(state, "tolerated")
	var country: Country = state.countries.merrow
	place.quarrel = state.settling_rules.quarrel.fight_at
	country.last_quarrel = -1000
	country.next_event = 1
	for month in 60:
		if country.event.is_empty():
			EventMechanic._next(state, country)
	_check(country.event.get("id", "") == "border_quarrel" and country.event.province == "kinoke", "nobody asked: %s" % country.event)
	_check(EventMechanic.effect_lines(state, country, country.event, "protect").size() >= 3, "the card says too little")
	_check(Commands.answer_event(state, "merrow", "home") == "", "it could not be answered")
	_check(place.quarrel == 0.0 and country.answers.size() == 1, "the quarrel goes on")
	_check(SettlingMechanic.quarrel_place(state, country) == null, "it asks again at once")


func test_every_kind_of_settler_finds_new_land() -> void:
	var state := _whole_world()
	var home: Province = state.provinces.aldermoor
	var country: Country = state.countries.merrow
	state.add_pop("tamrin", state.cultures.tamrin.genes, "labourers", "aldermoor", 100.0)
	var son := _first_pop(state, "aldermoor", "gentry")
	son.size = 100.0
	son.savings = 10.0
	var total := state.total_population()
	SettlingMechanic._sons_look(state, country, home, son)
	_close(son.size, 75.0, "gentry who stayed")
	var trader := state.add_pop("tamrin", state.cultures.tamrin.genes, "merchants", "aldermoor", 100.0)
	for id in home.neighbours:
		state.provinces[id].pops.assign(state.provinces[id].pops.filter(func(pop: Pop) -> bool: return pop.pop_class != "merchants"))
	total = state.total_population()
	SettlingMechanic._traders_look(state, country, home, trader)
	_close(trader.size, 75.0, "merchants who stayed")
	_close(state.total_population(), total, "people after all moves")


# --- Records and the ledger ---

func test_records_count_births_deaths_and_moves() -> void:
	var state := _new_game()
	var simulation := Simulation.new(state)
	simulation.advance_months(1)
	var before := state.population_of("merrow")
	simulation.advance_months(12)
	var record: Dictionary = state.records.countries.merrow
	_check(record.recent.people.size() == 13, "wrong number of months")
	_check(record.yearly.people.size() == 1, "wrong number of years")
	_close(record.recent.people[-1], state.population_of("merrow"), "people written down", 0.5)
	var born := 0.0
	var died := 0.0
	for i in range(1, 13):
		born += record.recent.born[i]
		died += record.recent.died[i]
	_check(born > 0.0 and died > 0.0, "nobody was born or died")
	_check(absf(record.recent.people[0] - before) < 0.5, "the first month is wrong")
	var classes := 0.0
	for series: String in record.recent:
		_check(record.recent[series].size() == 13, "%s has the wrong length" % series)
		if series.begins_with("class/"):
			classes += record.recent[series][-1]
	_close(classes, record.recent.people[-1], "all classes together", 0.5)


func test_records_survive_saving() -> void:
	var state := _new_game()
	Simulation.new(state).advance_months(3)
	var loader := DataLoader.new()
	loader.only_country = "merrow"
	var other := loader.new_game()
	_check(SaveGame.unpack(bytes_to_var(var_to_bytes(SaveGame.pack(state))), other) == "", "could not load")
	_check(other.records == state.records, "the records changed")
	_check(other.provinces.port_merrow.pops[0].past == state.provinces.port_merrow.pops[0].past, "a pop lost its past")


func test_pops_keep_their_past_when_they_divide_and_join() -> void:
	var state := _new_game()
	var home: Province = state.provinces.port_merrow
	home.pops.clear()
	_people_of(state, home.id, "tamrin", "labourers", 2)
	var pop := home.pops[0]
	pop.past = PackedFloat32Array([80.0, 90.0])
	home.pops[1].past = PackedFloat32Array([50.0])
	var twin := Pop.new()
	pop.split_off(pop.size / 4.0, twin)
	_close(twin.past[1], 22.5, "the part that left", 0.01)
	_close(pop.past[0], 60.0, "the part that stayed", 0.01)
	pop.absorb(home.pops[1], home.pops[1].size)
	_close(pop.size_before(0), 117.5, "together", 0.01)
	_close(pop.size_before(1), 60.0, "together a month earlier", 0.01)


func test_spare_hands() -> void:
	var state := _new_game()
	var home: Province = state.provinces.port_merrow
	home.pops.clear()
	_people_of(state, home.id, "tamrin", "labourers", 4)
	home.pops[0].job = "salt_pan"
	var people := home.population()
	home.odd_jobs_share = 300.0 / people
	var hands := WorkMechanic.spare_hands(state, home)
	_close(hands.odd_jobs.labourers + hands.unemployed.labourers, people - home.pops[0].size, "without a job", 0.5)
	_check(hands.unemployed.labourers > 0.0, "casual work should not be enough for everyone")
	_check(hands.farmers.is_empty(), "there are no farmers")


func test_clergy_live_on_what_others_pay() -> void:
	var state := _new_game()
	var home: Province = state.provinces.port_merrow
	var merrow: Country = state.countries[home.owner]
	Simulation.new(state).advance_months(1)
	var posts := ClergyMechanic.posts(merrow)
	var held := 0.0
	for source: String in posts:
		held += posts[source]
	_check(held > 0.0, "someone should pay them")
	_check(held <= 300.0 * 1.05, "no more people in posts than there are")
	_check(Commands.set_spending(state, merrow.id, "learned", 10.0) == "", "the order should be accepted")
	Simulation.new(state).advance_months(4)
	_check(merrow.learning == "few" and merrow.spends.learned > 2.0, "spending should grow slowly")
	merrow.spends.learned = 10.0
	SpendingMechanic.run(state)
	_check(merrow.learning == "many", "the state should pay many")


func test_fewer_officials_cost_control_but_not_honesty() -> void:
	var state := _new_game()
	var merrow: Country = state.countries.merrow
	var before := SpendingMechanic.with_officials(state, merrow, 1.0)
	var after := SpendingMechanic.with_officials(state, merrow, 0.75)
	_check(after.cost < before.cost and after.control < before.control, "fewer officials should cost less and hold less")
	Commands.set_spending(state, merrow.id, "officials", 0.0)
	_close(merrow.spending.officials, 0.5, "the slider should stop at its least")
	Simulation.new(state).advance_months(1)
	_close(merrow.spends.officials, 0.95, "spending should move 5 points a month")
	_close(merrow.officials_paid, 1.0, "those who are left should be paid in full")


func test_clergy_lean_toward_who_pays_them() -> void:
	var state := _new_game()
	Simulation.new(state).advance_months(1)
	var armance := ClergyMechanic.heading_for(state, state.countries.new_armance)
	var verhaven := ClergyMechanic.heading_for(state, state.countries.verhaven)
	_check(armance < verhaven, "tithes and one faith should make them more clerical than colleges and trade")


# --- Kinds of units and their weapons ---

func _full_market(state: GameState) -> void:
	for good: String in ["weapons", "horses", "cannon", "uniforms", "gunpowder"]:
		for market: Market in state.markets.values():
			market.stock[good] = 10000.0


func test_a_unit_gets_a_new_pattern_over_six_months() -> void:
	var state := _new_game()
	var country := _player(state)
	var unit := _company(state)
	_check(unit.pattern == "pike", "new units should start with pikes")
	var before := BattleMechanic.strength(state, unit, state.provinces[unit.province()])
	country.techs.flintlock = 0
	_close(BattleMechanic.strength(state, unit, state.provinces[unit.province()]), before, "strength on the day the tech is learned")
	unit.pop.size = 100.0
	for i in 6:
		_full_market(state)
		SupplyMechanic.run(state)
	_check(unit.pattern == "flintlock" and unit.next_pattern == "", "the swap should be finished after six months")
	_close(BattleMechanic.strength(state, unit, state.provinces[unit.province()]) / before, 1.15, "gain in strength", 0.01)
	_check(country.patterns_since.has("flintlock"), "the year was not written down")
	country.techs.bayonet_drill = 0
	Commands.set_equipment(state, country.id, EquipmentMechanic.REPAIRS)
	_full_market(state)
	SupplyMechanic.run(state)
	_check(unit.next_pattern == "", "repairs only should stop new patterns")


func _learn(state: GameState, country: String, techs: Array) -> void:
	for tech: String in techs:
		state.countries[country].techs[tech] = 0
	state.countries[country].effects = EstateDeals.effects_of(state, state.countries[country])


func test_fort_techs_change_the_walls() -> void:
	var state := _whole_world()
	_war(state)
	var place: Province = state.provinces.port_merrow
	place.storm_by = "verhaven"
	var before := FortMechanic.walls(state, place)
	_learn(state, "merrow", ["star_forts"])
	_close(FortMechanic.walls(state, place) - before, 1.0, "star forts", 0.01)
	_learn(state, "merrow", ["concrete_forts"])
	_close(FortMechanic.walls(state, place) - before, 2.0, "concrete forts", 0.01)
	_full_market(state)
	var guns := _company(state, "port_merrow", "battery")
	guns.country = "verhaven"
	_close(FortMechanic.walls(state, place) - before, 1.5, "one battery outside", 0.01)
	_learn(state, "verhaven", ["siege_trenches"])
	_close(FortMechanic.walls(state, place) - before, 1.25, "siege trenches", 0.01)


func test_soldiers_techs_change_strength_supply_and_marching() -> void:
	var state := _new_game()
	_full_market(state)
	var foot := _company(state)
	var horse := _company(state, "port_merrow", "horse")
	var place: Province = state.provinces.port_merrow
	place.ground = "forest"
	var riders := BattleMechanic.man_strength(state, horse, place)
	var defends := BattleMechanic.strength(state, foot, place)
	foot.days_here = 30
	_learn(state, "merrow", ["revolver"])
	_close(BattleMechanic.man_strength(state, horse, place) / riders, 1.2, "revolver", 0.01)
	_learn(state, "merrow", ["skirmishers"])
	_close(BattleMechanic.strength(state, foot, place) / defends, 1.15, "skirmishers in the woods", 0.01)
	_learn(state, "merrow", ["field_trenches"])
	_close(BattleMechanic.strength(state, foot, place) / defends, 1.15 * 1.2, "trenches", 0.01)
	foot.days_here = 0
	_close(BattleMechanic.strength(state, foot, place) / defends, 1.15, "no trenches on the first day", 0.01)
	_learn(state, "merrow", ["machine_guns"])
	_close(BattleMechanic.strength(state, foot, place) / defends, 1.15 * 1.25, "machine guns", 0.01)
	_learn(state, "merrow", ["supply_magazines", "general_staff", "army_corps"])
	_close(state.rules.armies.supply_lost_per_province * state.countries.merrow.effect("supply_lost"), 0.1, "supplies lost for each province", 0.001)
	_close(ArmyMechanic.march_time(state, foot), 1.0 / 1.2, "time on the road", 0.01)


func test_nations_learn_only_what_they_can_use() -> void:
	var state := _whole_world()
	var merrow: Country = state.countries.merrow
	_check(ResearchMechanic.problem(state, merrow, "village_gunsmiths") != "", "Merrow raises no warriors")
	_check(ResearchMechanic.problem(state, state.countries.ikarra, "village_gunsmiths") == "", "Ikarra should be able to learn from its smiths")
	for province in merrow.provinces:
		province.defences = 0
	_check(not ResearchMechanic.is_useful(state, merrow, "star_forts"), "star forts without a fort")
	merrow.techs.rifle_musket = 0
	_check(not ResearchMechanic.is_useful(state, merrow, "percussion_musket"), "an older musket")
	_check(EquipmentMechanic.newest(state, merrow, "small_arms") == "rifle_musket", "the newest musket")


func test_horse_and_batteries_need_foot() -> void:
	var state := _new_game()
	_full_market(state)
	var guns := _company(state, "port_merrow", "battery")
	var place: Province = state.provinces.port_merrow
	_close(BattleMechanic.man_strength(state, guns, place), 0.5, "guns alone")
	var foot := _company(state)
	_close(BattleMechanic.man_strength(state, guns, place), 2.0, "guns with foot")
	_check(ArmyMechanic.holds_land(state, foot) and not ArmyMechanic.holds_land(state, guns), "only foot should hold land")
	_check(MarchingMechanic.march_days(state, guns, "port_merrow", place.neighbours[0]) > MarchingMechanic.march_days(state, foot, "port_merrow", place.neighbours[0]), "siege guns should be slow")
	var riders := _company(state, "port_merrow", "horse")
	place.ground = "grassland"
	_close(BattleMechanic.man_strength(state, riders, place), 1.5, "horse on grassland")
	place.ground = "forest"
	_close(BattleMechanic.man_strength(state, riders, place), 0.75, "horse in a forest")


func test_the_militia_comes_and_goes_with_one_order() -> void:
	var state := _new_game()
	var people := state.total_population()
	_check(Commands.call_militia(state, state.player, true) == "", "nobody came")
	var units := MilitiaMechanic.units(state, state.player)
	_check(units.size() > 1, "every province should send some")
	_close(state.total_population(), people, "people", 0.01)
	_check(Commands.move_unit(state, state.player, units[0].id, _player(state).provinces[1].id) != "", "the militia should stay at home")
	_check(Commands.call_militia(state, state.player, false) == "" and MilitiaMechanic.units(state, state.player).is_empty(), "they should go home")
	_close(state.total_population(), people, "people afterwards", 0.01)


func test_peoples_who_live_by_custom_raise_warriors() -> void:
	var state := _load("ikarra")
	var country: Country = state.countries.ikarra
	for pop: Pop in country.provinces[0].pops:
		if pop.pop_class == "farmers" and Commands.raise_unit(state, "ikarra", pop.id) == "":
			break
	var units := state.units_of("ikarra")
	_check(units.size() == 1 and units[0].type == "warriors" and units[0].pattern == "own_arms", "warriors should come in place of foot")


func test_units_fill_up_again_at_home() -> void:
	var state := _new_game()
	var unit := _company(state)
	var people := state.total_population()
	unit.pop.size = 80.0
	EquipmentMechanic.recruit(state)
	_close(unit.pop.size, 90.0, "men after a month", 0.01)
	_close(state.total_population(), people - 20.0, "people", 0.01)
	_check(unit.weapons < 1.0, "recruits should need weapons")


func test_riders_pursue_and_a_beaten_army_counts_in_the_war() -> void:
	var state := _whole_world()
	WarMechanic.begin(state, "vesh", "merrow", "payment", "")
	_full_market(state)
	for i in 3:
		_company(state)
	_company(state, "port_merrow", "horse")
	var place: Province = state.provinces.port_merrow
	var enemy: ArmyUnit = null
	state.countries.vesh.treasury = 10000.0
	for pop: Pop in state.countries.vesh.provinces[0].pops.duplicate():
		if enemy == null and pop.pop_class == "farmers" and Commands.raise_unit(state, "vesh", pop.id) == "":
			enemy = state.units[pop.unit]
	enemy.mustering = 0
	enemy.pop.province = place.id
	var war: Dictionary = WarMechanic.wars_of(state, "merrow")[0]
	var record := {}
	for day in 60:
		BattleMechanic.run_day(state)
		if state.battles.has(place.id):
			record = state.battles[place.id].vesh
		elif not record.is_empty():
			break
	_check(record.get("fled", false) and record.get("pursued", 0.0) > 0.0, "the riders should have pursued them")
	_check(war.tally.merrow > 14.0, "beating their whole army should count 15, was %.1f" % war.tally.merrow)


func test_armies_that_meet_on_the_road_fight() -> void:
	var state := _touching(_whole_world())
	WarMechanic.begin(state, "vesh", "merrow", "payment", "")
	var ours := _company(state)
	var theirs := _company(state, "port_merrow")
	theirs.country = "vesh"
	theirs.pop.province = "aldermoor"
	ours.route.assign(["aldermoor"])
	theirs.route.assign(["port_merrow"])
	var met := false
	for day in 60:
		ArmyMechanic.run_day(state)
		BattleMechanic.run_day(state)
		met = met or not state.battles.is_empty()
	_check(met, "they passed each other")


func test_guns_wear_down_the_walls_of_a_fort() -> void:
	var state := _new_game()
	_full_market(state)
	var place: Province = state.provinces.port_merrow
	place.storm_by = state.player
	_close(FortMechanic.walls(state, place), 3.0, "walls without guns")
	for i in 5:
		_company(state, "port_merrow", "battery")
		_close(FortMechanic.walls(state, place), maxf(1.5, 2.5 - 0.5 * i), "walls with %d batteries" % (i + 1))


# --- Reading, research and techs ---

func test_the_clergy_research_a_tech() -> void:
	var state := _new_game()
	var merrow: Country = state.countries.merrow
	Simulation.new(state).advance_months(1)
	_check(Commands.queue_tech(state, "merrow", "bayonet_drill") != "", "bayonets need the flintlock first")
	_check(Commands.queue_tech(state, "merrow", "flintlock") == "", "the flintlock should be open")
	_check(Commands.queue_tech(state, "merrow", "steam_pump") != "", "nothing uses the steam pump yet")
	var before := EquipmentMechanic.newest(state, merrow, "small_arms")
	ResearchMechanic.run_country(state, "merrow")
	_check(merrow.researched.points > 0.0 and merrow.research.flintlock > 0.0, "nobody worked on the flintlock")
	merrow.research.flintlock = 0.99999
	ResearchMechanic.run_country(state, "merrow")
	_check(merrow.techs.has("flintlock") and merrow.queue.is_empty(), "the flintlock was not learned")
	_check(before == "pike" and EquipmentMechanic.newest(state, merrow, "small_arms") == "flintlock", "the flintlock should open a new pattern")


func test_early_and_known_techs_change_the_cost() -> void:
	var state := DataLoader.new().new_game()
	var merrow: Country = state.countries.merrow
	state.calendar.year = 1690
	merrow.contacts.assign([])
	merrow.homeland = false
	var alone := ResearchMechanic.cost(state, merrow, "newspapers")
	state.countries.verhaven.techs.newspapers = 0
	merrow.contacts.assign(["verhaven"])
	_close(ResearchMechanic.cost(state, merrow, "newspapers") / alone, 0.9, "cost with one teacher")
	state.calendar.year = 1670
	merrow.contacts.assign([])
	_close(ResearchMechanic.cost(state, merrow, "newspapers") / alone, 2.0, "cost twenty years early")


func test_foreign_masters_teach_half() -> void:
	var state := _new_game()
	var merrow: Country = state.countries.merrow
	merrow.treasury = 100000.0
	merrow.homeland = true
	_check(Commands.hire_masters(state, "merrow", "fodder_crops") != "", "nobody could teach it in 1650")
	state.calendar.year = 1710
	_check(Commands.hire_masters(state, "merrow", "fodder_crops") == "", "masters should come")
	_check(Commands.hire_masters(state, "merrow", "flintlock") != "", "one group at a time")
	for month in 120:
		ResearchMechanic._learn_from_masters(state, merrow)
	_close(merrow.research.fodder_crops, 0.5, "what they taught", 0.001)
	_check(merrow.masters.is_empty(), "they should have gone home")


func test_reading_follows_the_clergy() -> void:
	var state := _new_game()
	var merrow: Country = state.countries.merrow
	_check(merrow.literacy > 0.25 and merrow.literacy < 0.4, "a quarter of ordinary people should read, and most of the rich")
	Simulation.new(state).advance_months(1)
	Commands.set_scholars(state, "merrow", "inquire")
	var idle: float = LiteracyMechanic.support(state, merrow)["Teachers the state pays"]
	Commands.set_scholars(state, "merrow", "teach")
	_close(idle, 0.0, "teaching by those who inquire")
	_check(LiteracyMechanic.support(state, merrow)["Teachers the state pays"] > 0.0, "teachers should support reading")
	for province in merrow.provinces:
		for pop in province.pops:
			_check(pop.literacy == 0.0 or not SlaveryMechanic.is_owned(state, pop), "nobody teaches the enslaved")


# --- Institutions and the law of rank ---

func test_an_institution_passes_on_and_is_embraced() -> void:
	var state := DataLoader.new().new_game()
	var country: Country = state.countries.merrow
	_check(country.embraced.has("print_culture") and not country.embraced.has("joint_stock"), "Merrow began with the wrong institutions")
	var before := InstitutionMechanic.share(country, "joint_stock")
	var view := {}
	for month in 24:
		InstitutionMechanic.look_around(state, view)
		InstitutionMechanic.run(state, view)
	_check(InstitutionMechanic.share(country, "joint_stock") > before, "joint-stock companies did not reach Merrow")
	country.treasury = 1000000.0
	_check(Commands.embrace(state, "merrow", "joint_stock") != "", "it was embraced before enough people lived with it")
	_check(Commands.change_law(state, "merrow", "rank", "wealth") != "" and PoliticsMechanic.problem_with_law(state, country, "rank", "wealth") != "", "wealth-based rank did not need the institution")
	country.lives_with.joint_stock = 0.5
	country.effects = EstateDeals.effects_of(state, country)
	var trade := country.effect("trade")
	InstitutionMechanic.rule(state, country)   ## As a computer-run nation does it.
	_check(country.embraced.has("joint_stock"), "a rich ruler did not embrace it")
	_close(1000000.0 - country.treasury, 0.4 * 0.5 * state.population_of("merrow"), "price", 0.1)
	_close(country.effect("trade") - trade, 0.1, "effect on trade")
	_check(PoliticsMechanic.problem_with_law(state, country, "rank", "wealth") == "", "wealth-based rank is still closed")


func test_an_institution_begins_where_a_nation_qualifies() -> void:
	var state := DataLoader.new().new_game()
	var view := {}
	InstitutionMechanic.look_around(state, view)
	var country: Country = state.countries.vesh
	state.calendar.year = 1721
	state.institution_rules.births.chance_yearly = 1.0
	_check(InstitutionMechanic.birthplace(state, view, country, "standing_armies") == "", "it could begin without soldiers")
	country.armed_since = PoliticsMechanic.months(state) - 120
	InstitutionMechanic._begin_new_ones(state, view)
	_check(state.held[state.provinces[country.capital].area].get("standing_armies", 0.0) == 1.0, "it did not begin in the capital")
	state.calendar.year = 1731
	InstitutionMechanic._begin_new_ones(state, view)
	_check(state.places_know.old_world.has("natural_philosophy"), "the Old World did not step in after ten years")


func test_the_law_of_rank_changes_class_and_movement() -> void:
	var state := _new_game()
	var country := _player(state)
	country.embraced.lapsing_rank = 0
	country.effects = EstateDeals.effects_of(state, country)
	var move := country.effect("move")
	var change := country.effect("change_class")
	Commands.set_rank_law(state, country.id, "lapsing")
	_close(country.effect("move") - move, 0.25, "movement between provinces")
	_close(country.effect("change_class") - change, 0.5, "change of class")   ## From a quarter below to a quarter above.
	Commands.set_rank_law(state, country.id, "renewed")
	_check(LawEffectMechanic.heirs_pay(country, state.laws.rank.renewed.heirs_pay) > 0.0, "heirs pay nothing")


func test_newcomers_bring_what_they_live_with() -> void:
	var state := DataLoader.new().new_game()
	var place: Province = state.provinces.veshkar
	state.held[place.area] = {}
	var all := 0.0
	for id: String in state.area_provinces[place.area]:
		all += state.provinces[id].population()
	InstitutionMechanic.bring(state, all * 0.1, place, {"print_culture": 1.0})
	_close(state.held[place.area].print_culture, 0.1, "share after settlers came")

func _leaving(state: GameState, ids: Array, kind := "national", culture := "tamrin") -> Dictionary:
	## Rebels who hold these provinces and want to leave: their party.
	for id: String in ids:
		var province: Province = state.provinces[id]
		for pop in province.pops:
			pop.militancy = 9.0
		var revolt := RevoltMechanic.begin(state, province, kind, {"asks": "leave", "to": "", "culture": culture})
		revolt.culture = culture
		RebellionMechanic.hold(state, province)
	return RebellionMechanic.party_of(state, state.provinces[ids[0]])


func test_a_region_breaks_away_and_the_player_picks_a_side() -> void:
	var state := _whole_world()
	var merrow: Country = state.countries.merrow
	var party := _leaving(state, ["aldermoor", "fairlow", "winterbrook"])
	merrow.treasury = 10000.0
	var plan := NationMechanic.plan(state, merrow, party)
	_check(not plan.is_empty() and plan.land.size() >= 2 and not state.provinces.port_merrow in plan.land, "the plan is %s" % plan)
	_check(RebellionMechanic.prize_text(state, merrow, party, "regional").contains("to found"), "the player is not told")
	var people := state.total_population()
	var coins := merrow.treasury
	RebellionMechanic.settle(state, merrow, party, "regional", true)
	var id: String = state.provinces.aldermoor.owner
	_check(id != "merrow" and id != "" and state.provinces.fairlow.owner == id, "nobody left")
	if not state.countries.has(id):
		return
	_close(state.total_population(), people, "all the people")
	_check(state.countries[id].treasury > 0.0 and merrow.treasury < coins, "the treasury was not shared")
	_check(WarMechanic.truce_months(state, "merrow", id) == 60, "there is no truce")
	_check(state.provinces.aldermoor.control > 0.5, "it does not govern itself")
	_check(merrow.event.get("id", "") == "nation_splits", "the player is not asked")
	_check(Commands.answer_event(state, "merrow", "follow") != "There is no such choice to make now." and state.player == id, "the player did not follow them")
	Simulation.new(state).advance_months(3)
	var again := DataLoader.new().new_game()
	_check(SaveGame.unpack(SaveGame.pack(state), again) == "" and again.player == id and again.countries[id].name == state.countries[id].name, "the save lost the new nation")


func test_too_few_people_found_no_nation() -> void:
	var state := _whole_world()
	var place: Province = state.provinces.winterlow
	var party := _leaving(state, [place.id], "national", place.largest_culture())
	state.nation_rules = state.nation_rules.duplicate(true)
	state.nation_rules.breakaway.least_people = 1000000
	RebellionMechanic.settle(state, state.countries.merrow, party, "local", true)
	_check(place.owner == "", "they belong to %s" % place.owner)


func test_forgotten_regions_want_to_leave() -> void:
	var state := _whole_world()
	var place: Province = state.provinces.winterlow
	place.control = 0.1
	place.neglected = 239
	_check(not NationMechanic.is_neglected(state, place), "forgotten too soon")
	NationMechanic.note_neglect(state, place)
	_check(NationMechanic.is_neglected(state, place), "never forgotten")
	for pop in place.pops:
		pop.militancy = 9.0
	var revolt := RevoltMechanic.begin(state, place, "hunger")
	_check(revolt.demand.asks == "leave" and RebellionMechanic.cause_of(revolt) == "leave", "they want %s" % revolt.demand)


func test_peoples_without_a_state_join_together() -> void:
	var state := _whole_world()
	var place: Province = state.provinces.winterlow
	_check(NationMechanic.grievances(state).is_empty(), "somebody lost land already")
	var formed := 0
	for people: String in ["tushevan", "kuhiran", "wennatok"]:
		place.lost_land = {"people": {people: true}, "since": PoliticsMechanic.months(state)}
		_check(NationMechanic.grievances(state).get(people, "") == "merrow", "the %s forgot who took their land" % people)
		var land := NationMechanic.confederates(state, people)
		if land.is_empty():
			continue
		formed += 1
		var areas := {}
		for province in land:
			areas[province.area] = true
			_check(province.owner == "", "%s has a state" % province.name)
		_check(areas.size() <= 6 and ClientMechanic.people_in(land) >= 3000.0, "%d areas" % areas.size())
		var id := NationMechanic.confederate(state, people, land, "merrow")
		_check(state.countries[id].provinces.size() == land.size() and state.countries[id].first_people == people, "%s is wrong" % id)
		print(state.countries[id].name, " ", land.size(), " ", roundi(ClientMechanic.people_in(land)))
	_check(formed > 0, "nobody joined together")
	Simulation.new(state).advance_months(12)
	place.lost_land.since = -130
	_check(NationMechanic.grievances(state).is_empty(), "they never forget")



# --- Rivers and great projects ---

func test_projects_share_a_river_until_it_is_full() -> void:
	var state := _load("concord")
	var country := _player_of(state, "concord")
	country.treasury = 100000.0
	var area: String = state.provinces.new_accord.area
	var before := WaterMechanic.crops(state, state.provinces.new_accord)
	for kind: String in ["banks", "boats"]:
		_check(Commands.start_water_work(state, "concord", kind, "new_accord", "" if kind == "boats" else area, "state") == "", "could not begin " + kind)
		_check(Commands.start_water_work(state, "concord", "mills", "new_accord", area, "state") != "", "began two projects at once")
		country.water_work.months = 1
		WaterMechanic.run(state)
	_check(WaterMechanic.used(state, "new_accord") == 2, "the projects did not use the water")
	_check(WaterMechanic.crops(state, state.provinces.new_accord) > before + 0.1, "watered fields give no more")
	_check(Travel.step_days(state, "brotherhope", "new_accord") < Travel.days_without_road(state, "brotherhope", "new_accord") / 2.0, "boats are no faster")
	_check(Commands.start_water_work(state, "concord", "mills", "new_accord", area, "state") != "", "a full river took another project")


func test_a_low_river_serves_the_chosen_use_first() -> void:
	var state := _load("concord")
	var country := _player_of(state, "concord")
	country.treasury = 100000.0
	for kind: String in ["banks", "boats"]:
		Commands.start_water_work(state, "concord", kind, "new_accord", "" if kind == "boats" else String(state.provinces.new_accord.area), "state")
		country.water_work.months = 1
		WaterMechanic.run(state)
	WaterMechanic.make_dry(state, state.areas[state.provinces.new_accord.area].region)
	state.low_rivers.new_accord = {}
	WaterMechanic._ask(state, "new_accord")
	_check(country.event.get("id", "") == "river_low", "nobody was asked")
	_check(WaterMechanic.harvest_lost(state, state.provinces.commonfield) > WaterMechanic.harvest_lost(state, state.provinces.new_accord), "water did not protect the harvest")
	_check(Commands.answer_event(state, "concord", "mills") != "", "mills that do not exist could get the water")
	Commands.answer_event(state, "concord", "boats")
	_check(state.provinces.new_accord.parched and not state.boat_ways.is_empty(), "the boats did not get the water")


func _player_of(state: GameState, id: String) -> Country:
	state.player = id
	return state.countries[id]


func test_allies_of_one_people_become_one_nation() -> void:
	var state := _whole_world()
	_check(NationMechanic.union_problem(state, "merrow", "concord").contains("10 years"), "strangers can unite")
	DiplomacyMechanic.sign_pact(state, "alliance", "merrow", "concord")
	for pact in DiplomacyMechanic.pacts_between(state, "merrow", "concord"):
		pact.since = -100000
	DiplomacyMechanic.remember(state, "concord", "merrow", "Gifts", 100.0)
	var land: int = state.countries.merrow.provinces.size() + state.countries.concord.provinces.size()
	var problem := Commands.propose_union(state, "merrow", "concord")
	_check(problem == "" and state.countries[state.player].provinces.size() == land, "no union: %s" % problem)


func test_a_nation_speaks_for_its_people() -> void:
	var state := _whole_world()
	var vesh: Country = state.countries.vesh
	NationMechanic._watch(state, vesh)
	_check(NationMechanic.share_won(state, vesh, "veshari") == 0.0, "it won some already")
	for province: Province in state.provinces.values():
		if province.owner != "vesh" and province.largest_culture() == "veshari":
			state.give_province(province, "vesh")
	var scopes := DecisionMechanic.listed(state, vesh).filter(func(scope: Dictionary) -> bool: return scope.id == "proclaim_nation")
	_check(scopes.size() == 1 and DecisionMechanic.problem_with(state, vesh, scopes[0]) == "", "it cannot be proclaimed")
	if not scopes.is_empty():
		_check(DecisionMechanic.effect_lines(state, vesh, scopes[0]).size() >= 3, "nothing to read")
		DecisionMechanic.take(state, vesh, scopes[0])
	var again := DataLoader.new().new_game()
	_check(SaveGame.unpack(SaveGame.pack(state), again) == "" and again.countries.vesh.name == "Nation of the Veshari", "the save lost its name")


func test_a_failing_state_falls_apart() -> void:
	var state := _whole_world()
	var merrow: Country = state.countries.merrow
	var people := state.total_population()
	merrow.officials_paid = 0.0
	merrow.unpaid_months = 23
	for province in merrow.provinces:
		province.control = 0.1
	NationMechanic._watch(state, merrow)
	_check(merrow.provinces.size() == 26 and merrow.unpaid_months == 24, "it fell with its capital")
	merrow.capital_lost = PoliticsMechanic.months(state)
	NationMechanic._watch(state, merrow)
	_check(merrow.provinces.size() < 26 and merrow.capital != "" and ClientMechanic.living_nations(state) > 17, "it holds together")
	_check(merrow.event.get("id", "") == "nation_splits", "the player is not asked")
	_close(state.total_population(), people, "all the people")
	print(state.countries.values().filter(func(c: Country) -> bool: return not c.founding.is_empty()).map(func(c: Country) -> String: return "%s %d" % [c.name, c.provinces.size()]))


func test_the_household_law_trades_births_for_work() -> void:
	var state := _new_game()
	var country := _player(state)
	var weaver: Pop = null
	for province in country.provinces:
		for pop in province.pops:
			_check(pop.paid_work == 0.0, "a father's household starts with paid work")
			if pop.culture == "tamrin" and pop.job != "" and pop.owner == 0 and state.jobs[pop.job].building != "land":
				weaver = pop
	var births := PopulationMechanic.birth_rate(state, weaver)
	var work := WorkMechanic.output_share(state, weaver)
	Commands.set_household_law(state, country.id, "family_trade")
	var anger := HouseholdMechanic.militancy(state, PoliticsMechanic.context(state, country.id), weaver)
	_check(anger.size() == 1, "nobody minds the new law")
	for month in 120:
		HouseholdMechanic.run_country(state, country.id)
	_close(weaver.paid_work, 0.1, "paid work after ten years")
	_close(PopulationMechanic.birth_rate(state, weaver) / births, 0.95, "births")
	_close(WorkMechanic.output_share(state, weaver) / work, 1.04, "work done")
	var causes := PopulationMechanic.birth_causes(state, weaver)
	_close(causes.values().reduce(func(sum: float, part: float) -> float: return sum + part, 0.0), PopulationMechanic.birth_rate(state, weaver) * 12.0, "the causes of births add up")
	country.household_since -= 12 * 30
	_check(HouseholdMechanic.militancy(state, PoliticsMechanic.context(state, country.id), weaver).is_empty(), "the anger never fades")


func test_women_lead_estates_for_a_reason() -> void:
	var state := _new_game()
	var country := _player(state)
	var voices := EstateMechanic.voices_of(state, PoliticsMechanic.context(state, country.id))
	var women := 0
	for i in 400:
		country.estates.gentry.leader = {}
		EstateMechanic._lead(state, country, "gentry", voices.gentry)
		var leader: Dictionary = country.estates.gentry.leader
		if leader.woman:
			women += 1
			_check(HouseholdMechanic.reason_text(state, leader) != "", "no reason for %s" % leader.name)
	_check(women > 4 and women < 50, "%d of 400 were women" % women)
	country.estates.gentry.leader.merge({"until": state.calendar.year, "reason": "gentry_regent", "woman": true}, true)
	EstateMechanic._lead(state, country, "gentry", {})
	_check(not country.estates.gentry.leader.woman and not country.estates.gentry.leader.has("until"), "the regent stays")


func test_the_player_hears_of_every_new_nation() -> void:
	var state := _whole_world()
	state.notices.clear()
	var vesh: Country = state.countries.vesh
	var land: Array[Province] = [state.provinces[vesh.capital]]
	var id := NationMechanic.break_away(state, vesh, NationMechanic._who(state, vesh, land))
	_check(state.notices.any(func(event: Dictionary) -> bool: return event.get("nation", "") == id and event.kind == "nation_abroad"), "no news of it")


# --- Mines, metals and fisheries ---

func test_mine_places_get_dearer_and_wait_for_shafts() -> void:
	var state := _whole_world()
	var mine: Province = state.provinces.arillayoc
	var nation: Country = state.countries[mine.owner]
	nation.treasury = 1000000.0
	var before := MineMechanic.price(state, nation, mine, "silver_mine")
	_check(Commands.build(state, nation.id, mine.id, "silver_mine") != "", "digging past the surface without shaft mining")
	nation.techs["shaft_mining"] = true
	_check(Commands.build(state, nation.id, mine.id, "silver_mine", 2) == "", "a bigger mine")
	_check(MineMechanic.price(state, nation, mine, "silver_mine") > before, "places did not get more expensive")
	_check(Commands.sink_shafts(state, nation.id, mine.id, "silver_mine") == "", "deep shafts")
	for i in 1900:
		BuildingMechanic.run_day(state)
	_close(MineMechanic.size(state, mine, "silver_mine"), 150.0, "size with deep shafts")
	_check(WorksOwnerMechanic.stakes(mine, "silver_mine").state > 0.8, "the state paid for the shafts but does not own them")


func test_royalty_follows_the_mining_law() -> void:
	var state := _new_game()
	Commands.set_mining_law(state, "merrow", "state")
	Simulation.new(state).advance_months(1)
	var sum := 0.0
	for place in _player(state).provinces:
		sum += place.royalty
	_check(sum > 0.0, "no royalty was paid")


func test_a_harbour_limits_fisheries() -> void:
	var state := _new_game()
	_player(state).treasury = 1000000.0
	var port: Province = state.provinces.port_merrow
	for i in 5:
		Commands.build(state, "merrow", "port_merrow", "fishery", 5)
	_close(MineMechanic.begun(port, "fishery"), FishingMechanic.harbour_room(state, port), "levels at the docks")


func test_vesh_makes_bronze_and_others_stone() -> void:
	var state := _whole_world()
	var open := func(id: String, job: String) -> bool: return WorkMechanic.is_open(state, state.countries[id], state.jobs[job])
	_check(open.call("vesh", "bronze_toolmaker") and not open.call("vesh", "toolmaker"), "tools in Vesh")
	_check(open.call("tolum", "stone_toolmaker") and not open.call("tolum", "bronze_toolmaker"), "tools in Tolume")
	_check(open.call("seora", "toolmaker") and not open.call("seora", "stone_toolmaker"), "tools in Seora")
	_check(EquipmentMechanic.first_pattern(state, state.countries.vesh, "company") == "bronze_arms", "arms of Vesh")


# --- Beer, wine and spirits ---

func test_people_drink_by_habit_and_price() -> void:
	var state := _new_game()
	var market := state.home_market(_player(state))
	DevTools.usual_prices(state, market)
	var usual := IntoxicantMechanic.habits(state, "tamrin", "farmers")
	var normal := IntoxicantMechanic.mix(state, market, usual, false)
	_check(normal.beer > normal.wine, "Tamrin farmers drink wine")
	_check(IntoxicantMechanic.habits(state, "tamrin", "gentry").wine > 0.4, "gentry do not drink wine")
	market.prices.beer *= 2.0
	_check(IntoxicantMechanic.mix(state, market, usual, false).tobacco > normal.tobacco, "dear beer does not make people smoke")
	market.prices.beer /= 2.0
	_check(IntoxicantMechanic.mix(state, market, usual, true).tobacco > 2.0 * normal.tobacco, "temperance does not make people smoke")


func test_the_drink_law() -> void:
	var state := _new_game()
	var country := _player(state)
	var home: Province = state.provinces[country.capital]
	var wine := {"wine": 1.0}
	_close(MarketMechanic.shop_cost(state, home, wine), MarketMechanic.cost_at(state, home, wine), "drink is taxed without a law")
	Commands.set_drink_law(state, country.id, "licensed")
	_close(MarketMechanic.shop_cost(state, home, wine), MarketMechanic.cost_at(state, home, wine) * (1.0 + 0.15 * home.control), "duty")
	MarketMechanic.shop(state)
	_check(country.budget.get("Duty on drink", 0.0) > 0.0, "the duty never reached the treasury")
	Commands.set_drink_law(state, country.id, "temperance")
	_check(not WorkMechanic.is_open(state, country, state.jobs.brewery), "breweries run under temperance")
	Commands.set_drink_law(state, country.id, "free")
	IntoxicantMechanic.stop_stills(state, country)
	_check(not WorkMechanic.is_open(state, country, state.jobs.grain_distillery), "the stills still run on grain")
	_check(WorkMechanic.is_open(state, country, state.jobs.distillery) and WorkMechanic.is_open(state, country, state.jobs.brewery), "too much was stopped")


# --- Strategic geography ---

func test_a_manned_fort_projects_zone_of_control_and_blocks_supply() -> void:
	var state := _whole_world()
	var a: Province = state.provinces.port_merrow
	var b: Province = state.provinces.aldermoor
	var c: Province = state.provinces.wendlow
	var d: Province = state.provinces.highfell
	var e: Province = state.provinces.saltreach
	for p in [a, b, c, d, e]:
		p.neighbours.clear()
		p.defences = 0
	a.neighbours.assign([b.id])
	b.neighbours.assign([a.id, c.id, e.id])
	c.neighbours.assign([b.id, d.id, e.id])
	d.neighbours.assign([c.id])
	e.neighbours.assign([b.id, c.id])
	state.give_province(a, "verhaven")
	for p in [b, c, d, e]:
		state.give_province(p, "merrow")
	WarMechanic.begin(state, "verhaven", "merrow", "payment", "")
	# Blockhouses (level 2) do not project ZoC.
	c.defences = 2
	_check(not FortMechanic.is_active_fort(state, c), "blockhouses projected ZoC")
	_check(FortMechanic.hostile_zoc(state, "verhaven").is_empty(), "hostile ZoC existed without a manned fort")
	# An empty fort (level 3) does not project ZoC.
	c.defences = FortMechanic.fort_level(state)
	_check(not FortMechanic.is_active_fort(state, c), "empty fort projected ZoC")
	# A manned fort projects ZoC over itself and adjacent friendly provinces.
	var gar := _company(state, c.id)
	gar.garrison = true
	_check(FortMechanic.is_active_fort(state, c), "manned fort was not active")
	var zoc := FortMechanic.hostile_zoc(state, "verhaven")
	_check(zoc.has(b.id) and zoc.has(c.id) and zoc.has(e.id), "manned fort ZoC missed neighbours")
	# Entering b from a allows marching to c (the fort) or back to a, but blocks bypassing to e.
	_check(FortMechanic.can_step(state, "verhaven", b.id, c.id, zoc, a.id), "cannot march onto covering fort")
	_check(FortMechanic.can_step(state, "verhaven", b.id, a.id, zoc, a.id), "cannot retreat to entered_from")
	_check(not FortMechanic.can_step(state, "verhaven", b.id, e.id, zoc, a.id), "bypassed enemy fort ZoC into e")
	# Overland supply lines cannot reach d behind the manned fort in c.
	state.ports.erase(d.id)
	var lines := SupplyMechanic.supply_lines(state, "verhaven")
	_check(lines.get(b.id, 0.0) > 0.0, "frontier province adjacent to home had no supply")
	_check(not lines.has(d.id), "overland supply passed through an active enemy fort")


func test_river_crossing_gives_full_penalty_regardless_of_roads() -> void:
	var state := _whole_world()
	var crossing_from := ""
	var crossing_to := ""
	var along_from := ""
	var along_to := ""
	for river_id: String in state.rivers:
		var info: Dictionary = state.rivers[river_id]
		if int(info.capacity) < int(state.war_rules.land.river_crossing_capacity):
			continue
		if not info.links.is_empty() and along_from == "":
			along_from = info.links[0][0]
			along_to = info.links[0][1]
		for pid: String in info.provinces:
			if not state.provinces.has(pid):
				continue
			for nb in state.provinces[pid].neighbours:
				if not BattleMechanic.river_crossing(state, nb, pid).is_empty():
					crossing_from = nb
					crossing_to = pid
					break
			if crossing_to != "":
				break
		if crossing_to != "" and along_from != "":
			break
	_check(crossing_to != "", "no major river crossing found on map")
	_check(BattleMechanic.river_crossing(state, along_from, along_to).is_empty(), "same-river valley link counted as crossing")
	# Even with a Highway (level 3), the river crossing keeps the full penalty.
	state.roads[Travel.road_key(crossing_from, crossing_to)] = {"from": crossing_from, "to": crossing_to, "level": 3}
	var cross := BattleMechanic.river_crossing(state, crossing_from, crossing_to)
	_close(float(cross.multiplier), float(state.war_rules.land.river_crossing), "river crossing multiplier with highway")
	var unit := _company(state, crossing_to)
	var prov: Province = state.provinces[crossing_to]
	prov.owner = "verhaven"
	prov.occupier = ""
	unit.crossed_river = false
	var normal_power := BattleMechanic.strength(state, unit, prov)
	unit.crossed_river = true
	var crossed_power := BattleMechanic.strength(state, unit, prov)
	_close(crossed_power, normal_power * float(state.war_rules.land.river_crossing), "attacker strength with river crossing")


func test_economic_geography_bonuses_for_rivers_ports_and_local_inputs() -> void:
	var state := _new_game()
	var port: Province = state.provinces.port_merrow
	# River waterpower bonus applies on river provinces for non-fishing works.
	_check(state.river_at.has(port.id), "port_merrow not on a river")
	_close(WaterMechanic.river_power_bonus(state, port, "cloth_works"), float(state.water_rules.river_power), "river waterpower on river")
	_close(WaterMechanic.river_power_bonus(state, port, "fishery"), 0.0, "river waterpower applied to fishery")
	# Same-province raw material bonus raises output when inputs are made on site.
	port.on_site = {}
	var base_out := MethodMechanic.output(state, port, "cloth_works")
	port.on_site = {"wool": 1.0}
	var local_out := MethodMechanic.output(state, port, "cloth_works")
	_close(local_out, base_out * (1.0 + float(state.market_rules.nearby.same_province_bonus)), "on-site raw material bonus")
	# River-mouth and developed harbour hub carrying bonus.
	_check(TradeWorksMechanic.is_river_mouth(state, port), "port_merrow not detected as river mouth")
	port.harbour = 2
	var expected_hub: float = float(state.market_rules.hub.river_mouth_carries) + float(state.market_rules.hub.harbour_carries)
	_close(TradeWorksMechanic.hub_carries(state, port), expected_hub, "river-mouth + docks hub carrying bonus")



func test_marines_need_their_tech_and_fight_best_where_they_land() -> void:
	var state := _new_game()
	_full_market(state)
	var merrow: Country = state.countries.merrow
	var place: Province = state.provinces.port_merrow
	place.harbour = maxi(place.harbour, 1)
	merrow.treasury = 100000.0
	merrow.techs.erase("marines")
	var pop := _first_pop(state, "port_merrow", "farmers")
	pop.size = 1000.0
	_check(Commands.raise_unit(state, "merrow", pop.id, "marines").contains("learn a tech"), "marines before their tech")
	_learn(state, "merrow", ["marines"])
	_close(state.war_rules.landing.morale * BattleMechanic.known(state, "merrow", "landing"), 0.66, "landing morale of foot")
	var problem := Commands.raise_unit(state, "merrow", pop.id, "marines")
	_check(problem == "", "marines with their tech: " + problem)
	for i in 6:
		_company(state)
	_check(WarRulerMechanic._next_kind(state, merrow) == "marines", "computer nations should want a second unit for six of foot")
	var unit := _company(state, "port_merrow", "marines")
	_close(MarchingMechanic.landing_morale(state, unit), 0.9, "landing morale of marines")
	unit.pattern = "flintlock"
	_close(BattleMechanic.man_strength(state, unit, place), 1.15, "marines at home")
	place.owner = "vesh"
	unit.landed_in = place.id
	unit.days_here = 0
	_close(BattleMechanic.man_strength(state, unit, place), 1.25 * 1.15, "marines on the beach")
	unit.days_here = 30
	_close(BattleMechanic.man_strength(state, unit, place), 1.15, "marines after 30 days")
