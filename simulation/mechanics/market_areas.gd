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
	measure_due(state)
	check_provinces(state)


static func measure_due(state: GameState) -> void:
	var month := state.calendar.month - 1
	var number := 0
	for market: Market in state.markets.values():
		if number % 12 == month:
			measure(state, market)
		number += 1


static func check_provinces(state: GameState) -> void:
	var month := state.calendar.month - 1
	var moves := {}
	for province: Province in state.province_list():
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
	var all_provs := state.province_list()
	var most := 0
	for province in all_provs:
		most = maxi(most, province.number)
	market.days.resize(most + 1)
	market.days.fill(INF)
	market.boarded.resize(most + 1)
	market.boarded.fill("")
	market.landed.resize(most + 1)
	market.landed.fill("")
	market.days[center.number] = 0.0
	_spread(state, market, [center.id])

	var provinces := state.provinces
	var sea_tiles := state.sea_tiles
	var harbours: Array = state.public_works.harbours
	var port_map := state.ports
	var ports := {}   ## Sea tile -> the coast there that is reached first.
	var port_aboard := {}
	for coast: String in port_map:
		var tile: String = port_map[coast]
		var prov: Province = provinces[coast]
		var aboard: float = market.days[prov.number] + float(harbours[prov.harbour].loading_days) * 0.5
		port_aboard[coast] = aboard
		if not ports.has(tile) or aboard < port_aboard[ports[tile]]:
			ports[tile] = coast
	var tried: Array = []
	for coast: String in ports.values():
		if port_aboard[coast] < INF:
			tried.append(coast)
	tried.sort_custom(func(a: String, b: String) -> bool: return port_aboard[a] < port_aboard[b])
	var reached: Array[String] = []
	var reached_set := {}
	var chosen := tried.slice(0, int(state.market_rules.ports_tried))
	if not chosen.is_empty():
		var sea := state.sea
		var sea_far := state.sea_far
		var ship_speed := Routes.ship_speed(state, owner)
		# Precompute per-port metadata once for all chosen origins.
		var to_list: Array[String] = []
		var to_nums: PackedInt32Array = PackedInt32Array()
		var to_tiles: PackedStringArray = PackedStringArray()
		var to_tp: PackedFloat32Array = PackedFloat32Array()
		var to_load: PackedFloat32Array = PackedFloat32Array()
		var tile_slow := {}
		for coast: String in port_map:
			var tile: String = port_map[coast]
			var prov: Province = provinces[coast]
			to_list.append(coast)
			to_nums.append(prov.number)
			to_tiles.append(tile)
			to_tp.append(float(sea_tiles[tile].coasts[coast]))
			to_load.append(float(harbours[prov.harbour].loading_days))
			if not tile_slow.has(tile):
				tile_slow[tile] = PresenceMechanic.slowness(state, owner, tile)
		var to_weighted: PackedFloat32Array = PackedFloat32Array()
		to_weighted.resize(to_list.size())
		for i in to_list.size():
			to_weighted[i] = to_tp[i] * float(tile_slow[to_tiles[i]])
		var days_arr := market.days
		var boarded_arr := market.boarded
		var landed_arr := market.landed
		for from: String in chosen:
			var from_prov: Province = provinces[from]
			var from_num := from_prov.number
			var before: float = days_arr[from_num]
			if boarded_arr[from_num] != "":
				continue
			var from_tile: String = port_map[from]
			var from_tp: float = float(sea_tiles[from_tile].coasts[from])
			var from_weighted: float = from_tp * float(tile_slow[from_tile])
			var from_load: float = float(harbours[from_prov.harbour].loading_days)
			var easiest: Dictionary = PresenceMechanic._easiest_ways(state, owner, from_tile)
			var far_from: Dictionary = sea_far[from_tile]
			var sea_from: Dictionary = sea.get(from, {})
			for i in to_list.size():
				var to := to_list[i]
				if to == from:
					continue
				var dist_sea: Variant = sea_from.get(to)
				if dist_sea == null or dist_sea == INF:
					continue
				var number := to_nums[i]
				var to_tile := to_tiles[i]
				var units: float = from_weighted + to_weighted[i] + easiest.get(to_tile, INF)
				var by_tiles: float = from_tp + far_from.get(to_tile, INF) + to_tp[i]
				var sail: float = units * minf(1.0, float(dist_sea) / maxf(by_tiles, 1.0)) / ship_speed
				var total: float = before + maxf(1.0, sail) + (from_load + to_load[i]) * 0.5
				if total < days_arr[number]:
					days_arr[number] = total
					boarded_arr[number] = from
					landed_arr[number] = to
					if not reached_set.has(to):
						reached_set[to] = true
						reached.append(to)
		market.days = days_arr
		market.boarded = boarded_arr
		market.landed = landed_arr
	_spread(state, market, reached)

	market.to_homeland = INF
	var freight: float = state.homeland.freight
	var per_unit: float = state.homeland.freight_per_map_unit
	var between_day: float = state.market_rules.between_centers_a_day
	for coast: String in state.to_west_edge:
		market.to_homeland = minf(market.to_homeland, freight + per_unit * state.to_west_edge[coast]
			+ market.days[provinces[coast].number] * between_day)
	for province in market.provinces:
		province.haul = haul_to(state, market, province)


