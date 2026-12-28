class_name FarmMechanic
extends RefCounted
## Farms and plantations: new fields of one crop, which the state or an estate pays for. They only use arable land that
## nobody works yet, so no other crop loses ground. The land law decides who owns fields that the state paid for, and an
## estate owns its own. Farmers still choose what they grow: a farm raises how many can grow its crop.
## Province.land.planted holds the places of each crop. Numbers and climates are under "farms" in data/land.json.


static func rules(state: GameState) -> Dictionary:
	return state.land_rules.farms


static func hundred(state: GameState) -> float:
	return float(state.rules.pops.normal_size)


static func crop_name(state: GameState, job: String) -> String:
	return state.goods[state.jobs[job].makes].name.to_lower()


static func grows(province: Province, job: String) -> bool:
	return province.slots.get(job, 0) > 0 or province.land.get("planted", {}).get(job, 0.0) >= 1.0


static func suits(state: GameState, province: Province, job: String) -> bool:
	## Whether ground, warmth and rain would let a crop grow that is not here yet.
	var crop: Dictionary = rules(state).crops.get(job, {})
	return not crop.is_empty() and province.ground in crop.grounds and province.center.y >= crop.south_of and province.center.y <= crop.north_of \
		and not (crop.has("not_between") and province.center.y > crop.not_between[0] and province.center.y < crop.not_between[1]) \
		and province.land.rain >= crop.rain[0] and province.land.rain <= crop.rain[1]


static func unused(state: GameState, province: Province) -> float:
	## Places on arable land that is still wild. Farms under way have taken theirs.
	return LandMechanic.left_to_clear(state, province) * LandMechanic.per_share(state, province)


static func in_use(state: GameState, province: Province) -> float:
	## Share of the arable land under the plough or set aside for farms under way.
	return clampf((province.land.fields + province.land.held) / maxf(LandMechanic.farmable(state, province), 0.001), 0.0, 1.0)


static func problem(state: GameState, country: Country, province: Province, job: String, levels := 1) -> String:
	if not rules(state).crops.has(job):
		return "This is not a crop."
	if not LandMechanic.may_pay(state, country):
		return "Land law: %s. Villages clear their own land, and nobody can pay for more." % state.laws.land[country.land_law].name
	if not province.treaty.is_empty():
		return "A treaty keeps land in %s for its people." % province.name
	if not grows(province, job) and not suits(state, province, job):
		return "The ground or climate of %s does not suit %s." % [province.name, crop_name(state, job)]
	if unused(state, province) < levels * hundred(state) - 0.01:
		return "All the arable land in %s is in use. Draining marsh or terracing slopes can make more, where there is any." % province.name
	return ""


static func price(state: GameState, province: Province, job: String, levels := 1) -> float:
	var land := province.land
	var share: float = levels * hundred(state) / LandMechanic.per_share(state, province)
	var easy: float = clampf(land.scrub + LandMechanic.open_ground(province) - state.land_rules.fields.never_farmed, 0.0, share) / share
	var coins: float = levels * hundred(state) * (LandMechanic.price_per_place(state, province, easy) + rules(state).coins_per_place)
	return coins + (0.0 if grows(province, job) else float(rules(state).introduce))


static func days(state: GameState, province: Province, job: String) -> int:
	return int(rules(state).days if grows(province, job) else rules(state).introduce_days)


static func begin(state: GameState, province: Province, job: String, levels: int, estate := "") -> void:
	## Whoever calls this has already paid. farm: how many days it takes in all.
	var time := days(state, province, job)
	province.land.held += levels * hundred(state) / LandMechanic.per_share(state, province)
	province.construction.append({"job": job, "farm": time, "days_left": time, "levels": levels, "estate": estate})


static func finish(state: GameState, province: Province, project: Dictionary) -> void:
	var country: Country = state.countries[province.owner]
	var places: float = project.levels * hundred(state)
	var new := not grows(province, project.job)
	province.land.held = maxf(0.0, province.land.held - places / LandMechanic.per_share(state, province))
	var made := LandMechanic.add_fields(state, country, province, places, project.get("estate", ""))
	var planted: Dictionary = province.land.get_or_add("planted", {})
	planted[project.job] = planted.get(project.job, 0.0) + made
	var crop := crop_name(state, project.job)
	state.log_event(country.id, ("%s now grows %s. The first fields have room for %d farmers." % [province.name, crop, roundi(made)]) if new \
		else "New fields of %s in %s are ready, with room for %d farmers." % [crop, province.name, roundi(made)], "land", province.id)


static func shrink(land: Dictionary, left: float) -> void:
	## Fields were lost, and paid ones went with the rest.
	var planted: Dictionary = land.get("planted", {})
	for job: String in planted:
		planted[job] *= left


# --- What rulers and estates pay for ---

static func pays(state: GameState, country: Country, province: Province, job: String) -> bool:
	## Whether the crop is expensive, its ground here is full, and farmers would live better by it.
	var good: String = state.jobs[job].makes
	var market := state.market_at(province)
	var new := not grows(province, job)
	if market.prices[good] < state.goods[good].base_price * (rules(state).new_crop_price if new else rules(state).good_price):
		return false
	var workers := 0.0
	for other: String in state.jobs:
		if WorkMechanic.site(state, other) == job:
			workers += province.workers_in(other)
	if not new and WorkMechanic.places(state, province, job) - workers >= hundred(state):
		return false
	return PrudenceMechanic.gain(state, country, province, job, RulerMechanic.average_income(country)) >= 1.0 + state.rules.rulers.pays_better_by


static func best(state: GameState, country: Country, estate := "") -> Dictionary:
	## The most expensive crop that could have more ground, where most farmers wait for land. An estate looks where its own people live.
	var found := {}
	if not LandMechanic.may_pay(state, country):
		return found
	var most := 0.0
	for province in country.provinces:
		if unused(state, province) < hundred(state) or not province.treaty.is_empty() or (estate != "" and province.people_in(estate) <= 0.0) \
				or RebellionMechanic.is_held(state, province.id) or province.construction.any(func(other: Dictionary) -> bool: return other.has("farm")):
			continue
		var hands := LandMechanic.farm_hands(state, province)
		if hands.working + hands.idle < LandMechanic.room(state, province) * (1.0 - rules(state).spare):
			continue
		var market := state.market_at(province)
		for job: String in rules(state).crops:
			var good: String = state.jobs[job].makes
			var score: float = market.prices[good] / state.goods[good].base_price * (1.0 + hands.idle / hundred(state))
			if estate != "" and country.estates[estate].purse < 0.5 * price(state, province, job):
				continue   ## It would save for years and pay for nothing else.
			if score > most and problem(state, country, province, job) == "" and pays(state, country, province, job):
				most = score
				found = {"type": "crop", "province": province.id, "job": job, "people": hands.idle, "cost": price(state, province, job)}
	return found
