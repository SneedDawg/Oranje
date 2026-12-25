class_name EstateDeals
extends RefCounted
## What the estates do for and to the state: help, harm, bargains, loans, privileges and ultimatums.
## Every number is in data/estates.json. The player gives the orders through Commands.


static func run(state: GameState) -> void:
	## Runs after EstateMechanic has brought power and satisfaction up to date.
	for country: Country in state.countries.values():
		if country.provinces.is_empty():
			continue
		for id: String in country.estates:
			_check_promise(state, country, id)
			_repay(state, country, id)
		country.effects = effects_of(state, country)
		if country.petition.is_empty():
			_maybe_threaten(state, country)
		if country.id != state.player:
			_rule(state, country)


# --- Help and harm ---

static func leverage(state: GameState, estate: Dictionary) -> float:
	## From -1, doing all the harm it can, to 1, giving all the help it can. Weak estates can do little of either.
	var rules: Dictionary = state.estate_rules.rules
	var reach: float = minf(1.0, estate.power / rules.full_reach_at)
	if estate.furious_until > PoliticsMechanic.months(state):
		return -reach
	if estate.satisfaction >= rules.helps_above:
		return reach * minf(1.0, (estate.satisfaction - rules.helps_above) / rules.full_within)
	if estate.satisfaction < rules.harms_below:
		return -reach * minf(1.0, (rules.harms_below - estate.satisfaction) / rules.full_within)
	return 0.0


static func acts_of(state: GameState, id: String, estate: Dictionary) -> Dictionary:
	## Effect -> what this estate adds to it now through its satisfaction.
	var pull := leverage(state, estate)
	var entry: Dictionary = state.estate_rules.estates[id]
	var acts: Dictionary = entry.gifts.effects if pull > 0.0 else entry.threats.effects
	var result := {}
	for effect: String in acts:
		result[effect] = acts[effect] * absf(pull)
	return result


static func effects_of(state: GameState, country: Country) -> Dictionary:
	## Effect -> what is added to 1 wherever a rule asks Country.effect().
	var sum := {}
	for id: String in country.estates:
		var estate: Dictionary = country.estates[id]
		var acts: Array[Dictionary] = [acts_of(state, id, estate)]
		for privilege: String in estate.privileges:
			acts.append(state.estate_rules.estates[id].privileges[privilege].effects)
		for act in acts:
			for effect: String in act:
				sum[effect] = sum.get(effect, 0.0) + act[effect]
	if AssemblyMechanic.exists(country):
		sum.control = sum.get("control", 0.0) + state.laws.meetings[country.meeting_law].control
	CustomMechanic.add_effects(state, country, sum)
	LawEffectMechanic.add_effects(state, country, sum)
	InstitutionMechanic.add_effects(state, country, sum)
	ResearchMechanic.add_effects(state, country, sum)
	var given: Dictionary = ClientMechanic.type_of(state, country.id).get("effects", {})
	if state.nation_rules.has(country.founding.get("origin", "")):   ## A breakaway or a confederation.
		given = state.nation_rules[country.founding.origin].effects
	for effect: String in given:
		sum[effect] = sum.get(effect, 0.0) + given[effect]
	return sum


static func loan_interest(state: GameState, country: Country) -> float:
	return state.estate_rules.rules.loan_interest * country.effect("loan_interest")


# --- Privileges ---

static func grant_privilege(state: GameState, country: Country, id: String, privilege: String) -> void:
	## The estate is pleased, and those it hurts are not.
	var rules: Dictionary = state.estate_rules.rules
	var about: Dictionary = state.estate_rules.estates[id].privileges[privilege]
	var estate: Dictionary = country.estates[id]
	estate.privileges[privilege] = PoliticsMechanic.months(state)
	EstateMechanic.shock(state, estate, rules.privilege_first * 0.5)
	if about.get("no_tax", false):
		country.taxes[id] = 0.0
	for rival: String in about.get("rivals", []):
		if country.estates.has(rival):
			EstateMechanic.remember(state, country.estates[rival], "%s for the %s" % [about.name, EstateMechanic.name_of(state, id)],
				-rules.privilege_first * rules.rival_loses)
	state.log_event(country.id, "The %s have been given a privilege: %s." % [EstateMechanic.name_of(state, id), about.name], "estates")


