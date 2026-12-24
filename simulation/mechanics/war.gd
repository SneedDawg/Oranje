class_name WarMechanic
extends RefCounted
## Who is at war, for what, how the war stands and how it ends. Fighting is in battles.gd and navy.gd.
## GameState.wars: id -> {id, attacker, defender, aim, province, unjust, since, held, tally, offer}.
## aim is "province" or "payment". tally: country -> points from battles and ships. offer: {from, terms, month}.
## terms are "aim" (the attacker gets what it wanted), "even" (nothing changes) or "payment" (the attacker pays).


static func run(state: GameState) -> void:
	for id: int in state.wars.keys():
		var war: Dictionary = state.wars[id]
		if state.countries[war.attacker].provinces.is_empty() or state.countries[war.defender].provinces.is_empty():
			end(state, war, "even")
			continue
		if war.aim == "province" and state.provinces[war.province].owner != war.defender:
			end(state, war, "even")   ## It has gone to somebody else.
			continue
		if war.aim == "province":
			war.held = war.held + 1 if state.provinces[war.province].occupier == war.attacker else 0
		if not war.offer.is_empty() and PoliticsMechanic.months(state) - war.offer.month > state.war_rules.peace.offer_months:
			war.offer = {}
			war.quiet_until = PoliticsMechanic.months(state) + 6


# --- Who fights whom ---

static func between(state: GameState, a: String, b: String) -> Dictionary:
	for war: Dictionary in state.wars.values():
		if war.attacker == a and war.defender == b or war.attacker == b and war.defender == a:
			return war
	return {}


static func at_war(state: GameState, a: String, b: String) -> bool:
	return not state.wars.is_empty() and not between(state, a, b).is_empty()


