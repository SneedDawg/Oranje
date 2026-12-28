class_name DiplomacyMechanic
extends RefCounted
## What nations think of each other, how far their word is trusted, and the agreements between them.
## Numbers and the list of agreements are in data/diplomacy.json. Computer nations: diplomacy_rulers.gd.
## GameState.pacts: id -> {id, kind, a, b, good, target, since, ends}. a offered it. ends is the month it runs out, or -1.
## GameState.memories: "a>b" -> {cause: {points, month}}, what a remembers of b.
## GameState.calls: calls to war waiting for the player: {war, from, side, month}.


static func begin(state: GameState, promises := []) -> void:
	## promises: agreements that stand when the game begins, from data/countries.json.
	for id: String in state.countries:
		state.trust[id] = float(state.diplomacy_rules.trust.start)
	for promise: Dictionary in promises:
		var nations: Array = promise.between
		for i in nations.size():
			for j in range(i + 1, nations.size()):
				_add_pact(state, promise.kind, nations[i], nations[j])


static func run(state: GameState) -> void:
	var now := PoliticsMechanic.months(state)
	var rules: Dictionary = state.diplomacy_rules
	for id: String in state.trust:
		state.trust[id] = minf(100.0, state.trust[id] + rules.trust.yearly / 12.0)
	for pact: Dictionary in state.pacts.values():
		if state.countries[pact.a].provinces.is_empty() or state.countries[pact.b].provinces.is_empty():
			state.pacts.erase(pact.id)
		elif pact.ends >= 0 and now >= pact.ends:
			_tell_both(state, pact, "%s between %s and %s has ended." % [rules.pacts[pact.kind].name, state.countries[pact.a].name, state.countries[pact.b].name])
			end_pact(state, pact)
		elif rules.pacts[pact.kind].has("coins"):
			var coins: float = minf(rules.pacts[pact.kind].coins, maxf(0.0, state.countries[pact.a].treasury))
			state.countries[pact.a].note_money("Subsidies", -coins)
			state.countries[pact.b].note_money("Subsidies", coins)
			remember(state, pact.b, pact.a, "Gifts", rules.standing.gift * coins / rules.actions.gift, rules.standing.gifts_most)
	SubjectMechanic.run(state)
	state.offers = state.offers.filter(func(offer: Dictionary) -> bool: return now - offer.month <= rules.rulers.offer_months)
	for call: Dictionary in state.calls.duplicate():
		if not state.wars.has(call.war):
			state.calls.erase(call)
		elif now - call.month >= rules.calls.months:
			answer_call(state, call, false)


# --- Standing and trust ---

static func standing_parts(state: GameState, who: String, about: String) -> Dictionary:
	## Reason -> points: what one country thinks of another.
	var rules: Dictionary = state.diplomacy_rules.standing
	var a: Country = state.countries[who]
	var b: Country = state.countries[about]
	var parts := {}
	var trade: float = trade_share(a, about) * 100.0 * rules.trade
	if trade >= 0.5:
		parts["Trade"] = minf(trade, rules.trade_most)
	if b.first_people != "" and a.first_people != "" and CasteMechanic.is_first_or_kin(state, who, b.first_people):
		parts["Kindred people"] = rules.kin
	var ties := pacts_between(state, who, about).size()
	if ties > 0:
		parts["Agreements"] = minf(ties * rules.pact, rules.pacts_most)
	if WarMechanic.together(state, who, about):
		parts["A common enemy"] = rules.common_enemy
	if WarMechanic.at_war(state, who, about):
		parts["At war"] = rules.at_war
	if state.rivals.get(who, "") == about or state.rivals.get(about, "") == who:
		parts["Rivals"] = rules.rivals
	if b.embargoes.has(who):
		parts["Embargo"] = rules.embargo
	if a.beliefs.get("slavery", "") == "forbidden" and SlaveryMechanic.is_allowed(state, about):
		parts["Slavery"] = rules.slavery
	var lost := 0
	for province in b.provinces:
		lost += int(province.lost_by.has(who))
	if lost > 0:
		parts["Lost land"] = maxf(lost * rules.lost_land, rules.lost_most)
	var remembered: Dictionary = state.memories.get(who + ">" + about, {})
	for cause: String in remembered:
		var points := _still(state, remembered[cause])
		if absf(points) >= 0.5:
			parts[cause] = points
	return parts


