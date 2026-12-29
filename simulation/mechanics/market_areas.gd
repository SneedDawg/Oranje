class_name MarketAreaMechanic
extends RefCounted
## Which market each province belongs to: the one whose center is easiest to reach, whoever owns it.
## Carrying goods to and from the center costs money for every day on the way. Good roads and harbours, and the
## presence of the center's owner at sea, shorten the way. An embargo between the owner of a province and the owner
## of its center shuts the province out. It goes to the next market, or opens a small one of its own.


static func begin(state: GameState) -> void:
	## Opens the markets of a new game. Goods and prices follow in DataLoader.
	for id: String in state.market_rules.centers:
		if state.provinces.has(id) and state.provinces[id].owner != "":
			_open(state, id)
	var shut_out: Array[Province] = []
	for province: Province in state.provinces.values():
		if province.owner == "":
			continue
		var best := best_for(state, province)
		if best != "":
			join(state, province, best)
		else:
			shut_out.append(province)
	_shelter(state, shut_out, false)
	for market: Market in state.markets.values():
		update_size(state, market)


# --- Each month ---

static func start_month(state: GameState) -> void:
	## Before anyone works or shops: moves the provinces that an embargo shut out and closes markets nobody needs.
	for id: String in state.markets.keys():
		var market: Market = state.markets[id]
		if _is_outgrown(state, market):
			_close(state, market)
	TradeWorksMechanic.review_centers(state)
	var shut_out: Array[Province] = []
	for province: Province in state.provinces.values():
		if province.owner != "" and not is_open_to(state, state.markets.get(province.market), province.owner):
			shut_out.append(province)
	_find_places(state, shut_out)
	for id: String in state.markets.keys():
		if state.markets[id].provinces.is_empty():
			state.markets.erase(id)
	for market: Market in state.markets.values():
		update_size(state, market)
		OrdersMechanic.start_month(state, market)


static func run(state: GameState) -> void:
	## Each month one province in twelve looks again for the easiest market, and one market in twelve measures its roads again.
	for id: String in state.markets.keys():
		measure_in_turn(state, id)
	move_provinces(state)


static func measure_in_turn(state: GameState, id: String) -> void:
	## Step 1, for one market.
	if state.markets.has(id) and state.markets.keys().find(id) % 12 == state.calendar.month - 1:
		measure(state, state.markets[id])


static func move_provinces(state: GameState) -> void:
	## Step 2.
	var month := state.calendar.month - 1
	var moves := {}
	for province: Province in state.provinces.values():
		if province.owner == "" or province.number % 12 != month or province.market == province.id:
			continue
		var best := best_for(state, province)
		if best == "" or best == province.market:
			continue
		var now: float = felt_days(state, state.markets[province.market], province)
		var margin: float = state.market_rules.move_if_easier_by_days
		if owner_of(state, state.markets[best]) == province.owner and push(state, state.markets[province.market], province) > 0.0:
			margin = 0.0   ## The trade law brings provinces home as soon as it can.
		if felt_days(state, state.markets[best], province) <= now - margin:
			_change(state, province, best, moves)
	_tell(state, moves)
	for market: Market in state.markets.values():
		if market.local:
			_look_beyond(state, market)


# --- How far a market reaches ---

static func owner_of(state: GameState, market: Market) -> String:
	## The nation that holds the center.
	return state.provinces[market.center].owner


static func is_open_to(state: GameState, market: Market, country: String) -> bool:
	if market == null:
		return false
	var owner := owner_of(state, market)
	return owner != "" and (owner == country or TradeMechanic.may_trade(state, state.countries[country], state.countries[owner]))


static func days_to(market: Market, province: Province) -> float:
	return market.days[province.number]


