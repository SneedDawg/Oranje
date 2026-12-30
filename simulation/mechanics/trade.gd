class_name TradeMechanic
extends RefCounted
## Merchants carry goods between market centers, from where they are cheap to where they are expensive, by land and sea.
## The most profitable cargoes go first, until the merchants of both markets can carry no more. Between centers of two
## nations a cargo pays dues to the owner of each center, any export duty of the nation it leaves, and the tariff of the
## nation it enters.
## A few colonies can also trade with their homeland in the Old World. See data/homeland.json.

const HOMELAND := "homeland"   ## Stands for the Old World in the trade records.


static func run(state: GameState) -> void:
	var posts := TradeWorksMechanic.foreign_posts(state)
	var books := {}   ## Market center -> what its merchants can still carry, and what it can spare or lacks
	for id: String in state.markets:
		books[id] = _open_book(state, state.markets[id], posts.get(id, []))
	_find_go_betweens(state, books)
	for country: Country in state.countries.values():
		_open_contracts(state, country, books)
	var cargoes := _find_cargoes(state, books)
	cargoes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:   ## Food for a hungry market goes first, then what a state ordered.
		return a.rank > b.rank if a.rank != b.rank else a.profit_share > b.profit_share)
	for cargo in cargoes:
		_carry(state, books, cargo)
	for country: Country in state.countries.values():
		country.trade = no_trade()
		country.partners = {}
	for id: String in state.markets:
		_close_book(state, state.markets[id], books[id])
	for id: String in state.markets:
		_pay_posts(state, books[id])
	_name_partners(state, books)
	for country: Country in state.countries.values():
		if country.trade.earned > 0.0:
			country.trade.kept = ClientTypeMechanic.trade_share(state, country, country.trade.earned) / country.trade.earned
		else:
			ClientTypeMechanic.trade_share(state, country, 0.0)
		if country.homeland:
			_remember_homeland(state, country, books)
	TradePolicyMechanic.remember_flows(state)


static func no_trade() -> Dictionary:
	## What a country's merchants earned last month, the share of it they keep, and the cargoes that stayed behind.
	return {"earned": 0.0, "kept": 1.0, "missed": 0.0}


static func each_earns(market: Market, country: String) -> float:
	## Coins for one merchant of a nation. The merchants of a market share what its cargoes earned, by what they can carry
	## and by the advantage of their nation.
	return market.earned.get(country, 0.0)


static func share_out(market: Market, coins: float) -> void:
	## Barter at a center goes to all its merchants alike.
	var people := 0.0
	var nations := {}
	for province in market.provinces:
		people += province.people_in("merchants")
		nations[province.owner] = true
	if people <= 0.0:
		return
	market.merchant_income += coins
	for id: String in nations:
		market.earned[id] = market.earned.get(id, 0.0) + coins / people


# --- Before trading ---

static func _open_book(state: GameState, market: Market, posts: Array) -> Dictionary:
	var room := 0.0
	var strength := 0.0   ## The same room, counted by the advantage of those who fill it.
	var weights := {}     ## Country id -> its part in what the market earns.
	var abroad := {}      ## Country id -> the part of that which its trading post here carries.
	var merchants := {}   ## Country id -> its merchants in this market.
	var each := {}        ## Country id -> value one of them can carry.
	for province in market.provinces:
		var people := province.people_in("merchants")
		if people <= 0.0 or province.closed:
			continue
		if not each.has(province.owner):
			each[province.owner] = _load(state, province.owner)
		merchants[province.owner] = merchants.get(province.owner, 0.0) + people
		var carried: float = people * each[province.owner] * TradeWorksMechanic.carries(state, province)
		weights[province.owner] = weights.get(province.owner, 0.0) + carried
		room += carried
	for id: String in posts:
		var carried: float = state.market_rules.foreign_post.merchants * _load(state, id)
		abroad[id] = carried
		weights[id] = weights.get(id, 0.0) + carried
		room += carried
	for id: String in weights:
		var advantage := TradeWorksMechanic.advantage(state, state.countries[id], market)
		abroad[id] = abroad.get(id, 0.0) / maxf(weights[id], 0.001)
		weights[id] *= advantage
		strength += weights[id]
	var book := {"room": room, "homeland_room": room * state.homeland.share_of_merchants, "earned": 0.0, "merchants": merchants,
		"advantage": strength / maxf(room, 0.001), "weights": weights, "abroad": abroad, "post_pay": {},
		"spare": {}, "lacks": {}, "homeland_sold": {}, "homeland_bought": {}, "sent": {}, "missed": 0.0, "missed_profit": 0.0}
	for good: String in state.goods:
		var wants := MarketMechanic.stock_wanted(state, market, good)
		var held: float = market.stock[good] if good != "grain" else MarketMechanic.grain_held(market)
		book.spare[good] = clampf(held - MarketMechanic.stock_kept(state, market, good), 0.0, market.stock[good])
		book.lacks[good] = maxf(0.0, wants - held) * state.rules.trade.fills_gap
	return book