static func standing(state: GameState, who: String, about: String) -> float:
	return clampf(total(standing_parts(state, who, about)), -100.0, 100.0)


static func total(parts: Dictionary) -> float:
	var sum := 0.0
	for part: String in parts:
		sum += parts[part]
	return sum


static func trade_share(country: Country, partner: String) -> float:
	## Share of its foreign trade, by value, done with one partner last month. The homeland counts as foreign.
	var all := 0.0
	for trade: Array in country.partners.values():
		all += trade[0] + trade[1]
	var here: Array = country.partners.get(partner, [0.0, 0.0])
	return (here[0] + here[1]) / all if all > 0.0 else 0.0


static func _still(state: GameState, memory: Dictionary) -> float:
	var faded: float = (PoliticsMechanic.months(state) - memory.month) / (state.diplomacy_rules.standing.memory_years * 12.0)
	return memory.points * clampf(1.0 - faded, 0.0, 1.0)


static func jewelry_problem(state: GameState, country: String, other: String) -> String:
	## Why a nation cannot send jewelry to another now, or "".
	var giver: Country = state.countries[country]
	var market := state.home_market(giver)
	var amount: float = state.diplomacy_rules.actions.jewelry
	if country == other or WarMechanic.at_war(state, country, other):
		return "You cannot send gifts there."
	if state.countries[other].style != "native":
		return "They are not a native nation."
	if market == null or market.stock.jewelry < amount:
		return "Your market has %d jewelry. This takes %d." % [0 if market == null else floori(market.stock.jewelry), int(amount)]
	if giver.treasury < amount * market.prices.jewelry:
		return "You need %d coins." % ceili(amount * market.prices.jewelry)
	return ""


static func remember(state: GameState, who: String, about: String, cause: String, points: float, most := 100.0) -> void:
	## Adds to a memory, which then fades from today.
	if who == about or points == 0.0:
		return
	var known: Dictionary = state.memories.get_or_add(who + ">" + about, {})
	var before := _still(state, known[cause]) if known.has(cause) else 0.0
	known[cause] = {"points": clampf(before + points, -most, most), "month": PoliticsMechanic.months(state)}


static func lose_trust(state: GameState, country: String, points: float, deed: String) -> void:
	var before: float = state.trust[country]
	state.trust[country] = maxf(0.0, before - points)
	var text := "%s %s. Trust in its word -%d. %d → %d." % [state.countries[country].name, deed, roundi(points), roundi(before), roundi(state.trust[country])]
	state.log_event(country, text, "diplomacy")
	if country != state.player:
		state.log_event(state.player, text, "diplomacy")


static func alarm(state: GameState, taker: String, victim: String, points: float) -> void:
	## Everyone notices when a nation takes land, most of all those it could reach next.
	var rules: Dictionary = state.diplomacy_rules.standing
	for id: String in state.countries:
		var other: Country = state.countries[id]
		if id in [taker, victim] or other.provinces.is_empty() or WarMechanic.together(state, id, taker):
			continue
		var near := can_reach(state, taker, id)
		remember(state, id, taker, "Conquests", -points * (rules.conquest_near if near else rules.conquest_far), rules.conquest_most)


static func unjust_war_costs(state: GameState, attacker: String) -> Dictionary:
	## Country -> standing the attacker would lose with it by a war without a just cause. The war panel shows the same.
	var rules: Dictionary = state.diplomacy_rules.standing
	var costs := {}
	for id: String in state.countries:
		if id == attacker or state.countries[id].provinces.is_empty():
			continue
		var before: float = _still(state, state.memories.get(id + ">" + attacker, {}).get("Unjust wars", {"points": 0.0, "month": 0}))
		var points: float = rules.unjust_near if can_reach(state, attacker, id) else rules.unjust_far
		costs[id] = clampf(rules.unjust_most + before, 0.0, points)
	return costs


static func condemn(state: GameState, attacker: String) -> void:
	## Other nations think less of one that attacks without a just cause.
	var costs := unjust_war_costs(state, attacker)
	for id: String in costs:
		remember(state, id, attacker, "Unjust wars", -costs[id], state.diplomacy_rules.standing.unjust_most)


static func share_border(state: GameState, a: String, b: String) -> bool:
	var pa: Array[Province] = state.countries[a].provinces
	var pb: Array[Province] = state.countries[b].provinces
	var provinces := state.provinces
	if pa.size() <= pb.size():
		for province in pa:
			for id in province.neighbours:
				if provinces[id].owner == b:
					return true
	else:
		for province in pb:
			for id in province.neighbours:
				if provinces[id].owner == a:
					return true
	return false


