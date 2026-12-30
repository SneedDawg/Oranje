class_name DevTools
extends RefCounted
## Shortcuts for trying things out, behind the panel that F12 opens. They skip every price, vote and wait.
## Each one changes the world and answers with a sentence that says what it did, or why it could not.

const ANGRY := 9.0


# --- A nation ---

static func add_coins(state: GameState, country: Country, coins: float) -> String:
	country.treasury = maxf(0.0, country.treasury + coins)
	return "%s now has %d coins." % [country.name, roundi(country.treasury)]


static func clear_debts(state: GameState, country: Country) -> String:
	## The lenders get their coins back, so that their own books stay right.
	var all := DebtMechanic.owed(country)
	if all <= 0.0:
		return "%s owes nothing." % country.name
	country.treasury += all
	DebtMechanic.repay(state, country, all)
	country.credit.barred_until = 0
	return "The debts of %s are paid: %d coins." % [country.name, roundi(all)]


static func set_people(state: GameState, country: Country, what: String, value: float) -> String:
	## what: militancy, consciousness (0 to 10) or literacy (0 to 1).
	for province in country.provinces:
		for pop in state.everyone_in(province):
			pop.set(what, value)
	if what == "literacy":
		LiteracyMechanic.count(state, country)
		return "%d%% of the people of %s can now read." % [roundi(value * 100.0), country.name]
	return "Everyone in %s now has a %s of %d." % [country.name, what, roundi(value)]


static func full_control(country: Country) -> String:
	for province in country.provinces:
		province.control = 1.0
	return "%s has 100%% control everywhere. It drifts back month by month." % country.name


static func finish_all(state: GameState, country: Country) -> String:
	var done := 0
	for province in country.provinces:
		done += _finish_in(state, province)
	if not country.water_work.is_empty():
		var work := country.water_work
		country.water_work = {}
		WaterMechanic._finish(state, country, work)
		done += 1
	return "Building projects finished in %s: %d." % [country.name, done]


# --- Trade policy ---

static func set_trade_policy(state: GameState, country: Country, policy: Dictionary) -> String:
	var problem := TradePolicyMechanic.problem_with(state, country, policy)
	if problem != "":
		return problem
	TradePolicyMechanic.enact(state, country, policy)
	return "The trade policy of %s is in force: tariff of %s, special rules: %d." % [country.name, TradePolicyMechanic.percent(state.rules.tariffs[country.tariff]), country.trade_rules.size()]


static func trade_trouble(state: GameState, country: Country, what: String, good: String) -> String:
	## what: riot, boycott, cargo or age, which makes every rule ten years older.
	match what:
		"riot":
			TradePolicyMechanic.begin_riot(state, country, {"kind": "excise", "what": good})
			return "A riot over %s breaks out." % TradePolicyMechanic.good_name(state, good)
		"boycott":
			TradePolicyMechanic.begin_boycott(state, country, good)
			return "A boycott of %s begins." % TradePolicyMechanic.good_name(state, good)
		"cargo":
			if TradePolicyMechanic.main_partner(state, country, good, "in") == "":
				return "No other nation sells them %s." % TradePolicyMechanic.good_name(state, good)
			TradePolicyMechanic.destroy_cargo(state, country, good)
			return "A cargo of %s is destroyed." % TradePolicyMechanic.good_name(state, good)
	for rule in country.trade_rules:
		rule.since -= 120
	country.trade_voted -= 120
	country.assembly.get("rests", {}).erase("trade")
	return "The trade policy of %s is ten years older." % country.name


# --- Learning ---

static func learn(state: GameState, country: Country, techs: Array) -> String:
	## Leaves out what it knows already and techs whose part of the game is not built yet.
	var learned: Array[String] = []
	var told := state.notices.size()
	for tech: String in techs:
		if not country.techs.has(tech) and not ResearchMechanic.about(state, tech).has("waits_for"):
			ResearchMechanic.learn(state, country, tech)
			learned.append(ResearchMechanic.about(state, tech).name)
	state.notices.resize(told)   ## No card for each. The news list has them.
	return "%s has nothing new to learn there." % country.name if learned.is_empty() else "%s has learned: %s." % [country.name, ", ".join(learned)]


