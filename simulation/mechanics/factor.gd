class_name FactorMechanic
extends RefCounted
## A factor's post: a trading agent holds an area across the sea for the state. Control there does not depend on distance
## or on presence at sea, and the state pays no officials. The factor keeps part of the tax and squeezes the working people.
## Province.factor is the province with the post, for all land it holds. The numbers are under "factor" in data/public_works.json.


static func rules(state: GameState) -> Dictionary:
	return state.public_works.factor


static func land(state: GameState, province: Province) -> Array[Province]:
	## What one post would hold: all the owner's land in the area.
	var result: Array[Province] = []
	for id: String in state.area_provinces.get(province.area, []):
		if state.provinces[id].owner == province.owner:
			result.append(state.provinces[id])
	return result


static func is_distant(state: GameState, country: Country, province: Province) -> bool:
	## Whether only the sea leads there from the capital.
	return province.owner == country.id and province.id != country.capital and is_inf(ClientMechanic.days_from_capital(state, country.id, province))


static func seat_in(state: GameState, province: Province) -> Province:
	## The harbour where the post would stand: the coastal province with the most people, or null.
	var best: Province = null
	for place in land(state, province):
		if Routes.is_coast(state, place.id) and (best == null or place.population() > best.population()):
			best = place
	return best


static func problem(state: GameState, country: Country, province: Province) -> String:
	## Why the area of this province cannot be left to a factor now, or "".
	if province.owner != country.id:
		return "That province is not yours."
	if province.factor != "":
		return "A factor holds it already."
	if not is_distant(state, country, province):
		return "Your officials can travel there by land. A factor is for land across the sea."
	if seat_in(state, province) == null:
		return "It has no coast."
	for place in land(state, province):
		if place.has_seat:
			return "A governor sits in %s." % place.name
		if place.occupier != "" or state.revolts.has(place.id):
			return "First bring peace to %s." % place.name
	if not WarMechanic.wars_of(state, country.id).is_empty():
		return "Wait until your war is over."
	if country.treasury < rules(state).fee:
		return "You need %d coins." % int(rules(state).fee)
	return ""


static func open(state: GameState, country: Country, province: Province, free := false) -> void:
	var seat := seat_in(state, province)
	for place in land(state, province):
		place.factor = seat.id
	if free:
		return
	country.note_money("Factors", -float(rules(state).fee))
	state.log_event(country.id, "A factor in %s now holds %s." % [seat.name, state.areas[seat.area].name], "project", seat.id)


static func close(state: GameState, country: Country, province: Province) -> void:
	var post := province.factor
	for place in country.provinces:
		if place.factor == post:
			place.factor = ""
	state.log_event(country.id, "The factor's post in %s is closed. Your officials rule there again." % state.provinces[post].name, "project", post)


static func check(state: GameState, country: Country) -> void:
	## A post ends when its harbour is lost, or becomes the capital.
	for place in country.provinces:
		if place.factor != "" and (state.provinces[place.factor].owner != country.id or place.id == country.capital):
			close(state, country, place)


static func hold(state: GameState, country: Country, targets: Dictionary) -> void:
	for province in country.provinces:
		if province.factor != "":
			targets[province.id] = float(rules(state).control)


static func passes_on(state: GameState, province: Province) -> float:
	## Share of the collected tax that reaches the treasury.
	return 1.0 - float(rules(state).keeps) if province.factor != "" else 1.0


static func pay_upkeep(state: GameState, country: Country) -> void:
	var posts := country.provinces.filter(func(province: Province) -> bool: return province.factor == province.id).size()
	if posts > 0:
		country.note_money("Factors", -minf(posts * float(rules(state).upkeep), maxf(0.0, country.treasury)))


static func militancy(state: GameState, pop: Pop) -> Dictionary:
	if state.provinces[pop.province].factor == "" or not pop.pop_class in rules(state).classes:
		return {}
	return {"Squeezed by the factor": float(rules(state).militancy)}


# --- Comparing the ways to hold an area ---

static func compare(state: GameState, country: Country, province: Province) -> Dictionary:
	## {direct, factor, client}, each {control, coins} a month for the state. client also has {type, problem}, and is
	## empty where no type of client fits. Direct rule counts officials at the number they would come to have.
	var here := land(state, province)
	var posts := here.map(func(place: Province) -> String: return place.factor)
	for place in here:
		place.factor = ""
	var targets := ControlMechanic.targets_of(state, country)
	var one: float = GovernmentMechanic.cost_of_one(state, country) * country.spends.officials
	var people := 0.0
	var result := {"direct": {"control": 0.0, "coins": 0.0}, "factor": {"control": float(rules(state).control), "coins": -float(rules(state).upkeep)}, "client": {}}
	for place in here:
		people += place.population()
		result.direct.control += targets[place.id] * place.population()
		result.direct.coins += place.taxable * targets[place.id] - place.population() * GovernmentMechanic.reach_at(state, targets[place.id]) * one
		result.factor.coins += place.taxable * rules(state).control * (1.0 - rules(state).keeps)
	result.direct.control /= maxf(people, 1.0)
	var ids := here.map(func(place: Province) -> String: return place.id)
	if ClientMechanic.problem_with_land(state, country.id, ids) == "" and SubjectMechanic.bond(state, country.id).is_empty():
		for type: String in state.client_rules.types:
			if ClientMechanic.problem_with_type(state, country.id, ids, type) != "":
				continue
			var seen := ClientMechanic.preview(state, country.id, {"provinces": ids, "type": type})
			if result.client.is_empty() or seen.income[1] > result.client.coins:
				result.client = {"control": seen.control[1], "coins": seen.income[1], "type": type}
	for i in here.size():
		here[i].factor = posts[i]
	return result


# --- How computer nations use it ---

static func rule(state: GameState, country: Country) -> void:
	## Once a year: a nation leaves small distant places it cannot hold to a factor, and takes them back once it can.
	var numbers := rules(state)
	var done := {}
	for province in country.provinces:
		if done.has(province.area):
			continue
		done[province.area] = true
		if province.factor == "" and (maxf(province.control, province.control_target) >= numbers.rulers_below or country.treasury < numbers.fee * numbers.rulers_fees):
			continue
		if province.factor == "" and problem(state, country, province) != "":
			continue
		var held: float = compare(state, country, province).direct.control
		if province.factor == "" and held < numbers.rulers_below:
			open(state, country, province)
		elif province.factor != "" and held >= numbers.rulers_back:
			close(state, country, province)
