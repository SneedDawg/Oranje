class_name DiplomacyRulerMechanic
extends RefCounted
## How computer nations use diplomacy. They use Commands like the player and take at most one step a year.
## Limits are under "rulers" in data/diplomacy.json, and tastes under "diplomacy" in data/rulers.json.


static func run(state: GameState, country: Country, yearly: bool) -> void:
	for war in WarMechanic.wars_of(state, country.id):
		_go_home(state, country, war)
	if yearly:
		var powers := {}
		_choose_rival(state, country, powers)
		_drop_partners(state, country)
		_take_a_step(state, country, powers)


static func _go_home(state: GameState, country: Country, war: Dictionary) -> void:
	## An ally that has fought long and is losing makes its own peace.
	var rules: Dictionary = state.diplomacy_rules.rulers
	if not WarMechanic.leads(war, country.id) and PoliticsMechanic.months(state) - war.since >= rules.leaves_after and WarMechanic.score(state, war, country.id) <= rules.leaves_below:
		Commands.leave_war(state, country.id, war.id)


static func _choose_rival(state: GameState, country: Country, powers := {}) -> void:
	## A nation keeps its rival until one outgrows the other by far, or they make a pact. Then it looks for a new one.
	if state.rulers[country.ruler].get("neutral", false):
		return
	var rules: Dictionary = state.diplomacy_rules.rivals
	var ours := maxf(DiplomacyMechanic._power(state, country.id, powers), 1.0)
	var now: String = state.rivals.get(country.id, "")
	if now != "":
		if _may_be_rival(state, country, now, ours, rules.ends_apart, powers):
			return
		state.rivals.erase(country.id)
	var best := ""
	var most: float = rules.needs
	for id: String in state.countries:
		if id == country.id or not _may_be_rival(state, country, id, ours, rules.apart, powers):
			continue
		var points := -DiplomacyMechanic.standing(state, country.id, id)
		var wanted: Array = state.rulers[country.ruler].get("claims", {}).get("wants", [])
		for province in state.countries[id].provinces:
			if province.lost_by.has(country.id):
				points += rules.lost_land
			if province.known_for.any(func(good: String) -> bool: return wanted.has(good)):
				points += rules.wanted_good
		if points > most:
			most = points
			best = id
	if best != "":
		state.rivals[country.id] = best
		var text := "%s now sees %s as its rival. Standing between them %d." % [country.name, state.countries[best].name, roundi(state.diplomacy_rules.standing.rivals)]
		state.log_event(state.player, text, "diplomacy" if best == state.player else "diplomacy_abroad")


static func _may_be_rival(state: GameState, country: Country, id: String, ours: float, apart: float, powers := {}) -> bool:
	if state.countries[id].provinces.is_empty() or state.rulers.get(state.countries[id].ruler, {}).get("neutral", false) and id != state.player:
		return false
	var ratio := DiplomacyMechanic._power(state, id, powers) / ours
	if ratio > apart or ratio < 1.0 / apart:
		return false
	for pact in DiplomacyMechanic.pacts_between(state, country.id, id):
		if state.diplomacy_rules.pacts[pact.kind].get("no_attack", false):
			return false
	return DiplomacyMechanic.can_reach(state, country.id, id)


static func _drop_partners(state: GameState, country: Country) -> void:
	for pact in DiplomacyMechanic.pacts_of(state, country.id):
		if pact.ends < 0 and not SubjectMechanic.is_subject_kind(state, pact.kind) and DiplomacyMechanic.standing(state, country.id, DiplomacyMechanic.partner(pact, country.id)) < state.diplomacy_rules.rulers.ends_below:
			Commands.end_agreement(state, country.id, pact.id, false)
			return


static func _take_a_step(state: GameState, country: Country, powers := {}) -> void:
	if not WarMechanic.wars_of(state, country.id).is_empty():
		return
	var neutral: bool = state.rulers[country.ruler].get("neutral", false)
	if not neutral and DiplomacyMechanic.greatest_danger(state, country.id, "", powers) != "" and DiplomacyMechanic.allies(state, country.id).is_empty() and not _sworn(state, country.id):
		if _offer_best(state, country, "alliance", powers):
			return
	if not neutral and SubjectMechanic.bond(state, country.id).is_empty():
		for kind: String in ["protectorate", "tributary"]:
			if SubjectMechanic.subjects(state, country.id).size() < state.diplomacy_rules.liberty.rulers_most and _offer_best(state, country, kind, powers):
				return
	if not neutral and _guarantee(state, country, powers):
		return
	if not _offer_best(state, country, "commercial", powers):
		_offer_best(state, country, "trading_post", powers)


static func _sworn(state: GameState, country: String) -> bool:
	## Whether it has friends by a promise as old as the nation itself, so that it need not look for an ally.
	return DiplomacyMechanic.pacts_of(state, country).any(func(pact: Dictionary) -> bool: return state.diplomacy_rules.pacts[pact.kind].get("founding", false))


static func _offer_best(state: GameState, country: Country, kind: String, powers := {}) -> bool:
	## Offers an agreement to the partner it wants most. True if it made an offer.
	var rules: Dictionary = state.diplomacy_rules
	var best := ""
	var most := float(rules.pacts[kind].needs)   ## It must want this itself as much as the other side must.
	for id: String in state.countries:
		if id == country.id or state.countries[id].provinces.is_empty() or DiplomacyMechanic.problem(state, country.id, id, kind, "", "", powers) != "" or _was_refused(state, country.id, id, kind):
			continue
		if state.rulers.get(state.countries[id].ruler, {}).get("neutral", false) and kind == "alliance" and id != state.player:
			continue
		if kind in ["commercial", "trading_post"] and DiplomacyMechanic.trade_share(country, id) < rules.rulers.trade_share:
			continue
		var points := DiplomacyMechanic.total(DiplomacyMechanic.answer_parts(state, id, country.id, kind, "", "", powers))
		if points >= most and (id == state.player or DiplomacyMechanic.agrees(state, country.id, id, kind, "", "", powers)):
			most = points
			best = id
	if best == "":
		return false
	Commands.offer_agreement(state, country.id, best, kind)
	return true


static func _was_refused(state: GameState, from: String, to: String, kind: String) -> bool:
	return PoliticsMechanic.months(state) - int(state.refusals.get("%s>%s>%s" % [from, to, kind], -100000)) < state.diplomacy_rules.rulers.again_years * 12


static func _guarantee(state: GameState, country: Country, powers := {}) -> bool:
	## Protects one weak nation that it likes and that a rival could swallow.
	var rules: Dictionary = state.diplomacy_rules.rulers
	if state.trust[country.id] < state.diplomacy_rules.trust.least or DiplomacyMechanic.pacts_of(state, country.id).any(func(pact: Dictionary) -> bool: return pact.kind == "guarantee" and pact.a == country.id):
		return false
	var ours := DiplomacyMechanic._power(state, country.id, powers)
	for id: String in state.countries:
		if id == country.id or state.countries[id].provinces.is_empty() or DiplomacyMechanic._power(state, id, powers) * rules.guarantee_strength > ours:
			continue
		if not DiplomacyMechanic.defenders(state, id).is_empty() or DiplomacyMechanic.standing(state, country.id, id) < rules.guarantee_standing or not WarMechanic.wars_of(state, id).is_empty() or DiplomacyMechanic.greatest_danger(state, id, country.id, powers) == "":
			continue
		if Commands.offer_agreement(state, country.id, id, "guarantee") == "":
			return true
	return false
