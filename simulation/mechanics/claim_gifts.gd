class_name ClaimGiftMechanic
extends RefCounted
## Jewelry for the people of land that is being claimed: the price of the land, gifts, and amends for squatters or a broken
## treaty. The state buys it at its home market while the claim runs. A claim keeps what is still owed under "orders":
## [{kind: land, gift or amends, size, given}]. How much each takes is under "jewelry" in data/claims.json.

const GOOD := "jewelry"


static func size_of(state: GameState, province: Province, kind: String) -> float:
	## People who know that there is gold in their land ask for more.
	var rules: Dictionary = state.claims_rules.jewelry
	return maxf(1.0, ceilf(RevoltMechanic.people_in(ClaimMechanic.inhabitants(province)) * rules[kind])) * (rules.gold_times if MintMechanic.knows_gold(province) else 1.0)


static func price_of(state: GameState, country: Country, province: Province, kind: String) -> float:
	return size_of(state, province, kind) * price(state, country)


static func price(state: GameState, country: Country) -> float:
	var market := state.home_market(country)
	return state.goods[GOOD].base_price if market == null else market.prices[GOOD]


static func in_stock(state: GameState, country: Country) -> float:
	var market := state.home_market(country)
	return 0.0 if market == null else market.stock[GOOD]


static func ordered(claim: Dictionary, kind: String) -> int:
	return claim.get("orders", []).filter(func(order: Dictionary) -> bool: return order.kind == kind).size()


static func missing(claim: Dictionary, kind := "") -> float:
	## Jewelry still to be bought, for one kind or for all.
	var total := 0.0
	for order: Dictionary in claim.get("orders", []):
		if kind == "" or order.kind == kind:
			total += order.size - order.given
	return total


static func resented(state: GameState, country: Country, province: Province) -> float:
	## Points of welcome lost to squatters and broken treaties. Amends give back part of them.
	var reasons := ClaimMechanic.welcome_reasons(state, country, province, "treaty", "settlers")
	return -reasons.get("They came without asking", 0.0) - reasons.get("You broke a treaty near here", 0.0)


static func problem(state: GameState, country: Country, claim: Dictionary, kind: String) -> String:
	var place: Province = state.provinces[claim.province]
	if kind == "gift" and claim.gifts + ordered(claim, "gift") >= state.claims_rules.welcome.most_gifts:
		return "More gifts would not change their minds."
	if kind == "amends":
		if place.amends.has(country.id):
			return "You have made amends here already."
		if ordered(claim, "amends") > 0:
			return "Jewelry for amends is being bought."
	if country.treasury < price_of(state, country, place, kind):
		return "You need %d coins." % ceili(price_of(state, country, place, kind))
	return ""


static func place_order(state: GameState, country: Country, claim: Dictionary, kind: String) -> void:
	claim.get_or_add("orders", []).append({"kind": kind, "size": size_of(state, state.provinces[claim.province], kind), "given": 0.0})
	_buy(state, country, claim)


static func run(state: GameState) -> void:
	for id: String in state.claims:
		if missing(state.claims[id]) > 0.0:
			_buy(state, state.countries[id], state.claims[id])


static func _buy(state: GameState, country: Country, claim: Dictionary) -> void:
	## What the market has and the treasury can pay for, the oldest order first.
	var market := state.home_market(country)
	if market == null:
		return
	for order: Dictionary in claim.orders.duplicate():
		var got := market.take(GOOD, minf(order.size - order.given, maxf(0.0, country.treasury) / market.prices[GOOD]), country.id)
		if got > 0.0:
			country.note_money("Claims", -got * market.prices[GOOD])
			order.given += got
		if order.given >= order.size - 0.01:
			claim.orders.erase(order)
			match order.kind:
				"gift":
					claim.gifts += 1
				"amends":
					state.provinces[claim.province].amends[country.id] = PoliticsMechanic.months(state)
