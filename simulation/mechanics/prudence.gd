class_name PrudenceMechanic
extends RefCounted
## How rulers and estates judge whether a building will pay. They do not trust a price that stands above its usual level,
## and they count what is already being built, and works that stand empty, in the same market, so that a trade is not built up until nobody earns.
## The player sees today's prices. Numbers are under "prudence" in data/rules.json.


static func note_prices(state: GameState, market: Market) -> void:
	## Once a month, after prices moved.
	for good: String in market.prices:
		var usual: float = market.usual_prices.get(good, state.goods[good].base_price)
		market.usual_prices[good] = lerpf(usual, market.prices[good], 1.0 / state.rules.prudence.remembers_months)


static func price_factor(state: GameState, market: Market, good: String, more: float) -> float:
	## Expected price next to today's, from 0 to 1. more: what the new building would add to the goods made in a month.
	var price: float = market.prices[good]
	var steady := minf(1.0, market.usual_prices.get(good, price) / maxf(price, 0.001))
	if good == "grain":   ## It is harvested once a year, so a month says nothing.
		return steady
	var wanted: float = market.demand[good] + market.exported[good]
	var made: float = market.made[good] + coming(state, market, good) + more
	return steady * pow(minf(1.0, wanted / maxf(made, 1.0)), state.rules.prudence.glut_weight)


static func coming(state: GameState, market: Market, good: String) -> float:
	## What works and mines under construction in this market will add in a month, and part of what empty works could.
	var total := 0.0
	var hundred: float = state.rules.pops.normal_size
	var sites := state.jobs.keys().filter(func(job: String) -> bool:
		return state.jobs[job].makes == good and state.jobs[job].building == "works" and not state.jobs[job].has("shares"))
	for province in market.provinces:
		for site: String in sites:
			if province.slots.get(site, 0) > 0:
				var empty: float = province.slots[site] * hundred
				for job in MethodMechanic.jobs_of(state, site):
					empty -= province.workers_in(job)
				total += maxf(0.0, empty) * state.jobs[site].amount * MethodMechanic.first_pace(state, site) * state.rules.prudence.empty_counts
		for project in province.construction:
			if not state.jobs.has(project.job) or state.jobs[project.job].makes != good:   ## Such as a clearing.
				continue
			var places: float = hundred * project.get("levels", 1)
			var pace := MethodMechanic.first_pace(state, project.job)
			if project.has("method"):
				places *= province.slots.get(project.job, 0)
				pace = MethodMechanic.pace(state, province, project.job, project.method) - 1.0
			total += places * pace * state.jobs[project.job].amount
	return total


static func gain(state: GameState, country: Country, province: Province, job: String, earned: Dictionary, levels := 1) -> float:
	## Expected pay after tax of another 100 places, or more levels of 100, next to what those who would work there earn now.
	## earned is from RulerMechanic.average_income.
	var entry: Dictionary = state.jobs[job]
	var hundred: float = state.rules.pops.normal_size
	var now: float = earned.get(entry["class"], 0.0)
	if WorkMechanic.jobless(state, province, entry["class"]) >= hundred:
		now = minf(now, province.odd_jobs_pay)   ## People there are waiting for this work.
	var factor := price_factor(state, state.market_at(province), entry.makes, hundred * levels * entry.amount * MethodMechanic.first_pace(state, WorkMechanic.site(state, job)))
	return WorkMechanic.pay_for(state, province, job, factor) * (1.0 - country.tax_on(entry["class"])) / maxf(now, 0.1)
