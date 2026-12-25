class_name HarvestMechanic
extends RefCounted
## Step 2: once a year, each province brings in its grain.


static func run(state: GameState) -> void:
	if state.calendar.month != int(state.rules.harvest.month):
		return
	var amounts := {}
	for country: Country in state.countries.values():
		var total := 0.0
		for province in state.provinces_of(country.id):
			var roll := _roll(state)
			if roll.name == "failed" and state.rng.randf() < province.watered * state.water_rules.dry.protects:
				roll = _named(state, "poor")   ## Water from the river saves what the sky does not give.
			province.last_harvest = roll.name
			var amount: float = province.grain_labour * state.jobs.grain_farm.amount * province.fertility * WaysMechanic.soil(state, province) * roll.multiplier * (1.0 - WaterMechanic.harvest_lost(state, province))
			province.grain_labour = 0.0
			amounts[province] = amount
			total += amount
			if roll.name == "failed":
				province.sparked_until = PoliticsMechanic.months(state) + int(state.revolt_rules.rules.spark_months)
				state.log_event(country.id, "The harvest failed in %s." % province.name, "trouble", province.id)
		state.log_event(country.id, "The harvest will feed everyone for %d months." % (total / max(state.population_of(country.id), 1.0)))
	for market: Market in state.markets.values():
		bring_in(state, market, amounts)


static func bring_in(state: GameState, market: Market, amounts: Dictionary) -> void:
	## Puts the harvest of its provinces into a market, and notes how much of it each will have to carry.
	## amounts: province -> grain.
	var total := 0.0
	for province in market.provinces:
		total += amounts[province]
	for province in market.provinces:
		province.harvest_share = amounts[province] / maxf(total, 1.0)
		var eaten: float = province.population() * state.classes.farmers.needs.food.grain * 12.0
		province.bread_grown = clampf(amounts[province] / maxf(eaten, 1.0), 0.0, 1.0)
		province.grain_sent = clampf(1.0 - eaten / maxf(amounts[province], 1.0), 0.0, 1.0)
	market.stock.grain += total
	market.made.grain += total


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