static func _find_go_betweens(state: GameState, books: Dictionary) -> void:
	## Peoples born of trade carry more between the markets of their two parent peoples. Each book gets
	## "go_betweens", [parents, extra share of its room], and "peoples", culture -> share of everyone there.
	var born := {}   ## Culture -> its way.
	for culture: String in state.cultures:
		var way: String = state.cultures[culture].get("way", "")
		if way != "" and WaysMechanic.rules(state, way).has("between_parents"):
			born[culture] = WaysMechanic.rules(state, way)
	if born.is_empty():
		return
	for market: Market in state.markets.values():
		var peoples := {}
		var everyone := 0.0
		var merchants := 0.0
		var extra := {}
		for province in market.provinces:
			for pop in province.pops:
				everyone += pop.size
				peoples[pop.culture] = peoples.get(pop.culture, 0.0) + pop.size
				if pop.pop_class == "merchants":
					merchants += pop.size
					if born.has(pop.culture) and WaysMechanic.entry_of(state, pop).has("between_parents"):
						extra[pop.culture] = extra.get(pop.culture, 0.0) + pop.size * (born[pop.culture].between_parents - 1.0)
		for culture: String in peoples:
			peoples[culture] /= maxf(everyone, 1.0)
		books[market.center].peoples = peoples
		books[market.center].go_betweens = extra.keys().map(func(culture: String) -> Array:
			return [state.cultures[culture].parents, extra[culture] / maxf(merchants, 1.0), born[culture].parents_share])


static func _ease(books: Dictionary, carrier: Market, from: Market, to: Market) -> float:
	## How much more its merchants carry between these two markets, thanks to their go-betweens.
	var result := 1.0
	for entry: Array in books[carrier.center].get("go_betweens", []):
		var there: Dictionary = books[to.center].peoples
		var here: Dictionary = books[from.center].peoples
		for way: Array in [[entry[0][0], entry[0][1]], [entry[0][1], entry[0][0]]]:
			if here.get(way[0], 0.0) >= entry[2] and there.get(way[1], 0.0) >= entry[2]:
				result += entry[1]
				break
	return result


static func _load(state: GameState, country: String) -> float:
	## Coins of goods one of its merchants can carry in a month.
	return state.rules.merchants.trade_value_per_person * state.countries[country].effect("trade") * (1.0 - state.war_rules.sea.blockaded_trade * NavyMechanic.blockaded_share(state, country))


static func _open_contracts(state: GameState, country: Country, books: Dictionary) -> void:
	## The home market of the state takes more of an ordered good than it would by itself.
	if country.provinces.is_empty() or country.contracts.is_empty():
		return
	var home := state.home_market(country)
	country.contracts = country.contracts.filter(func(contract: Dictionary) -> bool: return state.markets.has(contract.from))
	for contract: Dictionary in country.contracts:
		contract.brought = 0.0
		contract.cost = 0.0
		if not books.has(home.center) or home.center == contract.from:
			continue
		var held: float = home.stock[contract.good] if contract.good != "grain" else MarketMechanic.grain_held(home)
		var wanted: float = MarketMechanic.stock_wanted(state, home, contract.good) + home.demand[contract.good] * state.market_rules.contracts.stock_months
		var book: Dictionary = books[home.center]
		book.lacks[contract.good] = maxf(book.lacks[contract.good], wanted - held)
		book.get_or_add("contracts", {})[contract.from + ">" + contract.good] = {"country": country, "contract": contract}


static func may_trade(state: GameState, a: Country, b: Country) -> bool:
	## War alone does not stop merchants. Embargoes and blockades do.
	return not a.embargoes.has(b.id) and not b.embargoes.has(a.id)


