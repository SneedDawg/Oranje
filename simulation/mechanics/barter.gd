class_name BarterMechanic
extends RefCounted
## People on land without a state trade a few furs and other light goods for cloth, tools and weapons.
## A trading post in a province gathers all the barter within its reach, for the merchants who live beside it.
## Elsewhere the easiest market center gathers what its access allows. Barter ends when a nation takes the land.
## Province.barter: {"post": province id or "", "center": market center, "good", "amount", "worth"}, or empty.


static func run(state: GameState) -> void:
	var posts := reached_by_posts(state)
	var month := state.calendar.month - 1
	var gathered := {}   ## Market center -> coins its merchants earned.
	for province: Province in state.provinces.values():
		province.post_income = 0.0
	for province: Province in state.provinces.values():
		if province.owner != "":
			province.barter = {}
			continue
		if not gives_anything(state, province):
			continue
		var post: String = posts.get(province.id, {}).get("post", "")
		var center: String = state.provinces[post].market if post != "" else ""
		if post == "":   ## One province in twelve looks for a center again each month.
			center = province.barter.get("center", "") if province.barter.get("post", "") == "" else ""
			if not state.markets.has(center) or province.number % 12 == month:
				center = best_center(state, province)
		if not state.markets.has(center):
			province.barter = {}
			continue
		var earned := _trade(state, province, post, center)
		if post != "":
			state.provinces[post].post_income += earned
		else:
			gathered[center] = gathered.get(center, 0.0) + earned
	for center: String in gathered:
		TradeMechanic.share_out(state.markets[center], gathered[center])


static func gives_anything(state: GameState, province: Province) -> bool:
	return state.market_rules.barter.gives.has(province.ground) and not province.pops.is_empty()


static func offered(state: GameState, province: Province) -> Dictionary:
	## Good -> what its people have to give each month.
	var people := RevoltMechanic.people_in(ClaimMechanic.inhabitants(province))
	var result := {}
	var gives: Dictionary = state.market_rules.barter.gives.get(province.ground, {})
	for good: String in gives:
		result[good] = gives[good] * people
	return result


static func best_center(state: GameState, province: Province) -> String:
	var best := ""
	var most: float = state.market_rules.barter.least_access
	for id: String in state.markets:
		var access := MarketAreaMechanic.access_to(state, state.markets[id], province)
		if access > most and MarketAreaMechanic.owner_of(state, state.markets[id]) != "":
			most = access
			best = id
	return best


static func reached_by_posts(state: GameState) -> Dictionary:
	## Province without a state -> {post, days} of the nearest trading post.
	var result := {}
	for country: Country in state.countries.values():
		for province in country.provinces:
			if province.trade_works.has("post") and state.markets.has(province.market):
				var days := around(state, province)
				for id: String in days:
					if state.provinces[id].owner == "" and (not result.has(id) or days[id] < result[id].days):
						result[id] = {"post": province.id, "days": days[id]}
	return result


static func around(state: GameState, post: Province, reach := -1.0) -> Dictionary:
	## Province -> days overland, as far as a post reaches, or as many days as asked.
	if reach < 0.0:
		reach = state.market_rules.works.post[1].reach_days
	var days := {post.id: 0.0}
	var queue: Array[String] = [post.id]
	var next := 0
	while next < queue.size():
		var here := queue[next]
		next += 1
		for id in state.provinces[here].neighbours:
			var total: float = days[here] + Travel.step_days(state, here, id)
			if total <= reach and total < days.get(id, INF) - 0.001:
				days[id] = total
				queue.append(id)
	return days


static func worth_of_post(state: GameState, province: Province) -> Dictionary:
	## {coins, people}: what a post here would earn in a month, and from how many people.
	var taken := reached_by_posts(state)
	var result := {"coins": 0.0, "people": 0.0}
	var days := around(state, province)
	for id: String in days:
		var place: Province = state.provinces[id]
		if place.owner != "" or taken.has(id) and taken[id].post != province.id and taken[id].days <= days[id]:
			continue
		var goods := offered(state, place)
		for good: String in goods:
			result.coins += goods[good] * MarketMechanic.price_for_makers(state, province, good) * (1.0 - state.market_rules.barter.paid) * state.market_rules.barter.post_gathers
			result.people += RevoltMechanic.people_in(ClaimMechanic.inhabitants(place))
	return result


static func _trade(state: GameState, province: Province, post: String, center: String) -> float:
	## Moves the goods both ways and returns what the merchants earned.
	var rules: Dictionary = state.market_rules.barter
	var market: Market = state.markets[center]
	var owner := MarketAreaMechanic.owner_of(state, market)
	var share: float = rules.post_gathers if post != "" else MarketAreaMechanic.access_to(state, market, province)
	var goods := offered(state, province)
	var worth := 0.0
	for good: String in goods:
		worth += goods[good] * share * market.prices[good]
	if worth <= 0.0:
		province.barter = {}
		return 0.0
	var paid := 0.0
	for good: String in rules.takes:
		paid += market.take(good, worth * rules.paid / rules.takes.size() / market.prices[good], owner) * market.prices[good]
	var part: float = clampf(paid / (worth * rules.paid), 0.0, 1.0)   ## They give no more than they are paid for.
	var earned := 0.0
	for good: String in goods:
		var amount: float = goods[good] * share * part
		market.stock[good] += amount
		market.made[good] += amount
		earned += amount * (market.prices[good] if post == "" else MarketMechanic.price_for_makers(state, state.provinces[post], good))
		province.barter = {"post": post, "center": center, "good": good, "amount": amount, "worth": amount * market.prices[good]}
	market.note_seller(state.provinces[post].owner if post != "" else owner, worth * part)
	return maxf(0.0, earned - paid)


static func partner(state: GameState, province: Province) -> String:
	## The nation its people trade with, or "".
	if province.barter.is_empty():
		return ""
	return state.provinces[province.barter.post if province.barter.post != "" else province.barter.center].owner


static func text(state: GameState, province: Province) -> String:
	if province.barter.is_empty():
		return "Nobody comes to trade with its people." if gives_anything(state, province) else ""
	var barter := province.barter
	return "Its people barter %s %s a month, worth %d coins, at the %s of %s." % [String.num(barter.amount, 1), String(state.goods[barter.good].name).to_lower(),
		roundi(barter.worth), "trading post" if barter.post != "" else "market", state.provinces[barter.post if barter.post != "" else barter.center].name]