static func forget(state: GameState, country: Country, tech: String) -> String:
	country.techs.erase(tech)
	country.effects = EstateDeals.effects_of(state, country)
	return "%s no longer knows: %s." % [country.name, ResearchMechanic.about(state, tech).name]


static func techs_until(state: GameState, year: int) -> Array:
	return state.research_rules.techs.keys().filter(func(tech: String) -> bool: return ResearchMechanic.about(state, tech).year <= year)


static func embrace(state: GameState, country: Country, institutions: Array) -> String:
	## All its people live with the institution from now on, and the state embraces it.
	var embraced: Array[String] = []
	var told := state.notices.size()
	for institution: String in institutions:
		var entry := InstitutionMechanic.about(state, institution)
		if country.embraced.has(institution) or entry.has("waits_for"):
			continue
		var areas := {}
		for province in country.provinces:
			if InstitutionMechanic.can_live_in(state, province.area, institution):
				areas[province.area] = true
		if areas.is_empty():
			continue
		for area: String in areas:
			state.held.get_or_add(area, {})[institution] = 1.0
		if not state.began.has(institution):
			state.began[institution] = state.calendar.year
		country.lives_with[institution] = 1.0   ## So that it costs nothing.
		InstitutionMechanic.embrace(state, country, institution)
		embraced.append(entry.name)
	state.notices.resize(told)
	return "%s has nothing new to embrace there." % country.name if embraced.is_empty() else "%s has embraced: %s." % [country.name, ", ".join(embraced)]


# --- Goods ---

static func add_goods(state: GameState, market: Market, goods: Array, amount: float) -> String:
	for good: String in goods:
		market.stock[good] = maxf(0.0, market.stock[good] + amount)
	var what: String = state.goods[goods[0]].name if goods.size() == 1 else "every good"
	return "The market of %s: %s of %s." % [state.provinces[market.center].name, "%+d" % roundi(amount), what]


static func fill_orders(state: GameState, market: Market, good: String) -> String:
	## Its makers work at full pace for the rest of this month's orders.
	if market.can_make.get(good, 0.0) <= 0.0 or not OrdersMechanic.to_order(state, good):
		return "Nobody makes %s to order there." % state.goods[good].name.to_lower()
	market.orders[good] = market.can_make[good]
	return "The makers of %s have orders for 100%% of what they can make." % state.goods[good].name.to_lower()


static func empty_stock(state: GameState, market: Market, good: String) -> String:
	market.stock[good] = 0.0
	return "The market of %s has no %s left." % [state.provinces[market.center].name, state.goods[good].name.to_lower()]


static func usual_prices(state: GameState, market: Market) -> String:
	for good: String in market.prices:
		market.prices[good] = float(state.goods[good].base_price)
	return "Every price in the market of %s is back at its base price." % state.provinces[market.center].name


# --- A province ---

static func give_land(state: GameState, land: Array[Province], to: String) -> String:
	## to: a country, or "" to leave the land without a state.
	var given := 0
	var names := ""
	for province in land:
		var from := province.owner
		if from == to:
			continue
		if from == state.player and state.countries[from].provinces.size() == 1:
			return "You cannot give away your last province. Play as another nation first."
		if from != "":
			PeaceMechanic.hand_over(state, province, to, from, true)
		else:
			_join(state, province, state.countries[to])
		province.control = 1.0 if to != "" else 0.0
		for unit in state.units_in(province.id):
			if state.countries.has(unit.country) and not unit.at_sea:
				PeaceMechanic.bring_home(state, unit)
		names = province.name
		given += 1
	state.sea_days.clear()
	var owner: String = state.countries[to].name if to != "" else "nobody"
	if given == 0:
		return "That land already belongs to %s." % owner
	return "%s now belongs to %s." % [names, owner] if given == 1 else "%d provinces now belong to %s." % [given, owner]


static func _join(state: GameState, province: Province, country: Country) -> void:
	## Land without a state joins a nation, as at the end of a claim. See ClaimMechanic.
	SettlingMechanic.forget(province)
	state.give_province(province, country.id)
	ClaimMechanic.bring_food(state, country, province)
	OwnersMechanic.join_nation(state, country, province, false)
	LandMechanic.join_nation(state, province)
	for id: String in state.claims.keys():
		if state.claims[id].province == province.id:
			ClaimMechanic.stop(state, state.countries[id])