static func tariff(state: GameState, buyer: Country, seller: Country, good := "") -> float:
	## The share of its price a foreign good pays on entry, after treaties. A seller of null is the homeland.
	## Without a good, what most goods pay: see TradePolicyMechanic.special_goods for the others.
	var usual := TradePolicyMechanic.import_rate(state, {"tariff": buyer.tariff, "rules": buyer.trade_rules}, good)
	if state.pacts.is_empty():
		return usual
	var share := 1.0
	for pact in DiplomacyMechanic.pacts_of(state, buyer.id):
		var kind: Dictionary = state.diplomacy_rules.pacts[pact.kind]
		if pact.kind == "exemption" and good != "" and pact.good == good and pact.b == buyer.id and seller != null and pact.a == seller.id:
			return 0.0
		if not kind.has("tariff"):
			continue
		var other := DiplomacyMechanic.partner(pact, buyer.id)
		if seller != null and other == seller.id:
			share = minf(share, kind.tariff)
		elif pact.kind == "customs_union":   ## Members charge outsiders the same.
			var member: Country = state.countries[other]
			usual = maxf(usual, TradePolicyMechanic.import_rate(state, {"tariff": member.tariff, "rules": member.trade_rules}, good))
	return usual * share


static func sole_buyers(state: GameState, seller: String) -> Dictionary:
	## Good -> the only country it may be sold to abroad.
	var result := {}
	for pact: Dictionary in state.pacts.values():
		if pact.kind == "sole_buyer" and pact.b == seller:
			result[pact.good] = pact.a
	return result


static func dues(state: GameState, a: String, b: String) -> float:
	## The share of a cargo's price that each of two centers takes, given their owners. A nation and those it protects
	## take nothing from each other.
	if a == b or SubjectMechanic.bond(state, a).get("a", "") == b or SubjectMechanic.bond(state, b).get("a", "") == a:
		return 0.0
	return state.market_rules.dues


static func _find_cargoes(state: GameState, books: Dictionary) -> Array[Dictionary]:
	## Every trade that would pay. A cargo pays if the price there, less tariff, dues and freight, beats the price here.
	var cargoes: Array[Dictionary] = []
	var closed := HealthMechanic.closed_towns(state)
	var special := {}   ## "buyer>seller" -> good -> tariff, for goods with a rule of their own.
	for from: Market in state.markets.values():
		var seller: Country = state.countries[MarketAreaMechanic.owner_of(state, from)]
		var offered: Array = state.goods.keys().filter(func(good: String) -> bool: return books[from.center].spare[good] > 0.0)
		var sole := sole_buyers(state, seller.id)
		var duties := {}   ## Good -> export duty.
		for rule: Dictionary in seller.trade_rules:
			if rule.kind == "export_duty":
				duties[rule.what] = TradePolicyMechanic.export_rate(state, seller, rule.what)
		for to: Market in state.markets.values():
			var buyer: Country = state.countries[MarketAreaMechanic.owner_of(state, to)]
			if from == to or not may_trade(state, seller, buyer):
				continue
			var abroad := seller != buyer
			var freight := Routes.freight(state, from.center, to.center)
			if is_inf(freight) or not closed.is_empty() and Routes.is_closed(state, from.center, to.center, closed):
				continue
			var ways := {"light": HospitalMechanic.dues_between(state, from.center, to.center), "dues": dues(state, seller.id, buyer.id),
				"toll": 0.0, "premium": 0.0, "duty": 0.0}
			var general := 0.0
			var own: Dictionary = {}
			if abroad and not TradePolicyMechanic.is_free_port(buyer, to.center):
				general = tariff(state, buyer, seller)
				own = _special_tolls(state, special, buyer, seller)
			var kept: float = 1.0 - ways.dues - (state.market_rules.own_centers if ways.dues == 0.0 else 0.0)
			var lacks: Dictionary = books[to.center].lacks
			for good: String in offered:
				if lacks[good] <= 0.0 or abroad and (seller.export_bans.has(good) or sole.get(good, buyer.id) != buyer.id):
					continue
				ways.toll = own.get(good, general)
				ways.duty = duties.get(good, 0.0) if abroad else 0.0
				ways.premium = state.diplomacy_rules.pacts.sole_buyer.premium if abroad and sole.has(good) else 0.0
				ways.order = books[to.center].get("contracts", {}).get(from.center + ">" + good, {})
				_consider(cargoes, from, to, good, from.prices[good], to.prices[good] * (kept - ways.toll) - freight * state.goods[good].bulk, ways, state.market_rules.contracts.profit)
		if seller.homeland and not closed.has(from.center):
			_consider_homeland(state, books[from.center], cargoes, from, seller)
	return cargoes


