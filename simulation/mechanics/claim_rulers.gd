class_name ClaimRulerMechanic
extends RefCounted
## How computer-run nations claim land. They use Commands and pay like the player.
## What each kind of ruler likes is under "claims" in data/rulers.json, and the pace is under "rulers" in data/claims.json.


static func run(state: GameState, country: Country, ruler: Dictionary, yearly: bool) -> void:
	if state.claims.has(country.id):
		_work_on(state, country, state.claims[country.id])
	elif yearly and ruler.has("claims"):
		_consider(state, country, ruler)
	_stand_down(state, country)


static func _consider(state: GameState, country: Country, ruler: Dictionary) -> void:
	var rules: Dictionary = state.claims_rules.rulers
	var taste: Dictionary = ruler.claims
	if PoliticsMechanic.months(state) - country.last_claim < rules.rest_years * 12 or state.rng.randf() > taste.eager:
		return
	if country.treasury < rules.spare_coins + RulerMechanic.monthly_costs(country) * 3.0:
		return
	var seats := ClaimMechanic.seats_of(state, country)
	var wants: Array = taste.get("wants", []).duplicate()
	if _wants_coal(state, country):
		wants.append("coal")
	var by_sea: bool = taste.get("by_sea", false)
	var next_door_set := {}
	var own_sea_groups := {}
	var provinces := state.provinces
	for own in country.provinces:
		for nb in own.neighbours:
			var p: Province = provinces[nb]
			if p.owner == "" and not p.refusals.has(country.id):
				next_door_set[nb] = true
		if by_sea:
			var grp := state.sea_group_of(own.id)
			if grp >= 0:
				own_sea_groups[grp] = true
	var candidates: Array[Province] = []
	if by_sea and not own_sea_groups.is_empty():
		for province in state.provinces.values():
			if province.owner != "" or province.refusals.has(country.id):
				continue
			if next_door_set.has(province.id) or own_sea_groups.has(state.sea_group_of(province.id)):
				candidates.append(province)
	else:
		for province in state.provinces.values():
			if next_door_set.has(province.id):
				candidates.append(province)
	var welcome_ctx := ClaimMechanic.welcome_context(state, country)
	var most_gifts := int(state.claims_rules.welcome.most_gifts)
	var best: Province = null
	var most := 0.0
	for province in candidates:
		var next_door := next_door_set.has(province.id)
		var control := ClaimMechanic.expected_control(state, province, seats)
		if control < state.claims_rules.control_needed or (taste.how == "settlers" and ClaimMechanic.settlers_problem(state, country, province) != ""):
			continue
		var reasons := ClaimMechanic.welcome_reasons(state, country, province, taste.terms, taste.how, most_gifts, welcome_ctx)
		if taste.how == "settlers" and ClaimMechanic.answer(state, ClaimMechanic.welcome(reasons)) == "refuse":
			continue   ## Nobody sends settlers to be driven out.
		var score: float = rules.worth[province.worth] + (rules.next_door if next_door else 0.0)
		for good: String in wants:
			if province.known_for.has(good):
				score += rules.wanted_goods
		if taste.get("kin_first", false) and reasons.has("Their people already live in your nation"):
			score += rules.kin
		score *= control
		if score > most:
			most = score
			best = province
	if best != null:
		Commands.claim_land(state, country.id, best.id, _terms_for(state, country, best, taste), taste.how)


static func _terms_for(state: GameState, country: Country, province: Province, taste: Dictionary) -> String:
	## Those who would sign a treaty buy the land where they can easily pay for it and the people are as willing.
	if taste.terms != "treaty":
		return taste.terms
	var spare: float = country.treasury - state.claims_rules.rulers.spare_coins - RulerMechanic.monthly_costs(country) * 3.0
	if ClaimGiftMechanic.price_of(state, country, province, "land") * 2.0 > spare \
			or ClaimGiftMechanic.size_of(state, province, "land") > ClaimGiftMechanic.in_stock(state, country) * 4.0:
		return "treaty"
	var gifts := int(state.claims_rules.welcome.most_gifts)
	var said := func(terms: String) -> String: return ClaimMechanic.answer(state, ClaimMechanic.welcome(ClaimMechanic.welcome_reasons(state, country, province, terms, taste.how, gifts)))
	return "purchase" if said.call("purchase") == said.call("treaty") else "treaty"


