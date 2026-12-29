class_name TradeWorksMechanic
extends RefCounted
## Buildings for trade: market halls, warehouses, trading posts, the exchange, and new market centers. Universities,
## town works, quarantine stations, hospitals and the buildings of StateWorksMechanic use the same rules.
## They are public works like harbours, one level at a time. Merchants also pay for halls and warehouses themselves
## (see EstateProjects). Levels and prices are under "works" in data/markets.json.


static func level(province: Province, kind: String) -> int:
	return int(province.trade_works.get(kind, 0))


static func rules(state: GameState, province: Province, kind: String) -> Dictionary:
	## What the present level does.
	return state.market_rules.works[kind][level(province, kind)]


static func next(state: GameState, province: Province, kind: String) -> Dictionary:
	## The level that could be built next, or empty at the highest.
	var levels: Array = state.market_rules.works[kind]
	return levels[level(province, kind) + 1] if level(province, kind) + 1 < levels.size() else {}


static func problem(state: GameState, country: Country, province: Province, kind: String) -> String:
	## Why this cannot be built here now, or "".
	var wanted := next(state, province, kind)
	if kind == "center":
		return problem_with_center(state, country, province)
	if wanted.is_empty():
		return "%s in %s cannot get any larger." % [rules(state, province, kind).name, province.name]
	var merchants := province.people_in("merchants")
	if merchants < wanted.get("merchants", 0):
		return "This needs %d merchants in %s. It has %d." % [int(wanted.merchants), province.name, roundi(merchants)]
	if kind in StateWorksMechanic.KINDS:
		return StateWorksMechanic.problem(state, country, province, kind)
	match kind:
		"mint":
			return MintMechanic.problem(country, province)
		"university":
			if not country.embraced.has(wanted.institution):
				return "Your nation must first embrace %s." % String(state.institution_rules.institutions[wanted.institution].name).to_lower()
			if province.population() < wanted.people:
				return "This needs %d people in %s. It has %d." % [int(wanted.people), province.name, roundi(province.population())]
		"hall":
			for id: String in state.area_provinces[province.area]:
				var other: Province = state.provinces[id]
				if other != province and other.owner == country.id and level(other, "hall") > 0:
					return "One market hall serves the whole area. It stands in %s." % other.name
		"town", "hospital":
			if kind == "hospital" and not ClergyMechanic.can_exist(state, country):
				return "Your people have no Clergy who could work in it."
			if HealthMechanic.townspeople(province) < wanted.townspeople:
				return "This needs %d townspeople in %s. It has %d." % [int(wanted.townspeople), province.name, roundi(HealthMechanic.townspeople(province))]
		"quarantine":
			if not Routes.is_coast(state, province.id) or province.harbour < int(wanted.harbour):
				return "This needs a harbour with a %s." % String(state.public_works.harbours[int(wanted.harbour)].name).to_lower()
		"warehouse":
			if not state.markets.has(province.id):
				return "Warehouses stand at market centers."
		"post":
			if BarterMechanic.worth_of_post(state, province).people <= 0.0:
				return "No people without a state who have goods to barter live within %d days." % int(wanted.reach_days)
		"exchange":
			if not state.markets.has(province.id):
				return "An exchange stands at a market center."
			if province.harbour < int(wanted.harbour):
				return "This needs a harbour with %s." % String(state.public_works.harbours[int(wanted.harbour)].name).to_lower()
			if not country.embraced.has(wanted.institution):
				return "Your nation must first embrace %s." % String(state.institution_rules.institutions[wanted.institution].name).to_lower()
			for other in country.provinces:
				if level(other, "exchange") > 0:
					return "Your exchange stands in %s." % other.name
	return ""


static func finish(state: GameState, country: Country, province: Province, project: Dictionary) -> void:
	if project.kind == "center":
		open_center(state, country, province)
		return
	province.trade_works[project.kind] = project.level
	province.trade_neglect.erase(project.kind)
	state.log_event(country.id, "%s finished in %s." % [state.market_rules.works[project.kind][project.level].name, province.name], "project", province.id)