static func _aboard(state: GameState, market: Market, coast: String) -> float:
	return market.days[state.provinces[coast].number] + Seas.loading_days(state, coast) / 2.0


static func _spread(state: GameState, market: Market, queue: Array) -> void:
	## Goes on overland from the provinces in the queue using Dijkstra, as long as the way gets shorter.
	if queue.is_empty():
		return
	var provinces := state.provinces
	var days_arr := market.days
	var boarded_arr := market.boarded
	var landed_arr := market.landed
	var roads := state.roads
	var boat_ways := state.boat_ways
	var has_fast_ways := not roads.is_empty() or not boat_ways.is_empty()
	var road_entries: Array = state.public_works.roads
	var boats_speed: float = state.water_rules.boats_speed
	var open_days := state.open_days
	var heap_d: Array[float] = []
	var heap_p: Array[Province] = []
	for id: String in queue:
		var prov: Province = provinces[id]
		var d := days_arr[prov.number]
		var idx := heap_p.size()
		heap_d.append(d)
		heap_p.append(prov)
		while idx > 0:
			var parent := (idx - 1) >> 1
			if heap_d[parent] <= d:
				break
			heap_d[idx] = heap_d[parent]
			heap_p[idx] = heap_p[parent]
			idx = parent
		heap_d[idx] = d
		heap_p[idx] = prov
	while not heap_p.is_empty():
		var here: Province = heap_p[0]
		var so_far: float = heap_d[0]
		var last_idx := heap_p.size() - 1
		if last_idx > 0:
			heap_p[0] = heap_p[last_idx]
			heap_d[0] = heap_d[last_idx]
		heap_p.resize(last_idx)
		heap_d.resize(last_idx)
		if last_idx > 0:
			var idx := 0
			while true:
				var left := idx * 2 + 1
				if left >= last_idx:
					break
				var smallest := left
				var right := left + 1
				if right < last_idx and heap_d[right] < heap_d[left]:
					smallest = right
				if heap_d[idx] <= heap_d[smallest]:
					break
				var tmp_d := heap_d[idx]
				var tmp_p := heap_p[idx]
				heap_d[idx] = heap_d[smallest]
				heap_p[idx] = heap_p[smallest]
				heap_d[smallest] = tmp_d
				heap_p[smallest] = tmp_p
				idx = smallest
		var here_num := here.number
		if so_far > days_arr[here_num] + 0.0005:
			continue
		var here_id := here.id
		var here_boarded := boarded_arr[here_num]
		var here_landed := landed_arr[here_num]
		var cached_open: Variant = open_days.get(here_id)
		for id in here.neighbours:
			var nb: Province = provinces[id]
			var number := nb.number
			var base_days: float
			if cached_open != null and cached_open.has(id):
				base_days = cached_open[id]
			else:
				base_days = Travel.days_without_road(state, here_id, id)
				cached_open = open_days[here_id]
			var speed := 1.0
			if has_fast_ways:
				var key := here_id + "+" + id if here_id < id else id + "+" + here_id
				var road: Variant = roads.get(key)
				if road != null:
					var lvl: int = road.get("level", 0)
					if lvl > 0:
						speed = road_entries[lvl - 1].speed
				if boat_ways.has(key):
					speed = maxf(speed, boats_speed)
			var total := so_far + base_days / speed
			if total < days_arr[number] - 0.001:
				days_arr[number] = total
				boarded_arr[number] = here_boarded
				landed_arr[number] = here_landed
				var pidx := heap_p.size()
				heap_d.append(total)
				heap_p.append(nb)
				while pidx > 0:
					var parent := (pidx - 1) >> 1
					if heap_d[parent] <= total:
						break
					heap_d[pidx] = heap_d[parent]
					heap_p[pidx] = heap_p[parent]
					pidx = parent
				heap_d[pidx] = total
				heap_p[pidx] = nb
	market.days = days_arr
	market.boarded = boarded_arr
	market.landed = landed_arr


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

