class_name CourtMechanic
extends RefCounted
## What the state buys for itself at the market of its capital: goods for its offices, out of the cost of administration,
## and fine things for the court of a rich computer ruler. The numbers are under "court" and "paid_work" in rules.json.


static func furnish_offices(state: GameState, country: Country) -> void:
	## Before the officials are paid. What the market does not have leaves more for them.
	var rules: Dictionary = state.rules.paid_work
	country.office_money -= _buy(state, country, rules.office_goods, country.office_money * rules.office_goods_share)


static func run(state: GameState, country: Country) -> void:
	var coins := allowance(state, country)
	if coins > 0.0:
		country.note_money("Court", -_buy(state, country, state.rules.court.goods, coins))


static func allowance(state: GameState, country: Country) -> float:
	## Coins a month. Players spend their savings themselves.
	if country.id == state.player:
		return 0.0
	var rules: Dictionary = state.rules.court
	var costs := RulerMechanic.monthly_costs(country)
	return minf(maxf(0.0, country.treasury - costs * rules.keeps_months) / rules.over_months, costs * rules.most_of_costs)


static func _buy(state: GameState, country: Country, shares: Dictionary, coins: float) -> float:
	## Returns what was spent.
	var market := state.home_market(country)
	if market == null or coins <= 0.0:
		return 0.0
	var stop: float = state.rules.market.comforts_stop_at
	var spent := 0.0
	for good: String in shares:
		var wish: float = clampf((stop - market.prices[good] / state.goods[good].base_price) / (stop - 1.0), 0.0, 1.0)
		spent += market.take(good, coins * shares[good] * wish / market.prices[good], country.id) * market.prices[good]
	return spent