static func scale_people(province: Province, times: float) -> String:
	for pop in province.pops:
		pop.size = maxf(1.0, pop.size * times)
	return "%s now has %d people." % [province.name, roundi(province.population())]


static func set_anger(province: Province, value: float) -> String:
	for pop in province.pops:
		pop.militancy = value
	return "Everyone in %s now has a militancy of %d." % [province.name, roundi(value)]


static func make_tribesmen(state: GameState, province: Province) -> String:
	for pop in province.pops:
		if pop.pop_class == "farmers" and pop.owner == 0 and pop.revolt == 0 and not pop.governs:
			TribeMechanic._change(state, pop, TribeMechanic.CLASS)
	return "%s now has %d Tribesmen. Its wild land feeds %d." % [province.name, roundi(TribeMechanic.people(province)), roundi(TribeMechanic.feeds(state, province))]


static func mix_peoples(state: GameState, province: Province, origin: String) -> String:
	## A fifth of the two largest peoples that can mix become mixed families, and a new people at once.
	var here := province.people_by("culture")
	var peoples := here.keys().filter(func(id: String) -> bool: return not AssimilationMechanic.is_mixed(state, id))
	peoples.sort_custom(func(a: String, b: String) -> bool: return here[a] > here[b])
	var pair := []
	for i in peoples.size():
		for j in range(i + 1, peoples.size()):
			if pair.is_empty() and not BlendingMechanic.are_related(state, peoples[i], peoples[j]):
				pair = [peoples[i], peoples[j]]
	if pair.is_empty():
		return "%s does not have two peoples that can mix." % province.name
	var newcomer: String = pair[1]
	pair.sort()
	var other: String = pair[0] if pair[1] == newcomer else pair[1]
	var sides := {newcomer: {"people": 1.0, "rank": 0.0, "traders": 0.0, "enslaved": 0.0}, other: {"people": 1.0, "rank": 0.0, "traders": 0.0, "enslaved": 0.0}}
	if origin == "trade":
		sides[newcomer].merge({"traders": 1.0, "rank": 2.0}, true)
	elif origin == "bondage":
		sides[newcomer].merge({"enslaved": 1.0, "rank": -1.0}, true)
	province.meetings["+".join(pair)] = {"kinds": {origin: 1.0}, "sides": sides}
	var families := BlendingMechanic.mixed_group(state, pair)
	var ancestry: Dictionary = state.cultures[families].ancestry
	for pop: Pop in province.pops.duplicate():
		if pop.culture in pair and pop.owner == 0 and pop.revolt == 0 and not pop.governs:
			var part := Portions.take(state, pop, pop.size * 0.2)
			part.culture = families
			part.ancestry = ancestry.duplicate()
	var before := state.cultures.size()
	BlendingMechanic.found(state, province, families)
	if state.cultures.size() == before:
		return "The mixed families of %s joined a people of the same parents that lives here or next door." % province.name
	var born: Dictionary = state.cultures[state.cultures.keys()[-1]]
	return "The %s have emerged in %s from %s and %s." % [born.name, province.name, state.cultures[pair[0]].name, state.cultures[pair[1]].name]


static func make_wards(state: GameState, country: Country, serves: String) -> String:
	## Sets the law of wardship without a vote and binds every people it can.
	Commands.set_wardship_law(state, country.id, serves)
	WardshipMechanic.note_candidates(state, country)
	if serves == "none":
		return "%s has no wards." % country.name
	for culture in country.could_be_wards:
		Commands.set_wards(state, country.id, culture, true)
	return "Wards of %s: %s." % [country.name, Chronicle.join_words(country.wards.keys().map(func(id: String) -> String: return state.cultures[id].name))] if not country.wards.is_empty() \
		else "No people in %s is of low standing and large enough." % country.name


static func set_familiarity(province: Province, value: float) -> String:
	## Only between peoples numerous enough here to marry, which a month of play finds out.
	for pair: String in province.familiarity:
		province.familiarity[pair] = value
	return "Familiarity is now %d%% for %d pairs of peoples in %s." % [roundi(value * 100.0), province.familiarity.size(), province.name]


static func land_clan(state: GameState, province: Province) -> String:
	## Wherever the owner of the province has room for it.
	if province.owner == "":
		return "%s has no state to land in." % province.name
	var home := TribeMechanic.land_clan(state, state.countries[province.owner], "brannoch", 200.0)
	return "No province of %s has wild land for 200 more Tribesmen." % state.countries[province.owner].name if home == null else "The clan has settled in %s." % home.name


