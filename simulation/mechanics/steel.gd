class_name SteelMechanic
extends RefCounted
## What steel needs beyond the ordinary rules for goods and works: demand before the first steelworks stands, the one
## order that relays every railway of a nation with steel, and how computer nations start their first steelworks.
## Its jobs are in jobs.json, the Steel railway and "rails" in public_works.json.

const GOOD := "steel"
const RAILS := "steel_rails"   ## What a tech opens. See research.json.
const WORKS := "steelworks"


# --- Demand ---

static func note_demand(state: GameState) -> void:
	## Tool works and arsenals that would earn more with steel ask for it even where none is made. Otherwise its price
	## would lie at the bottom and nobody would build the first steelworks.
	var users: Array = state.jobs.keys().filter(func(job: String) -> bool: return state.jobs[job].uses.has(GOOD) and state.jobs[job].has("shares"))
	for market: Market in state.markets.values():
		var wanted := 0.0
		for province in market.provinces:
			if province.owner == "":
				continue
			for job: String in users:
				if not WorkMechanic.is_open(state, state.countries[province.owner], state.jobs[job]) or MethodMechanic.is_barred(state, province, job):
					continue
				for other in MethodMechanic.jobs_of(state, state.jobs[job].shares):
					var people := province.workers_in(other)
					if other != job and people > 0.0 and WorkMechanic.pay_for(state, province, job) > WorkMechanic.pay_for(state, province, other):
						wanted += people * state.jobs[job].uses[GOOD] * MethodMechanic.output(state, province, job)
		market.demand[GOOD] += maxf(0.0, wanted - market.stock[GOOD])


# --- Railways of steel ---

static func level(state: GameState) -> int:
	## The level of road that is only built by relaying.
	for i in state.public_works.roads.size():
		if state.public_works.roads[i].has("relay"):
			return i + 1
	return 0


static func problem(state: GameState, country: Country) -> String:
	## Why a nation cannot give the order, or "".
	if not ResearchMechanic.opened(state, country, RAILS):
		return "You must first learn %s." % MethodMechanic.tech_for(state, RAILS)
	return ""


static func relays(state: GameState, country: Country) -> bool:
	return country.steel_rails and problem(state, country) == ""


static func stretches(state: GameState, country: Country) -> Array[Dictionary]:
	## Its iron railways, the busiest first: the ones between the most people.
	var found: Array[Dictionary] = []
	var iron := level(state) - 1
	for road: Dictionary in state.roads.values():
		if road.level == iron and PublicWorksMechanic.keeper(state, road) == country.id and state.provinces[road.to].owner in ["", country.id]:
			found.append(road)
	var busy := func(road: Dictionary) -> float: return state.provinces[road.from].population() + state.provinces[road.to].population()
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return busy.call(a) > busy.call(b))
	return found


static func under_way(country: Country) -> int:
	return country.provinces.filter(func(province: Province) -> bool: return province.public_work.get("relay", false)).size()


static func at_once(state: GameState, count: int) -> int:
	var rules: Dictionary = state.public_works.rails
	return maxi(int(rules.least_at_once), ceili(count * rules.share_at_once))


static func relay(state: GameState) -> void:
	## Each month, before crews are called up: starts on the next stretches.
	for country: Country in state.countries.values():
		if not relays(state, country) or country.provinces.is_empty():
			continue
		var left := stretches(state, country)
		var busy := under_way(country)
		for road in left:
			if busy >= at_once(state, left.size()):
				break
			if _begin(state, country, road):
				busy += 1


static func _begin(state: GameState, country: Country, road: Dictionary) -> bool:
	## The end with more people sends the crews, if it has no other public work.
	var ends: Array = [state.provinces[road.from], state.provinces[road.to]]
	if ends.any(func(place: Province) -> bool: return place.public_work.get("kind", "") == "road" and place.public_work.to in [road.from, road.to]):
		return false
	ends.sort_custom(func(a: Province, b: Province) -> bool: return a.population() > b.population())
	for place: Province in ends:
		if place.owner != country.id or not place.public_work.is_empty() or RebellionMechanic.is_held(state, place.id):
			continue
		var project := PublicWorksMechanic.plan(state, place, "road", road.to if place.id == road.from else road.from)
		if country.treasury < PublicWorksMechanic.price(state, place, project):
			return false
		place.public_work = project
		return true
	return false


static func finished(state: GameState, country: Country, province: Province, to: String) -> void:
	state.log_event(country.id, "The railway from %s to %s is relaid with steel." % [province.name, state.provinces[to].name], "routine", province.id)
	if stretches(state, country).is_empty():
		state.log_event(country.id, "Every railway of %s now runs on steel." % country.name, "routine", province.id)


