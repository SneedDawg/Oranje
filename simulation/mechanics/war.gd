class_name WarMechanic
extends RefCounted
## Who is at war, for what, and how the war stands. Fighting is in battles.gd and navy.gd, and peace in peace.gd.
## GameState.wars: id -> {id, attacker, defender, attackers, defenders, aim, province, unjust, broke_truce, since, held, tally, offer,
## record, conduct}. record is what goes into the history, see WarRecordMechanic. conduct: country -> how its army treats enemy land, see LootingMechanic.
## attacker and defender lead their sides and make the peace. attackers and defenders list everyone, leaders first.
## aim is "province" or "payment". tally: country -> points from battles and ships. offer: {from, terms, month}. See PeaceMechanic.


static func run(state: GameState) -> void:
	for id: int in state.wars.keys():
		var war: Dictionary = state.wars[id]
		for side: String in ["attackers", "defenders"]:
			for country: String in war[side].duplicate():
				if state.countries[country].provinces.is_empty() and country != war[side][0]:
					war[side].erase(country)
		if state.countries[war.attacker].provinces.is_empty() or state.countries[war.defender].provinces.is_empty():
			PeaceMechanic.end(state, war, PeaceMechanic.even())
			continue
		if war.aim == "province" and not state.provinces[war.province].owner in war.defenders:
			PeaceMechanic.end(state, war, PeaceMechanic.even())   ## It has gone to somebody else.
			continue
		if war.aim == "province":
			war.held = war.held + 1 if state.provinces[war.province].occupier in war.attackers else 0
		if not war.offer.is_empty() and PoliticsMechanic.months(state) - war.offer.month > state.war_rules.peace.offer_months:
			war.offer = {}
			war.quiet_until = PoliticsMechanic.months(state) + 6


# --- Who fights whom ---

static func side_of(war: Dictionary, country: String) -> String:
	return "attackers" if country in war.attackers else "defenders" if country in war.defenders else ""


static func friends(war: Dictionary, country: String) -> Array:
	## Everyone on its side, itself included.
	return war[side_of(war, country)]


static func foes(war: Dictionary, country: String) -> Array:
	return war.defenders if country in war.attackers else war.attackers


static func between(state: GameState, a: String, b: String) -> Dictionary:
	## The war in which two countries are on opposite sides, or {}.
	for war: Dictionary in state.wars.values():
		if a in war.attackers and b in war.defenders or b in war.attackers and a in war.defenders:
			return war
	return {}


static func together(state: GameState, a: String, b: String) -> bool:
	## Whether two countries fight on the same side of a war.
	for war: Dictionary in state.wars.values():
		if a in war.attackers and b in war.attackers or a in war.defenders and b in war.defenders:
			return true
	return false


static func at_war(state: GameState, a: String, b: String) -> bool:
	if not state.revolts.is_empty() and (RevoltMechanic.is_rising(a) or RevoltMechanic.is_rising(b)):
		return RevoltMechanic.opposes(state, a, b)
	return not state.wars.is_empty() and not between(state, a, b).is_empty()