static func end_privilege(state: GameState, country: Country, id: String, privilege: String) -> void:
	var rules: Dictionary = state.estate_rules.rules
	var estate: Dictionary = country.estates[id]
	var name: String = state.estate_rules.estates[id].privileges[privilege].name
	estate.privileges.erase(privilege)
	RevoltMechanic.spark(state, country, "estate")
	EstateMechanic.shock(state, estate, rules.revoked)
	EstateMechanic.remember(state, estate, "You took back: %s" % name, rules.memories.revoked)
	state.log_event(country.id, "The %s have lost their privilege: %s." % [EstateMechanic.name_of(state, id), name], "estates")


static func starting_privileges(state: GameState, country: Country, id: String) -> Dictionary:
	## What a new estate holds: old privileges, for which nobody is grateful any more, and what the land law gives.
	var result := {}
	var long_ago: int = PoliticsMechanic.months(state) - int(state.estate_rules.rules.privilege_years) * 12
	for privilege: String in country.starting_privileges.get(id, []):
		result[privilege] = long_ago
	country.starting_privileges.erase(id)
	var law: Dictionary = state.laws.land[country.land_law]
	if law.get("estate", "") == id:
		result[law.privilege] = long_ago
	return result


static func follow_land_law(state: GameState, country: Country) -> void:
	## Ends the privilege that came with the old land law and begins the one of the new.
	var law: Dictionary = state.laws.land[country.land_law]
	for id: String in country.estates:
		for privilege: String in country.estates[id].privileges.keys():
			var from: String = state.estate_rules.estates[id].privileges[privilege].get("law", "")
			if from != "" and from != country.land_law:
				end_privilege(state, country, id, privilege)
	if country.estates.has(law.get("estate", "")) and not country.estates[law.estate].privileges.has(law.privilege):
		grant_privilege(state, country, law.estate, law.privilege)


static func refusal(state: GameState, country: Country, kind: String) -> String:
	## An estate with more power than everyone else together keeps the land law that favours it.
	var most: float = state.estate_rules.rules.can_refuse_above
	var id: String = state.laws.land[country.land_law].get("estate", "")
	if AssemblyMechanic.exists(country) or kind != "land" or not country.estates.has(id) or country.estates[id].power <= most:
		return ""
	return "The %s hold %d%% of all power and keep this law. You need them below %d%%." % [EstateMechanic.name_of(state, id), roundi(country.estates[id].power * 100.0), roundi(most * 100.0)]


# --- What an estate asks for ---

static func demand_text(state: GameState, demand: Dictionary) -> String:
	match demand.asks:
		"law":
			return "the %s law changed to %s" % [state.laws.menu[demand.kind].name.to_lower(), state.laws[demand.kind][demand.law].name]
		"taxes":
			if not demand.has("estate"):
				return "lower taxes"
			return "the tax on %s cut to %d%%" % [EstateMechanic.name_of(state, demand.estate), roundi(demand.rate * 100.0)]
		"tariff":
			return "no tariffs" if demand.level == "none" else "%s tariffs" % demand.level
		"granary":
			return "the state granary opened"
		"subsidy":
			return "help with the price of food"
		"privilege", "end_privilege":
			var privilege: String = state.estate_rules.estates[demand.estate].privileges[demand.privilege].name
			return ("%s for the %s" if demand.asks == "privilege" else "an end to %s of the %s") % [privilege.to_lower(), EstateMechanic.name_of(state, demand.estate)]
	return "change"