static func pay_upkeep(state: GameState) -> void:
	## A building that goes unpaid for too long loses a level.
	for country: Country in state.countries.values():
		for province in country.provinces:
			for kind: String in province.trade_works.keys():
				var now := rules(state, province, kind)
				if country.treasury >= now.upkeep:
					country.note_money({"university": "Universities", "town": "Town works", "quarantine": "Quarantine", "hospital": "Hospitals",
						"school": "Schools", "courthouse": "Courthouses", "mission": "Missions", "barracks": "Barracks", "mint": "Upkeep of the mint"}.get(kind, "Trade buildings"), -now.upkeep)
					province.trade_neglect[kind] = maxi(0, province.trade_neglect.get(kind, 0) - 1)
					continue
				province.trade_neglect[kind] = province.trade_neglect.get(kind, 0) + 1
				if province.trade_neglect[kind] < state.public_works.neglect_months:
					continue
				province.trade_neglect.erase(kind)
				if kind == "center":
					close_center(state, province, "Without upkeep")
					continue
				province.trade_works[kind] = level(province, kind) - 1
				if province.trade_works[kind] == 0:
					province.trade_works.erase(kind)
				state.log_event(country.id, "Without upkeep, the %s of %s has fallen into ruin." % [String(now.name).to_lower(), province.name], "", province.id)


# --- What they do ---

static func is_river_mouth(state: GameState, province: Province) -> bool:
	## A coastal province where a river meets the sea.
	return Routes.is_coast(state, province.id) and state.river_at.has(province.id)


static func hub_carries(state: GameState, province: Province) -> float:
	## Extra carrying share from natural river-mouth and developed harbour geography.
	var hub: Dictionary = state.market_rules.hub
	var bonus := float(hub.river_mouth_carries) if is_river_mouth(state, province) else 0.0
	if province.harbour >= 2:
		bonus += float(province.harbour - 1) * float(hub.harbour_carries)
	return bonus


static func carries(state: GameState, province: Province) -> float:
	## How much more its merchants carry. 1 is the usual load.
	return 1.0 + rules(state, province, "hall").carries + hub_carries(state, province)


static func warehouse(state: GameState, market: Market) -> Dictionary:
	return rules(state, state.provinces[market.center], "warehouse")


static func advantage(state: GameState, country: Country, market: Market) -> float:
	## How well its merchants do against others who want the same cargo. 1 is usual.
	var parts := advantage_parts(state, country, market)
	var total := 1.0
	for part: String in parts:
		total += parts[part]
	return maxf(0.1, total)


static func advantage_parts(state: GameState, country: Country, market: Market) -> Dictionary:
	## Reason -> what it adds.
	var result := {}
	var law: Dictionary = state.laws.trade[country.trade_law]
	if law.advantage != 0.0:
		result["%s law" % law.name] = law.advantage
	if MarketAreaMechanic.owner_of(state, market) == country.id:
		result["You own the center"] = state.market_rules.advantage.owner
	var tile := Seas.port(state, market.center)
	if tile != "":
		var held: float = PresenceMechanic.of(state, country.id, tile) * state.market_rules.advantage.presence
		if held >= 0.005:
			result["Presence at sea"] = held
	for province in country.provinces:
		if province.trade_works.has("exchange"):
			result["Exchange"] = rules(state, province, "exchange").advantage
	return result


# --- Founding a market center ---

static func problem_with_center(state: GameState, country: Country, province: Province) -> String:
	## Everything but whether enough people would join, which preview() works out.
	var needs: Dictionary = state.market_rules.founding
	if state.markets.has(province.id) and not state.markets[province.id].local:
		return "A market center stands here already."
	if province.people_in("merchants") < needs.merchants:
		return "This needs %d merchants in %s. It has %d." % [int(needs.merchants), province.name, roundi(province.people_in("merchants"))]
	for market: Market in state.markets.values():
		if not market.local and MarketAreaMechanic.owner_of(state, market) == country.id and MarketAreaMechanic.days_to(market, province) < needs.days_from_own:
			return "Your market of %s is only %d days away. This needs %d." % [state.provinces[market.center].name, roundi(MarketAreaMechanic.days_to(market, province)), int(needs.days_from_own)]
	return ""