static func wars_of(state: GameState, country: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for war: Dictionary in state.wars.values():
		if war.attacker == country or war.defender == country:
			result.append(war)
	return result


static func foe(war: Dictionary, country: String) -> String:
	return war.defender if war.attacker == country else war.attacker


static func holder(province: Province) -> String:
	## Who really holds a province now.
	return province.occupier if province.occupier != "" else province.owner


# --- Starting ---

static func truce_months(state: GameState, a: String, b: String) -> int:
	var key := a + "+" + b if a < b else b + "+" + a
	return maxi(0, int(state.truces.get(key, -100000)) - PoliticsMechanic.months(state))


static func problem(state: GameState, country: String, other: String) -> String:
	## Why a country cannot attack another now, or "".
	if country == other or state.countries[other].provinces.is_empty():
		return "There is nobody to fight."
	if at_war(state, country, other):
		return "You are already at war with %s." % state.countries[other].name
	var truce := truce_months(state, country, other)
	if truce > 0:
		return "Your truce with %s lasts for another %d months." % [state.countries[other].name, truce]
	return ""


static func targets(state: GameState, country: String, other: String) -> Array[Province]:
	## Provinces a country could claim: next to its own land, or on a coast its ships can reach.
	var result: Array[Province] = []
	for province in state.countries[other].provinces:
		if ClaimMechanic.is_near(state, state.countries[country], province):
			result.append(province)
	return result


static func cause(state: GameState, country: String, other: String, aim: String, province: String) -> String:
	## What makes a war just in the eyes of the attacker's own people, or "".
	if aim == "payment":
		return "They have closed their markets to you" if state.countries[other].embargoes.has(country) else ""
	var place: Province = state.provinces[province]
	if place.lost_by.has(country):
		return "It was once yours"
	var kin := 0.0
	for pop in place.pops:
		if CasteMechanic.is_first_or_kin(state, country, pop.culture):
			kin += pop.size
	return "Your own kin live there" if kin > place.population() / 2.0 else ""


static func begin(state: GameState, country: String, other: String, aim: String, province: String) -> void:
	var war := {"id": state.next_war, "attacker": country, "defender": other, "aim": aim, "province": province,
		"unjust": cause(state, country, other, aim, province) == "", "since": PoliticsMechanic.months(state),
		"held": 0, "tally": {country: 0.0, other: 0.0}, "offer": {}}
	state.next_war += 1
	state.wars[war.id] = war
	state.sea_days.clear()
	if war.unjust:
		for place in state.countries[country].provinces:
			for pop in place.pops:
				UnrestMechanic.stir(pop, state.war_rules.anger.unjust_at_once)
	if other == state.hospital_rules.country:
		state.hospital.get_or_add("foes", {})[country] = true
	var place := province if province != "" else String(state.countries[other].capital)
	tell(state, war, "%s has declared war on %s. It wants %s." % [state.countries[country].name, state.countries[other].name, aim_text(state, war)], "war", place)


static func aim_text(state: GameState, war: Dictionary) -> String:
	return state.provinces[war.province].name if war.aim == "province" else "a payment"


static func tell(state: GameState, war: Dictionary, text: String, kind: String, province := "") -> void:
	for id: String in [war.attacker, war.defender]:
		state.log_event(id, text, kind, province)
	if not state.player in [war.attacker, war.defender]:
		state.log_event(state.player, text, "war_abroad", province)


# --- How it stands ---

static func score_parts(state: GameState, war: Dictionary, country: String) -> Dictionary:
	## Reason -> points for one side. The interface shows the same list.
	var rules: Dictionary = state.war_rules.score
	var other := foe(war, country)
	var parts := {}
	var people := 0.0
	var held := 0.0
	for province in state.countries[other].provinces:
		people += province.population()
		if province.occupier == country:
			held += province.population()
	if held > 0.0:
		parts["Land occupied"] = rules.occupied * held / maxf(people, 1.0)
	if war.attacker == country and war.held > 0:
		parts["%s is held" % aim_text(state, war)] = rules.aim_held + minf(rules.aim_most, war.held * rules.aim_monthly)
	if war.tally[country] > 0.0:
		parts["Battles and ships"] = minf(war.tally[country], rules.battles_most)
	var shut := NavyMechanic.blockaded_share(state, other, country)
	if shut > 0.0:
		parts["Blockade"] = rules.blockade * shut
	var months: int = PoliticsMechanic.months(state) - war.since
	if war.defender == country and months > rules.patience_months:
		parts["They have not won"] = (months - rules.patience_months) * rules.defender_monthly
	return parts


static func score(state: GameState, war: Dictionary, country: String) -> float:
	## From -100, lost, to 100, won.
	var sum := 0.0
	for side: String in [country, foe(war, country)]:
		var parts := score_parts(state, war, side)
		for part: String in parts:
			sum += parts[part] if side == country else -parts[part]
	return clampf(sum, -100.0, 100.0)


static func note_losses(state: GameState, loser: String, enemies: Array, points: float) -> void:
	## Points for whoever is fighting the loser, less for what they lose themselves.
	for enemy: String in enemies:
		var war := between(state, loser, enemy)
		if war.is_empty():
			continue
		var from_theirs := minf(war.tally[loser], points)
		war.tally[loser] -= from_theirs
		war.tally[enemy] += points - from_theirs


static func anger(state: GameState, country: String) -> Dictionary:
	## Causes of militancy from war. See UnrestMechanic.causes.
	var rules: Dictionary = state.war_rules.anger
	var longest := 0
	var unjust := false
	for war in wars_of(state, country):
		longest = maxi(longest, PoliticsMechanic.months(state) - war.since)
		unjust = unjust or war.attacker == country and war.unjust
	var causes := {}
	if longest > 0:
		causes["War"] = minf(rules.war_most, longest / 12.0 * rules.war_yearly)
	if unjust:
		causes["An unjust war"] = float(rules.unjust)
	return causes


# --- Peace ---

static func good_for(war: Dictionary, terms: String) -> String:
	match terms:
		"aim":
			return war.attacker
		"payment":
			return war.defender
	return ""


static func terms_text(state: GameState, war: Dictionary, terms: String) -> String:
	var attacker: String = state.countries[war.attacker].name
	var defender: String = state.countries[war.defender].name
	match terms:
		"aim":
			return "%s goes to %s" % [state.provinces[war.province].name, attacker] if war.aim == "province" else "%s pays %s %s coins" % [defender, attacker, str(roundi(payment(state, war.defender)))]
		"payment":
			return "%s pays %s %s coins" % [attacker, defender, str(roundi(payment(state, war.attacker)))]
	return "nothing changes hands"


static func payment(state: GameState, loser: String) -> float:
	return clampf(state.population_of(loser) * state.war_rules.peace.payment_per_person, 0.0, maxf(0.0, state.countries[loser].treasury))


static func would_accept(state: GameState, war: Dictionary, country: String, terms: String) -> bool:
	## Whether a computer nation agrees to terms.
	var rules: Dictionary = state.war_rules.peace
	var now := score(state, war, country)
	var months: int = PoliticsMechanic.months(state) - war.since
	var winner := good_for(war, terms)
	if winner == country:
		return true
	if winner == "":
		return now < 0.0 and now > -rules.gives_in or months >= rules.even_after_months and now <= rules.even_within or months >= rules.tired_months * 2
	return now <= -(rules.gives_in if months < rules.tired_months else rules.gives_in_tired)


static func can_dictate(state: GameState, war: Dictionary, country: String, terms: String) -> bool:
	if terms == "aim" and war.aim == "province" and war.held < state.war_rules.score.hold_months:
		return false   ## The defender gets a chance to win it back.
	return good_for(war, terms) == country and score(state, war, country) >= state.war_rules.score.dictate


static func end(state: GameState, war: Dictionary, terms: String) -> void:
	var a: String = war.attacker
	var b: String = war.defender
	state.wars.erase(war.id)
	var text := "%s and %s have made peace: %s." % [state.countries[a].name, state.countries[b].name, terms_text(state, war, terms)]
	for province: Province in state.provinces.values():
		if province.owner == a and province.occupier == b or province.owner == b and province.occupier == a:
			_give_back(state, province)
		if province.siege_by in [a, b]:
			province.siege_by = ""
			province.siege = 0.0
	if terms == "aim" and war.aim == "province":
		_hand_over(state, state.provinces[war.province], a, b)
	elif terms != "even":
		var loser := b if terms == "aim" else a
		var winner := a if terms == "aim" else b
		var coins := payment(state, loser)
		state.countries[loser].note_money("War payments", -coins)
		state.countries[winner].note_money("War payments", coins)
	state.truces[a + "+" + b if a < b else b + "+" + a] = PoliticsMechanic.months(state) + int(state.war_rules.peace.truce_years * 12)
	for unit: ArmyUnit in state.units.values():
		if unit.country in [a, b]:
			_bring_home(state, unit)
	state.sea_days.clear()
	tell(state, war, text, "peace", war.province if war.province != "" else String(state.countries[b].capital))


static func _give_back(state: GameState, province: Province) -> void:
	province.occupier = ""
	province.control = province.control_before * state.war_rules.occupation.control_left


static func _hand_over(state: GameState, province: Province, winner: String, loser: String) -> void:
	for pop in province.pops:
		pop.revolt = 0
		if not CasteMechanic.is_first_or_kin(state, winner, pop.culture):
			UnrestMechanic.stir(pop, state.war_rules.peace.conquered_militancy)
	state.revolts.erase(province.id)
	province.treaty = {}
	OwnersMechanic.leave_nation(province)
	province.occupier = ""
	province.construction.clear()
	province.lost_by[loser] = PoliticsMechanic.months(state)
	var country: Country = state.countries[loser]
	country.rally_points.erase(province.id)
	if country.settlement_province == province.id:
		country.settlement_province = ""
	state.give_province(province, winner)
	if not SlaveryMechanic.is_allowed(state, winner):
		for pop: Pop in province.pops.duplicate():
			if SlaveryMechanic.is_owned(state, pop):
				SlaveryMechanic.set_free(state, pop)
	if country.provinces.is_empty():
		for unit in state.units_of(loser):
			unit.at_sea = false
			unit.tile = ""
			unit.pop.province = province.id
			ArmyMechanic.break_up(state, unit)
		state.claims.erase(loser)
		state.log_event(state.player, "%s is no more." % country.name, "war")


static func _bring_home(state: GameState, unit: ArmyUnit) -> void:
	## Peace sends armies back from land that is closed to them again.
	unit.retreating = false
	var ends: String = unit.route.back() if not unit.route.is_empty() else unit.province()
	if NavyMechanic.is_ship(state, unit):
		NavyMechanic.keep_home(state, unit)
		return
	if MarchingMechanic.may_enter(state, unit.country, ends) and MarchingMechanic.may_enter(state, unit.country, unit.province()):
		return
	var place := nearest_own(state, unit.country, unit.province())
	if place == "":
		return
	unit.pop.province = place
	unit.route.clear()
	unit.voyage.clear()
	unit.at_sea = false
	unit.tile = ""
	unit.days_left = 0


static func nearest_own(state: GameState, country: String, from: String) -> String:
	var best := ""
	var middle: Vector2 = state.provinces[from].center
	for province in state.countries[country].provinces:
		if province.occupier == "" and (best == "" or middle.distance_to(province.center) < middle.distance_to(state.provinces[best].center)):
			best = province.id
	return best
