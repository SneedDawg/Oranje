class_name TradeMechanic
extends RefCounted
## Merchants carry goods from where they are cheap to where they are dear, by land and sea.
## The most profitable cargoes go first, until the merchants of both countries can carry no more.
## A few colonies can also trade with their homeland in the Old World. See data/homeland.json.

const HOMELAND := "homeland"   ## Stands for the Old World in the trade records.


static func run(state: GameState) -> void:
	var books := {}   ## country -> what its merchants can still carry, and what it can spare or lacks
	for country: Country in state.countries.values():
		books[country.id] = _open_book(state, country)
	var cargoes := _find_cargoes(state, books)
	cargoes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.profit_share > b.profit_share)
	for cargo in cargoes:
		_carry(state, books, cargo)
	for country: Country in state.countries.values():
		_close_book(state, country, books[country.id])


# --- Before trading ---

static func _open_book(state: GameState, country: Country) -> Dictionary:
	var market := country.market
	var merchants := 0.0
	for province in country.provinces:
		merchants += province.people_in("merchants")
	var room: float = merchants * state.rules.merchants.trade_value_per_person * country.effect("trade")
	room *= 1.0 - state.war_rules.sea.blockaded_trade * NavyMechanic.blockaded_share(state, country.id)
	var book := {"room": room, "homeland_room": room * state.homeland.share_of_merchants, "earned": 0.0,
		"spare": {}, "lacks": {}, "homeland_sold": {}, "homeland_bought": {}, "missed": 0.0, "missed_profit": 0.0}
	for good: String in state.goods:
		var wants := MarketMechanic.stock_wanted(state, market, good)
		book.spare[good] = maxf(0.0, market.stock[good] - MarketMechanic.stock_kept(state, market, good))
		book.lacks[good] = maxf(0.0, wants - market.stock[good]) * state.rules.trade.fills_gap
	return book


static func may_trade(state: GameState, a: Country, b: Country) -> bool:
	## War alone does not stop merchants. Embargoes and blockades do.
	return not a.embargoes.has(b.id) and not b.embargoes.has(a.id)


static func tariff(state: GameState, buyer: Country, seller: Country) -> float:
	## The share of its price a foreign good pays on entry, after treaties. A seller of null is the homeland.
	var usual: float = state.rules.tariffs[buyer.tariff]
	if state.pacts.is_empty():
		return usual
	var share := 1.0
	for pact in DiplomacyMechanic.pacts_of(state, buyer.id):
		var kind: Dictionary = state.diplomacy_rules.pacts[pact.kind]
		if not kind.has("tariff"):
			continue
		var other := DiplomacyMechanic.partner(pact, buyer.id)
		if seller != null and other == seller.id:
			share = minf(share, kind.tariff)
		elif pact.kind == "customs_union":   ## Members charge outsiders the same.
			usual = maxf(usual, state.rules.tariffs[state.countries[other].tariff])
	return usual * share


static func sole_buyers(state: GameState, seller: String) -> Dictionary:
	## Good -> the only country it may be sold to abroad.
	var result := {}
	for pact: Dictionary in state.pacts.values():
		if pact.kind == "sole_buyer" and pact.b == seller:
			result[pact.good] = pact.a
	return result


static func _find_cargoes(state: GameState, books: Dictionary) -> Array[Dictionary]:
	## Every trade that would pay. A cargo pays if the price there, less tariff and freight, beats the price here.
	var cargoes: Array[Dictionary] = []
	for seller: Country in state.countries.values():
		if seller.provinces.is_empty():
			continue
		var offered: Array = state.goods.keys().filter(func(good: String) -> bool:
			return books[seller.id].spare[good] > 0.0 and not seller.export_bans.has(good))
		var sole := sole_buyers(state, seller.id)
		for buyer: Country in state.countries.values():
			if buyer == seller or buyer.provinces.is_empty() or not may_trade(state, seller, buyer):
				continue
			var freight := Routes.freight(state, seller.id, buyer.id)
			var dues := HospitalMechanic.dues_between(state, seller.id, buyer.id)
			var toll := tariff(state, buyer, seller)
			var lacks: Dictionary = books[buyer.id].lacks
			for good: String in offered:
				if lacks[good] > 0.0 and sole.get(good, buyer.id) == buyer.id:
					_consider(cargoes, seller, buyer, good, seller.market.prices[good],
						buyer.market.prices[good] * (1.0 - toll) - freight * state.goods[good].bulk, dues, toll,
						state.diplomacy_rules.pacts.sole_buyer.premium if sole.has(good) else 0.0)
		if seller.homeland:
			_consider_homeland(state, books[seller.id], cargoes, seller)
	return cargoes


static func _consider(cargoes: Array[Dictionary], seller: Country, buyer: Country, good: String, cost: float, worth: float, dues := 0.0, toll := 0.0, premium := 0.0) -> void:
	## A seller or buyer of null is the homeland. dues is the share of the cost paid to the light, toll the tariff,
	## and premium what a sole buyer pays the seller's treasury on top of the cost.
	worth -= cost * (dues + premium)
	if worth > cost:
		cargoes.append({"seller": seller, "buyer": buyer, "good": good, "cost": cost, "profit": worth - cost, "profit_share": worth / cost, "dues": cost * dues, "toll": toll, "premium": cost * premium})


