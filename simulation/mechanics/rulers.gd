class_name RulerMechanic
extends RefCounted
## Runs every country that has no player. A ruler looks at the same numbers the player can see
## and gives its orders through Commands. What each kind of ruler prefers is in data/rulers.json.


static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	if id == state.player or country.provinces.is_empty() or not state.rulers.has(country.ruler):
		return
	var rules: Dictionary = state.rules.rulers
	var turn := state.countries.keys().find(id) + 1   ## Countries take turns, so they do not all decide in the same month.
	var month := state.calendar.year * 12 + state.calendar.month + turn
	var ruler: Dictionary = state.rulers[country.ruler]
	if month % 12 == 0:
		if not SpendingMechanic.review(state, country, ruler):
			review_taxes(state, country, ruler)
		review_tariff(state, country, ruler)
		review_granary(state, country, ruler)
		review_subsidy(state, country)
	if month % 12 == 8:
		InstitutionMechanic.rule(state, country)
		ResearchMechanic.rule(state, country)
	if month % 12 == 6:
		review_borders(state, country, ruler)
		review_laws(state, country, ruler)
		review_slavery(state, country)
		review_slave_owners(state, country)
		DecisionMechanic.rule(state, country, ruler)
	if month % 12 == 4:
		WaterMechanic.rule(state, country, ruler)
	if month % 12 == 2:
		TradeWorksMechanic.rule(state, country, ruler)
		SteelMechanic.rule(state, country, ruler)
	if month % 12 == 7:
		DocksMechanic.rule(state, country, ruler)
	if month % 12 == 10:
		ClientMechanic.rule(state, country, ruler)
		FactorMechanic.rule(state, country)
	DebtMechanic.rule(state, country, ruler)
	MintMechanic.rule(state, country)
	WorksOwnerMechanic.rule(state, country)
	ClaimRulerMechanic.run(state, country, ruler, month % 12 == 3)
	DiplomacyRulerMechanic.run(state, country, month % 12 == 5)
	WarRulerMechanic.run(state, country, ruler, month % 12 == 9)
	AssemblyMechanic.rule(state, country, ruler)
	answer_unrest(state, country, ruler)
	if month % int(rules.build_every_months) == 0 and state.rng.randf() < rules.builds_chance:
		build(state, country, ruler)
	if month % int(rules.build_every_months) == 1:
		build_public_work(state, country, ruler)


# --- What a ruler looks at ---

static func monthly_costs(country: Country) -> float:
	## What the state spent last month, without one-off building and weapons.
	return maxf(usual_costs(country.budget), 1.0)


static func usual_costs(budget: Dictionary) -> float:
	var total := 0.0
	for line: String in budget:
		if budget[line] < 0.0 and not line in ["Building", "Weapons", "Public works", "Deals before a vote", "Paid to owners", "Paid to rebels", "Lost to rebels", "Shipping", "Claims", "Gifts", "War payments", "Subsidies", "Land bought and sold", "Works bought and sold", "Shipbuilding", "Clearing land", "Costly land works", "Institutions", "Foreign masters", "Court", "Clients", "Bringing settlers", "Settlers' passage", "Water works", "People bought", "Debt paid back"]:
			total -= budget[line]
	return total


static func months_saved(country: Country) -> float:
	return country.treasury / monthly_costs(country)


static func first_people_share(state: GameState, country: Country) -> float:
	## Share of the country that is, or is close kin to, its first people.
	var close := {}
	var kin := 0.0
	var people := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if not close.has(pop.culture):
				close[pop.culture] = CasteMechanic.is_first_or_kin(state, country.id, pop.culture)
			people += pop.size
			if close[pop.culture]:
				kin += pop.size
	return kin / max(people, 1.0)


# --- Decisions ---