static func _wants_coal(state: GameState, country: Country) -> bool:
	## A nation with steam pumps and little coal of its own looks for more, whatever its taste.
	var rules: Dictionary = state.claims_rules.rulers
	if not country.techs.has(rules.coal_tech):
		return false
	var places := 0
	for province in country.provinces:
		places += HeatingMechanic.coal_places(state, province)
	return places < rules.coal_places


static func _work_on(state: GameState, country: Country, claim: Dictionary) -> void:
	var rules: Dictionary = state.claims_rules
	if claim.idle >= rules.rulers.gives_up_after:
		Commands.abandon_claim(state, country.id)
		return
	var province: Province = state.provinces[claim.province]
	if claim.progress > 0.5 and claim.gifts < rules.welcome.most_gifts and claim.get("orders", []).is_empty():
		var points := ClaimMechanic.welcome(ClaimMechanic.welcome_reasons(state, country, province, claim.terms, claim.how, claim.gifts))
		var now := ClaimMechanic.answer(state, points)
		if now != "willing" and ClaimMechanic.answer(state, points + rules.welcome.gift * (rules.welcome.most_gifts - claim.gifts)) != now:
			if ClaimGiftMechanic.resented(state, country, province) < 10.0 or Commands.give_gifts(state, country.id, "amends") != "":
				Commands.give_gifts(state, country.id)
	if claim.how == "soldiers":
		_send_soldiers(state, country, claim)


static func _send_soldiers(state: GameState, country: Country, claim: Dictionary) -> void:
	## Raises one company a month until there are enough, and marches them there.
	var men := 0.0
	var known := {}
	for unit in state.units_of(country.id):
		if NavyMechanic.is_ship(state, unit):
			continue
		men += unit.pop.size
		if unit.province() != claim.province and unit.route.is_empty():
			Commands.move_unit(state, country.id, unit.id, claim.province, known)   ## Companies still mustering set out when ready.
	if men >= claim.needed or country.treasury < 500.0:
		return
	var ways := MarchingMechanic.ways_from(state, country.id, claim.province)
	var places := country.provinces.filter(func(place: Province) -> bool: return ways.has(place.id) and not state.revolts.has(place.id))
	places.sort_custom(func(a: Province, b: Province) -> bool: return ways[a.id].days < ways[b.id].days)
	for place: Province in places:
		for pop in place.pops:
			if pop.pop_class in ["farmers", "labourers", "tribesmen"] and not SlaveryMechanic.is_owned(state, pop) \
					and Commands.raise_unit(state, country.id, pop.id) == "":
				return


static func _stand_down(state: GameState, country: Country) -> void:
	## Soldiers with nothing left to do settle down where they are, or go home first.
	if not WarMechanic.wars_of(state, country.id).is_empty() or not RevoltMechanic.in_arms(state, country.id).is_empty():
		return
	if state.claims.has(country.id):
		if state.claims[country.id].how == "soldiers":
			return
	elif PoliticsMechanic.months(state) - country.last_claim < state.claims_rules.rulers.garrison_months:
		for unit in state.units_of(country.id):
			if state.provinces[unit.province()].owner != country.id and unit.route.is_empty() and not unit.at_sea:
				_go_home(state, country, unit)
		return
	var in_forts := FortRulerMechanic.peace_garrisons(state, country)
	var kept := WarRulerMechanic.garrison(state, country) - in_forts.size()
	for unit in state.units_of(country.id):
		if unit.at_sea or not unit.route.is_empty() or NavyMechanic.is_ship(state, unit) or in_forts.has(unit):
			continue
		if kept > 0 and state.provinces[unit.province()].owner == country.id and ArmyMechanic.is_regular(state, unit):
			kept -= 1
			continue
		if Commands.disband_unit(state, country.id, unit.id) != "":
			_go_home(state, country, unit)


static func _go_home(state: GameState, country: Country, unit: ArmyUnit) -> void:
	if Commands.move_unit(state, country.id, unit.id, country.capital) != "":
		ArmyMechanic.break_up(state, unit)   ## Cut off, they stay where they are.