static func _special_tolls(state: GameState, known: Dictionary, buyer: Country, seller: Country) -> Dictionary:
	var key := "%s>%s" % [buyer.id, seller.id if seller != null else HOMELAND]
	if not known.has(key):
		known[key] = {}
		for good: String in TradePolicyMechanic.special_goods(state, buyer, seller):
			known[key][good] = tariff(state, buyer, seller, good)
	return known[key]


static func _consider(cargoes: Array[Dictionary], from: Market, to: Market, good: String, cost: float, worth: float, ways := {}, least := 0.0) -> void:
	## A market of null is the homeland. ways holds shares: light and dues are paid on the cost to the light and to the
	## owner of the center it leaves, duty is an export duty on the cost, toll and dues are paid on the price to the owner of the center it enters, and premium is what a
	## sole buyer pays the seller's treasury on top of the cost.
	worth -= cost * (ways.get("light", 0.0) + ways.get("dues", 0.0) + ways.get("premium", 0.0) + ways.get("duty", 0.0))
	var order: Dictionary = ways.get("order", {})   ## A state contract: the treasury makes good what the merchants would lose.
	var loss := 0.0
	if not order.is_empty():
		loss = maxf(0.0, cost * (1.0 + least) - worth)
		worth += loss
	if worth > cost:
		cargoes.append({"from": from, "to": to, "good": good, "cost": cost, "profit": worth - cost, "profit_share": worth / cost,
			"rank": 2 if good == "grain" and to != null and MarketMechanic.grain_held(to) < to.demand.grain * 2.0 else 0 if order.is_empty() else 1,
			"order": order, "loss": loss,
			"light": cost * ways.get("light", 0.0), "dues": ways.get("dues", 0.0), "toll": ways.get("toll", 0.0), "premium": cost * ways.get("premium", 0.0), "duty": cost * ways.get("duty", 0.0)})


static func _consider_homeland(state: GameState, book: Dictionary, cargoes: Array[Dictionary], market: Market, country: Country) -> void:
	var sole := sole_buyers(state, country.id)
	var free := TradePolicyMechanic.is_free_port(country, market.center)
	var toll := 0.0 if free else tariff(state, country, null)
	var special: Dictionary = {} if free else _special_tolls(state, {}, country, null)
	for good: String in state.homeland.buys:
		if book.spare[good] > 0.0 and not country.export_bans.has(good) and not sole.has(good):
			_consider(cargoes, market, null, good, market.prices[good], homeland_price(state, country, good) - market.to_homeland * state.goods[good].bulk,
				{"duty": TradePolicyMechanic.export_rate(state, country, good)})
	for good: String in state.homeland.sells:
		if book.lacks[good] > 0.0 and homeland_has(state, good):
			_consider(cargoes, null, market, good, homeland_price(state, country, good),
				market.prices[good] * (1.0 - special.get(good, toll)) - market.to_homeland * state.goods[good].bulk, {"toll": special.get(good, toll)})


# --- The homeland ---

static func homeland_entry(state: GameState, good: String) -> Dictionary:
	## Its usual price and amount this year. Empty if it does not trade in the good yet.
	var entry: Dictionary = state.homeland["buys" if state.homeland.buys.has(good) else "sells"][good]
	return entry if state.calendar.year >= entry.get("from", 0) else entry.get("before", {})


static func homeland_has(state: GameState, good: String) -> bool:
	return not homeland_entry(state, good).is_empty()


static func homeland_price(state: GameState, country: Country, good: String) -> float:
	## What the homeland pays for a good it buys, or asks for one it sells.
	return homeland_entry(state, good).price * homeland_level(state, country, good) * state.goods[good].base_price


static func homeland_level(state: GameState, country: Country, good: String) -> float:
	## 1 is the normal price. Selling a lot pushes it down. Buying a lot pushes it up.
	var buys: bool = state.homeland.buys.has(good)
	var usual: float = country.homeland_trade.get(good, 0.0) / homeland_normal(state, good)
	var bend: float = state.homeland.price_bends * (-1.0 if buys else 1.0)
	var limits: Array = state.homeland["buys_price_range" if buys else "sells_price_range"]
	return clampf(pow(maxf(usual, 0.01), bend), limits[0], limits[1])


