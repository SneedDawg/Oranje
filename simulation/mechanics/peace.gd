class_name PeaceMechanic
extends RefCounted
## How wars end. The war score is a budget: each demand has a cost, and the total may not pass the score.
## Costs are under "demands" and the rest under "peace" in data/war.json.
## Terms are {winner, demands}. The leader of the winning side gets what is demanded. No demands means nothing changes.
## A demand is {kind, from} and, by kind: province with province and to, payment with halves, end_pact with pact,
## give_up_claim with province, client with provinces, type, origin and former: land that becomes a nation under the winner.
## give_up_claim protectorate and tributary make the loser a subject.


static func even() -> Dictionary:
	return {"winner": "", "demands": []}


# --- What can be asked, and what it costs ---

static func options(state: GameState, war: Dictionary, winner: String) -> Array[Dictionary]:
	## Everything the leader of a side could demand now.
	var result: Array[Dictionary] = []
	var loser := WarMechanic.foe(war, winner)
	for enemy: String in WarMechanic.foes(war, winner):
		for province in state.countries[enemy].provinces:
			if not province.occupier in WarMechanic.friends(war, winner) and not ClaimMechanic.is_near(state, state.countries[winner], province):
				continue
			result.append({"kind": "province", "from": enemy, "province": province.id, "to": winner})
			for third: String in province.lost_by:
				if third != winner and third != enemy and not state.countries[third].provinces.is_empty():
					result.append({"kind": "province", "from": enemy, "province": province.id, "to": third})
	result.append_array(client_options(state, war, winner))
	var worth := half_year(state, loser)
	for halves in range(1, int(state.war_rules.demands.payment_most) + 1):
		if worth > 1.0 and state.countries[loser].treasury >= worth * halves:
			result.append({"kind": "payment", "from": loser, "halves": halves})
	var ties := DiplomacyMechanic.pacts_between(state, winner, loser)
	for kind: String in ["commercial", "passage"]:
		if not ties.any(func(pact: Dictionary) -> bool: return pact.kind == kind):
			result.append({"kind": kind, "from": loser})
	for kind: String in ["protectorate", "tributary"]:
		if SubjectMechanic.problem(state, winner, loser, kind) == "":
			result.append({"kind": kind, "from": loser})
	if state.countries[loser].embargoes.has(winner):
		result.append({"kind": "end_embargo", "from": loser})
	for pact: Dictionary in DiplomacyMechanic.pacts_of(state, loser):
		if state.diplomacy_rules.pacts[pact.kind].get("defends", false) and not winner in [pact.a, pact.b] or SubjectMechanic.is_subject_kind(state, pact.kind) and winner != pact.a:
			result.append({"kind": "end_pact", "from": loser, "pact": pact.id})
	for province in state.countries[winner].provinces:
		if province.lost_by.has(loser):
			result.append({"kind": "give_up_claim", "from": loser, "province": province.id})
	if SlaveryMechanic.is_allowed(state, loser) and state.countries[loser].slave_trade_law != "banned" and state.countries[winner].beliefs.get("slavery", "") == "forbidden":
		result.append({"kind": "end_imports", "from": loser})
	return result


static func client_options(state: GameState, war: Dictionary, winner: String) -> Array[Dictionary]:
	## Nations that could rise from enemy land the winner's side holds: those of the past, and peoples who never had one.
	var result: Array[Dictionary] = []
	if winner == state.hospital_rules.country or not SubjectMechanic.bond(state, winner).is_empty():
		return result
	for enemy: String in WarMechanic.foes(war, winner):
		var country: Country = state.countries[enemy]
		var held := country.provinces.filter(func(province: Province) -> bool: return province.occupier in WarMechanic.friends(war, winner) and province.id != country.capital)
		if held.is_empty() or ClientMechanic.living_nations(state) >= int(state.client_rules.rules.most_nations):
			continue
		var lands := {}   ## Nation or people -> the provinces it would have.
		var past := ClientMechanic.formers(state)
		for province: Province in held:
			for id: String in past:
				if past[id].land.has(province.id) and ClientMechanic.is_remembered(state, past[id]):
					lands.get_or_add(id, []).append(province.id)
			var people := ClientMechanic.leading_people(state, province)
			if people != "":
				lands.get_or_add("people " + people, []).append(province.id)
		for key: String in lands:
			var ids: Array = lands[key]
			var land := ClientMechanic.places(state, ids)
			if ClientMechanic.people_in(land) < state.client_rules.rules.least_people or not ClientMechanic.is_joined(state, land):
				continue
			for who in ClientMechanic.identities(state, enemy, ids):
				if who.origin == "unit" or who.former != ("" if key.begins_with("people ") else key):
					continue
				for type: String in state.war_rules.demands.client.types:
					if ClientTypeMechanic.problem(state, winner, ids, type) == "":
						result.append({"kind": "client", "from": enemy, "provinces": ids, "type": type, "origin": who.origin, "former": who.former})
						break
	return result