static func demands(state: GameState, country: Country, id: String) -> Array[Dictionary]:
	## Single steps that would please the estate, the most welcome first. Each has "points" of satisfaction.
	var rules: Dictionary = state.estate_rules.rules
	var facts := PoliticsMechanic.context(state, country.id)
	var voices: Dictionary = EstateMechanic.voices_of(state, facts)[id]
	var policies: Dictionary = state.estate_rules.estates[id].policies
	var result: Array[Dictionary] = []
	for kind: String in state.laws.menu:
		if not PoliticsMechanic.matters(state, country, kind):
			continue
		var now := PoliticsMechanic.current(state, country, kind)
		var before := EstateMechanic.opinion(state, facts, voices, kind, now)
		for law: String in PoliticsMechanic.next_settings(state, country, kind):
			result.append({"asks": "law", "kind": kind, "law": law, "from": now,
				"points": (EstateMechanic.opinion(state, facts, voices, kind, law) - before) * rules.law_points})
	var cut := PoliticsMechanic.tax_cut(state, country, id)
	if not cut.is_empty():
		var satisfaction: Array = EstateMechanic.if_taxed(state, country, id, cut.rate).satisfaction[id]
		cut.points = satisfaction[1] - satisfaction[0]
		result.append(cut)
	for level: String in policies.get("tariff", {}):
		result.append({"asks": "tariff", "level": level, "from": country.tariff,
			"points": (policies.tariff[level] - policies.tariff.get(country.tariff, 0.0)) * rules.policy_points})
	if policies.has("granary_open") and not country.granary_open:
		result.append({"asks": "granary", "points": (policies.granary_open["true"] - policies.granary_open["false"]) * rules.policy_points})
	if policies.has("food_subsidy") and FoodMechanic.aid_is_wanted(state, country):
		result.append({"asks": "subsidy", "level": "relief", "points": policies.food_subsidy.relief * rules.policy_points})
	result = result.filter(func(demand: Dictionary) -> bool: return demand.points >= rules.worth_asking)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.points > b.points)
	return result


static func is_met(state: GameState, country: Country, demand: Dictionary) -> bool:
	## Going further than was asked counts too.
	match demand.asks:
		"law":
			if state.laws.menu[demand.kind].get("no_scale", false):
				return PoliticsMechanic.current(state, country, demand.kind) == demand.law
			var scale := PoliticsMechanic.settings(state, demand.kind)
			var from := scale.find(demand.from)
			var step: int = scale.find(demand.law) - from
			return (scale.find(PoliticsMechanic.current(state, country, demand.kind)) - from) * signi(step) >= absi(step)
		"taxes":
			return country.tax_on(demand.estate) <= demand.rate + 0.001
		"tariff":
			var asked: float = state.rules.tariffs[demand.level]
			var before: float = state.rules.tariffs[demand.from]
			var now: float = state.rules.tariffs[country.tariff]
			return now >= asked if asked > before else now <= asked
		"granary":
			return country.granary_open
		"subsidy":
			return country.food_subsidy != "none"
	return true


# --- Ultimatums ---

static func _maybe_threaten(state: GameState, country: Country) -> void:
	## A strong estate that has had enough sends its demand with a threat.
	var rules: Dictionary = state.estate_rules.rules
	for id: String in EstateMechanic.by_power(country):
		var estate: Dictionary = country.estates[id]
		if estate.power < rules.ultimatum_power or estate.satisfaction >= rules.ultimatum_below or estate.furious_until > PoliticsMechanic.months(state) \
				or state.rng.randf() >= rules.ultimatum_chance_monthly:
			continue
		var wanted := demands(state, country, id)
		if AssemblyMechanic.exists(country):   ## A ruler cannot change a law alone there.
			wanted = wanted.filter(func(demand: Dictionary) -> bool: return demand.asks != "law")
		var again: float = state.rules.petitions.years_before_asking_again * 12.0
		if wanted.is_empty() or PoliticsMechanic.months(state) < country.refused.get(PoliticsMechanic.demand_key(wanted[0]), -INF) + again:
			continue
		var demand := wanted[0]
		demand.sender = id
		demand.leader = estate.leader.name
		demand.ultimatum = true
		demand.people = estate.people
		demand.groups = []
		demand.until = PoliticsMechanic.months(state) + int(state.rules.petitions.months_to_answer)
		country.petition = demand
		state.log_event(country.id, "Ultimatum: %s" % PoliticsMechanic.petition_text(state, demand), "ultimatum")
		return


