class_name OrdersMechanic
extends RefCounted
## People make what is wanted. Works, craftsmen, growers and mines get orders for what sold last month and for what the
## shelves lack, and makers are paid only for goods that found a buyer. Grain, fish, fuel and coin metals have rules of their own.
## The numbers are under "orders" in rules.json.


static func to_order(state: GameState, good: String) -> bool:
	return not good in MintMechanic.METALS and not state.rules.orders.never.has(good)


static func start_month(state: GameState, market: Market) -> void:
	## Closes the books of last month: what sold, what it cost to make, and what is ordered now.
	var rules: Dictionary = state.rules.orders
	var warehouse: float = TradeWorksMechanic.warehouse(state, market).stock_months
	for good: String in market.costs_now:
		var each: float = market.costs_now[good][0] / maxf(market.costs_now[good][1], 0.001)
		market.cost_to_make[good] = lerpf(market.cost_to_make.get(good, market.prices[good]), each, rules.cost_memory)
	market.costs_now = {}
	market.can_make = market.can_make_now
	market.can_make_now = {}
	market.shop_money = 0.0
	for good: String in market.prices:
		var left: float = market.sold.get(good, 0.0) + market.exported.get(good, 0.0)
		var came: float = market.made.get(good, 0.0) + market.imported.get(good, 0.0)
		if market.made.get(good, 0.0) > 0.0 and not good in MintMechanic.METALS:
			market.paid_share[good] = lerpf(paid(market, good), minf(rules.paid_most, left / came), rules.sales_memory)
		if to_order(state, good):
			var wanted: float = market.demand.get(good, 0.0) + market.exported.get(good, 0.0)
			var shelves: float = wanted * lerpf(rules.stock_months * (1.0 + warehouse), rules.ship_months + warehouse, market.for_ships.get(good, 0.0))
			market.orders[good] = maxf(0.0, wanted + rules.fills_shelves * (shelves - market.stock[good]) - market.made_at_home.get(good, 0.0))
	var idle := {}   ## What makers could have made besides, if it had been ordered.
	for good: String in market.can_make:
		idle[good] = maxf(0.0, market.can_make[good] - market.made.get(good, 0.0))
	market.start_month()
	for good: String in idle:
		market.spare[good] = maxf(market.spare[good], 0.25 * market.stock[good]) + idle[good]


static func paid(market: Market, good: String) -> float:
	## Share of what is made that brings its makers money. It passes 1 for a while when old stock sells.
	return market.paid_share.get(good, 1.0)


static func busy(market: Market, good: String) -> float:
	## Share of what the makers of a good could make that is ordered. 1 for goods that are not made to order.
	if market.can_make.get(good, 0.0) <= 0.0 or not market.orders.has(good):
		return 1.0
	return clampf(market.orders[good] / market.can_make[good], 0.0, 1.0)


static func text(state: GameState, market: Market, good: String) -> String:
	## For the interface: how busy the makers of a good are, and why.
	if market.can_make.get(good, 0.0) <= 0.0 or not market.orders.has(good):
		return "Nobody made it last month." if to_order(state, good) else "It is not made to order."
	var wanted: float = market.orders[good]
	return "Busy: %d%%. Orders this month: %d. Its makers could make %d." % [roundi(busy(market, good) * 100.0), roundi(wanted), roundi(market.can_make[good])]


static func price_text(state: GameState, market: Market, good: String) -> String:
	## For the interface: today's price and the usual one, next to 1650.
	var base: float = state.goods[good].base_price
	var result := "Price: %d%% of normal in 1650." % roundi(100.0 * market.prices[good] / base)
	if market.cost_to_make.has(good):
		result += "\nCost of making: %d%% of normal in 1650. The price drifts around it." % roundi(100.0 * usual_price(state, market, good) / base)
	if to_order(state, good) and market.paid_share.has(good):
		result += "\nSold: %d%% of what was made in recent months. Makers are paid only for what sells." % roundi(100.0 * minf(1.0, paid(market, good)))
	return result


static func usual_price(state: GameState, market: Market, good: String) -> float:
	## The price a good drifts around. For made goods it follows what they cost to make, for the rest it never changes.
	var base: float = state.goods[good].base_price
	if not market.cost_to_make.has(good):
		return base
	return clampf(market.cost_to_make[good], state.rules.orders.cost_least * base, state.rules.orders.cost_most * base)


static func note_cost(state: GameState, market: Market, entry: Dictionary, workers: float, hands: float, output: float) -> void:
	## What this month's goods cost: materials, a fair wage for each worker, and what the shops keep.
	## workers counts the pace of the works, hands the people.
	var good: String = entry.makes
	if not to_order(state, good):
		return
	market.can_make_now[good] = market.can_make_now.get(good, 0.0) + output
	if state.goods[good].type in ["Agricultural", "Mineral"]:
		return
	var wage: float = state.rules.orders.craft_wage if entry["class"] == "artisans" else state.rules.orders.works_wage
	var book: Array = market.costs_now.get_or_add(good, [0.0, 0.0])
	book[0] += (market.cost_of(entry.uses) * workers + wage * hands) / (1.0 - state.rules.merchants.share_of_sales)
	book[1] += output


static func make_for_ships(state: GameState) -> void:
	## Where a good is cheap next to other markets, or the homeland pays more, its makers stock more for merchants to take away.
	var rules: Dictionary = state.rules.orders
	for good: String in state.goods:
		if not to_order(state, good):
			continue
		var average := 0.0
		for market: Market in state.markets.values():
			average += market.prices[good] / state.markets.size()
		for market: Market in state.markets.values():
			market.for_ships[good] = clampf((1.0 - market.prices[good] / average) / rules.ships_all, 0.0, 1.0)
			var owner: Country = state.countries.get(state.provinces[market.center].owner)
			if owner != null and owner.homeland and state.homeland.buys.has(good) and market.made.get(good, 0.0) > 0.0:
				var gain: float = TradeMechanic.homeland_price(state, owner, good) / market.prices[good] - 1.0
				market.for_ships[good] = maxf(market.for_ships[good], clampf((gain - rules.homeland_from) / (rules.homeland_all - rules.homeland_from), 0.0, 1.0))