static func half_year(state: GameState, country: String) -> float:
	## Six months of tax income.
	return state.countries[country].budget.get("Taxes", 0.0) * 6.0


static func price_parts(state: GameState, war: Dictionary, winner: String, province: Province) -> Dictionary:
	## Reason -> points of war score for a province. It follows what the province is worth next to the average
	## province that belongs to a nation. Without a war it is the plain price, which also guides sales and threats.
	var rules: Dictionary = state.war_rules.demands.province
	var average := {"people": 0.0, "land": 0.0, "buildings": 0.0}
	var count := 0
	for country: Country in state.countries.values():
		for place in country.provinces:
			count += 1
			var value := _value(state, place)
			for part: String in value:
				average[part] += value[part]
	var parts := {"Any province": float(rules.base)}
	var own := _value(state, province)
	for part: String in own:
		if average[part] > 0.0:
			parts[part.capitalize()] = rules.value * rules.weights[part] * own[part] * count / average[part]
	var owner: Country = state.countries[province.owner]
	if province.id == owner.capital:
		parts["Capital"] = float(rules.capital)
	if war.is_empty():
		return parts
	if war.aim == "province" and war.province == province.id and winner == war.attacker:
		_scale(parts, "The aim of the war", rules.aim)
	if WarMechanic.cause(state, winner, province.owner, "province", province.id) != "":
		_scale(parts, "A just cause", rules.just)
	if not province.occupier in WarMechanic.friends(war, winner):
		_scale(parts, "Your side does not hold it", rules.not_held)
	return parts


static func _value(state: GameState, province: Province) -> Dictionary:
	var works := 0.0
	for job: String in province.slots:
		if state.jobs[job].building == "works":
			works += province.slots[job]
	return {
		"people": float(province.population()),
		"land": float(state.claims_rules.rulers.worth.get(province.worth, 1)),
		"buildings": works + (province.harbour + province.granary + province.trade_works.size() + province.defences + int(province.has_seat)) * state.war_rules.demands.province.harbour_or_seat,
	}


static func _scale(parts: Dictionary, reason: String, times: float) -> void:
	var sum := 0.0
	for part: String in parts:
		sum += parts[part]
	parts[reason] = sum * (times - 1.0)


static func province_cost(state: GameState, war: Dictionary, winner: String, province: Province) -> float:
	var rules: Dictionary = state.war_rules.demands.province
	var sum := 0.0
	var parts := price_parts(state, war, winner, province)
	for part: String in parts:
		sum += parts[part]
	return clampf(sum, rules.least, rules.most)


static func price_text(state: GameState, war: Dictionary, winner: String, province: Province) -> String:
	## What makes up the price, for the interface.
	var rules: Dictionary = state.war_rules.demands.province
	var parts := price_parts(state, war, winner, province)
	var lines: Array[String] = []
	var sum := 0.0
	for part: String in parts:
		sum += parts[part]
		if roundi(parts[part]) != 0:
			lines.append("%s %+d" % [part, roundi(parts[part])])
	if sum < rules.least:
		lines.append("Lowest price for any province: %d" % rules.least)
	elif sum > rules.most:
		lines.append("Highest price for any province: %d" % rules.most)
	return "\n".join(lines)


static func cost(state: GameState, war: Dictionary, winner: String, demand: Dictionary) -> int:
	var rules: Dictionary = state.war_rules.demands
	match demand.kind:
		"province":
			return roundi(province_cost(state, war, winner, state.provinces[demand.province]))
		"client":
			var sum := 0.0
			for id: String in demand.provinces:
				sum += province_cost(state, war, winner, state.provinces[id])
			return roundi(sum * rules.client.share)
		"payment":
			return int(rules.payment * demand.halves)
		"end_pact":
			if state.pacts.has(demand.pact) and SubjectMechanic.is_subject_kind(state, state.pacts[demand.pact].kind):
				return int(rules.free_subject)
	return int(rules[demand.kind])