static func push(state: GameState, market: Market, province: Province) -> float:
	## Days by which the trade law makes a foreign center seem further away. Friends in a customs union and overlords do
	## not count as foreign. Over water the law works only as well as the nation holds the sea where the ships call.
	var owner := owner_of(state, market)
	if owner == province.owner or owner == "" or province.owner == "":
		return 0.0
	var days: float = state.laws.trade[state.countries[province.owner].trade_law].pushes_away
	if days == 0.0 or SubjectMechanic.bond(state, province.owner).get("a", "") == owner or DiplomacyMechanic.has_pact(state, owner, province.owner, "customs_union"):
		return 0.0
	var landed := market.landed[province.number]
	return days if landed == "" else days * PresenceMechanic.of(state, province.owner, Seas.port(state, landed))


static func felt_days(state: GameState, market: Market, province: Province) -> float:
	## What a province compares when it chooses a market.
	return days_to(market, province) + push(state, market, province)


static func haul_to(state: GameState, market: Market, province: Province) -> float:
	## Coins to carry one unit of bulk 1 between a province and the center.
	return days_to(market, province) * state.market_rules.carrying_a_day


static func access(state: GameState, province: Province) -> float:
	## Share of the price of grain that is left after carrying it to the center.
	return access_to(state, state.market_at(province), province) if province.market != "" else 0.0


static func access_to(state: GameState, market: Market, province: Province) -> float:
	var grain: Dictionary = state.goods.grain
	return clampf(1.0 - haul_to(state, market, province) * grain.bulk / grain.base_price, 0.0, 1.0)


static func best_for(state: GameState, province: Province, with_local := false, without := "") -> String:
	## The easiest market that is open to the owner of a province, or "" if none is within reach. Local markets only
	## take in others who are shut out as well.
	var best := ""
	var least := INF
	for id: String in state.markets:
		var market: Market = state.markets[id]
		if id == without or market.local and id != province.id and not (with_local and owner_of(state, market) == province.owner):
			continue
		if days_to(market, province) >= least or access_to(state, market, province) <= 0.0 or not is_open_to(state, market, province.owner):
			continue
		var felt := felt_days(state, market, province)
		if felt < least:
			least = felt
			best = id
	return best


static func measure(state: GameState, market: Market) -> void:
	## Works out the way from a center to every province: overland across any border, or by sea on ships that know the
	## water as well as the owner of the center does. One voyage is enough, because sailing twice only adds loading.
	var center: Province = state.provinces[market.center]
	var owner := center.owner
	var most := 0
	for province: Province in state.provinces.values():
		most = maxi(most, province.number)
	market.days.resize(most + 1)
	market.days.fill(INF)
	market.boarded.resize(most + 1)
	market.boarded.fill("")
	market.landed.resize(most + 1)
	market.landed.fill("")
	market.days[center.number] = 0.0
	_spread(state, market, [center.id])

	var numbers := {}   ## Coast -> number of its province.
	var loading := {}   ## Coast -> days ships need to load there.
	var aboard := {}    ## Coast -> days until a cargo from the center is on board there.
	var ports := {}     ## Sea tile -> the coast there that is reached first.
	for coast: String in state.ports:
		var tile: String = state.ports[coast]
		numbers[coast] = state.provinces[coast].number
		var mouth_cut: float = 1.0 - float(state.market_rules.hub.river_mouth_loading) if TradeWorksMechanic.is_river_mouth(state, state.provinces[coast]) else 1.0
		loading[coast] = Seas.loading_days(state, coast) * mouth_cut
		aboard[coast] = market.days[numbers[coast]] + loading[coast] / 2.0
		if not ports.has(tile) or aboard[coast] < aboard[ports[tile]]:
			ports[tile] = coast
	var tried: Array = ports.values().filter(func(coast: String) -> bool: return aboard[coast] < INF)
	tried.sort_custom(func(a: String, b: String) -> bool: return aboard[a] < aboard[b])
	var reached := {}   ## The coasts where the way by sea is shorter, in the order they were found.
	var speed := Routes.ship_speed(state, owner)
	for from: String in tried.slice(0, int(state.market_rules.ports_tried)):
		var before: float = market.days[numbers[from]]
		if market.boarded[numbers[from]] != "":
			continue
		var ways := PresenceMechanic.ways_from(state, owner, from)
		for to: String in ways:
			if to == from:
				continue
			var number: int = numbers[to]
			var total: float = before + (maxf(1.0, ways[to] / speed) + (loading[from] + loading[to]) / 2.0)   ## The same as Travel.sea_days.
			if total < market.days[number]:
				market.days[number] = total
				market.boarded[number] = from
				market.landed[number] = to
				reached[to] = true
	_spread(state, market, reached.keys())

	market.to_homeland = INF
	for coast: String in state.to_west_edge:
		market.to_homeland = minf(market.to_homeland, state.homeland.freight + state.homeland.freight_per_map_unit * state.to_west_edge[coast]
			+ market.days[state.provinces[coast].number] * state.market_rules.between_centers_a_day)
	for province in market.provinces:
		province.haul = haul_to(state, market, province)