static func homeland_normal(state: GameState, good: String) -> float:
	## How much the homeland handles each month at its normal price. It grows with the years.
	var years: float = state.calendar.year - state.rules.start.year + (state.calendar.month - 1) / 12.0
	return homeland_entry(state, good).normal * pow(1.0 + state.homeland.grows_yearly, years)


# --- Trading ---

static func _carry(state: GameState, books: Dictionary, cargo: Dictionary) -> void:
	var from: Market = cargo.from
	var to: Market = cargo.to
	var good: String = cargo.good
	var overseas := from == null or to == null
	var amount := INF
	if from != null:
		amount = books[from.center].spare[good]
	if to != null:
		amount = minf(amount, books[to.center].lacks[good])
	if cargo.loss > 0.0:
		amount = minf(amount, maxf(0.0, cargo.order.country.treasury) / cargo.loss)
	var shares: Array[Array] = [[from, INF], [to, INF]]
	if not overseas:   ## Both sides want it. They share it by their advantage, and either takes what the other cannot carry.
		var ours: float = books[from.center].room * books[from.center].advantage
		var theirs: float = books[to.center].room * books[to.center].advantage
		var first := amount * ours / maxf(ours + theirs, 0.001)
		shares = [[from, first], [to, amount - first], [from, INF], [to, INF]]
	for share: Array in shares:
		var carrier: Market = share[0]
		if carrier == null or amount <= 0.0:
			continue
		var book: Dictionary = books[carrier.center]
		var room: float = minf(book.room, book.homeland_room) if overseas else book.room
		var weight: float = cargo.cost if overseas else cargo.cost / _ease(books, carrier, from, to)   ## Room that one unit takes.
		var part := minf(minf(amount, share[1]), room / weight)
		if part <= 0.0:
			continue
		amount -= part
		book.room -= part * weight
		book.earned += part * cargo.profit
		if overseas:
			book.homeland_room -= part * cargo.cost
		_hand_over(state, books, cargo, part)
		if not cargo.order.is_empty():
			cargo.order.contract.brought += part
			cargo.order.contract.cost += part * cargo.loss
			cargo.order.country.note_money("State contracts", -part * cargo.loss)
		HospitalMechanic.take_dues(state, part * cargo.light)
	for side: Market in [from, to]:   ## What stayed behind for want of merchants.
		if side != null and amount > 0.0:
			books[side.center].missed += amount * cargo.cost
			books[side.center].missed_profit += amount * cargo.profit


static func _hand_over(state: GameState, books: Dictionary, cargo: Dictionary, amount: float) -> void:
	var from: Market = cargo.from
	var to: Market = cargo.to
	var good: String = cargo.good
	var there := to.center if to != null else HOMELAND
	var seller: Country = state.countries[MarketAreaMechanic.owner_of(state, from)] if from != null else null
	var buyer: Country = state.countries[MarketAreaMechanic.owner_of(state, to)] if to != null else null
	if seller != buyer:
		TradePolicyMechanic.note_flow(seller, buyer, good, amount * (to.prices[good] if to != null else cargo.cost))
	if from != null:
		var book: Dictionary = books[from.center]
		var owner := seller
		from.stock[good] -= amount
		from.exported[good] += amount
		book.spare[good] -= amount
		if good == "grain":
			from.grain_revenue += amount * cargo.cost
		if cargo.premium > 0.0:
			owner.note_money("Sole buyer deals", amount * cargo.premium)
		if cargo.duty > 0.0:
			owner.note_money("Export duties", amount * cargo.duty)
		if cargo.dues > 0.0:
			owner.note_money("Market dues", amount * cargo.cost * cargo.dues)
		book.sent[there] = book.sent.get(there, 0.0) + amount * cargo.cost
		if to == null:
			book.homeland_sold[good] = book.homeland_sold.get(good, 0.0) + amount
	if to != null:
		var book: Dictionary = books[to.center]
		var owner := buyer
		to.stock[good] += amount
		to.imported[good] += amount
		book.lacks[good] -= amount
		if cargo.toll > 0.0:
			owner.note_money("Tariffs", amount * to.prices[good] * cargo.toll)
		if cargo.dues > 0.0:
			owner.note_money("Market dues", amount * to.prices[good] * cargo.dues)
		if from == null:
			book.homeland_bought[good] = book.homeland_bought.get(good, 0.0) + amount
			book.homeland_value = book.get("homeland_value", 0.0) + amount * cargo.cost


# --- After trading ---