static func total(state: GameState, war: Dictionary, terms: Dictionary) -> int:
	var sum := 0
	for demand: Dictionary in terms.demands:
		sum += cost(state, war, terms.winner, demand)
	return sum


static func takes_land(terms: Dictionary) -> bool:
	return terms.demands.any(func(demand: Dictionary) -> bool: return demand.kind in ["province", "client"])


static func truce_years(state: GameState, war: Dictionary, terms: Dictionary) -> int:
	var rules: Dictionary = state.war_rules.peace
	return int(rules.truce_years) + floori(total(state, war, terms) / float(rules.truce_points_per_year))


static func demand_text(state: GameState, demand: Dictionary, winner: String) -> String:
	var from: String = state.countries[demand.from].map_name
	match demand.kind:
		"province":
			return "%s goes %sto %s" % [state.provinces[demand.province].name, "back " if state.provinces[demand.province].lost_by.has(demand.to) else "", state.countries[demand.to].map_name]
		"client":
			return "%s becomes %s of %s, with %s" % [ClientMechanic.identity(state, demand.from, demand).name, state.client_rules.types[demand.type].words, state.countries[winner].map_name,
				"1 province" if demand.provinces.size() == 1 else "%d provinces" % demand.provinces.size()]
		"payment":
			return "%s pays %d coins" % [from, roundi(half_year(state, demand.from) * demand.halves)]
		"commercial":
			return "%s signs a commercial treaty" % from
		"passage":
			return "%s opens its land to the armies of %s" % [from, state.countries[winner].map_name]
		"protectorate", "tributary":
			return "%s becomes %s of %s" % [from, state.diplomacy_rules.pacts[demand.kind].words, state.countries[winner].map_name]
		"end_embargo":
			return "%s ends its embargo" % from
		"end_pact":
			var pact: Dictionary = state.pacts.get(demand.pact, {})
			if not pact.is_empty() and SubjectMechanic.is_subject_kind(state, pact.kind):
				return "%s is free of %s" % [state.countries[pact.b].map_name, state.countries[pact.a].map_name]
			return "%s ends its pact" % from if pact.is_empty() else "%s ends %s with %s" % [from, state.diplomacy_rules.pacts[pact.kind].words, state.countries[DiplomacyMechanic.partner(pact, demand.from)].map_name]
		"give_up_claim":
			return "%s gives up its claim to %s" % [from, state.provinces[demand.province].name]
	return "%s ends the import of enslaved people" % from


static func terms_text(state: GameState, terms: Dictionary) -> String:
	if terms.demands.is_empty():
		return "nothing changes hands"
	return Chronicle.join_words(terms.demands.map(func(demand: Dictionary) -> String: return demand_text(state, demand, terms.winner)))


# --- Who agrees ---

static func problem(state: GameState, war: Dictionary, terms: Dictionary, freely := false) -> String:
	## Why these terms cannot be put on the table, or "". freely: the loser itself offers them.
	if terms.demands.is_empty():
		return ""
	var known := options(state, war, terms.winner)
	var seen := {}
	for demand: Dictionary in terms.demands:
		if not known.any(func(other: Dictionary) -> bool: return same(other, demand)):
			return "%s is not possible now." % demand_text(state, demand, terms.winner)
		var key: String = demand.kind + String(demand.get("province", "")) + str(demand.get("pact", "")) + str(demand.get("provinces", ""))
		if seen.has(key):
			return "The same thing is asked twice."
		seen[key] = true
		for id: String in demand.get("provinces", [demand.province] if demand.kind == "province" else []):
			if seen.has("land " + id):
				return "%s is asked for twice." % state.provinces[id].name
			seen["land " + id] = true
		if demand.kind in ["protectorate", "tributary"]:
			if seen.has("subject"):
				return "A nation is either a protectorate or a tributary."
			seen["subject"] = true
		if demand.kind == "province" and not freely and terms.winner == war.attacker and war.aim == "province" and demand.province == war.province and war.held < state.war_rules.score.hold_months:
			return "%s must be held for %d months first." % [state.provinces[war.province].name, state.war_rules.score.hold_months]
	if freely:
		return ""
	var score := WarMechanic.score(state, war, terms.winner)
	if takes_land(terms) and score < state.war_rules.peace.land_from:
		return "No land changes hands below a war score of %d." % state.war_rules.peace.land_from
	if total(state, war, terms) > score:
		return "The demands cost %d and your war score is %d." % [total(state, war, terms), maxi(0, floori(score))]
	return ""


