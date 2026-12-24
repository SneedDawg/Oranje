class_name HarvestMechanic
extends RefCounted
## Step 2: once a year, each province brings in its grain.


static func run(state: GameState) -> void:
	if state.calendar.month != int(state.rules.harvest.month):
		return
	for country: Country in state.countries.values():
		var amounts := {}
		var total := 0.0
		for province in state.provinces_of(country.id):
			var roll := _roll(state)
			province.last_harvest = roll.name
			var amount: float = province.grain_labour * state.jobs.grain_farm.amount * province.fertility * WaysMechanic.soil(state, province) * roll.multiplier
			province.grain_labour = 0.0
			amounts[province] = amount
			total += amount
			if roll.name == "failed":
				province.sparked_until = PoliticsMechanic.months(state) + int(state.revolt_rules.rules.spark_months)
				state.log_event(country.id, "The harvest failed in %s." % province.name, "trouble", province.id)
		for province: Province in amounts:
			province.harvest_share = amounts[province] / max(total, 1.0)
		country.market.stock.grain += total
		country.market.made.grain += total
		state.log_event(country.id, "The harvest will feed everyone for %d months." % (total / max(state.population_of(country.id), 1.0)))


static func _roll(state: GameState) -> Dictionary:
	var pick := state.rng.randf()
	for roll: Dictionary in state.rules.harvest.rolls:
		pick -= roll.chance
		if pick <= 0.0:
			return roll
	return state.rules.harvest.rolls.back()
