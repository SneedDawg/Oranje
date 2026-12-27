class_name Routes
extends RefCounted
## How far apart places are, over land and by sea. Goods, people and soldiers all use this.


static func is_coast(state: GameState, province: String) -> bool:
	return state.sea.has(province)


static func is_harbour(state: GameState, province: String) -> bool:
	## Docks or better, where ships can load at a quay.
	return state.provinces[province].harbour >= 2


static func at_sea(state: GameState, from: String, to: String) -> float:
	## Map units along the shipping lanes. INF when there is no way by sea.
	return state.sea.get(from, {}).get(to, INF)


static func sailing_days(state: GameState, from: String, to: String, country := "") -> int:
	## Time on the water, without loading. country: whose ships.
	return maxi(1, ceili(at_sea(state, from, to) / ship_speed(state, country)))


static func ship_speed(state: GameState, country := "") -> float:
	## Map units a day. Without a country, for ships that have learned nothing new.
	return state.rules.travel.sea_units_a_day * (state.countries[country].effect("ship_speed") if state.countries.has(country) else 1.0)


static func step(state: GameState, from: String, to: String) -> float:
	## How hard it is to go overland from a province to its neighbour. 1 is an ordinary march of
	## days_per_march. Marching, supply lines and overland freight all use this. Ground and roads decide it: see Travel.
	return Travel.step_days(state, from, to) / state.public_works.travel.ordinary_step_days


static func steps_from(state: GameState, country: String, may_pass: Callable) -> Dictionary:
	## Province -> the easiest way there overland from anywhere in a country, counted with step().
	var steps := {}
	var queue: Array[String] = []
	for province in state.provinces_of(country):
		steps[province.id] = 0.0
		queue.append(province.id)
	var next := 0
	while next < queue.size():
		var here := queue[next]
		next += 1
		for neighbour: String in state.provinces[here].neighbours:
			var total: float = steps[here] + step(state, here, neighbour)
			if total < steps.get(neighbour, INF) and may_pass.call(neighbour):
				steps[neighbour] = total
				queue.append(neighbour)
	return steps


# --- Between markets ---

static func freight(state: GameState, a: String, b: String) -> float:
	## What it costs to carry one unit of bulk 1 between two market centers.
	var way := _way(state, a, b)
	return (state.market_rules.loading + way.days * state.market_rules.between_centers_a_day) * HospitalMechanic.danger(state, a, b) * _checks(state, way.from) * _checks(state, way.to)


static func _checks(state: GameState, port: String) -> float:
	## Ships wait at a quarantine station, which makes freight more expensive. port may be empty.
	return 1.0 + TradeWorksMechanic.rules(state, state.provinces[port], "quarantine").freight if port != "" else 1.0


static func is_closed(state: GameState, a: String, b: String, closed: Dictionary) -> bool:
	## Whether goods between two centers would pass through a town that is closed for sickness.
	var way := _way(state, a, b)
	return closed.has(a) or closed.has(b) or closed.has(way.from) or closed.has(way.to)


static func _way(state: GameState, a: String, b: String) -> Dictionary:
	## {days, from, to}, by whichever nation's ships know the water better. from and to are the coasts of the voyage, or empty.
	var there: Market = state.markets[a]
	var number: int = state.provinces[b].number
	var back: Market = state.markets[b]
	var other: int = state.provinces[a].number
	if back.days[other] < there.days[number]:
		return {"days": back.days[other], "from": back.boarded[other], "to": back.landed[other]}
	return {"days": there.days[number], "from": there.boarded[number], "to": there.landed[number]}


static func passes(state: GameState, a: String, b: String, island: String, detour: float) -> bool:
	## Whether goods between two market centers go by sea, and near enough to an island that calling there
	## would make the voyage at most "detour" times as long.
	var way := _way(state, a, b)
	return way.from != "" and at_sea(state, way.from, island) + at_sea(state, island, way.to) <= at_sea(state, way.from, way.to) * detour