static func can_reach(state: GameState, from: String, to: String) -> bool:
	if share_border(state, from, to):
		return true
	var from_country: Country = state.countries[from]
	if from != state.player:
		var taste: Dictionary = state.rulers.get(from_country.ruler, {}).get("war", {})
		if not taste.get("by_sea", false):
			return false
	var sea := state.sea
	var from_groups := {}
	for province in from_country.provinces:
		if sea.has(province.id):
			from_groups[state.sea_group_of(province.id)] = true
	if from_groups.is_empty():
		return false
	for province in state.countries[to].provinces:
		if sea.has(province.id) and from_groups.has(state.sea_group_of(province.id)):
			return true
	return false


# --- Agreements ---

static func pacts_of(state: GameState, country: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for pact: Dictionary in state.pacts.values():
		if pact.a == country or pact.b == country:
			result.append(pact)
	return result


static func pacts_between(state: GameState, a: String, b: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for pact: Dictionary in state.pacts.values():
		if pact.a == a and pact.b == b or pact.a == b and pact.b == a:
			result.append(pact)
	return result


static func has_pact(state: GameState, a: String, b: String, kind: String) -> bool:
	for pact: Dictionary in state.pacts.values():
		if pact.kind == kind and (pact.a == a and pact.b == b or pact.a == b and pact.b == a):
			return true
	return false


static func partner(pact: Dictionary, country: String) -> String:
	return pact.b if pact.a == country else pact.a


static func pact_text(state: GameState, pact: Dictionary) -> String:
	var kind: Dictionary = state.diplomacy_rules.pacts[pact.kind]
	var text: String = kind.name
	if pact.get("good", "") != "":
		text += " of %s" % String(state.goods[pact.good].name).to_lower()
	if pact.get("target", "") != "":
		text += " against %s" % state.countries[pact.target].name
	return text


static func may_pass(state: GameState, country: String, owner: String) -> bool:
	## Whether an army may cross the land of another country in friendship.
	return not state.pacts.is_empty() and (has_pact(state, country, owner, "passage") or SubjectMechanic.protector(state, country) == owner or SubjectMechanic.protector(state, owner) == country) or not state.wars.is_empty() and WarMechanic.together(state, country, owner)


static func allies(state: GameState, country: String) -> Array[String]:
	var result: Array[String] = []
	for pact in pacts_of(state, country):
		if pact.kind == "alliance":
			result.append(partner(pact, country))
	return result


static func defenders(state: GameState, country: String, attacker := "") -> Array[String]:
	## Nations that have promised to fight for a country when it is attacked.
	var result: Array[String] = []
	for pact in pacts_of(state, country):
		var kind: Dictionary = state.diplomacy_rules.pacts[pact.kind]
		var other := partner(pact, country)
		if kind.get("defends", false) and (not kind.get("from_gives", false) or pact.b == country) and other != attacker and not result.has(other):
			result.append(other)
	return result


static func help_expected(state: GameState, country: String, attacker: String, powers := {}) -> float:
	## The strength an attacker should expect to meet besides the country's own. Friends whose word is doubted count for less.
	var sum := 0.0
	for friend in defenders(state, country, attacker):
		if WarMechanic.wars_of(state, friend).is_empty():
			sum += _power(state, friend, powers) * clampf(state.trust[friend] / state.diplomacy_rules.trust.full_help, 0.0, 1.0)
	for friend in SubjectMechanic.loyal(state, country, attacker):
		sum += _power(state, friend, powers)
	return sum


static func help_in_attack(state: GameState, country: String, target: String) -> float:
	## Half the strength of allies who are free to join an attack, as they may still refuse.
	var sum := 0.0
	for friend in allies(state, country):
		var bound := pacts_between(state, friend, target).any(func(pact: Dictionary) -> bool: return state.diplomacy_rules.pacts[pact.kind].get("no_attack", false))
		if friend != state.player and not bound and WarMechanic.wars_of(state, friend).is_empty() and WarMechanic.truce_months(state, friend, target) == 0:
			sum += WarRulerMechanic.power(state, friend) * 0.5
	for friend in SubjectMechanic.loyal(state, country, target, true):
		sum += WarRulerMechanic.power(state, friend)
	return sum


static func problem(state: GameState, from: String, to: String, kind: String, good := "", target := "", powers := {}) -> String:
	## Why an agreement cannot be offered now, or "".
	var rules: Dictionary = state.diplomacy_rules.pacts[kind]
	var other: Country = state.countries[to]
	if from == to or other.provinces.is_empty():
		return "Choose another nation."
	if WarMechanic.at_war(state, from, to):
		return "You are at war with %s." % other.name
	for pact in pacts_between(state, from, to):
		if pact.kind == kind and (not rules.get("good", false) or pact.good == good) and (not rules.get("target", false) or pact.target == target) \
				and not (rules.get("from_gives", false) and pact.a != from):
			return "You already have this agreement."
	if rules.get("client", false):
		return "A client is made out of your own land."
	if rules.get("founding", false):
		return "This promise was sworn when both nations were founded. Offer an alliance instead."
	if rules.get("subject", false):
		var unfit := SubjectMechanic.problem(state, from, to, kind, powers)
		if unfit != "":
			return unfit
	elif rules.get("no_attack", false) or rules.get("defends", false):
		for side: String in [from, to]:
			var led := SubjectMechanic.protector(state, side)
			if led != "":
				return "%s decides the wars and alliances of %s." % [state.countries[led].name, state.countries[side].name]
		if SubjectMechanic.bond(state, to).get("a", "") == from or SubjectMechanic.bond(state, from).get("a", "") == to:
			return "One of you pays tribute to the other. That already forbids war between you."
	if kind == "guarantee" and has_pact(state, from, to, "alliance"):
		return "Your alliance already promises this."
	if kind == "trading_post":
		if TradeWorksMechanic.post_center(state, {"a": from, "b": to}) == "":
			return "%s owns no market center." % other.name
		if not TradeMechanic.may_trade(state, state.countries[from], other):
			return "An embargo stops trade between you."
	if rules.has("with") and not has_pact(state, from, to, rules.with):
		return "This needs %s first." % state.diplomacy_rules.pacts[rules.with].words
	if rules.get("good", false):
		if not state.goods.has(good):
			return "Choose a good."
		for pact in pacts_of(state, to):
			if pact.kind == kind and pact.b == to and pact.good == good:
				return "%s already sells its %s to %s alone." % [other.name, String(state.goods[good].name).to_lower(), state.countries[pact.a].name]
	if rules.get("target", false) and (not state.countries.has(target) or target in [from, to]):
		return "Choose a third nation."
	if rules.get("defends", false):
		if kind == "alliance" and minf(state.trust[from], state.trust[to]) < state.diplomacy_rules.trust.least:
			return "Trust in %s is below %d, so nobody signs an alliance." % ["you" if state.trust[from] < state.diplomacy_rules.trust.least else other.name, state.diplomacy_rules.trust.least]
		if not WarMechanic.wars_of(state, to).is_empty() and kind == "guarantee":
			return "%s is already at war." % other.name
	return ""


static func _add_pact(state: GameState, kind: String, a: String, b: String, good := "", target := "") -> Dictionary:
	var pact := {"id": state.next_pact, "kind": kind, "a": a, "b": b, "good": good, "target": target, "since": PoliticsMechanic.months(state), "ends": -1}
	state.next_pact += 1
	state.pacts[pact.id] = pact
	return pact


static func sign_pact(state: GameState, kind: String, a: String, b: String, good := "", target := "") -> void:
	var pact := _add_pact(state, kind, a, b, good, target)
	if target != "":
		for side: String in [a, b]:
			if not state.countries[side].embargoes.has(target):
				Commands.set_embargo(state, side, target, true)
	if SubjectMechanic.is_subject_kind(state, kind):
		SubjectMechanic.began(state, pact)
	if kind == "alliance":   ## It takes the place of weaker promises.
		for old in pacts_between(state, a, b):
			if old.kind in ["non_attack", "guarantee"]:
				state.pacts.erase(old.id)
	state.offers = state.offers.filter(func(offer: Dictionary) -> bool: return not (offer.kind == kind and offer.from in [a, b]))
	_tell_both(state, pact, "%s signed by %s and %s." % [pact_text(state, pact), state.countries[a].name, state.countries[b].name] if not state.diplomacy_rules.pacts[kind].get("free", false) and not SubjectMechanic.is_subject_kind(state, kind) \
		else "%s is now %s of %s." % [state.countries[b].name, state.diplomacy_rules.pacts[kind].words, state.countries[a].name] if SubjectMechanic.is_subject_kind(state, kind) \
		else "%s now gives %s %s." % [state.countries[a].name, state.countries[b].name, state.diplomacy_rules.pacts[kind].words])


static func _tell_both(state: GameState, pact: Dictionary, text: String) -> void:
	for id: String in [pact.a, pact.b]:
		state.log_event(id, text, "diplomacy", String(state.countries[partner(pact, id)].capital))
	if not state.player in [pact.a, pact.b] and state.diplomacy_rules.pacts[pact.kind].group in ["safety", "subjects"]:
		state.log_event(state.player, text, "diplomacy_abroad", String(state.countries[pact.b].capital))


static func end_pact(state: GameState, pact: Dictionary) -> void:
	## Ends it and whatever rests on it.
	state.pacts.erase(pact.id)
	if pact.target != "":
		for side: String in [pact.a, pact.b]:
			if state.countries[side].embargoes.has(pact.target):
				Commands.set_embargo(state, side, pact.target, false)
	for other in pacts_between(state, pact.a, pact.b):
		if state.diplomacy_rules.pacts[other.kind].get("with", "") == pact.kind:
			end_pact(state, other)


static func fall_out(state: GameState, a: String, b: String) -> void:
	## War ends every agreement between two countries.
	for pact in pacts_between(state, a, b):
		end_pact(state, pact)


# --- Whether they agree ---

static func _power(state: GameState, country: String, powers: Dictionary) -> float:
	if powers.has(country):
		return powers[country]
	var p := WarRulerMechanic.power(state, country)
	powers[country] = p
	return p


static func answer_parts(state: GameState, from: String, to: String, kind: String, good := "", target := "", powers := {}) -> Dictionary:
	## Reason -> points a computer nation gives an offer. It agrees when the total reaches "needs".
	var rules: Dictionary = state.diplomacy_rules.answers
	var asker: Country = state.countries[from]
	var other: Country = state.countries[to]
	var parts := {}
	var opinion := standing(state, to, from)
	parts["Standing"] = opinion * (0.5 if kind in ["commercial", "joint_embargo"] else 1.0)
	parts["Trust in your word"] = (state.trust[from] - 50.0) * rules.trust
	parts["Their ruler's taste"] = float(state.rulers.get(other.ruler, {}).get("diplomacy", {}).get(kind, 0.0))
	var danger: float = state.diplomacy_rules.rulers.danger
	var ours := _power(state, from, powers)
	var theirs := _power(state, to, powers)
	match kind:
		"alliance":
			var feared := greatest_danger(state, to, from, powers)
			if feared != "":
				parts["Danger from %s" % state.countries[feared].map_name] = rules.shared_danger
			parts["Your strength"] = rules.strength * clampf(ours / maxf(theirs, 1.0), 0.0, 1.5)
			var count := allies(state, from).size() + allies(state, to).size()
			parts["Other allies"] = rules.each_ally * count
			if not WarMechanic.wars_of(state, from).is_empty():
				parts["Your war"] = rules.their_wars
			if _wants_land(state, to, from, powers):
				parts["They want your land"] = rules.wants_land
		"non_attack":
			if _wants_land(state, to, from, powers):
				parts["They want your land"] = rules.wants_land
			if ours > theirs * danger and can_reach(state, from, to):
				parts["Your strength"] = rules.fear
		"protectorate":
			parts["Love of freedom"] = rules.freedom
			var danger_to := greatest_danger(state, to, from, powers)
			if danger_to != "":
				parts["Danger from %s" % state.countries[danger_to].map_name] = rules.shared_danger
			parts["Your strength"] = rules.strength * clampf(ours / maxf(theirs, 1.0) / 2.0, 0.0, 2.0)
			parts["Friends of their own"] = rules.each_ally * defenders(state, to, from).size()
		"tributary":
			parts["Love of freedom"] = rules.freedom
			if can_reach(state, from, to):
				parts["They fear your army"] = rules.fear * clampf(ours / maxf(theirs + help_expected(state, to, from, powers), 1.0) / 2.0, 0.0, 2.5)
		"passage":
			if has_pact(state, from, to, "alliance"):
				parts["Alliance"] = rules.fear
			elif ours > theirs * danger:
				parts["They fear your army"] = -rules.fear
		"commercial":
			parts["Trade with you"] = minf(trade_share(other, from) * 100.0 * rules.trade, 30.0)
			if other.tariff == "high":
				parts["They live on tariffs"] = rules.high_tariff
		"trading_post":
			parts["Trade with you"] = minf(trade_share(other, from) * 100.0 * rules.trade, 30.0)
			parts["Their merchants"] = rules.own_merchants
			if other.trade_law != "protected":
				parts["%s law" % state.laws.trade[other.trade_law].name] = rules.trade_law[other.trade_law]
		"sole_buyer":
			parts["The higher price"] = rules.premium
			parts["Their other buyers"] = rules.other_buyers * _sold_to_others(state, other, from)
		"joint_embargo":
			parts["Standing of %s" % state.countries[target].map_name] = -standing(state, to, target)
			parts["Trade with %s" % state.countries[target].map_name] = trade_share(other, target) * 100.0 * rules.target_trade
		"customs_union":
			parts["Alliance"] = rules.union_ally
			parts["Trade with you"] = minf(trade_share(other, from) * 100.0 * rules.trade, 30.0)
			if other.tariff == "high":
				parts["They live on tariffs"] = rules.high_tariff
	if asker.homeland and other.homeland and kind in ["commercial", "customs_union"]:
		parts["Colonies of the Old World"] = 5.0
	for part: String in parts.keys():
		if absf(parts[part]) < 0.5:
			parts.erase(part)
	return parts


static func _sold_to_others(state: GameState, country: Country, buyer: String) -> float:
	## Share of its foreign sales that go to anyone else.
	var all := 0.0
	var here := 0.0
	for id: String in country.partners:
		all += country.partners[id][0]
		here += country.partners[id][0] if id == buyer else 0.0
	return 1.0 - here / all if all > 0.0 else 0.0


static func agrees(state: GameState, from: String, to: String, kind: String, good := "", target := "", powers := {}) -> bool:
	var rules: Dictionary = state.diplomacy_rules.pacts[kind]
	if rules.get("free", false):
		return true
	if state.rulers.get(state.countries[to].ruler, {}).get("neutral", false) and (rules.get("defends", false) or rules.get("target", false)):
		return false   ## It has sworn to take no side.
	return total(answer_parts(state, from, to, kind, good, target, powers)) >= rules.needs


static func is_danger(state: GameState, to: String, from: String, powers := {}) -> bool:
	## Whether one nation could attack another with good hope.
	if state.rulers.get(state.countries[from].ruler, {}).get("war", {}).is_empty() and from != state.player:
		return false
	return _power(state, from, powers) >= _power(state, to, powers) * state.diplomacy_rules.rulers.danger and can_reach(state, from, to)


static func greatest_danger(state: GameState, country: String, friend := "", powers := {}) -> String:
	## The strongest nation that could attack a country. One that the friend is tied to does not count.
	var worst := ""
	var most := 0.0
	var threshold: float = _power(state, country, powers) * state.diplomacy_rules.rulers.danger
	var my_overlord: String = SubjectMechanic.bond(state, country).get("a", "")
	var pacts_blocked := {}
	for pact: Dictionary in state.pacts.values():
		if pact.kind == "alliance" or pact.kind == "non_attack":
			if pact.a == country:
				pacts_blocked[pact.b] = true
			elif pact.b == country:
				pacts_blocked[pact.a] = true
			if friend != "":
				if pact.a == friend:
					pacts_blocked[pact.b] = true
				elif pact.b == friend:
					pacts_blocked[pact.a] = true
	var rulers := state.rulers
	var player := state.player
	for id: String in state.countries:
		if id == country or id == friend or pacts_blocked.has(id) or id == my_overlord:
			continue
		var other: Country = state.countries[id]
		if other.provinces.is_empty():
			continue
		if id != player and rulers.get(other.ruler, {}).get("war", {}).is_empty():
			continue
		var strength := _power(state, id, powers)
		if strength <= most or strength < threshold:
			continue
		if SubjectMechanic.bond(state, id).get("a", "") == country:
			continue
		if can_reach(state, id, country):
			most = strength
			worst = id
	return worst


static func _wants_land(state: GameState, who: String, whose: String, powers := {}) -> bool:
	var taste: Dictionary = state.rulers.get(state.countries[who].ruler, {}).get("war", {})
	return taste.get("eager", 0.0) >= 0.1 and is_danger(state, whose, who, powers)


# --- Calls to war ---

static func war_began(state: GameState, war: Dictionary) -> void:
	## Those who promised to defend the attacked nation are called, and then the attacker's allies are asked.
	var attacker: String = war.attacker
	if war.broke_truce:
		lose_trust(state, attacker, state.diplomacy_rules.trust.truce, "broke its truce with %s" % state.countries[war.defender].name)
		for friend in allies(state, attacker):
			if friend != state.player and standing(state, friend, attacker) < 40.0:
				for pact in pacts_between(state, friend, attacker):
					if pact.kind == "alliance":
						end_pact(state, pact)
						_tell_both(state, pact, "%s has ended its alliance with %s over the broken truce." % [state.countries[friend].name, state.countries[attacker].name])
	for leader: String in [war.attacker, war.defender]:   ## Protectorates follow without being asked.
		for friend in SubjectMechanic.loyal(state, leader, WarMechanic.foe(war, leader), leader == war.attacker):
			if WarMechanic.side_of(war, friend) == "" and WarMechanic.wars_of(state, friend).is_empty() and call_problem(state, war, leader, friend) == "":
				WarMechanic.join(state, war, friend, WarMechanic.side_of(war, leader))
	for friend in defenders(state, war.defender, attacker):
		call_up(state, war, war.defender, friend)
	if attacker != state.player:
		for friend in allies(state, attacker):
			call_up(state, war, attacker, friend)


static func call_problem(state: GameState, war: Dictionary, from: String, friend: String) -> String:
	## Why a friend cannot be asked into a war, or "".
	if WarMechanic.side_of(war, friend) != "":
		return "%s is already in this war." % state.countries[friend].name
	if from == war.attacker:
		for enemy: String in WarMechanic.foes(war, from):
			if WarMechanic.truce_months(state, friend, enemy) > 0:
				return "%s has a truce with %s." % [state.countries[friend].name, state.countries[enemy].name]
			for pact in pacts_between(state, friend, enemy):
				if state.diplomacy_rules.pacts[pact.kind].get("no_attack", false):
					return "%s has %s with %s." % [state.countries[friend].name, state.diplomacy_rules.pacts[pact.kind].words, state.countries[enemy].name]
	return ""


static func call_up(state: GameState, war: Dictionary, from: String, friend: String) -> void:
	if call_problem(state, war, from, friend) != "":
		return
	var call := {"war": war.id, "from": from, "friend": friend, "side": WarMechanic.side_of(war, from), "month": PoliticsMechanic.months(state)}
	if friend != state.player:
		answer_call(state, call, joins(state, war, from, friend))
		return
	state.calls.append(call)
	var enemy: String = state.countries[WarMechanic.foe(war, from)].name
	var duty := "You promised to defend it. Staying out costs %d trust." % state.diplomacy_rules.trust.ignored_call if call.side == "defenders" else "Staying out costs %d standing with it." % state.diplomacy_rules.standing.refused_help
	state.log_event(friend, "%s calls you to war against %s. %s You have %d months to answer in the Nations tab." % [state.countries[from].name, enemy, duty, state.diplomacy_rules.calls.months], "call", String(state.countries[from].capital))


static func call_parts(state: GameState, war: Dictionary, from: String, friend: String) -> Dictionary:
	## Reason -> points for joining.
	var rules: Dictionary = state.diplomacy_rules.calls
	var parts := {}
	if from == war.defender:
		parts["Their promise"] = rules.promise
	parts["Standing"] = standing(state, friend, from) * rules.standing
	var ours := WarRulerMechanic.power(state, friend)
	for id: String in WarMechanic.friends(war, from):
		ours += WarRulerMechanic.power(state, id)
	var theirs := 0.0
	for id: String in WarMechanic.foes(war, from):
		theirs += WarRulerMechanic.power(state, id)
	parts["The odds"] = rules.odds * clampf(log(maxf(ours, 1.0) / maxf(theirs, 1.0)) / log(2.0), -1.0, 1.0)
	if RulerMechanic.months_saved(state.countries[friend]) < 2.0:
		parts["Empty treasury"] = rules.empty_treasury
	if not WarMechanic.wars_of(state, friend).is_empty() or not RevoltMechanic.in_arms(state, friend).is_empty():
		parts["Trouble of their own"] = rules.own_war
	return parts


static func joins(state: GameState, war: Dictionary, from: String, friend: String) -> bool:
	return total(call_parts(state, war, from, friend)) >= (0.0 if from == war.defender else float(state.diplomacy_rules.calls.attack_needs))


static func answer_call(state: GameState, call: Dictionary, yes: bool) -> void:
	state.calls.erase(call)
	var war: Dictionary = state.wars.get(call.war, {})
	if war.is_empty() or WarMechanic.side_of(war, call.friend) != "":
		return
	var rules: Dictionary = state.diplomacy_rules
	if yes:
		WarMechanic.join(state, war, call.friend, call.side)
		remember(state, call.from, call.friend, "Stood by us", rules.standing.stood_by)
		return
	if call.side == "attackers":
		remember(state, call.from, call.friend, "Refused to help", -rules.standing.refused_help)
		state.log_event(call.from, "%s will not join the war." % state.countries[call.friend].name, "diplomacy")
		return
	lose_trust(state, call.friend, rules.trust.ignored_call, "did not come to the defence of %s" % state.countries[call.from].name)
	remember(state, call.from, call.friend, "Abandoned us", -rules.standing.abandoned)
	for pact in pacts_between(state, call.from, call.friend):
		if rules.pacts[pact.kind].get("defends", false):
			end_pact(state, pact)


# --- Single deals ---

static func price_of(state: GameState, province: Province) -> int:
	return roundi(PeaceMechanic.province_cost(state, {}, "", province) * state.diplomacy_rules.actions.price_per_point)


static func sale_parts(state: GameState, buyer: String, province: Province) -> Dictionary:
	## Reason -> points for selling a province.
	var owner: Country = state.countries[province.owner]
	var parts := {"Standing": standing(state, owner.id, buyer) * 0.5}
	if RulerMechanic.months_saved(owner) < 3.0:
		parts["They need money"] = 35.0
	parts["Worth of the land"] = -5.0 * state.claims_rules.rulers.worth.get(province.worth, 1)
	var kin := 0.0
	for pop in province.pops:
		kin += pop.size if CasteMechanic.is_first_or_kin(state, owner.id, pop.culture) else 0.0
	if kin > province.population() / 2.0:
		parts["Their own kin live there"] = -30.0
	if province.control < 0.3:
		parts["They hardly control it"] = 20.0
	if province.lost_by.has(buyer):
		parts["It was once yours"] = 10.0
	return parts


static func sale_problem(state: GameState, buyer: String, province: Province) -> String:
	var owner := province.owner
	if owner == "" or owner == buyer:
		return "Choose a province of another nation."
	if state.countries[owner].capital == province.id or state.countries[owner].provinces.size() == 1:
		return "No nation sells its capital."
	if province.occupier != "" or not WarMechanic.wars_of(state, owner).is_empty():
		return "Land does not change hands by sale in war."
	if not ClaimMechanic.is_near(state, state.countries[buyer], province):
		return "That province is out of your reach."
	if state.countries[buyer].treasury < price_of(state, province):
		return "You need %d coins." % price_of(state, province)
	return ""


static func gives_in(state: GameState, from: String, to: String, demand: Dictionary) -> bool:
	## Whether a weaker nation yields to a threat without a fight.
	var rules: Dictionary = state.diplomacy_rules.actions
	var odds := WarRulerMechanic.power(state, from) / maxf(WarRulerMechanic.power(state, to) + help_expected(state, to, from), 1.0)
	return odds >= rules["threat_" + String(demand.kind if demand.kind in ["province", "tributary"] else "payment")]


static func threat_problem(state: GameState, from: String, to: String) -> String:
	var problem_now := WarMechanic.problem(state, from, to)
	if problem_now != "":
		return problem_now
	var rest: int = state.threats.get(from + ">" + to, -100000) + int(state.diplomacy_rules.actions.threat_rest_years) * 12 - PoliticsMechanic.months(state)
	return "You threatened them not long ago. You can do it again in %d months." % rest if rest > 0 else ""


static func mediation_problem(state: GameState, country: String, war: Dictionary) -> String:
	var rules: Dictionary = state.diplomacy_rules.actions
	if WarMechanic.side_of(war, country) != "":
		return "You are in this war yourself."
	if state.trust[country] < rules.mediator_trust:
		return "Mediating needs a trust of %d. Yours is %d." % [rules.mediator_trust, roundi(state.trust[country])]
	if PoliticsMechanic.months(state) - war.since < rules.mediate_after:
		return "They will not listen before the war has lasted %d months." % rules.mediate_after
	if absf(WarMechanic.score(state, war, war.attacker)) > rules.mediate_within:
		return "One side is winning too clearly. The war score must be within %d of even." % rules.mediate_within
	return ""
