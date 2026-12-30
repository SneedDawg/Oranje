class_name EventMechanic
extends RefCounted
## Things that happen to a nation when their conditions hold. Every event is in data/events.json.
## A choice waits in Country.event until it is answered, and the answers are kept in Country.answers.


static func run(state: GameState) -> void:
	for country: Country in state.countries.values():
		if country.provinces.is_empty():
			continue
		EffectMechanic.pay_upkeep(state, country)
		if country.event.is_empty():
			_next(state, country)
		if country.event.is_empty():
			continue
		if country.id != state.player:
			answer(state, country, _rulers_choice(state, country))
		elif PoliticsMechanic.months(state) - country.event.month >= state.events.rules.answer_within_months:
			answer(state, country, state.events.events[country.event.id].otherwise)


# --- When an event comes ---

static func fire(state: GameState, country: Country, id: String, culture: String, province: String, facts := {}) -> void:
	## Other rules set off urgent events with this. The card comes before anything else. facts: more words for its text.
	EffectMechanic.apply(state, country, {"id": id, "culture": culture, "province": province}, state.events.events[id].get("at_once", []))
	country.urgent.append({"id": id, "culture": culture, "province": province, "facts": facts})
	if country.event.is_empty():
		_next(state, country)


static func _next(state: GameState, country: Country) -> void:
	var now := PoliticsMechanic.months(state)
	if not country.urgent.is_empty():
		var first: Dictionary = country.urgent.pop_front()
		var scope := _scope(state, country, first.id, {"culture": first.culture}, first.culture, first.province)
		scope.merge(first.get("facts", {}))
		_begin(state, country, scope)
		return
	var rules: Dictionary = state.events.rules
	if country.next_event == 0:
		country.next_event = now + int(rules.first_after_months)
	var ready := _ready(state, country)   ## Also counts how long conditions have held.
	if now < country.next_event or ready.is_empty():
		return
	ready.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.people > b.people)
	country.next_event = now + int(rules.gap_months)
	_begin(state, country, ready[0])


static func _begin(state: GameState, country: Country, scope: Dictionary) -> void:
	country.event = scope
	country.last_events[key_of(scope)] = PoliticsMechanic.months(state)
	if country.id == state.player:
		state.log_event(country.id, text(state, country), "event", scope.province, scope.culture)


static func _ready(state: GameState, country: Country) -> Array[Dictionary]:
	## Every event that could come this month, after a throw of the dice.
	var now := PoliticsMechanic.months(state)
	var shares := StandingMechanic.shares(state, country)
	var result: Array[Dictionary] = []
	for id: String in state.events.events:
		var event: Dictionary = state.events.events[id]
		if event.get("urgent", false):
			continue
		for scope in _scopes(state, country, id, shares):
			var key := key_of(scope)
			if country.last_events.has(key) and (not event.has("again_after_years") or now - country.last_events[key] < event.again_after_years * 12):
				continue
			if not ConditionMechanic.all_hold(state, country, scope, event.when, shares):
				country.holding.erase(key)
				continue
			var since: int = country.holding.get_or_add(key, now)
			if now - since < event.when.get("for_years", 0) * 12:
				continue
			var chance: float = 1.0 / maxf(event.usual_wait_months, 1.0)
			if event.get("precedent", false):
				chance *= 1.0 + state.standing.charters.precedent * country.charters.size()
			if state.rng.randf() < chance:
				result.append(scope)
	return result


static func _scopes(state: GameState, country: Country, id: String, shares: Dictionary) -> Array[Dictionary]:
	## Whom an event could be about.
	var about: Dictionary = state.events.events[id].about
	var result: Array[Dictionary] = []
	if about.has("people"):
		for culture: String in shares:
			if not AssimilationMechanic.is_mixed(state, culture):
				result.append(_scope(state, country, id, {"culture": culture}, culture, shares[culture].most))
		return result
	if about.has("quarrel"):
		var outside := SettlingMechanic.quarrel_place(state, country)
		if outside != null:
			var culture := _main_culture(state, outside.pops.filter(func(pop: Pop) -> bool: return pop.came_from == country.id))
			var quarrel := _scope(state, country, id, {"culture": culture}, culture, outside.id)
			quarrel.people = SettlingMechanic.settlers_from(outside, country.id)
			result.append(quarrel)
		return result
	var place := _where_most(state, country, id)
	if place != null:
		var scope := _scope(state, country, id, {"way": about.way}, "", place.id)
		scope.culture = _main_culture(state, EffectMechanic.theirs(state, country, scope))
		if scope.culture != "":
			result.append(scope)
	return result


static func _scope(state: GameState, country: Country, id: String, who: Dictionary, culture: String, province: String) -> Dictionary:
	var scope := {"id": id, "source": "events", "who": who, "culture": culture, "province": province, "month": PoliticsMechanic.months(state),
		"people": 0.0, "share": 0, "primary": country.first_people}
	if who.has("culture"):
		for place in country.provinces:
			for pop in place.pops:
				if pop.culture == culture:
					scope.people += pop.size
		scope.share = floori(100.0 * scope.people / maxf(state.population_of(country.id), 1.0))
	else:
		scope.people = EffectMechanic.people(state, country, scope)
	return scope