static func wars_of(state: GameState, country: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for war: Dictionary in state.wars.values():
		if country in war.attackers or country in war.defenders:
			result.append(war)
	return result


static func foe(war: Dictionary, country: String) -> String:
	## Who leads the other side.
	return war.defender if country in war.attackers else war.attacker


static func leader(war: Dictionary, country: String) -> String:
	return war.attacker if country in war.attackers else war.defender


static func leads(war: Dictionary, country: String) -> bool:
	return country in [war.attacker, war.defender]


static func holder(province: Province) -> String:
	## Who really holds a province now.
	return province.occupier if province.occupier != "" else province.owner


# --- Starting ---

static func truce_months(state: GameState, a: String, b: String) -> int:
	return maxi(0, int(state.truces.get(pair(a, b), -100000)) - PoliticsMechanic.months(state))


static func pair(a: String, b: String) -> String:
	return a + "+" + b if a < b else b + "+" + a


static func problem(state: GameState, country: String, other: String, may_break_truce := false) -> String:
	## Why a country cannot attack another now, or "".
	if country == other or state.countries[other].provinces.is_empty():
		return "There is nobody to fight."
	if at_war(state, country, other):
		return "You are already at war with %s." % state.countries[other].name
	if together(state, country, other):
		return "You are fighting on the same side as %s." % state.countries[other].name
	var led := SubjectMechanic.protector(state, country)
	if led != "":
		return "You are a protectorate of %s, which decides your wars." % state.countries[led].name
	for pact in DiplomacyMechanic.pacts_between(state, country, other):
		var kind: Dictionary = state.diplomacy_rules.pacts[pact.kind]
		if kind.get("no_attack", false) and (pact.a == country or not kind.get("from_gives", false) or kind.get("subject", false)):
			return "You have %s with %s. End it before you attack." % [kind.words, state.countries[other].name] if not kind.get("subject", false) else "One of you is the overlord of the other. That bond must end before a war."
	var truce := truce_months(state, country, other)
	if truce > 0 and not may_break_truce:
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
	if aim == "freedom":
		return "They refuse you your freedom"
	if RaidMechanic.gave_cause(state, other, country):
		return "Their raiders carried off your people"
	if aim == "payment":
		if state.countries[other].embargoes.has(country):
			return "They have closed their markets to you"
		var parts := DiplomacyMechanic.standing_parts(state, country, other)
		if parts.has("Refused to pay its debts"):
			return "They refuse to pay what they owe you"
		if parts.has("Seized our merchants' works"):
			return "They seized what your merchants owned"
		return "They stopped paying you tribute" if parts.has("Stopped tribute") else ""
	var place: Province = state.provinces[province]
	if place.lost_by.has(country):
		return "It was once yours"
	var kin := 0.0
	for pop in place.pops:
		if CasteMechanic.is_first_or_kin(state, country, pop.culture):
			kin += pop.size
	if kin > place.population() / 2.0:
		return "Your own kin live there"
	return "Settlers they protect press on your border" if SettlingMechanic.presses_on(state, country, other) else ""


static func begin(state: GameState, country: String, other: String, aim: String, province: String) -> void:
	var broke_truce := truce_months(state, country, other) > 0
	var war := {"id": state.next_war, "attacker": country, "defender": other, "attackers": [country], "defenders": [other],
		"aim": aim, "province": province, "unjust": broke_truce or cause(state, country, other, aim, province) == "", "broke_truce": broke_truce,
		"since": PoliticsMechanic.months(state), "held": 0, "tally": {country: 0.0, other: 0.0}, "offer": {}}
	state.next_war += 1
	state.wars[war.id] = war
	WarRecordMechanic.open(state, war)
	for pair: Array in [[country, other], [other, country]]:   ## People who share the enemy's nation see their chance.
		RevoltMechanic.spark(state, state.countries[pair[0]], "national", state.countries[pair[1]].first_people)
	state.sea_days.clear()
	if war.unjust:
		for place in state.countries[country].provinces:
			for pop in place.pops:
				UnrestMechanic.stir(pop, state.war_rules.anger.unjust_at_once * (state.war_rules.anger.broke_truce if broke_truce else 1.0))
	if broke_truce:
		state.truces.erase(pair(country, other))
	var place := province if province != "" else String(state.countries[other].capital)
	tell(state, war, "%s has declared war on %s%s. It wants %s." % [state.countries[country].name, state.countries[other].name,
		" and broken their truce" if broke_truce else "", aim_text(state, war)], "war", place)
	_meet(state, country, other)
	if war.unjust:
		DiplomacyMechanic.condemn(state, country)
	DiplomacyMechanic.war_began(state, war)


static func join(state: GameState, war: Dictionary, country: String, side: String) -> void:
	var enemies: Array = war.defenders if side == "attackers" else war.attackers
	war[side].append(country)
	war.tally[country] = 0.0
	WarRecordMechanic.add(state, war, country, side)
	state.sea_days.clear()
	for enemy: String in enemies:
		_meet(state, country, enemy)
	tell(state, war, "%s has joined the war on the side of %s." % [state.countries[country].name, state.countries[war[side][0]].name], "war", String(state.countries[country].capital))


static func _meet(state: GameState, a: String, b: String) -> void:
	## What changes between two countries as they come to blows.
	DiplomacyMechanic.fall_out(state, a, b)
	var keeper: String = state.hospital_rules.country
	if keeper in [a, b]:
		state.hospital.get_or_add("foes", {})[b if keeper == a else a] = true


static func aim_text(state: GameState, war: Dictionary) -> String:
	return state.provinces[war.province].name if war.aim == "province" else "its freedom" if war.aim == "freedom" else "a payment"


static func tell(state: GameState, war: Dictionary, text: String, kind: String, province := "", record := 0) -> void:
	## record: the war whose record a click on the news opens.
	for id: String in war.attackers + war.defenders:
		state.log_event(id, text, kind, province, "", record)
	if side_of(war, state.player) == "":
		state.log_event(state.player, text, "war_abroad", province, "", record)


# --- How it stands ---

static func score_parts(state: GameState, war: Dictionary, country: String) -> Dictionary:
	## Reason -> points for the side a country is on. The interface shows the same list.
	var rules: Dictionary = state.war_rules.score
	var ours := friends(war, country)
	var theirs := foes(war, country)
	var parts := {}
	var people := 0.0
	var held := 0.0
	for enemy: String in theirs:
		for province in state.countries[enemy].provinces:
			people += province.population()
			if province.occupier in ours:
				held += province.population()
	if held > 0.0:
		parts["Land occupied"] = rules.occupied * held / maxf(people, 1.0)
	if war.attacker == ours[0] and war.held > 0:
		parts["%s is held" % aim_text(state, war)] = rules.aim_held + minf(rules.aim_most, war.held * rules.aim_monthly)
	var fought := 0.0
	var shut := 0.0
	for ally: String in ours:
		fought += war.tally[ally]
		shut = maxf(shut, NavyMechanic.blockaded_share(state, theirs[0], ally))
	if fought > 0.0:
		parts["Battles and ships"] = minf(fought, rules.battles_most)
	if shut > 0.0:
		parts["Blockade"] = rules.blockade * shut
	var months: int = PoliticsMechanic.months(state) - war.since
	if war.defender == ours[0] and months > rules.patience_months:
		parts["They have not won"] = (months - rules.patience_months) * rules.defender_monthly
	return parts


static func score(state: GameState, war: Dictionary, country: String) -> float:
	## From -100, lost, to 100, won, for the side a country is on.
	var sum := 0.0
	for side: String in [country, foe(war, country)]:
		var parts := score_parts(state, war, side)
		for part: String in parts:
			sum += parts[part] if side == country else -parts[part]
	return clampf(sum, -100.0, 100.0)


static func note_losses(state: GameState, loser: String, enemies: Array, points: float) -> void:
	## Points for whoever is fighting the loser, less for what they lose themselves.
	for war in wars_of(state, loser):
		var against := enemies.filter(func(enemy: String) -> bool: return enemy in foes(war, loser))
		if against.is_empty():
			continue
		var from_theirs := minf(war.tally[loser], points)
		war.tally[loser] -= from_theirs
		for enemy: String in against:
			war.tally[enemy] += (points - from_theirs) / against.size()


static func anger(state: GameState, country: String) -> Dictionary:
	## Causes of militancy from war. See UnrestMechanic.causes.
	var rules: Dictionary = state.war_rules.anger
	var longest := 0
	var unjust := 0.0
	for war in wars_of(state, country):
		longest = maxi(longest, PoliticsMechanic.months(state) - war.since)
		if war.attacker == country and war.unjust:
			unjust = maxf(unjust, rules.unjust * (rules.broke_truce if war.broke_truce else 1.0))
	var causes := {}
	if longest > 0:
		causes["War"] = minf(rules.war_most, longest / 12.0 * rules.war_yearly)
	if unjust > 0.0:
		causes["An unjust war"] = unjust
	return causes


# --- Where armies go ---

static func nearest_own(state: GameState, country: String, from: String) -> String:
	var best := ""
	var middle: Vector2 = state.provinces[from].center
	for province in state.countries[country].provinces:
		if province.occupier == "" and (best == "" or middle.distance_to(province.center) < middle.distance_to(state.provinces[best].center)):
			best = province.id
	return best