static func review_slavery(state: GameState, country: Country) -> void:
	## Forbids slavery where the state is too weak to put down a revolt, and allows it again once it is not.
	## It leaves provinces alone where people are already held.
	if not SlaveryMechanic.is_allowed(state, country.id):
		return
	var rules: Dictionary = state.rules.rulers
	for province in country.provinces:
		var guarded := province.defences > 0 or RevoltMechanic.soldiers_in(state, province) > 0.0
		if province.no_slavery:
			if guarded or province.control >= rules.slavery_allowed_control:
				Commands.forbid_slavery_in(state, country.id, province.id, false)
		elif not guarded and province.id != country.capital and province.control < rules.slavery_banned_control and province.population() < rules.slavery_banned_people \
				and not province.pops.any(func(pop: Pop) -> bool: return pop.owner != 0):
			Commands.forbid_slavery_in(state, country.id, province.id, true)


static func review_slave_owners(state: GameState, country: Country) -> void:
	## A ruler who decides alone breaks gentry who have grown too strong by making the state the only owner, and pays them.
	if AssemblyMechanic.exists(country) or not SlaveryMechanic.may_own(state, country, "gentry"):
		return
	var rules: Dictionary = state.rules.rulers
	var price := SlaveryMechanic.compensation(state, country.id)
	if price > 0.0 and country.estates.gentry.power > rules.takes_slaves_above and country.treasury >= price * rules.takes_slaves_when_rich:
		if Commands.change_law(state, country.id, "slave_owners", "state", true) == "":
			state.log_abroad(country.id, "%s has made the state the only owner of enslaved people." % country.name)