static func _spread(state: GameState, market: Market, queue: Array) -> void:
	## Goes on overland from the provinces in the queue, as long as the way gets shorter.
	var next := 0
	while next < queue.size():
		var here: Province = state.provinces[queue[next]]
		next += 1
		var so_far := market.days[here.number]
		var steps := Travel.steps_from(state, here.id)
		for id: String in steps:
			var number: int = state.provinces[id].number
			var total: float = so_far + steps[id]
			if total < market.days[number] - 0.001:
				market.days[number] = total
				market.boarded[number] = market.boarded[here.number]
				market.landed[number] = market.landed[here.number]
				queue.append(id)


# --- Changing markets ---

static func new_owner(state: GameState, province: Province) -> void:
	## Called by GameState.give_province. Land without a state has no market, and newly won land joins one at once.
	if state.markets.is_empty():
		return   ## The game is still being set up.
	if province.owner == "":
		leave(state, province)
	elif not is_open_to(state, state.markets.get(province.market), province.owner):
		_find_places(state, [province])


static func join(state: GameState, province: Province, id: String) -> void:
	## Its people bring their part of the goods in the old market with them, and the grain they harvested.
	var market: Market = state.markets[id]
	var old: Market = state.markets.get(province.market)
	if old != null:
		var part := province.population() / maxf(people_of(old), 1.0)
		var grain := province.harvest_share
		leave(state, province)
		for good: String in old.stock:
			var moved: float = old.stock[good] * clampf(grain if good == "grain" else part, 0.0, 1.0)
			old.stock[good] -= moved
			market.stock[good] += moved
			if good == "grain" and moved > 0.0:
				add_harvest(market, province, moved)
	market.provinces.append(province)
	province.market = id
	province.haul = haul_to(state, market, province)


static func leave(state: GameState, province: Province) -> void:
	var market: Market = state.markets.get(province.market)
	province.market = ""
	province.haul = 0.0
	province.near = {}
	if market == null:
		return
	market.provinces.erase(province)
	var rest := 1.0 - province.harvest_share
	province.harvest_share = 0.0
	if rest > 0.001:
		for other in market.provinces:
			other.harvest_share /= rest


static func add_harvest(market: Market, province: Province, grain: float) -> void:
	## Everyone's part in the sales of grain follows from what each brought to the store.
	if grain <= 0.0 or market.stock.grain <= 0.0:
		return
	var share: float = minf(1.0, grain / market.stock.grain)
	for other in market.provinces:
		other.harvest_share *= 1.0 - share
	province.harvest_share += share


static func _change(state: GameState, province: Province, id: String, moves: Dictionary) -> void:
	## Moves a province, and notes it if a foreign market gains or loses it. moves is for _tell.
	var old := province.market
	join(state, province, id)
	if old == "" or old == id:
		return
	var from: String = state.provinces[old].owner
	var to: String = state.provinces[id].owner
	if from != to and province.owner in [from, to]:
		moves.get_or_add([province.owner, old, id], []).append(province)