static func _consider_homeland(state: GameState, book: Dictionary, cargoes: Array[Dictionary], country: Country) -> void:
	var freight := Routes.freight_to_homeland(state, country.id)
	var market := country.market
	var sole := sole_buyers(state, country.id)
	var toll := tariff(state, country, null)
	for good: String in state.homeland.buys:
		if book.spare[good] > 0.0 and not country.export_bans.has(good) and not sole.has(good):
			_consider(cargoes, country, null, good, market.prices[good], homeland_price(state, country, good) - freight * state.goods[good].bulk)
	for good: String in state.homeland.sells:
		if book.lacks[good] > 0.0:
			_consider(cargoes, null, country, good, homeland_price(state, country, good),
				market.prices[good] * (1.0 - toll) - freight * state.goods[good].bulk, 0.0, toll)


# --- The homeland ---

static func homeland_price(state: GameState, country: Country, good: String) -> float:
	## What the homeland pays for a good it buys, or asks for one it sells.
	var side := "buys" if state.homeland.buys.has(good) else "sells"
	return state.homeland[side][good].price * homeland_level(state, country, good) * state.goods[good].base_price


static func homeland_level(state: GameState, country: Country, good: String) -> float:
	## 1 is the normal price. Selling a lot pushes it down. Buying a lot pushes it up.
	var buys: bool = state.homeland.buys.has(good)
	var usual: float = country.homeland_trade.get(good, 0.0) / homeland_normal(state, good)
	var bend: float = state.homeland.price_bends * (-1.0 if buys else 1.0)
	var limits: Array = state.homeland["buys_price_range" if buys else "sells_price_range"]
	return clampf(pow(maxf(usual, 0.01), bend), limits[0], limits[1])


static func homeland_normal(state: GameState, good: String) -> float:
	## How much the homeland handles each month at its normal price. It grows with the years.
	var side := "buys" if state.homeland.buys.has(good) else "sells"
	var years: float = state.calendar.year - state.rules.start.year + (state.calendar.month - 1) / 12.0
	return state.homeland[side][good].normal * pow(1.0 + state.homeland.grows_yearly, years)


# --- Trading ---

static func _carry(state: GameState, books: Dictionary, cargo: Dictionary) -> void:
	var seller: Country = cargo.seller
	var buyer: Country = cargo.buyer
	var good: String = cargo.good
	var overseas := seller == null or buyer == null
	var amount := INF
	if seller != null:
		amount = books[seller.id].spare[good]
	if buyer != null:
		amount = minf(amount, books[buyer.id].lacks[good])
	for carrier: Country in [seller, buyer]:   ## The seller's merchants get the first chance.
		if carrier == null or amount <= 0.0:
			continue
		var book: Dictionary = books[carrier.id]
		var room: float = minf(book.room, book.homeland_room) if overseas else book.room
		var part := minf(amount, room / cargo.cost)
		if part <= 0.0:
			continue
		amount -= part
		book.room -= part * cargo.cost
		book.earned += part * cargo.profit
		if overseas:
			book.homeland_room -= part * cargo.cost
		_hand_over(state, books, cargo, part)
		HospitalMechanic.take_dues(state, part * cargo.dues)
	for side: Country in [seller, buyer]:   ## What stayed behind for want of merchants.
		if side != null and amount > 0.0:
			books[side.id].missed += amount * cargo.cost
			books[side.id].missed_profit += amount * cargo.profit


static func _hand_over(state: GameState, books: Dictionary, cargo: Dictionary, amount: float) -> void:
	var seller: Country = cargo.seller
	var buyer: Country = cargo.buyer
	var good: String = cargo.good
	if seller != null:
		var market := seller.market
		market.stock[good] -= amount
		market.exported[good] += amount
		books[seller.id].spare[good] -= amount
		if good == "grain":
			market.grain_revenue += amount * cargo.cost
		if cargo.premium > 0.0:
			seller.note_money("Sole buyer deals", amount * cargo.premium)
		_record(market, buyer, amount * cargo.cost, 0)
		if buyer == null:
			books[seller.id].homeland_sold[good] = books[seller.id].homeland_sold.get(good, 0.0) + amount
	if buyer != null:
		var market := buyer.market
		market.stock[good] += amount
		market.imported[good] += amount
		books[buyer.id].lacks[good] -= amount
		buyer.note_money("Tariffs", amount * market.prices[good] * cargo.toll)
		_record(market, seller, amount * cargo.cost, 1)
		if seller == null:
			books[buyer.id].homeland_bought[good] = books[buyer.id].homeland_bought.get(good, 0.0) + amount


static func _record(market: Market, partner: Country, value: float, side: int) -> void:
	## Keeps last month's trade with each partner: [value sold to them, value bought from them].
	market.partners.get_or_add(partner.id if partner != null else HOMELAND, [0.0, 0.0])[side] += value


static func _close_book(state: GameState, country: Country, book: Dictionary) -> void:
	country.market.merchant_income = ClientTypeMechanic.trade_share(state, country, book.earned)
	country.market.merchant_room = book.room
	country.market.missed_trade = book.missed
	country.market.missed_profit = book.missed_profit
	if not country.homeland:
		return
	for good: String in state.homeland.buys:
		_remember(state, country, good, book.homeland_sold.get(good, 0.0))
	for good: String in state.homeland.sells:
		_remember(state, country, good, book.homeland_bought.get(good, 0.0))


static func _remember(state: GameState, country: Country, good: String, amount: float) -> void:
	country.homeland_trade[good] = lerpf(country.homeland_trade.get(good, 0.0), amount, state.homeland.memory)