static func forecast(state: GameState, country: Country) -> Dictionary:
	## What relaying takes at today's prices: {count, price, steel, months}. months is -1 if no steel reaches its markets.
	var left := stretches(state, country)
	var result := {"count": left.size(), "price": 0.0, "steel": 0.0, "months": 0}
	var longest := 0.0
	var markets := {}
	for road in left:
		var place: Province = state.provinces[road.from if state.provinces[road.from].owner == country.id else road.to]
		var project := PublicWorksMechanic.plan(state, place, "road", road.to if place.id == road.from else road.from)
		result.price += PublicWorksMechanic.price(state, place, project)
		result.steel += project.goods.get(GOOD, 0.0)
		longest += maxf(1.0, project.labour_total / PublicWorksMechanic.rules_of(state, project).most_workers)
		markets[state.market_at(place)] = true
	if left.is_empty():
		return result
	var in_stock := 0.0
	var monthly := 0.0
	for market: Market in markets:
		in_stock += market.stock[GOOD]
		monthly += market.made[GOOD] + market.imported[GOOD]
	var by_crews := longest / minf(left.size(), at_once(state, left.size()))
	if in_stock < result.steel and monthly < 1.0:
		result.months = -1
	else:
		result.months = ceili(maxf(by_crews, maxf(0.0, result.steel - in_stock) / maxf(monthly, 1.0)))
	return result


# --- Computer nations ---

static func rule(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Once a year.
	if ResearchMechanic.opened(state, country, RAILS) and not country.steel_rails and _rails_pay(state, country):
		Commands.relay_railways(state, country.id, true)
	if ResearchMechanic.opened(state, country, WORKS):
		_build_works(state, country, ruler)


static func _rails_pay(state: GameState, country: Country) -> bool:
	## Whether better control and lower upkeep return the price soon enough.
	var left := stretches(state, country)
	if left.is_empty():
		return false
	var price: float = forecast(state, country).price
	if country.treasury < price / left.size() * at_once(state, left.size()):
		return false
	var now := RulerMechanic.tax_with(country, ControlMechanic.targets_of(state, country))
	for road in left:
		road.level += 1
	var better := RulerMechanic.tax_with(country, ControlMechanic.targets_of(state, country))
	for road in left:
		road.level -= 1
	var steel: Dictionary = state.public_works.roads[level(state) - 1]
	var iron: Dictionary = state.public_works.roads[level(state) - 2]
	var saved: float = (iron.upkeep - steel.upkeep) * country.effect("road_upkeep") * left.size()
	var monthly := better - now + saved
	return monthly > 0.0 and price / monthly <= state.public_works.rails.rulers_payback_years * 12.0


static func wanted_yearly(state: GameState, country: Country) -> float:
	## Steel for its rails, guns and ships in the coming year, and for the people who buy at its market.
	var total: float = state.home_market(country).demand[GOOD] * 12.0
	if relays(state, country):
		var left := stretches(state, country).size()
		total += mini(left, at_once(state, left) * 2) * state.public_works.roads[level(state) - 1].relay.goods[GOOD]
	var ship := WarRulerMechanic.best_heavy_ship(state, country)
	var wants_ship := country.provinces.any(func(place: Province) -> bool: return ship != "" and place.harbour >= state.unit_types[ship].harbour)
	for unit in state.units_of(country.id):
		wants_ship = wants_ship and unit.type != ship
		var arms: String = ArmyMechanic.kind(state, unit).get("arms", "")
		if arms == "":
			continue
		var best := EquipmentMechanic.newest(state, country, arms)
		if best != EquipmentMechanic.pattern_of(state, unit):
			total += EquipmentMechanic.about(state, best).needs.get(GOOD, 0.0) * unit.pop.size
	return total + (state.unit_types[ship].goods.get(GOOD, 0.0) if wants_ship else 0.0)


static func _build_works(state: GameState, country: Country, ruler: Dictionary) -> void:
	## One more level where the market has iron and coal, if its market makes less than the nation wants.
	var home := state.home_market(country)
	if home.made[GOOD] + PrudenceMechanic.coming(state, home, GOOD) >= wanted_yearly(state, country) / 12.0:
		return
	var spare: float = country.treasury - RulerMechanic.monthly_costs(country) * ruler.saves
	var hundred: float = state.rules.pops.normal_size
	var best: Province = null
	var most := -1.0
	for province in country.provinces:
		if state.market_at(province) != home or not Commands.can_build(state, province, WORKS) or BuildingMechanic.cost(state, WORKS, country, province) > spare:
			continue
		var way := MethodMechanic.best_job(state, province, WORKS, hundred)
		if not home.has_inputs(state.jobs[way].uses, hundred * MethodMechanic.first_pace(state, WORKS) * 0.5):   ## Half is enough. The rest follows once somebody pays for it.
			return
		if WorkMechanic.free_places(state, province, WORKS) >= hundred:   ## Those that stand there wait for workers.
			return
		var score: float = WorkMechanic.jobless(state, province, state.jobs[WORKS]["class"]) + hundred * province.slots.get(WORKS, 0) + province.population() * 0.01
		if score > most:
			most = score
			best = province
	if best != null:
		Commands.build(state, country.id, best.id, WORKS)