static func _tell(state: GameState, moves: Dictionary) -> void:
	## One line for all provinces of a nation that went the same way.
	for way: Array in moves:
		var names: Array = moves[way].map(func(province: Province) -> String: return province.name)
		if names.size() > 4:
			names = names.slice(0, 3) + ["%d other provinces" % (names.size() - 3)]
		state.log_event(way[0], "%s now %s at the market of %s. Before, the market was %s." % [Chronicle.join_words(names), "trades" if moves[way].size() == 1 else "trade",
			state.provinces[way[2]].name, state.provinces[way[1]].name], "market", moves[way][0].id)


static func _find_places(state: GameState, shut_out: Array[Province]) -> void:
	## Each goes to the best market still open to it. Those who find none open one of their own.
	var stranded: Array[Province] = []
	var moves := {}
	for province in shut_out:
		var best := best_for(state, province, true)
		if best != "" and access_to(state, state.markets[best], province) > state.market_rules.least_access:
			_change(state, province, best, moves)
		else:
			stranded.append(province)
	_tell(state, moves)
	_shelter(state, stranded)


static func _shelter(state: GameState, stranded: Array[Province], tell := true) -> void:
	## Neighbours of one nation share a local market in their largest town.
	var left := {}
	for province in stranded:
		left[province.id] = province
	while not left.is_empty():
		var group: Array[Province] = [left.values()[0]]
		left.erase(group[0].id)
		var next := 0
		while next < group.size():
			for id in group[next].neighbours:
				if left.has(id) and left[id].owner == group[0].owner:
					group.append(left[id])
					left.erase(id)
			next += 1
		var town := group[0]
		for province in group:
			if province.population() > town.population():
				town = province
		var market := _open(state, town.id)
		market.local = true
		if state.markets.has(town.market):
			market.prices = state.markets[town.market].prices.duplicate()
		for province in group:
			join(state, province, town.id)
		if tell:
			state.log_event(town.owner, "%s has opened a local market, because no other market within reach is open to it. It serves %d %s." % [
				town.name, group.size(), "province" if group.size() == 1 else "provinces"], "market", town.id)


static func open_new(state: GameState, province: Province) -> Market:
	## Opens a market where none was, with the prices its people know. Goods come with the provinces that join.
	var old: Market = state.markets.get(province.market)
	var market := _open(state, province.id)
	if old != null:
		market.prices = old.prices.duplicate()
	return market


static func _open(state: GameState, id: String) -> Market:
	var market := Market.new()
	market.center = id
	market.setup(state.goods)
	for good: String in market.stock:
		market.stock[good] = 0.0
	state.markets[id] = market
	measure(state, market)
	return market


static func _close(state: GameState, market: Market) -> void:
	## A local market sends its provinces to better ones. start_month removes it once it is empty.
	var center: Province = state.provinces[market.center]
	state.log_event(center.owner, "The local market of %s has closed. Its people trade at a better one now." % center.name, "market", center.id)
	for province: Province in market.provinces.duplicate():
		var best := best_for(state, province, true, market.center)
		if best != "":
			join(state, province, best)


static func _look_beyond(state: GameState, market: Market) -> void:
	## Counts how long a proper market has been open to the town that opened this one.
	var town: Province = state.provinces[market.center]
	var found := false
	for id: String in state.markets:
		var other: Market = state.markets[id]
		if not other.local and is_open_to(state, other, town.owner) and access_to(state, other, town) > state.market_rules.least_access:
			found = true
	if not found:
		market.better_since = -1
	elif market.better_since < 0:
		market.better_since = PoliticsMechanic.months(state)


static func _is_outgrown(state: GameState, market: Market) -> bool:
	return market.local and market.better_since >= 0 and PoliticsMechanic.months(state) - market.better_since >= state.market_rules.local_closes_after_months


static func people_of(market: Market) -> float:
	var people := 0.0
	for province in market.provinces:
		people += province.population()
	return people


static func update_size(state: GameState, market: Market) -> void:
	market.size = people_of(market) / state.rules.start.stocks_are_for_people