static func same(a: Dictionary, b: Dictionary) -> bool:
	return a.keys().all(func(key: String) -> bool: return str(a[key]) == str(b.get(key))) and a.size() == b.size()


static func can_impose(state: GameState, war: Dictionary, country: String, terms: Dictionary) -> bool:
	return terms.winner == country and not terms.demands.is_empty() and problem(state, war, terms) == "" \
		and WarMechanic.score(state, war, country) >= state.war_rules.peace.imposed_at


static func gives_in_at(state: GameState, war: Dictionary, loser: String, terms: Dictionary) -> float:
	## The war score against it at which a computer nation agrees to terms that are within the budget.
	var rules: Dictionary = state.war_rules.peace
	var tired: bool = PoliticsMechanic.months(state) - war.since >= rules.tired_months
	var line: float = rules.gives_in_tired if tired else rules.gives_in
	var ours := 0.0
	var theirs := 0.0
	for friend: String in WarMechanic.friends(war, loser):
		ours += WarRulerMechanic.power(state, friend)
	for enemy: String in WarMechanic.foes(war, loser):
		theirs += WarRulerMechanic.power(state, enemy)
	line -= rules.stronger_shifts * clampf(log(maxf(theirs, 1.0) / maxf(ours, 1.0)) / log(2.0), -1.0, 1.0)
	if not takes_land(terms):
		line -= rules.without_land
	return clampf(line, rules.land_from if takes_land(terms) else 10.0, rules.imposed_at)


static func would_accept(state: GameState, war: Dictionary, country: String, terms: Dictionary) -> bool:
	## Whether a computer nation that leads a side agrees to terms.
	var rules: Dictionary = state.war_rules.peace
	var score := WarMechanic.score(state, war, country)
	var months: int = PoliticsMechanic.months(state) - war.since
	if terms.demands.is_empty():
		return score < 0.0 and score > -rules.gives_in or months >= rules.even_after_months and score <= rules.even_within or months >= rules.tired_months * 2
	if terms.winner == country:
		## It is being offered something. It takes its aim, or a fair part of what it has earned.
		return terms.demands.any(func(demand: Dictionary) -> bool: return demand.get("province", "") == war.province and war.province != "") \
			or total(state, war, terms) >= score * rules.enough
	return problem(state, war, terms) == "" and -score >= gives_in_at(state, war, country, terms)


# --- What computer nations ask for ---

static func choose(state: GameState, war: Dictionary, winner: String) -> Dictionary:
	## The best demands within the budget: first the aim, then land worth having, then money and the rest.
	var score := WarMechanic.score(state, war, winner)
	var wishes: Array = []   ## [demand, value]
	var seats := ClaimMechanic.seats_of(state, state.countries[winner])
	for demand in options(state, war, winner):
		var value := 0.0
		match demand.kind:
			"province":
				if demand.to != winner:
					continue
				var place: Province = state.provinces[demand.province]
				if winner == war.attacker and place.id == war.province:
					if war.held < state.war_rules.score.hold_months:
						continue
					value = 100.0
				elif score >= state.war_rules.peace.land_from:
					value = _land_value(state, winner, place, seats)
			"client":   ## For a nation that could not hold the land itself.
				if score >= state.war_rules.peace.land_from:
					value = 9.0
			"payment":
				value = 6.0 + demand.halves + (90.0 if war.aim == "payment" and winner == war.attacker else 0.0)
			"protectorate", "tributary":
				value = 7.0 + state.rulers.get(state.countries[winner].ruler, {}).get("diplomacy", {}).get(demand.kind, 0.0) / 5.0
				if war.aim == "freedom" and winner == war.defender:
					value += 90.0
			"end_embargo":
				value = 8.0
			"end_imports":
				value = 5.0
			"commercial":
				value = 3.0
			"end_pact", "give_up_claim":
				value = 2.0
		if value > 0.0:
			wishes.append([demand, value])
	wishes.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var terms := {"winner": winner, "demands": []}
	var left := score
	var paid := false
	var bound := false
	var taken := {}
	for wish: Array in wishes:
		var demand: Dictionary = wish[0]
		var price := cost(state, war, winner, demand)
		var land: Array = demand.get("provinces", [demand.province] if demand.kind == "province" else [])
		if land.any(func(id: String) -> bool: return taken.has(id)):
			continue
		if price > left or paid and demand.kind == "payment" or bound and demand.kind in ["protectorate", "tributary"]:
			continue
		if demand.kind in ["protectorate", "tributary"]:
			bound = true
		terms.demands.append(demand)
		for id: String in land:
			taken[id] = true
		left -= price
		paid = paid or demand.kind == "payment"
	return terms


