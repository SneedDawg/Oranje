class_name DecisionMechanic
extends RefCounted
## Large, rare things a nation can choose to do. Every decision is in data/decisions.json.
## The player finds them in the State tab. Computer rulers look at the same list once a year.


static func run(state: GameState) -> void:
	## Tells the player, once, of a decision that can now be taken.
	var country: Country = state.countries[state.player]
	if country.provinces.is_empty():
		return
	var known := country.known_decisions
	var first := known.is_empty()   ## What is open from the start is no news.
	known[""] = true
	for scope in listed(state, country):
		if problem_with(state, country, scope) == "":
			if not first and not known.has(EventMechanic.key_of(scope)):
				state.log_event(country.id, "New decision in the State tab: %s." % title(state, country, scope), "decision", scope.province, scope.culture)
			known[EventMechanic.key_of(scope)] = true


static func listed(state: GameState, country: Country) -> Array[Dictionary]:
	## Every decision that matters to this nation now, as a scope for each people or old custom it could be about.
	var result: Array[Dictionary] = []
	var shares := StandingMechanic.shares(state, country)
	for id: String in state.decisions:
		if state.decisions[id].about.has("custom"):
			for custom in country.customs:
				var scope := _about_custom(state, country, id, custom)
				if ConditionMechanic.all_hold(state, country, scope, state.decisions[id].shown, shares):
					result.append(scope)
			continue
		if state.decisions[id].about.has("nation"):
			var scope := _about_nation(state, country, id)
			if ConditionMechanic.all_hold(state, country, scope, state.decisions[id].shown, shares):
				result.append(scope)
			continue
		for culture: String in shares:
			if AssimilationMechanic.is_mixed(state, culture):
				continue
			var scope := _scope(state, country, id, culture, shares)
			if ConditionMechanic.all_hold(state, country, scope, state.decisions[id].shown, shares):
				result.append(scope)
	return result


static func _scope(state: GameState, country: Country, id: String, culture: String, shares: Dictionary) -> Dictionary:
	return {"id": id, "source": "decisions", "who": {"culture": culture}, "culture": culture, "province": shares[culture].most, "people": shares[culture].people,
		"share": floori(shares[culture].share * 100.0), "primary": country.first_people, "faith": FaithMechanic.rival(country).get("faith", ""), "month": PoliticsMechanic.months(state)}


static func _about_custom(state: GameState, country: Country, id: String, custom: String) -> Dictionary:
	return {"id": id, "source": "decisions", "who": {"custom": custom}, "culture": country.first_people, "province": country.capital, "people": state.population_of(country.id),
		"share": 100, "primary": country.first_people, "faith": "", "month": PoliticsMechanic.months(state)}


static func _about_nation(state: GameState, country: Country, id: String) -> Dictionary:
	var scope := _about_custom(state, country, id, "")
	scope.who = {"nation": "all"}
	return scope


static func subject(scope: Dictionary) -> String:
	## The people or custom a decision is about. Commands.take_decision asks for it.
	return scope.who.values()[0]


static func problem_with(state: GameState, country: Country, scope: Dictionary) -> String:
	var decision: Dictionary = state.decisions[scope.id]
	var last: int = country.last_decisions.get(EventMechanic.key_of(scope), -100000)
	if PoliticsMechanic.months(state) - last < decision.get("again_after_years", 0) * 12:
		return "You did this %d years ago." % ((PoliticsMechanic.months(state) - last) / 12)
	for need in needs(state, country, scope):
		if not need.holds:
			return "Needs: %s" % need.text
	return EffectMechanic.problem_with(state, country, scope, decision.effects)


static func needs(state: GameState, country: Country, scope: Dictionary) -> Array[Dictionary]:
	## What must hold: [{text, holds}].
	var shares := StandingMechanic.shares(state, country)
	var wanted: Dictionary = state.decisions[scope.id].needs
	var result: Array[Dictionary] = []
	for what: String in wanted:
		result.append({"text": ConditionMechanic.words(state, country, scope, what, wanted[what], shares), "holds": ConditionMechanic.holds(state, country, scope, what, wanted[what], shares)})
	return result


static func take(state: GameState, country: Country, scope: Dictionary) -> void:
	var decision: Dictionary = state.decisions[scope.id]
	country.last_decisions[EventMechanic.key_of(scope)] = PoliticsMechanic.months(state)
	if not decision.effects.any(func(effect: Dictionary) -> bool: return effect.type in ["charter", "end_charter"]):   ## Charters make news of their own.
		var done: String = CustomMechanic.about(state, scope.who.custom).ended if scope.who.has("custom") else decision.done
		state.log_event(country.id, EffectMechanic.fill(state, country, scope, done), decision.get("news", "culture"), scope.province, scope.culture)
	EffectMechanic.apply(state, country, scope, decision.effects)


static func rule(state: GameState, country: Country, ruler: Dictionary) -> void:
	## A computer ruler takes at most one decision a year.
	for scope in listed(state, country):
		var taste: Dictionary = state.decisions[scope.id].get("ruler", {})
		if taste.has("chance"):   ## Something it does when it can well afford it, sooner or later.
			if state.rng.randf() < taste.chance * ruler.get("reforms", ruler.listens) and country.treasury >= taste.spare * EffectMechanic.cost_of(state, country, scope, state.decisions[scope.id].effects) and problem_with(state, country, scope) == "":
				take(state, country, scope)
				return
			continue
		if taste.is_empty() or ruler.listens < taste.listens or EffectMechanic.average_militancy(EffectMechanic.theirs(state, country, scope)) < taste.angry_over:
			continue
		if problem_with(state, country, scope) == "":
			take(state, country, scope)
			return


# --- Words ---

static func title(state: GameState, country: Country, scope: Dictionary) -> String:
	return EffectMechanic.fill(state, country, scope, state.decisions[scope.id].title)


static func text(state: GameState, country: Country, scope: Dictionary) -> String:
	var words: String = CustomMechanic.about(state, scope.who.custom).about if scope.who.has("custom") else state.decisions[scope.id].text
	return EffectMechanic.fill(state, country, scope, words)


static func effect_lines(state: GameState, country: Country, scope: Dictionary) -> PackedStringArray:
	return EffectMechanic.lines(state, country, scope, state.decisions[scope.id].effects)