static func spoil_hunting_ground(state: GameState, province: Province) -> String:
	## Fields spread over the wild land, and its owner is asked what to do.
	if province.owner == "" or TribeMechanic.people(province) <= 0.0:
		return "%s has no Tribesmen under a state." % province.name
	LandMechanic.break_ground(state, province, LandMechanic.per_share(state, province) * 0.15)
	TribeMechanic.ask(state, province)
	return "Fields have spread in %s. %s" % [province.name, TribeMechanic.text(state, province)]


static func finish_here(state: GameState, province: Province) -> String:
	return "Building projects finished in %s: %d." % [province.name, _finish_in(state, province)]


static func _finish_in(state: GameState, province: Province) -> int:
	if province.owner == "":
		return 0
	var done := province.construction.size()
	for project: Dictionary in province.construction:
		project.days_left = 1
		project.goods = {}
	BuildingMechanic.build_one_day(state, province)
	done -= province.construction.size()
	if not province.public_work.is_empty():
		PublicWorksMechanic._finish(state, state.countries[province.owner], province)
		done += 1
	return done


static func add_works(state: GameState, province: Province, job: String, levels: int) -> String:
	if province.owner == "":
		return "%s has no state to build there." % province.name
	if RebellionMechanic.is_held(state, province.id):
		return "Rebels hold %s. Nothing can be built there." % province.name
	BuildingMechanic.begin(state, state.countries[province.owner], province, job, WorksOwnerMechanic.STATE, levels)
	var project: Dictionary = province.construction.pop_back()
	var waiting := province.construction.duplicate()
	province.construction.assign([project])
	_finish_works(state, province)
	province.construction.assign(waiting)
	return "%s in %s: %+d levels." % [MethodMechanic.building_name(state, job, province), province.name, levels]


static func _finish_works(state: GameState, province: Province) -> void:
	province.construction[0].days_left = 1
	province.construction[0].goods = {}
	BuildingMechanic.build_one_day(state, province)


static func best_public_works(state: GameState, province: Province) -> String:
	## Fort, granary and, on a coast, harbour at their highest level.
	province.defences = state.public_works.defences.size() - 1
	province.fort_food = 1.0
	province.granary = state.public_works.granaries.size() - 1
	if Routes.is_coast(state, province.id):
		province.harbour = state.public_works.harbours.size() - 1
	state.sea_days.clear()
	return "%s has the best fort, granary%s." % [province.name, " and harbour" if Routes.is_coast(state, province.id) else ""]


# --- Trouble ---

static func outbreak(state: GameState, province: Province) -> String:
	if province.owner == "":
		return "Choose a province that belongs to a nation."
	HealthMechanic.fall_sick(state, province)
	return "Disease has broken out in %s." % province.name


static func empty_barns(state: GameState, province: Province) -> String:
	## Hunger follows if the market cannot feed them.
	province.store = 0.0
	province.store_own = 0.0
	province.state_grain = 0.0
	return "The barns and the granary of %s are empty." % province.name


static func drought(state: GameState, province: Province) -> String:
	var region: String = state.areas[province.area].region
	WaterMechanic.make_dry(state, region)
	return "The rains fail in %s for a year." % state.regions[region].name


static func revolt(state: GameState, province: Province, kind: String, at_once: bool) -> String:
	if province.owner == "":
		return "Choose a province that belongs to a nation."
	if state.revolts.has(province.id):
		return "There is already a revolt in %s." % province.name
	if kind == "slave" and not province.pops.any(func(pop: Pop) -> bool: return SlaveryMechanic.is_owned(state, pop)):
		return "Nobody is enslaved in %s." % province.name
	var country: Country = state.countries[province.owner]
	if kind == "restoration" and country.old_order.is_empty():
		return "No revolt has won in %s, so there is no old order to restore." % country.name
	var classes := []
	if kind == "estate":   ## The largest one here rises.
		var people := {}
		for pop in province.pops:
			if country.estates.has(pop.pop_class):
				people[pop.pop_class] = people.get(pop.pop_class, 0.0) + pop.size
		if people.is_empty():
			return "No estate lives in %s." % province.name
		classes = [FaithMechanic.largest(people)]
	set_anger(province, ANGRY)
	var began := RevoltMechanic.begin(state, province, kind, {}, classes) if at_once else RevoltMechanic.gather(state, province, kind, {}, classes)
	return "%s in %s %s." % [RevoltMechanic.kind_name(state, began), province.name, "has begun" if at_once else "is being prepared"]


