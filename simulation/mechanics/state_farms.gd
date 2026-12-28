class_name StateFarmMechanic
extends RefCounted
## Farms that the state builds and runs. Labourers work them for a wage that the treasury pays every month, whatever grain
## is worth. They grow less than farmers on land of their own. Their harvest fills the state granary of the area first,
## and only the rest is sold, so a farm can lose money and still feed people.
## The places are Province.slots.state_farm, a level is 100 places, and the land under them is closed to farmers.
## What one worker grows is in jobs.json, and the other numbers are under "state_farms" in food.json.

const JOB := "state_farm"


static func rules(state: GameState) -> Dictionary:
	return state.food_rules.state_farms


static func places(state: GameState, province: Province) -> float:
	return province.slots.get(JOB, 0) * float(state.rules.pops.normal_size)


# --- Building and closing ---

static func open_land(state: GameState, province: Province) -> float:
	## Room for a farm: fields that nobody works, and land that can still be cleared. Farms under way have taken theirs.
	var hands := LandMechanic.farm_hands(state, province)
	var open: float = maxf(0.0, LandMechanic.room(state, province) - hands.working - hands.idle) \
		+ LandMechanic.left_to_clear(state, province) * LandMechanic.per_share(state, province)
	for project in province.construction:
		if project.job == JOB:
			open -= project.get("levels", 1) * float(state.rules.pops.normal_size)
	return maxf(0.0, open)


static func problem(state: GameState, country: Country, province: Province, levels: int) -> String:
	if not LandMechanic.may_pay(state, country):
		return "Land law: %s. Villages hold all land, so the state cannot run farms." % state.laws.land[country.land_law].name
	if not province.treaty.is_empty():
		return "A treaty keeps land in %s for its people." % province.name
	if open_land(state, province) < levels * float(state.rules.pops.normal_size):
		return "%s has open land for %d more workers." % [province.name, floori(open_land(state, province))]
	return ""


static func finish(state: GameState, province: Province, levels: int) -> void:
	## Breaks new ground for the farm. If there is too little left, it takes fields that lie idle.
	LandMechanic.break_ground(state, province, levels * float(state.rules.pops.normal_size))


static func close(state: GameState, province: Province, levels: int) -> void:
	## The land joins the fields of the province, and anyone can farm it.
	var left: int = maxi(0, province.slots.get(JOB, 0) - levels)
	if left > 0:
		province.slots[JOB] = left
		return
	province.slots.erase(JOB)
	province.farm_wages = 0.0
	for pop in province.pops:
		if pop.job == JOB:
			pop.job = ""


# --- Work and wages ---

static func wage(state: GameState, province: Province, needs: float) -> float:
	## Coins a month before tax. needs: what a labourer's needs cost here. Nobody stays for a wage that is not paid.
	var country: Country = state.countries[province.owner]
	return needs * rules(state).wage_living / maxf(1.0 - country.tax_on(state.jobs[JOB]["class"]), 0.1) * country.farm_wages_paid


static func pay(state: GameState, country: Country) -> void:
	var due := {}   ## Province -> coins for each worker.
	var total := 0.0
	var full := country.farm_wages_paid
	country.farm_wages_paid = 1.0
	for province in country.provinces:
		province.farm_wages = 0.0
		var workers := minf(province.workers_in(JOB), places(state, province))
		if workers > 0.0:
			due[province] = wage(state, province, MarketMechanic.needs_at(state, province, state.jobs[JOB]["class"]))
			total += due[province] * workers
	if total <= 0.0:
		return
	country.farm_wages_paid = clampf(country.treasury / total, 0.0, 1.0)
	for province: Province in due:
		var each: float = due[province] * country.farm_wages_paid
		var shared: float = each * minf(1.0, places(state, province) / province.workers_in(JOB))
		province.farm_wages = shared * province.workers_in(JOB)
		for pop in province.pops:
			if pop.job == JOB:
				pop.income += shared
	country.note_money("State farms", -total * country.farm_wages_paid)
	if country.farm_wages_paid < 0.99 and full >= 0.99:
		state.log_event(country.id, "The treasury cannot pay the workers of the state farms. They leave for other work.", "trouble")


# --- The harvest ---

static func bring_in(state: GameState, province: Province, amount: float) -> float:
	## Fills the granaries that serve the province. Returns what is left to sell.
	for place in FoodMechanic.granaries_for(state, province):
		var stored := clampf(FoodMechanic.holds(state, place) - place.state_grain, 0.0, amount)
		place.state_grain += stored
		amount -= stored
	return amount


static func take_sales(state: GameState, province: Province, coins: float) -> float:
	## The state's part of what the province's harvest earned this month. Returns what is left for the farmers.
	province.farm_sales = coins * province.farm_share
	if province.farm_sales > 0.0:
		state.countries[province.owner].note_money("State farm grain", province.farm_sales)
	return coins - province.farm_sales


static func yearly(state: GameState, province: Province, workers: float) -> float:
	## Grain this many workers grow in an average year.
	var weather := 0.0
	for roll: Dictionary in state.rules.harvest.rolls:
		weather += roll.multiplier * roll.chance
	return workers * 12.0 * weather * WorkMechanic.made_by(state.countries[province.owner], state.jobs[JOB]) * province.fertility * WaysMechanic.soil(state, province)


# --- Computer rulers ---

static func rule(state: GameState, country: Country, spare: float) -> bool:
	## Builds one where an area cannot feed itself, or bread is expensive, and labourers have no work. True once it begins.
	## A ruler out of money closes one that loses, a level at a time.
	var hundred: float = state.rules.pops.normal_size
	if country.treasury <= 0.0 or country.farm_wages_paid < 0.99:
		for province in country.provinces:
			if province.slots.has(JOB) and province.farm_sales < province.farm_wages:
				close(state, province, 1)
				return false
		return false
	var best: Province = null
	var most := 0.0
	for province in country.provinces:
		var idle := WorkMechanic.jobless(state, province, state.jobs[JOB]["class"])
		if idle < hundred or province.construction.any(func(project: Dictionary) -> bool: return project.job == JOB):
			continue
		if province.bread_grown >= rules(state).rulers_feed_below and FoodMechanic.bread_price(state, province) < rules(state).rulers_dear_above:
			continue
		if idle > most and problem(state, country, province, 1) == "":
			most = idle
			best = province
	if best == null:
		return false
	var levels := clampi(floori(minf(most / hundred, spare / BuildingMechanic.cost(state, JOB, country))), 0, int(rules(state).most_levels))
	while levels > 0 and problem(state, country, best, levels) != "":
		levels -= 1
	return levels > 0 and Commands.build_state_farm(state, country.id, best.id, levels) == ""