static func _close_book(state: GameState, market: Market, book: Dictionary) -> void:
	market.merchant_income = book.earned
	market.merchant_room = book.room
	market.missed_trade = book.missed
	market.missed_profit = book.missed_profit
	market.earned = {}
	var all := 0.0
	for id: String in book.merchants:
		all += book.merchants[id]
	var strength := 0.0
	for id: String in book.weights:
		strength += book.weights[id]
	for id: String in book.weights:
		var part: float = book.earned * book.weights[id] / maxf(strength, 0.001)
		state.countries[id].trade.earned += part
		book.post_pay[id] = part * book.abroad[id]
		if book.merchants.has(id):
			market.earned[id] = part * (1.0 - book.abroad[id]) / book.merchants[id]
	if all <= 0.0:   ## Nobody to carry anything: the owner of the center should hear of it.
		state.countries[MarketAreaMechanic.owner_of(state, market)].trade.missed += book.missed
	for id: String in book.merchants:
		state.countries[id].trade.missed += book.missed * book.merchants[id] / all


static func _pay_posts(state: GameState, book: Dictionary) -> void:
	## What a trading post abroad earned goes to the merchants of its nation who live in its home market.
	for id: String in book.post_pay:
		if book.post_pay[id] <= 0.0:
			continue
		var home := state.home_market(state.countries[id])
		var people := 0.0
		for province in home.provinces:
			if province.owner == id:
				people += province.people_in("merchants")
		if people > 0.0:
			home.earned[id] = home.earned.get(id, 0.0) + book.post_pay[id] / people
		else:
			state.countries[id].note_money("Trading posts", book.post_pay[id])


static func _name_partners(state: GameState, books: Dictionary) -> void:
	## Goods lose their names in a market, so whoever sells there is taken to sell to all who buy there, in equal measure.
	## Cargoes from another market come from everyone who sells in that one.
	var sellers := {}   ## Center -> country id -> share of what is sold there.
	var buyers := {}
	for market: Market in state.markets.values():
		sellers[market.center] = _shares(state, market, market.sellers)
		buyers[market.center] = _shares(state, market, market.buyers)
	for market: Market in state.markets.values():
		var made := 0.0
		for value: float in market.sellers.values():
			made += value
		var bought := 0.0
		for value: float in market.buyers.values():
			bought += value
		var brought: float = books[market.center].get("homeland_value", 0.0)
		for from: String in books:
			brought += books[from].sent.get(market.center, 0.0)
		_share_value(state, sellers[market.center], buyers[market.center], bought * made / maxf(made + brought, 0.001))
		for there: String in books[market.center].sent:
			_share_value(state, sellers[market.center], {HOMELAND: 1.0} if there == HOMELAND else buyers[there], books[market.center].sent[there])
		_share_value(state, {HOMELAND: 1.0}, buyers[market.center], books[market.center].get("homeland_value", 0.0))


static func _shares(state: GameState, market: Market, values: Dictionary) -> Dictionary:
	var all := 0.0
	for value: float in values.values():
		all += value
	if all <= 0.0:
		return {MarketAreaMechanic.owner_of(state, market): 1.0}
	var result := {}
	for id: String in values:
		result[id] = values[id] / all
	return result


static func _share_value(state: GameState, sellers: Dictionary, buyers: Dictionary, value: float) -> void:
	if value <= 0.0:
		return
	for a: String in sellers:
		for b: String in buyers:
			if a == b:
				continue
			var part: float = value * sellers[a] * buyers[b]
			if a != HOMELAND:
				state.countries[a].partners.get_or_add(b, [0.0, 0.0])[0] += part
			if b != HOMELAND:
				state.countries[b].partners.get_or_add(a, [0.0, 0.0])[1] += part


static func _remember_homeland(state: GameState, country: Country, books: Dictionary) -> void:
	var sold := {}
	var bought := {}
	for id: String in books:
		if state.provinces[id].owner == country.id:
			for good: String in books[id].homeland_sold:
				sold[good] = sold.get(good, 0.0) + books[id].homeland_sold[good]
			for good: String in books[id].homeland_bought:
				bought[good] = bought.get(good, 0.0) + books[id].homeland_bought[good]
	for good: String in state.homeland.buys:
		_remember(state, country, good, sold.get(good, 0.0))
	for good: String in state.homeland.sells:
		_remember(state, country, good, bought.get(good, 0.0))


static func _remember(state: GameState, country: Country, good: String, amount: float) -> void:
	country.homeland_trade[good] = lerpf(country.homeland_trade.get(good, 0.0), amount, state.homeland.memory)