static func review_taxes(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Raises taxes when savings are short and shrinking. Eases them when savings are ample.
	var saved := months_saved(country)
	var losing: bool = country.budget.get("Taxes", 0.0) < monthly_costs(country)
	if saved < 1.0 or (saved < ruler.saves and losing):   ## An empty treasury pays only part of its costs.
		_move_taxes(state, country, ruler, state.rules.rulers.tax_step)
	elif saved > ruler.saves * 3.0:
		_move_taxes(state, country, ruler, -state.rules.rulers.tax_step)


static func lowest_tax(state: GameState, country: Country, ruler: Dictionary) -> float:
	## A very rich ruler goes below its usual limit.
	return minf(ruler.lowest_tax, state.rules.rulers.rich_lowest_tax) if months_saved(country) > state.rules.rulers.rich_months else ruler.lowest_tax


static func highest_tax(state: GameState, country: Country, ruler: Dictionary) -> float:
	## A ruler with an empty treasury goes above its usual limit.
	return ruler.highest_tax + (state.rules.rulers.empty_treasury_tax if months_saved(country) < 1.0 else 0.0)


static func _move_taxes(state: GameState, country: Country, ruler: Dictionary, step: float) -> void:
	## Raises spare the estates that already do harm, and cuts go to those that do not help, as long as there is a choice.
	var rules: Dictionary = state.estate_rules.rules
	var movable := country.estates.keys().filter(func(id: String) -> bool: return country.tax_on(id) < highest_tax(state, country, ruler) - 0.001 if step > 0.0 else country.tax_on(id) > lowest_tax(state, country, ruler) + 0.001)
	var first := movable.filter(func(id: String) -> bool:
		var satisfaction: float = country.estates[id].satisfaction
		return satisfaction >= rules.harms_below if step > 0.0 else satisfaction < rules.helps_above)
	if step > 0.0 and AssemblyMechanic.problem_with_rise(state, country) != "":
		var rates := {}
		for id: String in first if not first.is_empty() else movable:
			rates[id] = snappedf(minf(country.tax_on(id) + step, highest_tax(state, country, ruler)), 0.01)
		var last: int = country.assembly.rests.get("rise", -100000)
		if country.assembly.yours.is_empty() and not rates.is_empty() and PoliticsMechanic.months(state) >= last + int(state.rules.rulers.rise_again_years) * 12:
			Commands.bring_issue(state, country.id, {"asks": "rise", "rates": rates})
		return
	var moved: Array[String] = []
	for id: String in first if not first.is_empty() else movable:
		if Commands.set_tax(state, country.id, id, clampf(country.tax_on(id) + step, lowest_tax(state, country, ruler), highest_tax(state, country, ruler))) == "":
			moved.append("%s %d%%" % [EstateMechanic.name_of(state, id), roundi(country.tax_on(id) * 100.0)])
	if not moved.is_empty():
		state.log_event(country.id, "Taxes were %s: %s." % ["raised" if step > 0.0 else "lowered", Chronicle.join_words(moved)])


static func review_tariff(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Taxes come first. A ruler that is still short of money raises tariffs too, and returns to its usual ones later.
	var levels: Array = state.rules.tariffs.keys()
	var now := levels.find(country.tariff)
	var usual := levels.find(country.usual_tariff)
	var saved := months_saved(country)
	var wanted := now
	if saved < 1.0 and (AssemblyMechanic.problem_with_rise(state, country) != "" or country.estates.keys().all(func(id: String) -> bool: return country.tax_on(id) > highest_tax(state, country, ruler) - 0.001)):
		wanted = mini(now + 1, levels.size() - 1)
	elif saved > ruler.saves and now != usual:
		wanted = now + signi(usual - now)
	if wanted != now and Commands.set_tariff(state, country.id, levels[wanted]) == "":
		state.log_event(country.id, "Tariffs were %s to %d%%." % ["raised" if wanted > now else "lowered", roundi(state.rules.tariffs[levels[wanted]] * 100.0)])


static func review_borders(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Rulers who guard against strangers let in fewer people while their own are outnumbered.
	if ruler.strangers != "guard" or country.first_people == "":
		return
	var laws: Array = state.laws.immigration.keys()   ## Strictest first.
	var usual := laws.find(country.usual_immigration_law)
	var wanted := laws.find(country.immigration_law)
	var share := first_people_share(state, country)
	if share < state.rules.rulers.minority_below:
		wanted = maxi(0, usual - 1)
	elif share > state.rules.rulers.secure_above:
		wanted = usual
	if laws[wanted] != country.immigration_law and _seek_law(state, country, "immigration", laws[wanted]):
		state.log_event(country.id, "The immigration law is now %s." % state.laws.immigration[laws[wanted]].name)


static func _seek_law(state: GameState, country: Country, kind: String, law: String) -> bool:
	## Changes a law where the ruler may. Elsewhere it brings the law to the next assembly. True if it changed now.
	if not AssemblyMechanic.exists(country):
		return Commands.change_law(state, country.id, kind, law) == ""
	if not country.assembly.is_empty() and country.assembly.yours.is_empty():
		Commands.bring_issue(state, country.id, {"asks": "law", "kind": kind, "law": law})
	return false


static func review_subsidy(state: GameState, country: Country) -> void:
	## Relief costs nothing in good years, so every ruler with some money offers it and leaves it there.
	if country.food_subsidy == "none" and months_saved(country) >= 3.0:
		Commands.set_food_subsidy(state, country.id, "relief")


static func _build_health(state: GameState, country: Country, spare: float) -> bool:
	## Town works in the largest town that lacks them, then quarantine stations in ports with docks, then hospitals for
	## those whom none reaches. True once work begins.
	for kind: String in ["town", "quarantine", "hospital"]:
		if kind == "hospital" and HealthMechanic.scholars(state, country) < state.market_rules.works.hospital[1].staff * state.rules.rulers.scholars_for_hospital:
			continue
		var best: Province = null
		var most := 0.0
		for province in country.provinces:
			var people := HealthMechanic.townspeople(province) if kind != "hospital" else _unserved(state, province)
			if people <= most or kind == "quarantine" and not HealthMechanic.is_port(state, province) or TradeWorksMechanic.problem(state, country, province, kind) != "":
				continue
			var project := PublicWorksMechanic.plan(state, province, kind)
			if PublicWorksMechanic.price(state, province, project) > spare * 0.5 or not _can_supply(state.market_at(province), project):
				continue
			most = people
			best = province
		if best != null:
			return Commands.build_trade_work(state, country.id, best.id, kind) == ""
	return false


static func _unserved(state: GameState, province: Province) -> float:
	## People whom a hospital here would be the first to reach.
	if not HealthMechanic.is_town(state, province):
		return 0.0
	var people := 0.0
	for place in HealthMechanic.served_from(state, province):
		people += place.population()
	return people


static func _build_granary(state: GameState, country: Country, spare: float, highest: int) -> bool:
	## In the area with the most people for the granary it has, up to a level. True once work begins.
	var best: Province = null
	var most := 0.0
	var seen := {}
	for province in country.provinces:
		if seen.has(province.area):
			continue
		seen[province.area] = true
		var place := StateWorksMechanic.in_area(state, country, province.area, "granary")
		if place == null:
			place = StateWorksMechanic.best_site(state, country, province.area)
		var people := StateWorksMechanic.people_in(state, country, province.area)
		if people < state.rules.rulers.granary_for_people or place.granary >= highest or not place.public_work.is_empty() or FoodMechanic.problem_with_granary(state, country, place) != "":
			continue
		var project := PublicWorksMechanic.plan(state, place, "granary")
		var weight := people / (1.0 + place.granary * 3.0)
		if weight <= most or PublicWorksMechanic.price(state, place, project) > spare or not _can_supply(state.market_at(place), project):
			continue
		most = weight
		best = place
	return best != null and Commands.build_granary(state, country.id, best.id) == ""


static func review_granary(state: GameState, country: Country, ruler: Dictionary) -> void:
	var open := false
	match ruler.granary:
		"always":
			open = months_saved(country) >= 1.0
		"when_rich":
			open = months_saved(country) >= ruler.saves
	if open != country.granary_open and Commands.set_granary(state, country.id, open) == "":
		state.log_event(country.id, "The state granaries %s." % ("now feed the hungry for nothing" if open else "now only sell their grain"))


static func review_laws(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Changes one law by one step, and then leaves the laws alone for years.
	var rules: Dictionary = state.rules.rulers
	if ruler.strangers == "ignore" or country.first_people == "" or state.calendar.year - country.law_changed < rules.law_every_years:
		return
	var share := first_people_share(state, country)
	if share < rules.minority_below:
		_move_law(state, country, 1 if ruler.strangers == "guard" else -1)
	elif share > rules.secure_above and ruler.strangers == "guard" and _is_stricter_than_usual(state, country):
		_move_law(state, country, -1)


static func _is_stricter_than_usual(state: GameState, country: Country) -> bool:
	var castes: Array = state.laws.castes.keys()
	return castes.find(country.caste_law) > castes.find(country.usual_caste_law) \
		or state.laws.marriage[country.marriage_law].mixing < state.laws.marriage[country.usual_marriage_law].mixing


static func _move_law(state: GameState, country: Country, stricter: int) -> void:
	## Marriage law tightens first and caste law second. They loosen in the opposite order.
	var marriage: Array = state.laws.marriage.keys()
	marriage.sort_custom(func(a: String, b: String) -> bool: return state.laws.marriage[a].mixing > state.laws.marriage[b].mixing)
	var castes: Array = state.laws.castes.keys()
	var next_marriage := marriage.find(country.marriage_law) + stricter
	var next_caste := castes.find(country.caste_law) + stricter
	var can_marriage := next_marriage >= 0 and next_marriage < marriage.size()
	var can_caste := next_caste >= 0 and next_caste < castes.size()
	var news := ""
	if can_marriage and (stricter > 0 or not can_caste):
		if _seek_law(state, country, "marriage", marriage[next_marriage]):
			news = "The marriage law is now %s." % state.laws.marriage[marriage[next_marriage]].name
	elif can_caste:
		if _seek_law(state, country, "castes", castes[next_caste]):
			news = "The law on mixed ancestry is now %s." % state.laws.castes[castes[next_caste]].name
	if news == "":
		return
	country.law_changed = state.calendar.year
	state.log_event(country.id, news)
	state.log_event(state.player, "News from %s. %s" % [country.name, news])


static func answer_unrest(state: GameState, country: Country, ruler: Dictionary) -> void:
	## A ruler that listens grants petitions more often and settles with rebels who seem to be winning.
	var rules: Dictionary = state.rules.rulers
	if not country.petition.is_empty() and state.rng.randf() < rules.answers_chance_monthly:
		var yes: bool = state.rng.randf() < ruler.listens
		if not yes or Commands.answer_petition(state, country.id, true) != "":
			Commands.answer_petition(state, country.id, false)
	for province in country.provinces:
		if state.revolts.has(province.id) and state.revolts[province.id].progress > 0.0 and state.revolts[province.id].demand.asks != "leave" and state.rng.randf() < ruler.listens * rules.terms_chance_monthly * (rules.terms_when_marching if state.revolts[province.id].target != "" else 1.0):
			Commands.offer_terms(state, country.id, province.id)


static func build(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Starts at most one project, where workers would gain the most from it.
	var rules: Dictionary = state.rules.rulers
	var projects := 0
	for province in country.provinces:
		projects += province.construction.size()
	var spare: float = country.treasury - monthly_costs(country) * ruler.saves - country.center_fund
	var wealth := clampf(months_saved(country) / (ruler.saves * 3.0), 1.0, 3.0)   ## Rich states build more at once.
	if projects >= maxf(1.0, state.population_of(country.id) / 10000.0 * rules.projects_per_10000_people) * wealth:
		return
	if StateFarmMechanic.rule(state, country, spare):
		return
	if ruler.works > 0.0 and MethodMechanic.rule(state, country, spare):
		return
	if MineMechanic.rule(state, country, spare):
		return
	var best_score := 0.0
	var best_job := ""
	var best_place: Province = null
	var earned := average_income(country)
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		var weight: float = ruler.get({"mine": "land"}.get(entry.building, entry.building), 0.0)
		if entry.building in ["none", "state", "shore"] or entry.has("shares") or weight <= 0.0 or entry.building != "mine" and BuildingMechanic.cost(state, job, country) > spare:
			continue
		for province in country.provinces:
			var market := state.market_at(province)
			if not Commands.can_build(state, province, job) or WorkMechanic.free_places(state, province, job) >= state.rules.pops.normal_size \
					or BuildingMechanic.cost(state, job, country, province) > spare:
				continue
			if entry.get("state_only", false) and market.demand[entry.makes] <= market.made[entry.makes]:   ## Gunsmiths make enough.
				continue
			var way := MethodMechanic.best_job(state, province, job, state.rules.pops.normal_size)
			if not market.has_inputs(state.jobs[way].uses, state.rules.pops.normal_size * MethodMechanic.first_pace(state, job)):
				continue
			var gain := PrudenceMechanic.gain(state, country, province, way, earned)
			if gain < 1.0 + rules.pays_better_by:
				continue
			if entry.building == "mine" and WorksOwnerMechanic.pays_back(state, country, province, job, way) > state.deposit_rules.rules.ruler_payback_months:
				continue
			var score: float = gain * weight * sqrt(province.population())
			if score > best_score:
				best_score = score
				best_job = job
				best_place = province
	if ruler.land > 0.0:
		var farm := FarmMechanic.best(state, country)
		if not farm.is_empty() and farm.cost <= spare and Commands.build_farm(state, country.id, farm.province, farm.job) == "":
			return
	if ruler.land > 0.0 and _clear_land(state, country, spare):
		return
	if best_place != null:
		Commands.build(state, country.id, best_place.id, best_job)


static func _clear_land(state: GameState, country: Country, spare: float) -> bool:
	## Pays for new land where farmers are waiting for it. The costly works come last.
	var best: Province = null
	var how := ""
	var most: float = state.rules.pops.normal_size
	for province in country.provinces:
		var idle: float = LandMechanic.farm_hands(state, province).idle
		if idle < most:
			continue
		for kind: String in ["clear"] + LandMechanic.COSTLY:
			if LandMechanic.problem_with_clearing(state, country, province, kind) == "" and LandMechanic.plan(state, province, kind).coins <= spare:
				most = idle
				best = province
				how = kind
				break
	return best != null and Commands.clear_land(state, country.id, best.id, how) == ""


static func build_public_work(state: GameState, country: Country, ruler: Dictionary) -> void:
	## The road or governor whose extra tax pays back its price soonest. Larger nations have more projects under way at a time.
	var rules: Dictionary = state.rules.rulers
	var under_way := 0
	var people := 0.0
	for province in country.provinces:
		people += province.population()
		if not province.public_work.is_empty() and not province.public_work.get("relay", false):   ## Relaying goes on beside other works.
			under_way += 1
	if under_way >= maxi(1, ceili(people / rules.public_work_for_people)):
		return
	var at_hand: float = country.treasury - monthly_costs(country) * state.food_rules.stores.state_keeps_months - country.center_fund
	if MintMechanic.rule_building(state, country, at_hand):
		return
	if _build_granary(state, country, at_hand, 1):   ## The first granary of an area does not wait until they have saved all they like.
		return
	var spare: float = country.treasury - monthly_costs(country) * ruler.saves - country.center_fund
	if spare <= 0.0 or _build_health(state, country, spare * 0.5):   ## What is cheap for them comes before roads.
		return
	var seat_days := {}
	var held := ControlMechanic.targets_of(state, country, "", "", seat_days)
	var now := tax_with(country, held)
	var best_years := INF
	var best_place := ""
	var best_to := ""
	var best_kind := ""
	var best_hold := 0.0      ## For rulers rich enough to seat a governor whatever it earns.
	var hold_place := ""
	for way in _possible_roads(state, country):
		var province: Province = state.provinces[way[0]]
		if not province.public_work.is_empty():
			continue
		var project := PublicWorksMechanic.plan(state, province, "road", way[1])
		var price := PublicWorksMechanic.price(state, province, project)
		if price > spare or not _can_supply(state.market_at(province), project):
			continue
		var key := Travel.road_key(way[0], way[1])
		var standing: Dictionary = state.roads.get(key, {})
		var new_speed: float = state.public_works.roads[project.level - 1].speed
		if state.boat_ways.has(key):
			new_speed = maxf(new_speed, state.water_rules.boats_speed)
		var new_step: float = Travel.days_without_road(state, way[0], way[1]) / new_speed
		var can_improve := false
		for days: Dictionary in seat_days.values():
			var du: float = days.get(way[0], INF)
			var dv: float = days.get(way[1], INF)
			if absf(du - dv) > new_step + 1e-6:
				can_improve = true
				break
		if not can_improve:
			continue
		state.roads[key] = {"from": way[0], "to": way[1], "level": project.level, "neglect": 0}
		Travel.road_changed(state, way[0], way[1])
		var better := tax_with(country, ControlMechanic.targets_of(state, country))
		if standing.is_empty():
			state.roads.erase(key)
		else:
			state.roads[key] = standing
		Travel.road_changed(state, way[0], way[1])
		var upkeep: float = state.public_works.roads[project.level - 1].upkeep
		if not standing.is_empty():
			upkeep -= state.public_works.roads[standing.level - 1].upkeep
		var years := _years_to_pay(price, better - now - upkeep)
		if years < best_years and years <= rules.road_pays_back_years:
			best_years = years
			best_place = province.id
			best_to = way[1]
			best_kind = "road"
	for province in country.provinces:
		if country.treasury < state.public_works.governor.fee or GovernorMechanic.problem_with_seat(state, country, province) != "":
			continue
		var project := PublicWorksMechanic.plan(state, province, "governor")
		var price := PublicWorksMechanic.price(state, province, project)
		if price > spare or not _can_supply(state.market_at(province), project):
			continue
		var control := ControlMechanic.targets_of(state, country, province.id, "", seat_days)
		var better := tax_with(country, control)
		if spare >= price * rules.governor_when_rich and held[province.id] < rules.loosely_held_below:
			var hold := _better_held(country, held, control)
			if hold > best_hold:
				best_hold = hold
				hold_place = province.id
		var years := _years_to_pay(price, better - now - state.public_works.governor.salary)
		if years < best_years and years <= rules.governor_pays_back_years:
			best_years = years
			best_place = province.id
			best_kind = "governor"
	for province in country.provinces:
		if PublicWorksMechanic.problem_with_harbour(state, province) != "":
			continue
		var project := PublicWorksMechanic.plan(state, province, "harbour")
		var price := PublicWorksMechanic.price(state, province, project)
		if price > spare or not _can_supply(state.market_at(province), project):
			continue
		var better := tax_with(country, PresenceMechanic.with_harbour(state, country, province))
		var upkeep: float = state.public_works.harbours[project.level].upkeep - state.public_works.harbours[province.harbour].upkeep
		var years := _years_to_pay(price, better - now - upkeep)
		if years < best_years and years <= rules.road_pays_back_years:
			best_years = years
			best_place = province.id
			best_kind = "harbour"
	if hold_place != "":
		best_kind = "governor"
		best_place = hold_place
	if best_kind == "road":
		Commands.build_road(state, country.id, best_place, best_to)
	elif best_kind == "harbour":
		Commands.build_harbour(state, country.id, best_place)
	elif best_kind == "governor":
		Commands.found_governor(state, country.id, best_place)
	else:
		TradeWorksMechanic.rule_building(state, country, spare)
		if country.provinces.all(func(place: Province) -> bool: return place.public_work.is_empty() or place.public_work.get("relay", false)):
			if not _build_health(state, country, spare) and not _build_granary(state, country, spare * 0.5, 3):
				StateWorksMechanic.rule(state, country, ruler, spare)


static func _possible_roads(state: GameState, country: Country) -> Array[PackedStringArray]:
	## Every [from, to] inside the country that could be built or improved. The end with more people builds.
	var ways: Array[PackedStringArray] = []
	for province in country.provinces:
		for id in province.neighbours:
			var other: Province = state.provinces[id]
			var builds := province.population() > other.population() or province.population() == other.population() and province.id < id
			if other.owner == country.id and builds and PublicWorksMechanic.problem_with_road(state, province, id) == "":
				ways.append(PackedStringArray([province.id, id]))
	return ways


static func tax_with(country: Country, control: Dictionary) -> float:
	## What a month's tax would be if every province had this much control.
	var total := 0.0
	for province in country.provinces:
		total += province.taxable * control[province.id]
	return total


static func _better_held(country: Country, before: Dictionary, after: Dictionary) -> float:
	## People, counted by how much more firmly they would be held.
	var people := 0.0
	for province in country.provinces:
		people += province.population() * (after[province.id] - before[province.id])
	return people


static func _years_to_pay(price: float, monthly_gain: float) -> float:
	return price / monthly_gain / 12.0 if monthly_gain > 0.0 else INF


static func _can_supply(market: Market, project: Dictionary) -> bool:
	## Whether the market there has, or makes in a year, everything the project needs.
	for good: String in project.goods:
		if market.stock[good] + market.made[good] * 12.0 < project.goods[good]:
			return false
	return true


static func average_income(country: Country) -> Dictionary:
	## Class -> usual income of one person.
	var money := {}
	var people := {}
	for province in country.provinces:
		for pop in province.pops:
			money[pop.pop_class] = money.get(pop.pop_class, 0.0) + pop.usual_income * pop.size
			people[pop.pop_class] = people.get(pop.pop_class, 0.0) + pop.size
	for pop_class: String in money:
		money[pop_class] /= people[pop_class]
	return money
