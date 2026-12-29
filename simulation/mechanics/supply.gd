class_name SupplyMechanic
extends RefCounted
## Feeds and arms the army. A unit eats, in this order: what it forages, if it has been told to or stands on enemy land;
## what reaches it from the market where it stands, or that of the capital; the stores of supply units beside it; and its ship's rations.
## Marching makes everyone eat more.


static func run(state: GameState) -> void:
	## Before the market opens. What soldiers buy for themselves follows in MarketMechanic.
	var recover: float = state.rules.armies.larder_recovers_monthly
	for province: Province in state.provinces.values():
		province.ships_loaded = 0
		province.taken_by_army = 0.0
		if province.plundered > 0.0:
			province.plundered = maxf(0.0, province.plundered - recover)
	if state.units.is_empty():
		return
	var armies := _armies(state)
	var provinces := state.provinces
	for country: Country in state.countries.values():
		if not armies.has(country.id):
			continue
		var units: Array[ArmyUnit] = armies[country.id]
		var needs_lines := false
		for unit in units:
			if not unit.at_sea and not NavyMechanic.is_ship(state, unit) and not FortMechanic.is_surrounded(state, unit):
				if provinces[unit.province()].owner != country.id:
					needs_lines = true
					break
		var reach: Dictionary = supply_lines(state, country.id) if needs_lines else {}
		for unit in units:
			if NavyMechanic.is_ship(state, unit):
				unit.line = NavyMechanic.supply_line(state, unit)
			elif unit.at_sea or FortMechanic.is_surrounded(state, unit):
				unit.line = 0.0
			else:
				unit.line = reach.get(unit.province(), 0.0) if needs_lines else 1.0
			_forage(state, unit)
			_buy_marching_food(state, country, unit)
		for unit in units:
			if not FortMechanic.is_surrounded(state, unit):   ## A fort has its own stores.
				_arm(state, country, unit)
			if ArmyMechanic.kind(state, unit).has("fuel_per_man"):
				NavyMechanic.stoke(state, country, unit)
		EquipmentMechanic.supply(state, country, units)


static func _armies(state: GameState) -> Dictionary:
	## Country -> its units, sorted out once for all nations.
	var armies := {}
	for unit: ArmyUnit in state.units.values():
		if not armies.has(unit.country):
			armies[unit.country] = [] as Array[ArmyUnit]
		armies[unit.country].append(unit)
	return armies


static func feed(state: GameState) -> void:
	## After the market. Fills what is missing from stores and rations, and then fills up the stores.
	_hurt_locals(state)
	if state.units.is_empty():
		return
	var armies := _armies(state)
	for country: Country in state.countries.values():
		if not armies.has(country.id):
			continue
		var units: Array[ArmyUnit] = armies[country.id]
		for unit in units:
			if FortMechanic.is_surrounded(state, unit):
				unit.pop.food = 1.0
				continue
			var needed := food_needed(state, unit)
			var eaten := unit.pop.food * unit.pop.size + unit.foraged + unit.extra_food
			eaten += take_from_stores(state, unit, "grain", needed - eaten)
			var from_ship := clampf(needed - eaten, 0.0, unit.rations * unit.pop.size)
			unit.rations -= from_ship / unit.pop.size
			unit.pop.food = clampf((eaten + from_ship) / needed, 0.0, 1.0)
		for unit in units:
			_fill_stores(state, country, unit)
			unit.days_marched = 0


# --- Reaching the army ---

static func supply_lines(state: GameState, country: String) -> Dictionary:
	## Province -> share of its supplies that can get there overland. Full near home, less further out.
	## Overland supply cannot transit through active enemy forts or un-occupied enemy ZoC, though an army
	## besieging a frontier fort directly adjacent to supplied ground still draws supply there.
	var rules: Dictionary = state.rules.armies
	var lost: float = rules.supply_lost_per_province * state.countries[country].effect("supply_lost")
	var zoc := FortMechanic.hostile_zoc(state, country)
	var steps := Routes.steps_from(state, country, func(id: String) -> bool:
		return MarchingMechanic.may_enter(state, country, id) and not FortMechanic.supply_blocked(state, country, id, zoc))
	var terminal := {}   ## Blocked ZoC/fort provinces directly bordering an unblocked supplied province.
	for id: String in steps:
		for next in state.provinces[id].neighbours:
			if not steps.has(next) and MarchingMechanic.may_enter(state, country, next) and FortMechanic.supply_blocked(state, country, next, zoc):
				var total: float = steps[id] + Routes.step(state, id, next)
				if total < terminal.get(next, INF):
					terminal[next] = total
	for id: String in terminal:
		steps[id] = terminal[id]
	var harsh: Dictionary = state.war_rules.land.harsh_ground_supply
	var result := {}
	for id: String in steps:
		var stretched := steps[id] > rules.full_supply_within
		var extra: float = harsh.get(state.provinces[id].ground, 0.0) if stretched and state.provinces[id].owner != country else 0.0
		result[id] = clampf(1.0 - maxf(0.0, steps[id] - rules.full_supply_within) * lost - extra, 0.0, 1.0)
	_supply_by_sea(state, country, result, lost)
	return result