static func preview(state: GameState, country: Country, province: Province) -> Dictionary:
	## Who would join a center here at once: {joins: provinces, people, before, after: their access, loses: nation -> people}.
	var market := Market.new()
	market.center = province.id
	MarketAreaMechanic.measure(state, market)
	return _joiners(state, country, market)


static func _joiners(state: GameState, country: Country, market: Market) -> Dictionary:
	var result := {"joins": [] as Array[Province], "people": 0.0, "before": 0.0, "after": 0.0, "loses": {}}
	for other in country.provinces:
		if other.id != market.center and state.markets.has(other.market):
			if MarketAreaMechanic.felt_days(state, market, other) > MarketAreaMechanic.felt_days(state, state.markets[other.market], other) - state.market_rules.founding.join_if_nearer_by_days:
				continue
		if state.markets.has(other.id) and other.id != market.center and not state.markets[other.id].local:
			continue
		var people := other.population()
		result.joins.append(other)
		result.people += people
		result.before += MarketAreaMechanic.access(state, other) * people
		result.after += MarketAreaMechanic.access_to(state, market, other) * people
		if state.markets.has(other.market):
			var owner := MarketAreaMechanic.owner_of(state, state.markets[other.market])
			result.loses[owner] = result.loses.get(owner, 0.0) + people
	result.before /= maxf(result.people, 1.0)
	result.after /= maxf(result.people, 1.0)
	return result


static func open_center(state: GameState, country: Country, province: Province) -> void:
	province.trade_works.center = 1
	province.trade_neglect.erase("center")
	var market: Market = state.markets.get(province.id)
	if market == null:
		market = MarketAreaMechanic.open_new(state, province)
	market.local = false
	market.better_since = -1
	country.center_founded = PoliticsMechanic.months(state)
	country.center_fund = 0.0
	var found := _joiners(state, country, market)
	for joiner: Province in found.joins:
		if joiner.market != province.id:
			MarketAreaMechanic.join(state, joiner, province.id)
	MarketAreaMechanic.update_size(state, market)
	for owner: String in found.loses:
		if owner != "" and owner != country.id:
			DiplomacyMechanic.remember(state, owner, country.id, "Took trade from our market", state.market_rules.founding.standing)
	state.log_event(country.id, "The market center of %s has opened. It serves %d provinces with %d people." % [province.name, found.joins.size(), roundi(found.people)], "market", province.id)
	if country.id != state.player and found.loses.has(state.player):
		state.log_event(state.player, "%s has founded a market center in %s. %d people who traded at your markets now go there." % [country.name, province.name, roundi(found.loses[state.player])], "market", province.id)


static func review_centers(state: GameState) -> void:
	## A founded center without merchants closes in the end.
	var needs: Dictionary = state.market_rules.founding
	for id: String in state.markets.keys():
		var market: Market = state.markets[id]
		var province: Province = state.provinces[id]
		if not province.trade_works.has("center"):
			continue
		market.poor_months = market.poor_months + 1 if province.people_in("merchants") < needs.fails_below_merchants else 0
		if market.poor_months >= needs.fails_after_months:
			close_center(state, province, "Without merchants")


static func close_center(state: GameState, province: Province, why: String) -> void:
	## Its people go to the next market. Where there is none, it stays as a local market.
	province.trade_works.erase("center")
	var market: Market = state.markets.get(province.id)
	if market == null:
		return
	if province.owner != "":
		state.log_event(province.owner, "%s, the market center of %s has closed." % [why, province.name], "market", province.id)
	market.local = true
	market.better_since = PoliticsMechanic.months(state) - int(state.market_rules.local_closes_after_months)
	for other in market.provinces:
		if MarketAreaMechanic.best_for(state, other, false, province.id) == "":
			market.better_since = -1


# --- Trading posts abroad ---

static func post_center(state: GameState, pact: Dictionary) -> String:
	## Where the post of a trading post agreement stands: the market of the other side's capital, or another center it owns.
	var host: Country = state.countries[pact.b]
	if host.provinces.is_empty():
		return ""
	var home := state.home_market(host)
	if home != null and state.markets.has(home.center) and MarketAreaMechanic.owner_of(state, home) == host.id:
		return home.center
	for id: String in state.markets:
		if state.provinces[id].owner == host.id:
			return id
	return ""