static func events(state: GameState) -> Array:
	## Those that need no facts from another rule.
	return state.events.events.keys().filter(func(id: String) -> bool: return not state.events.events[id].get("urgent", false))


static func event(state: GameState, country: Country, province: Province, id: String) -> String:
	if not country.event.is_empty():
		return "%s must first answer the choice it already has." % country.name
	var scopes := EventMechanic._scopes(state, country, id, StandingMechanic.shares(state, country))
	if scopes.is_empty():
		return "There is nobody in %s that this event could be about." % country.name
	var here := scopes.filter(func(scope: Dictionary) -> bool: return scope.culture == province.largest_culture())
	EventMechanic._begin(state, country, scopes[0] if here.is_empty() else here[0])
	return "The event has come to %s." % country.name


# --- War ---

static func raise_units(state: GameState, country: Country, province: Province, type: String, count: int) -> String:
	## New people, so nobody leaves their work.
	var ship: bool = state.unit_types[type].category == "ships"
	if ship and Seas.port(state, province.id) == "":
		return "%s has no coast." % province.name
	if not MarchingMechanic.may_enter(state, country.id, province.id):
		return "%s may not enter %s. Choose its own land, land without a state or that of an enemy." % [country.name, province.name]
	var like: Pop = null
	for home: Province in [province] + country.provinces:
		for pop in home.pops:
			if state.classes[pop.pop_class].can_serve and pop.revolt == 0 and (like == null or pop.size > like.size):
				like = pop
		if like != null:
			break
	if like == null:
		return "Nobody in %s can serve." % country.name
	var men := float(ArmyMechanic.men_in(state, type))
	for i in count:
		var pop := state.add_pop(like.culture, like.genes, like.pop_class, province.id, 0.0)
		like.size += men
		like.split_off(men, pop)
		var unit := ArmyMechanic.take_into_service(state, country, pop, type)
		unit.mustering = 0
		if ship:
			NavyMechanic.launch(state, unit)
	return "%s has %d more: %s, in %s." % [country.name, count, state.unit_types[type].name, province.name]


static func land_army(state: GameState, country: Country, province: Province, companies: int, frigates: int) -> String:
	## An army ashore on an enemy coast and a fleet beside it, to try supplies over the sea.
	if Seas.port(state, province.id) == "":
		return "%s has no coast." % province.name
	if not WarMechanic.at_war(state, country.id, province.owner):
		return "%s is not at war with the owner of %s." % [country.name, province.name]
	var had := state.units.keys()
	raise_units(state, country, province, "company", companies)
	for id: int in state.units:
		if not had.has(id):
			state.units[id].landed_in = province.id
			state.units[id].landed_month = PoliticsMechanic.months(state)
	var home := country.provinces.filter(func(place: Province) -> bool: return Seas.port(state, place.id) != "")
	if not home.is_empty():
		var before := state.units.keys()
		raise_units(state, country, home[0], "frigate", frigates)
		for id: int in state.units:
			if not before.has(id):
				state.units[id].tile = Seas.port(state, province.id)
	return "%s has landed %d companies in %s, with %d frigates offshore." % [country.name, companies, province.name, frigates if not home.is_empty() else 0]


static func refit(state: GameState, country: Country) -> String:
	var units := state.units_of(country.id)
	for unit in units:
		unit.pop.size = maxf(unit.pop.size, ArmyMechanic.men_in(state, unit.type))
		for what: String in ["morale", "hull", "supply", "paid", "gunpowder", "weapons", "fires"]:
			unit.set(what, 1.0)
	return "Units of %s at full strength: %d." % [country.name, units.size()]


static func war(state: GameState, country: Country, other: Country) -> String:
	## A war for a payment, whatever truce or agreement stands between them.
	if country == other:
		return "Choose another nation as the second one."
	if WarMechanic.at_war(state, country.id, other.id):
		return "%s and %s are already at war." % [country.name, other.name]
	if WarMechanic.together(state, country.id, other.id):
		return "%s and %s are fighting on the same side." % [country.name, other.name]
	state.truces.erase(WarMechanic.pair(country.id, other.id))
	WarMechanic.begin(state, country.id, other.id, "payment", "")
	return "%s has declared war on %s." % [country.name, other.name]