static func _supply_by_sea(state: GameState, country: String, lines: Dictionary, lost: float) -> void:
	## Ships land supplies on any coast that is not blockaded, the more the better it knows the water.
	## The provinces behind that coast get a little less, unless an active enemy fort blocks the coast.
	var rules: Dictionary = state.rules.armies
	if not state.provinces_of(country).any(func(place: Province) -> bool: return Seas.port(state, place.id) != "" and not NavyMechanic.is_blockaded(state, country, Seas.port(state, place.id))):
		return
	var zoc := FortMechanic.hostile_zoc(state, country)
	var harsh: Dictionary = state.war_rules.land.harsh_ground_supply
	for coast: String in state.ports:
		var tile := Seas.port(state, coast)
		if NavyMechanic.is_blockaded(state, country, tile) or not MarchingMechanic.may_enter(state, country, coast):
			continue
		var landed: float = lerpf(rules.sea_supply_least, 1.0, PresenceMechanic.of(state, country, tile))
		lines[coast] = maxf(lines.get(coast, 0.0), landed)
		if FortMechanic.supply_blocked(state, country, coast, zoc):
			continue
		for next in state.provinces[coast].neighbours:
			if MarchingMechanic.may_enter(state, country, next):
				var next_extra: float = harsh.get(state.provinces[next].ground, 0.0) if state.provinces[next].owner != country else 0.0
				lines[next] = maxf(lines.get(next, 0.0), clampf(landed - lost - next_extra, 0.0, 1.0))


static func food_needed(state: GameState, unit: ArmyUnit) -> float:
	## Grain for this month, for men and animals, with more for days on the road (and harsh foreign ground while marching).
	var place: Province = state.provinces[unit.province()]
	var harsh: float = state.war_rules.land.harsh_ground_supply.get(place.ground, 0.0) if place.owner != unit.country and not unit.at_sea else 0.0
	var march_share := minf(1.0, unit.days_marched / 30.0)
	return unit.pop.size * (1.0 + ArmyMechanic.kind(state, unit).get("fodder", 0.0)) * (1.0 + (state.rules.armies.marching_food + harsh * 0.5) * march_share)


static func market_share(unit: ArmyUnit) -> float:
	## Share of its ordinary food a unit still has to buy, and can get, from the market.
	return minf(unit.line, 1.0 - minf(1.0, unit.foraged / unit.pop.size))


static func _buy_marching_food(state: GameState, country: Country, unit: ArmyUnit) -> void:
	## Soldiers buy ordinary food out of their pay. The state pays for the extra that marching takes.
	var extra := (food_needed(state, unit) - maxf(unit.pop.size, unit.foraged)) * unit.line
	unit.extra_food += buy(country, market_of(state, unit), "grain", extra)


static func market_of(state: GameState, unit: ArmyUnit) -> Market:
	## At home the market of the province it stands in. Elsewhere supplies come from the capital.
	var place: Province = state.provinces[unit.province()]
	return state.market_at(place) if place.owner == unit.country and not unit.at_sea else state.home_market(state.countries[unit.country])


static func buy(country: Country, market: Market, good: String, amount: float) -> float:
	## Buys for the army as far as the market and the treasury can go.
	var price: float = market.prices[good]
	var got := market.take(good, minf(amount, maxf(0.0, country.treasury) / price), country.id)
	if got > 0.0:
		country.note_money("Army supplies", -got * price)
	return got


static func _arm(state: GameState, country: Country, unit: ArmyUnit) -> void:
	## Gunpowder is used up each month and weapons wear out slowly.
	var powder := EquipmentMechanic.gunpowder_needed(state, unit)
	unit.gunpowder = 1.0 if powder <= 0.0 else issue(state, country, unit, "gunpowder", powder) / powder
	var arms := EquipmentMechanic.weapons_needed(state, unit)
	if arms > 0.0:
		unit.weapons -= state.rules.armies.weapons_wear_monthly
		unit.weapons += issue(state, country, unit, EquipmentMechanic.arms_good(state, unit), (1.0 - unit.weapons) * arms) / arms


static func issue(state: GameState, country: Country, unit: ArmyUnit, good: String, amount: float) -> float:
	var got := buy(country, market_of(state, unit), good, amount * unit.line)
	return got + take_from_stores(state, unit, good, amount - got)


# --- Supply units ---

