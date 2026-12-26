class_name HarvestMechanic
extends RefCounted
## Step 2: once a year, each province brings in its grain.


static func run(state: GameState) -> void:
	if state.calendar.month != int(state.rules.harvest.month):
		return
	var amounts := {}
	var weather := {}   ## Region or area -> the harvest most of its provinces share.
	for country: Country in state.countries.values():
		var total := 0.0
		for province in state.provinces_of(country.id):
			var roll := _weather(state, province, weather)
			if roll.name == "failed" and state.rng.randf() < province.watered * state.water_rules.dry.protects:
				roll = _named(state, "poor")   ## Water from the river saves what the sky does not give.
			province.last_harvest = roll.name
			var ground: float = province.fertility * WaysMechanic.soil(state, province) * roll.multiplier * (1.0 - WaterMechanic.harvest_lost(state, province))
			var amount: float = province.grain_labour * WorkMechanic.made_by(country, state.jobs.grain_farm) * ground * EstateBuildingMechanic.milled(state, province)
			var from_state: float = province.farm_labour * WorkMechanic.made_by(country, state.jobs[StateFarmMechanic.JOB]) * ground
			province.grain_labour = 0.0
			province.farm_labour = 0.0
			total += amount + from_state
			province.farm_grown = from_state
			from_state = StateFarmMechanic.bring_in(state, province, from_state)
			province.farm_share = from_state / maxf(amount + from_state, 1.0)
			amounts[province] = amount + from_state
			if roll.name == "failed":
				province.sparked_until = PoliticsMechanic.months(state) + int(state.revolt_rules.rules.spark_months)
				state.log_event(country.id, "The harvest failed in %s." % province.name, "trouble", province.id)
		state.log_event(country.id, "The harvest will feed everyone for %d months." % (total / max(state.population_of(country.id), 1.0)))
	for market: Market in state.markets.values():
		FoodMechanic.bring_in(state, market, amounts)


static func _weather(state: GameState, province: Province, known: Dictionary) -> Dictionary:
	## A bad year seldom stops at the border of a province. Some share it with the whole region, some with their area.
	var pick := state.rng.randf()
	var shared: Dictionary = state.rules.harvest.shared
	var where := ""
	if pick < shared.region:
		where = "region " + state.areas[province.area].region
	elif pick < shared.region + shared.area:
		where = "area " + province.area
	if where == "":
		return _roll(state)
	if not known.has(where):
		known[where] = _roll(state)
	return known[where]


static func _named(state: GameState, name: String) -> Dictionary:
	for roll: Dictionary in state.rules.harvest.rolls:
		if roll.name == name:
			return roll
	return state.rules.harvest.rolls.back()


static func _roll(state: GameState) -> Dictionary:
	var pick := state.rng.randf()
	for roll: Dictionary in state.rules.harvest.rolls:
		pick -= roll.chance
		if pick <= 0.0:
			return roll
	return state.rules.harvest.rolls.back()