static func threat_text(state: GameState, id: String) -> String:
	return state.estate_rules.estates[id].threats.text


static func enrage(state: GameState, estate: Dictionary, months: int) -> void:
	## It does its worst for a while, whatever its satisfaction.
	estate.furious_until = PoliticsMechanic.months(state) + months


# --- Bargains and loans ---

static func bargain_worth(state: GameState, estate: Dictionary) -> float:
	## Coins the estate pays now for a promise.
	return estate.purse * minf(1.0, state.estate_rules.rules.bargain_share * EstateMechanic.trait_of(state, estate, "bargains", 1.0))


static func _check_promise(state: GameState, country: Country, id: String) -> void:
	var estate: Dictionary = country.estates[id]
	if estate.promise.is_empty():
		return
	var rules: Dictionary = state.estate_rules.rules
	var name := EstateMechanic.name_of(state, id)
	var now := PoliticsMechanic.months(state)
	var met := is_met(state, country, estate.promise)
	if met and not estate.promise.has("since"):
		estate.promise.since = now
		state.log_event(country.id, "The %s have %s. Now it has to last %d months." % [name, demand_text(state, estate.promise), int(rules.promise_holds_months)], "estates")
	elif met and now >= estate.promise.since + rules.promise_holds_months:
		state.log_event(country.id, "Your promise to the %s is kept: %s." % [name, demand_text(state, estate.promise)], "estates")
		EstateMechanic.shock(state, estate, rules.promise_kept)
		EstateMechanic.remember(state, estate, "You kept a promise", rules.memories.promise_kept)
		estate.promise = {}
	elif not met and (estate.promise.has("since") or now >= estate.promise.until):
		var back := minf(estate.promise.get("coins", 0.0), maxf(0.0, country.treasury))
		country.note_money("Bargains", -back)
		estate.purse += back
		state.log_event(country.id, "You promised the %s %s, and broke your word. They take back %d coins. %s" % [name, demand_text(state, estate.promise), roundi(back), threat_text(state, id)], "ultimatum")
		EstateMechanic.remember(state, estate, "You broke a promise", rules.memories.promise_broken)
		EstateMechanic.shock(state, estate, rules.promise_broken)
		enrage(state, estate, int(rules.furious_months))
		estate.promise = {}


static func loan_offer(state: GameState, id: String, estate: Dictionary) -> float:
	## Coins the estate would lend now. Only content lenders lend, one loan at a time.
	var rules: Dictionary = state.estate_rules.rules
	if not state.estate_rules.estates[id].get("lends", false) or estate.loan > 0.0 or estate.satisfaction < rules.helps_above:
		return 0.0
	return estate.purse * rules.loan_share


static func _repay(state: GameState, country: Country, id: String) -> void:
	var estate: Dictionary = country.estates[id]
	if estate.loan <= 0.0:
		return
	var due: float = minf(estate.loan, estate.loan_payment)
	var paid := minf(due, maxf(0.0, country.treasury))
	country.note_money("Loan payments", -paid)
	estate.purse += paid
	estate.loan -= paid
	if estate.loan <= 0.01:
		estate.loan = 0.0
	if paid < due * 0.99:
		EstateMechanic.shock(state, estate, state.estate_rules.rules.missed_payment)


# --- Computer-run countries ---

static func _rule(state: GameState, country: Country) -> void:
	## A ruler that listens buys off a strong and angry estate with a privilege.
	if not state.rulers.has(country.ruler):
		return
	var rules: Dictionary = state.estate_rules.rules
	var listens: float = state.rulers[country.ruler].listens
	for id: String in country.estates:
		var estate: Dictionary = country.estates[id]
		if estate.satisfaction >= rules.harms_below or estate.power < rules.ultimatum_power or state.rng.randf() >= listens * rules.rulers_give_monthly:
			continue
		for privilege: String in state.estate_rules.estates[id].privileges:
			if not estate.privileges.has(privilege) and not state.estate_rules.estates[id].privileges[privilege].has("law"):
				Commands.give_privilege(state, country.id, id, privilege)
				break