static func foreign_posts(state: GameState) -> Dictionary:
	## Market center -> the nations with a post there.
	var result := {}
	for pact: Dictionary in state.pacts.values():
		if pact.kind == "trading_post" and TradeMechanic.may_trade(state, state.countries[pact.a], state.countries[pact.b]):
			var center := post_center(state, pact)
			if center != "":
				result.get_or_add(center, []).append(pact.a)
	return result


# --- Computer rulers ---

static func rule(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Once a year: the trade law, and money put aside for a market center where many people lack one.
	var founding: Dictionary = state.market_rules.founding
	var abroad := 0.0
	var badly := 0.0
	var people := maxf(state.population_of(country.id), 1.0)
	var owns_one := false
	for market: Market in state.markets.values():
		owns_one = owns_one or not market.local and MarketAreaMechanic.owner_of(state, market) == country.id
	for province in country.provinces:
		if not state.markets.has(province.market):
			continue
		var foreign := MarketAreaMechanic.owner_of(state, state.markets[province.market]) != country.id
		if foreign:
			abroad += province.population()
		if foreign or MarketAreaMechanic.access(state, province) < founding.rulers_access:
			badly += province.population()
	if owns_one and abroad / people >= founding.rulers_share and country.trade_law != "mercantilism" and country.law_changed <= state.calendar.year - 5:
		if RulerMechanic._seek_law(state, country, "trade", "mercantilism"):
			state.log_event(country.id, "The trade law is now %s, because foreign markets draw in too many provinces." % String(state.laws.trade.mercantilism.name).to_lower())
	if badly / people < founding.rulers_share or PoliticsMechanic.months(state) - country.center_founded < founding.rulers_every_years * 12:
		country.center_fund = 0.0
		return
	var towns := country.provinces.filter(func(place: Province) -> bool: return problem_with_center(state, country, place) == "")
	towns.sort_custom(func(a: Province, b: Province) -> bool: return a.population() > b.population())
	var best: Province = null
	var gain := 0.0
	for town: Province in towns.slice(0, 3):
		var plan := preview(state, country, town)
		if plan.people >= founding.people and plan.people * maxf(plan.after - plan.before, 0.05) > gain:
			gain = plan.people * maxf(plan.after - plan.before, 0.05)
			best = town
	if best == null:
		country.center_fund = 0.0
		return
	var spare: float = country.treasury - RulerMechanic.monthly_costs(country) * ruler.saves
	country.center_fund += maxf(0.0, spare - country.center_fund) * founding.rulers_save
	if country.center_fund >= PublicWorksMechanic.price(state, best, PublicWorksMechanic.plan(state, best, "center")) and best.public_work.is_empty():
		Commands.build_trade_work(state, country.id, best.id, "center")


static func rule_building(state: GameState, country: Country, spare: float) -> void:
	## A trading post where many people would barter, or the exchange. Halls and warehouses are left to the merchants.
	for province in country.provinces:
		if not state.markets.has(province.id) or problem(state, country, province, "exchange") != "":
			continue
		if PublicWorksMechanic.price(state, province, PublicWorksMechanic.plan(state, province, "exchange")) * 2.0 < spare:
			Commands.build_trade_work(state, country.id, province.id, "exchange")
			return
	var best: Province = null
	var most := 0.0
	for province in country.provinces:
		if level(province, "post") > 0 or not province.neighbours.any(func(id: String) -> bool: return state.provinces[id].owner == "" and BarterMechanic.gives_anything(state, state.provinces[id])):
			continue
		var plan := PublicWorksMechanic.plan(state, province, "post")
		if PublicWorksMechanic.price(state, province, plan) > spare * 0.5:
			continue
		var worth: float = BarterMechanic.worth_of_post(state, province).coins
		if worth > maxf(most, state.market_rules.works.post[1].upkeep * 4.0):
			most = worth
			best = province
	if best != null:
		Commands.build_trade_work(state, country.id, best.id, "post")