static func peace(state: GameState, country: Country) -> String:
	## Ends all its wars. Nothing changes hands, and no truces are left.
	var ended := 0
	for war: Dictionary in WarMechanic.wars_of(state, country.id):
		PeaceMechanic.end(state, war, PeaceMechanic.even())
		for a: String in war.attackers:
			for b: String in war.defenders:
				state.truces.erase(WarMechanic.pair(a, b))
		ended += 1
	return "Wars of %s that have ended: %d." % [country.name, ended]


static func opinion(state: GameState, country: Country, other: Country, points: float) -> String:
	## What the second nation thinks of the first.
	if country == other:
		return "Choose another nation as the second one."
	DiplomacyMechanic.remember(state, other.id, country.id, "Dev tools", points)
	return "%s now has an opinion of %d of %s." % [other.name, roundi(DiplomacyMechanic.standing(state, other.id, country.id)), country.name]


# --- A report ---

static func report(state: GameState, country: Country) -> String:
	## The figures of a nation as plain text, to paste into a message.
	var lines: Array[String] = ["%s, %s" % [country.name, state.calendar.text()], GameVersion.text(), "Dev tools used in this game: %s" % ("yes" if state.dev_tools_used else "no")]
	var people := 0.0
	var by_class := {}
	var by_people := {}
	var living := {}
	var anger := 0.0
	for province in country.provinces:
		for pop in province.pops:
			people += pop.size
			anger += pop.militancy * pop.size
			by_class[pop.pop_class] = by_class.get(pop.pop_class, 0.0) + pop.size
			living[pop.pop_class] = living.get(pop.pop_class, 0.0) + LivingScale.of_pop(state, pop) * pop.size
			by_people[pop.culture] = by_people.get(pop.culture, 0.0) + pop.size
	lines.append("People: %d in %d provinces. Average militancy: %.1f. Literacy: %d%%" % [roundi(people), country.provinces.size(), anger / maxf(people, 1.0), roundi(maxf(country.literacy, 0.0) * 100.0)])
	lines.append("Treasury: %d coins. Debts: %d" % [roundi(country.treasury), roundi(DebtMechanic.owed(country))])
	lines.append("\nBudget this month")
	for entry: String in country.budget:
		lines.append("  %s: %+d" % [entry, roundi(country.budget[entry])])
	lines.append("\nClasses (people, living standard)")
	for pop_class: String in by_class:
		lines.append("  %s: %d, %.1f" % [state.classes[pop_class].name, roundi(by_class[pop_class]), living[pop_class] / maxf(by_class[pop_class], 1.0)])
	lines.append("\nPeoples")
	for culture: String in by_people:
		lines.append("  %s: %d" % [state.cultures[culture].name, roundi(by_people[culture])])
	var market := state.home_market(country)
	lines.append("\nHome market (price, base price, stock, made, wanted)")
	for good: String in market.prices:
		lines.append("  %s: %.2f, %.2f, %d, %d, %d" % [state.goods[good].name, market.prices[good], state.goods[good].base_price, roundi(market.stock[good]), roundi(market.made.get(good, 0.0)), roundi(market.demand.get(good, 0.0))])
	var units := {}
	for unit in state.units_of(country.id):
		units[unit.type] = units.get(unit.type, 0) + 1
	lines.append("\nUnits")
	for type: String in units:
		lines.append("  %s: %d" % [state.unit_types[type].name, units[type]])
	lines.append("\nTechs: %s" % ", ".join(country.techs.keys().map(func(tech: String) -> String: return ResearchMechanic.about(state, tech).name)))
	lines.append("Institutions: %s" % ", ".join(country.embraced.keys().map(func(id: String) -> String: return InstitutionMechanic.about(state, id).name)))
	lines.append("Wars: %s" % ", ".join(WarMechanic.wars_of(state, country.id).map(func(fight: Dictionary) -> String: return "%s against %s" % [state.countries[fight.attacker].name, state.countries[fight.defender].name])))
	return "\n".join(lines)