static func take_from_stores(state: GameState, unit: ArmyUnit, good: String, amount: float) -> float:
	## Supply units share with every unit of their country in the same province. Aboard ship each has only its own.
	var got := 0.0
	if amount <= 0.0:
		return 0.0
	for other: ArmyUnit in state.units.values():
		if other.stores.is_empty() or other.country != unit.country:
			continue
		if other != unit and (other.province() != unit.province() or other.at_sea or unit.at_sea):
			continue
		var part: float = minf(amount - got, other.stores.get(good, 0.0))
		other.stores[good] = other.stores.get(good, 0.0) - part
		got += part
	return got


static func room_for(state: GameState, unit: ArmyUnit, good: String) -> float:
	return ArmyMechanic.kind(state, unit).get("carries", {}).get(good, 0.0) * unit.pop.size


static func _fill_stores(state: GameState, country: Country, unit: ArmyUnit) -> void:
	for good: String in ArmyMechanic.kind(state, unit).get("carries", {}):
		var missing: float = room_for(state, unit, good) - unit.stores.get(good, 0.0)
		if missing > 0.0:
			unit.stores[good] = unit.stores.get(good, 0.0) + buy(country, market_of(state, unit), good, missing * unit.line * state.rules.armies.stores_filled_monthly)
		else:
			unit.stores[good] = room_for(state, unit, good)   ## Fewer men can carry less.


static func load_rations(state: GameState, unit: ArmyUnit) -> void:
	## Food for a voyage, bought at the coast it leaves or taken from the stores there.
	var wanted: float = maxf(0.0, state.rules.armies.ship_carries_months - unit.rations) * unit.pop.size
	var place: Province = state.provinces[unit.province()]
	var got := buy(state.countries[unit.country], market_of(state, unit), "grain", wanted) if place.owner == unit.country else 0.0
	if ArmyMechanic.kind(state, unit).category != "supply":
		got += take_from_stores(state, unit, "grain", wanted - got)
	unit.rations += got / unit.pop.size


# --- Foraging ---

static func larder(state: GameState, province: Province) -> float:
	## Grain an army could still take here in a month. It fills up again over the following months. In a nation it comes
	## out of the store of the province, so there is no more than that holds.
	var rules: Dictionary = state.rules.armies
	var found: float = (province.population() * rules.larder_per_person + province.fertility * rules.larder_from_land) * (1.0 - province.plundered)
	return found if province.owner == "" else minf(found, province.store + province.state_grain)


static func _forage(state: GameState, unit: ArmyUnit) -> void:
	unit.foraged = 0.0
	unit.extra_food = 0.0
	if unit.at_sea or unit.mustering > 0 or FortMechanic.is_surrounded(state, unit):
		return
	var place: Province = state.provinces[unit.province()]
	if ArmyMechanic.kind(state, unit).get("stays", false):   ## The militia eats from the barns of its own province.
		unit.foraged = FoodMechanic.take(state, place, food_needed(state, unit), false)
	elif unit.foraging or ArmyMechanic.kind(state, unit).get("lives_off_land", false) and place.owner != unit.country:
		unit.foraged = _take_from_larder(state, place, food_needed(state, unit))
	elif unit.line < 1.0 and place.owner != "" and WarMechanic.at_war(state, unit.country, place.owner):
		## Whatever neither the supply line nor the supply units beside it bring, it takes from the enemy's people.
		var missing := food_needed(state, unit) * (1.0 - unit.line)
		var from_stores := take_from_stores(state, unit, "grain", missing)
		var taken := _take_from_larder(state, place, missing - from_stores)
		unit.foraged = minf(taken, unit.pop.size * (1.0 - unit.line))
		unit.extra_food = from_stores + taken - unit.foraged


static func _take_from_larder(state: GameState, place: Province, wanted: float) -> float:
	var left := larder(state, place)
	if left <= 0.0 or wanted <= 0.0:
		return 0.0
	var taken := minf(wanted, left)
	place.plundered += (1.0 - place.plundered) * taken / left
	place.taken_by_army += taken
	if place.owner != "":
		place.state_grain -= taken - FoodMechanic.take(state, place, taken, false)
	return taken


static func _hurt_locals(state: GameState) -> void:
	## Where people have no stores, what an army forages comes off their tables. Elsewhere they go hungry once the store is empty.
	for province: Province in state.provinces.values():
		if province.taken_by_army <= 0.0:
			continue
		if province.owner != "":
			state.log_event(province.owner, "An army foraged in %s. Its stores hold food for %.1f months." % [province.name, FoodMechanic.months_stored(state, province)], "trouble", province.id)
			continue
		var share := minf(1.0, province.taken_by_army / maxf(province.population(), 1.0))
		for pop in province.pops:
			pop.food *= 1.0 - share
		state.log_event(province.owner, "People in %s went short after an army foraged there." % province.name, "trouble", province.id)