static func _where_most(state: GameState, country: Country, id: String) -> Province:
	## The province with most of those who live by the way an event is about. Burned timber counts only where it burned.
	var event: Dictionary = state.events.events[id]
	var best: Province = null
	var most := 0.0
	for province in country.provinces:
		if event.when.has("burned_timber") and not ConditionMechanic._lost_timber(state, province):
			continue
		var here := 0.0
		for pop in province.pops:
			if pop.owner == 0 and WaysMechanic.practises(state, pop, event.about.way):
				here += pop.size
		if here > most:
			most = here
			best = province
	return best


static func _main_culture(state: GameState, pops: Array[Pop]) -> String:
	## Neighbours may have learned a way, so the most numerous people gives the event its name and face.
	var people := {}
	var most := ""
	for pop in pops:
		people[pop.culture] = people.get(pop.culture, 0.0) + pop.size
		if most == "" or people[pop.culture] > people[most]:
			most = pop.culture
	return most


static func _rulers_choice(state: GameState, country: Country) -> String:
	var event: Dictionary = state.events.events[country.event.id]
	var listens: float = state.rulers.get(country.ruler, {}).get("listens", 0.5)
	for choice: String in event.answers:
		var suits: Array = event.answers[choice].suits
		if listens >= suits[0] and listens <= suits[1] and problem_with(state, country, choice) == "":
			return choice
	return event.otherwise


# --- Answering ---

static func key_of(scope: Dictionary) -> String:
	## One answer is kept for each event and people, or decision and custom.
	if scope.who.has("custom"):
		return "%s %s" % [scope.id, scope.who.custom]
	return "%s %s" % [scope.id, scope.who.culture] if scope.who.has("culture") else scope.id


static func problem_with(state: GameState, country: Country, choice: String) -> String:
	if country.event.is_empty() or not state.events.events[country.event.id].answers.has(choice):
		return "There is no such choice to make now."
	return EffectMechanic.problem_with(state, country, country.event, state.events.events[country.event.id].answers[choice].effects)


static func answer(state: GameState, country: Country, choice: String) -> void:
	var scope := country.event
	country.event = {}
	if state.events.events[scope.id].answers[choice].effects.is_empty():   ## Only news. Nothing was decided.
		return
	carry_out(state, country, scope, choice)


static func carry_out(state: GameState, country: Country, scope: Dictionary, choice: String) -> void:
	var now := PoliticsMechanic.months(state)
	var key := key_of(scope)
	var before: Dictionary = country.answers.get(key, {})
	var record := scope.duplicate(true)
	record.merge({"answer": choice, "month": now, "since": now, "date": state.calendar.text()}, true)
	if before.get("answer", "") == choice:   ## Refused again: what has grown since the first time goes on growing.
		record.since = before.since
	country.answers[key] = record
	var entry: Dictionary = state.events.events[scope.id].answers[choice]
	var news := EffectMechanic.fill(state, country, record, entry.done)
	if entry.effects.any(func(effect: Dictionary) -> bool: return effect.type == "consciousness"):   ## A people was refused.
		RevoltMechanic.spark(state, country, "national", scope.culture)
	if entry.effects.any(func(effect: Dictionary) -> bool: return effect.type in ["charter", "quarrel", "debt"]):
		EffectMechanic.apply(state, country, scope, entry.effects)   ## These make news of their own.
		return
	if entry.effects.any(func(effect: Dictionary) -> bool: return effect.type in ["water", "town", "hunting", "trade"]):   ## Nobody abroad cares.
		state.log_event(country.id, news, "routine", scope.province)
		EffectMechanic.apply(state, country, scope, entry.effects)
		return
	state.log_event(country.id, news, "culture", scope.province, scope.culture)
	if not AssemblyMechanic.exists(country) or not entry.effects.any(func(effect: Dictionary) -> bool: return effect.type in ["primary", "standing"]):
		state.log_abroad(country.id, news, scope.province, scope.culture)
	EffectMechanic.apply(state, country, scope, entry.effects)


static func lost_vote(state: GameState, country: Country, issue: Dictionary) -> void:
	## The assembly has said no to what the ruler agreed to, which the people take as a refusal.
	if issue.get("scope", {}).get("source", "") == "events":
		carry_out(state, country, issue.scope, state.events.events[issue.scope.id].otherwise)


# --- Words ---

static func title(state: GameState, country: Country, scope: Dictionary) -> String:
	return EffectMechanic.fill(state, country, scope, _worded(state, scope).title)


static func text(state: GameState, country: Country) -> String:
	return EffectMechanic.fill(state, country, country.event, _worded(state, country.event).text)


static func picture(state: GameState, scope: Dictionary) -> String:
	## The name of its picture, or "". A wording for one people can have its own.
	return _worded(state, scope).get("picture", state.events.events[scope.id].get("picture", ""))


static func _worded(state: GameState, scope: Dictionary) -> Dictionary:
	var event: Dictionary = state.events.events[scope.id]
	return event.get("wordings", {}).get(scope.culture, event)


static func label(state: GameState, country: Country, scope: Dictionary, choice: String) -> String:
	return EffectMechanic.fill(state, country, scope, state.events.events[scope.id].answers[choice].label)


static func effect_lines(state: GameState, country: Country, scope: Dictionary, choice: String) -> PackedStringArray:
	return EffectMechanic.lines(state, country, scope, state.events.events[scope.id].answers[choice].effects)


static func card(state: GameState, country: Country) -> Dictionary:
	## The waiting choice as a notice.
	return {"date": state.calendar.text(), "text": text(state, country), "kind": "event", "province": country.event.province, "culture": country.event.culture}
