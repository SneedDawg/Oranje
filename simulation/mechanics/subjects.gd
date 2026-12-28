class_name SubjectMechanic
extends RefCounted
## Protectorates, tributaries and client states (see ClientMechanic). Each is an agreement in GameState.pacts whose kind has "subject" in
## data/diplomacy.json: a is the overlord and b the subject. Two more entries belong to it:
## liberty: 0 to 100, how much the subject wants to be free. demand: the month it asked an overlord who is the player.
## Numbers are under "liberty" in data/diplomacy.json.


static func is_subject_kind(state: GameState, kind: String) -> bool:
	return state.diplomacy_rules.pacts[kind].get("subject", false)


static func bond(state: GameState, country: String) -> Dictionary:
	## The agreement that makes a country a subject, or empty.
	for pact: Dictionary in state.pacts.values():
		if pact.b == country and is_subject_kind(state, pact.kind):
			return pact
	return {}


static func subjects(state: GameState, overlord: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for pact: Dictionary in state.pacts.values():
		if pact.a == overlord and is_subject_kind(state, pact.kind):
			result.append(pact)
	return result


static func protector(state: GameState, country: String) -> String:
	## Who decides the wars and alliances of a country, or "".
	var pact := bond(state, country)
	return pact.a if not pact.is_empty() and state.diplomacy_rules.pacts[pact.kind].get("led", false) else ""


static func loyal(state: GameState, overlord: String, enemy := "", attacks := false) -> Array[String]:
	## Protectorates and clients that still follow it to war. attacks: the overlord begins it.
	var result: Array[String] = []
	for pact in subjects(state, overlord):
		if state.diplomacy_rules.pacts[pact.kind].get("led", false) and (pact.liberty < state.diplomacy_rules.liberty.restless or state.diplomacy_rules.pacts[pact.kind].get("always_follows", false)) and pact.b != enemy \
				and ClientTypeMechanic.follows(state, pact, attacks, enemy):
			result.append(pact.b)
	return result


static func problem(state: GameState, overlord: String, subject: String, kind: String, powers := {}) -> String:
	## Why a country cannot become a subject, or "".
	var rules: Dictionary = state.diplomacy_rules.pacts[kind]
	var other: Country = state.countries[subject]
	if not bond(state, subject).is_empty():
		return "%s already has an overlord." % other.name
	if not bond(state, overlord).is_empty():
		return "A subject cannot have subjects."
	if not subjects(state, subject).is_empty():
		return "%s has subjects of its own." % other.name
	if subject == state.hospital_rules.country or overlord == state.hospital_rules.country:
		return "Saint Orlane has sworn to take no side."
	if DiplomacyMechanic._power(state, subject, powers) * rules.stronger > DiplomacyMechanic._power(state, overlord, powers):
		return "You must be %s times as strong as %s." % [str(rules.stronger), other.name]
	return ""


static func began(state: GameState, pact: Dictionary) -> void:
	## Called when the agreement is signed. A protectorate gives up its other promises of war and peace.
	pact.liberty = minf(target(state, pact), state.diplomacy_rules.liberty.start_most)
	state.rivals.erase(pact.b)
	if state.rivals.get(pact.a, "") == pact.b:
		state.rivals.erase(pact.a)
	for old in DiplomacyMechanic.pacts_of(state, pact.b):
		if old.id == pact.id or not state.pacts.has(old.id):
			continue
		var kind: Dictionary = state.diplomacy_rules.pacts[old.kind]
		var between: bool = pact.a in [old.a, old.b]
		if (kind.get("no_attack", false) or kind.get("defends", false)) and (between or state.diplomacy_rules.pacts[pact.kind].get("led", false)):
			DiplomacyMechanic.end_pact(state, old)


static func liberty_parts(state: GameState, pact: Dictionary) -> Dictionary:
	## Reason -> points toward a subject's wish to be free.
	var rules: Dictionary = state.diplomacy_rules.liberty
	var country: Country = state.countries[pact.b]
	var people := 0.0
	var anger := 0.0
	var aware := 0.0
	for province in country.provinces:
		for pop in province.pops:
			people += pop.size
			anger += pop.militancy * pop.size
			aware += pop.consciousness * pop.size
	var parts := {}
	if people > 0.0:
		parts["Consciousness"] = aware / people * (rules.consciousness if not AssemblyMechanic.exists(country) else rules.consciousness_with_assembly)
		parts["Militancy"] = anger / people * rules.militancy
	parts["Tribute"] = ClientTypeMechanic.burden(state, pact) * 100.0 * rules.tribute
	parts["Standing with the overlord"] = -DiplomacyMechanic.standing(state, pact.b, pact.a) * rules.standing
	parts["Its own strength"] = rules.strength * clampf(WarRulerMechanic.power(state, pact.b) / maxf(WarRulerMechanic.power(state, pact.a), 1.0), 0.0, 1.0)
	if state.diplomacy_rules.pacts[pact.kind].get("defends", false) and DiplomacyMechanic.greatest_danger(state, pact.b, pact.a) != "":
		parts["Need for protection"] = rules.danger
	parts.merge(ClientMechanic.liberty_parts(state, pact))
	return parts


static func target(state: GameState, pact: Dictionary) -> float:
	return clampf(DiplomacyMechanic.total(liberty_parts(state, pact)), 0.0, 100.0)


static func tribute(state: GameState, pact: Dictionary) -> float:
	## Coins the subject pays this month. A restless one keeps half of what it owes.
	return ClientTypeMechanic.owed(state, pact) * (0.5 if pact.liberty >= state.diplomacy_rules.liberty.restless else 1.0)


static func run(state: GameState) -> void:
	## Every month: tribute, Liberty Desire, and demands for freedom.
	var rules: Dictionary = state.diplomacy_rules.liberty
	for pact: Dictionary in state.pacts.values():
		if not is_subject_kind(state, pact.kind) or not state.pacts.has(pact.id):
			continue
		var subject: Country = state.countries[pact.b]
		var overlord: Country = state.countries[pact.a]
		var coins: float = minf(tribute(state, pact), maxf(0.0, subject.treasury))
		if coins > 0.0:
			subject.note_money("Tribute paid", -coins)
			overlord.note_money("Tribute", coins)
		var before: float = pact.liberty
		pact.liberty = move_toward(before, target(state, pact), rules.monthly)
		if before < rules.restless and pact.liberty >= rules.restless:
			for id: String in [pact.a, pact.b]:
				state.log_event(id, "%s is restless. Liberty Desire has reached %d. It pays half its tribute%s." % [subject.name, rules.restless,
					" and will not follow %s to war" % overlord.name if state.diplomacy_rules.pacts[pact.kind].get("led", false) and not state.diplomacy_rules.pacts[pact.kind].get("always_follows", false) else ""], "diplomacy", subject.capital)
		if pact.has("demand"):
			if PoliticsMechanic.months(state) - pact.demand >= state.diplomacy_rules.calls.months:
				answer(state, pact, false)
				continue
		if ClientMechanic.is_client_kind(state, pact.kind):
			ClientMechanic.run(state, pact)
		if not pact.has("demand") and pact.liberty >= rules.demands_freedom and pact.b != state.player and WarMechanic.wars_of(state, pact.b).is_empty():
			demand_freedom(state, pact)


# --- Breaking free ---

static func demand_freedom(state: GameState, pact: Dictionary) -> void:
	## A tributary simply stops paying. A protectorate asks, and fights if it is refused.
	var subject: Country = state.countries[pact.b]
	var overlord: Country = state.countries[pact.a]
	if not state.diplomacy_rules.pacts[pact.kind].get("led", false):
		DiplomacyMechanic.end_pact(state, pact)
		DiplomacyMechanic.remember(state, pact.a, pact.b, "Stopped tribute", -state.diplomacy_rules.standing.stopped_tribute)
		tell(state, pact, "%s has stopped paying tribute to %s. That is a just cause for war." % [subject.name, overlord.name])
	elif pact.a == state.player:
		pact.demand = PoliticsMechanic.months(state)
		state.log_event(pact.a, "%s demands its freedom. Liberty Desire is %d. You have %d months to answer in the Nations tab. Refusing means war." % [subject.name, roundi(pact.liberty), state.diplomacy_rules.calls.months], "call", subject.capital)
	else:
		answer(state, pact, not _would_fight(state, pact))


static func _would_fight(state: GameState, pact: Dictionary) -> bool:
	## A computer overlord fights if it has a taste for war, no other war, and the strength.
	var taste: Dictionary = state.rulers.get(state.countries[pact.a].ruler, {}).get("war", {})
	return taste.get("eager", 0.0) >= state.diplomacy_rules.liberty.fights_from and WarMechanic.wars_of(state, pact.a).is_empty() \
		and WarRulerMechanic.power(state, pact.a) >= WarRulerMechanic.power(state, pact.b) * state.war_rules.rulers.stronger_by


static func answer(state: GameState, pact: Dictionary, free: bool) -> void:
	if free:
		set_free(state, pact)
		return
	DiplomacyMechanic.end_pact(state, pact)
	WarMechanic.begin(state, pact.b, pact.a, "freedom", "")


static func set_free(state: GameState, pact: Dictionary) -> void:
	DiplomacyMechanic.end_pact(state, pact)
	DiplomacyMechanic.remember(state, pact.b, pact.a, "Gave us our freedom", state.diplomacy_rules.standing.set_free)
	tell(state, pact, "%s has set %s free." % [state.countries[pact.a].name, state.countries[pact.b].name])


static func tell(state: GameState, pact: Dictionary, text: String) -> void:
	for id: String in [pact.a, pact.b]:
		state.log_event(id, text, "diplomacy", String(state.countries[pact.b].capital))
	if not state.player in [pact.a, pact.b]:
		state.log_event(state.player, text, "diplomacy_abroad", String(state.countries[pact.b].capital))