static func _land_value(state: GameState, country: String, province: Province, seats: Array[Dictionary]) -> float:
	## Above 10 it is worth more than money. 0 when it could not be kept.
	var next_door := province.neighbours.any(func(id: String) -> bool: return state.provinces[id].owner == country)
	var just := WarMechanic.cause(state, country, province.owner, "province", province.id) != ""
	if not next_door and not just or ClaimMechanic.expected_control(state, province, seats) < state.war_rules.rulers.least_control:
		return 0.0
	return 10.0 + state.claims_rules.rulers.worth.get(province.worth, 1) * (2.0 if just else 1.0)


# --- The end ---

static func end(state: GameState, war: Dictionary, terms: Dictionary) -> void:
	var years := truce_years(state, war, terms)
	var text := "%s and %s have made peace: %s. The truce lasts %d years." % [state.countries[war.attacker].name, state.countries[war.defender].name, terms_text(state, terms), years]
	var freely: bool = terms.winner != "" and WarMechanic.score(state, war, terms.winner) < state.war_rules.peace.imposed_at
	var costs: Array = terms.demands.map(func(demand: Dictionary) -> int: return cost(state, war, terms.winner, demand))
	BattleMechanic.break_off(state, war.attackers, war.defenders)
	LootingMechanic.settle(state, war)
	WarRecordMechanic.close(state, war, terms_text(state, terms))
	state.wars.erase(war.id)
	_give_all_back(state, war.attackers, war.defenders)
	for demand: Dictionary in terms.demands:
		if demand.kind in ["province", "client"] and freely and demand.from != WarMechanic.foe(war, terms.winner) and demand.from != state.player:
			DiplomacyMechanic.lose_trust(state, WarMechanic.foe(war, terms.winner), state.diplomacy_rules.trust.gave_away_ally, "gave away land of its ally %s" % state.countries[demand.from].name)
		apply(state, terms.winner, demand)
	if terms.winner != "" and not terms.demands.is_empty():
		RevoltMechanic.spark_all(state, state.countries[WarMechanic.foe(war, terms.winner)])
	for i in terms.demands.size():
		if terms.demands[i].kind == "client" or terms.demands[i].kind == "province" and terms.demands[i].to == terms.winner:
			DiplomacyMechanic.alarm(state, terms.winner, terms.demands[i].from, costs[i])
	_make_truces(state, war.attackers, war.defenders, years)
	_go_home(state, war.attackers + war.defenders)
	WarMechanic.tell(state, war, text, "peace", war.province if war.province != "" else String(state.countries[war.defender].capital), war.id)


static func leave(state: GameState, war: Dictionary, country: String) -> void:
	## One ally makes its own peace. Nothing changes hands.
	var enemies := WarMechanic.foes(war, country)
	var side := WarMechanic.side_of(war, country)
	WarMechanic.tell(state, war, "%s has left the war and made its own peace." % state.countries[country].name, "peace", String(state.countries[country].capital))
	BattleMechanic.break_off(state, [country], enemies)
	LootingMechanic.settle(state, war)
	war[side].erase(country)
	_give_all_back(state, [country], enemies)
	_make_truces(state, [country], enemies, int(state.war_rules.peace.truce_years))
	_go_home(state, [country] + enemies)
	DiplomacyMechanic.lose_trust(state, country, state.diplomacy_rules.trust.left_war, "left its allies in a war")
	DiplomacyMechanic.remember(state, war[side][0], country, "Left our war", -state.diplomacy_rules.standing.left_war)


static func _make_truces(state: GameState, ours: Array, theirs: Array, years: int) -> void:
	for a: String in ours:
		for b: String in theirs:
			state.truces[WarMechanic.pair(a, b)] = PoliticsMechanic.months(state) + years * 12
			for side: Array in [[a, b], [b, a]]:
				DiplomacyMechanic.remember(state, side[0], side[1], "Past war", -state.diplomacy_rules.standing.past_war, state.diplomacy_rules.standing.past_war)


static func _give_all_back(state: GameState, ours: Array, theirs: Array) -> void:
	## Everything the two sides hold of each other.
	for province: Province in state.provinces.values():
		if province.occupier != "" and (province.owner in ours and province.occupier in theirs or province.owner in theirs and province.occupier in ours):
			_give_back(state, province)
		if province.siege_by != "" and (province.owner in ours and province.siege_by in theirs or province.owner in theirs and province.siege_by in ours):
			province.siege_by = ""
			province.siege = 0.0


static func _go_home(state: GameState, countries: Array) -> void:
	state.sea_days.clear()
	for unit: ArmyUnit in state.units.values():
		if unit.country in countries:
			bring_home(state, unit)


static func apply(state: GameState, winner: String, demand: Dictionary) -> void:
	var loser: Country = state.countries[demand.from]
	match demand.kind:
		"province":
			hand_over(state, state.provinces[demand.province], demand.to, demand.from)
		"client":
			ClientMechanic.found(state, loser.id, demand, winner)
		"payment":
			var coins := minf(half_year(state, loser.id) * demand.halves, maxf(0.0, loser.treasury))
			loser.note_money("War payments", -coins)
			state.countries[winner].note_money("War payments", coins)
		"commercial", "passage":
			DiplomacyMechanic.sign_pact(state, demand.kind, loser.id, winner)
		"protectorate", "tributary":
			DiplomacyMechanic.sign_pact(state, demand.kind, winner, loser.id)
		"end_embargo":
			Commands.set_embargo(state, loser.id, winner, false)
		"end_pact":
			if state.pacts.has(demand.pact):
				DiplomacyMechanic.end_pact(state, state.pacts[demand.pact])
		"give_up_claim":
			state.provinces[demand.province].lost_by.erase(loser.id)
		"end_imports":
			Commands.decree_law(state, loser.id, "slave_trade", "banned")


static func _give_back(state: GameState, province: Province) -> void:
	province.occupier = ""
	province.control = province.control_before * state.war_rules.occupation.control_left


static func hand_over(state: GameState, province: Province, winner: String, loser: String, welcome := false) -> void:
	## winner is empty when the people there leave to live without a state. welcome: they chose it themselves.
	if state.revolts.has(province.id):
		RevoltMechanic.drop(state, province)
	for pop in province.pops:
		if not welcome and not CasteMechanic.is_first_or_kin(state, winner, pop.culture):
			UnrestMechanic.stir(pop, state.war_rules.peace.conquered_militancy)
	province.treaty = {}
	province.liberties = {}
	OwnersMechanic.leave_nation(province)
	province.occupier = ""
	province.construction.clear()
	province.land.held = 0.0
	province.lost_by[loser] = PoliticsMechanic.months(state)
	province.taken = 0 if welcome else PoliticsMechanic.months(state)
	var country: Country = state.countries[loser]
	country.rally_points.erase(province.id)
	if country.settlement_province == province.id:
		country.settlement_province = ""
	state.give_province(province, winner)
	if winner == "":
		province.owners = {}
		for pop in province.pops:
			if not SlaveryMechanic.is_owned(state, pop):
				if pop.pop_class != TribeMechanic.CLASS:
					pop.pop_class = "farmers"   ## Everyone there lives off the land.
				pop.job = ""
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


static func bring_home(state: GameState, unit: ArmyUnit) -> void:
	## Peace sends armies back from land that is closed to them again.
	MarchingMechanic.cancel_ship(unit)
	unit.retreating = false
	var ends: String = unit.route.back() if not unit.route.is_empty() else unit.province()
	if NavyMechanic.is_ship(state, unit):
		NavyMechanic.keep_home(state, unit)
		return
	if MarchingMechanic.may_enter(state, unit.country, ends) and MarchingMechanic.may_enter(state, unit.country, unit.province()):
		return
	var place := WarMechanic.nearest_own(state, unit.country, unit.province())
	if place == "":
		return
	unit.pop.province = place
	unit.route.clear()
	unit.voyage.clear()
	unit.at_sea = false
	unit.tile = ""
	unit.days_left = 0
