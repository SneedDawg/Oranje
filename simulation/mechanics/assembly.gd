class_name AssemblyMechanic
extends RefCounted
## The assembly: who sits in it, what it raises, how it votes, and what happens when it is dissolved.
## Numbers are in data/assembly.json. The ruler acts through Commands.
##
## Country.assembly holds the state of it: {next, opened, until, planned, issues, yours, rests, held, war_taxes, met, dissolved, no_rises, rebels, record}.
## An issue is {asks, by, side, veto, deals} and what it asks for: see title(). by is an estate, or "" when the ruler brings it.
## side: 1 when the ruler supports it, -1 when the ruler opposes it. deals: estate -> true.


static func exists(country: Country) -> bool:
	return country.seats != ""


static func is_sitting(country: Country) -> bool:
	return country.assembly.get("opened", false)


static func new_assembly(state: GameState) -> Dictionary:
	return {
		"next": PoliticsMechanic.months(state) + int(state.assembly_rules.rules.first_in_months),   ## Month of the next meeting, or -1.
		"opened": false, "until": 0,
		"planned": false,     ## Whether the estates have said what they will raise.
		"issues": [],         ## What the estates raise.
		"yours": {},          ## The one issue the ruler brings, or empty.
		"rests": {},          ## Topic -> month of the last vote on it.
		"held": {},           ## Other policies the last assembly settled. The ruler cannot change them until the next.
		"war_taxes": {},      ## Estate -> its rate before a rise in war.
		"met": -1,            ## Month the last meeting opened.
		"dissolved": [],      ## Months in which it was dissolved.
		"no_rises": false,    ## No tax can rise until it meets again.
		"rebels": {},         ## {until, chance, issue, backers} while a rebellion may break out.
		"record": [],         ## Results of the last meeting: {title, yes, result, by}
	}


static func body(country: Country) -> String:
	return "the %s" % country.assembly_name


static func issues_of(country: Country) -> Array[Dictionary]:
	## Everything it votes on, the ruler's own issue last.
	var result: Array[Dictionary] = []
	result.assign(country.assembly.issues)
	if not country.assembly.yours.is_empty():
		result.append(country.assembly.yours)
	return result


# --- Seats and votes ---

static func seats(state: GameState, country: Country) -> Dictionary:
	## Estate -> share of the seats, for those that have any.
	var rule: Dictionary = state.assembly_rules.seats[country.seats]
	var result := {}
	var all := 0.0
	for id: String in country.estates:
		if id in rule.without:
			continue
		result[id] = country.estates[id][rule.by] * country.estates[id].get("seated", 1.0)   ## Not every people and faith has seats.
		all += result[id]
	for id: String in result:
		result[id] /= maxf(all, 0.001)
	return result


static func has_seat(state: GameState, country: Country, pop_class: String) -> bool:
	return exists(country) and not pop_class in state.assembly_rules.seats[country.seats].without


static func seats_for(state: GameState, country: Country, pop_class: String) -> String:
	## The narrowest rule on seats, wider than the one now, that lets a class in. Empty if it already has a seat.
	var ladder: Array = state.assembly_rules.seats.keys()   ## From the few to the many.
	for i in range(ladder.find(country.seats) + 1, ladder.size()):
		if not pop_class in state.assembly_rules.seats[ladder[i]].without:
			return "" if has_seat(state, country, pop_class) else ladder[i]
	return ""


static func set_seats(state: GameState, country: Country, seats_rule: String) -> void:
	## Changes who sits. A country without an assembly gets one.
	if not exists(country):
		country.assembly_name = "Assembly" if country.assembly_name == "" else country.assembly_name
		country.veto = true
		country.assembly = new_assembly(state)
		if int(state.laws.meetings[country.meeting_law].years) == 0:
			country.meeting_law = "four"
	country.seats = seats_rule


static func opinions(state: GameState, country: Country, issue: Dictionary) -> Dictionary:
	## Estate -> what it thinks of an issue, from -100 to 100.
	var rules: Dictionary = state.assembly_rules.rules
	var result := {}
	for id: String in country.estates:
		result[id] = 0.0
	match issue.asks:
		"law":
			var facts := PoliticsMechanic.context(state, country.id)
			var voices := EstateMechanic.voices_of(state, facts)
			var now := PoliticsMechanic.current(state, country, issue.kind)
			for id: String in result:
				result[id] = (EstateMechanic.opinion(state, facts, voices[id], issue.kind, issue.law) - EstateMechanic.opinion(state, facts, voices[id], issue.kind, now)) * rules.law + rules.habit
			if issue.get("compensate", false) and result.get("gentry", 0.0) < 0.0:
				result.gentry *= 1.0 - state.rules.laws.compensation_calms
		"taxes", "rise":
			var rates := rates_of(issue)
			var points := EstateMechanic.tax_points(state, country, rates)
			for id: String in result:
				result[id] = points[id] * rules.point + (rules.empty_treasury if issue.asks == "rise" and is_poor(country) else 0)
				if issue.asks == "taxes" and id != issue.estate:
					result[id] += rules.others_cut + minf(0.0, issue.rate - _average_tax(country, issue.estate)) * -100.0 * rules.below_average
		"privilege", "end_privilege":
			var rivals: Array = state.estate_rules.estates[issue.estate].privileges[issue.privilege].get("rivals", [])
			var sign := 1.0 if issue.asks == "privilege" else -1.0
			for id: String in result:
				result[id] = sign * (rules.privilege if id == issue.estate else (rules.rival_privilege if id in rivals else rules.other_privilege))
		"primary", "standing":
			var all := {}
			for province in country.provinces:
				for pop in province.pops:
					if result.has(pop.pop_class) and pop.owner == 0 and StandingMechanic.entry(state, country.id, pop.culture).seats:
						var weight := PoliticsMechanic.weight(pop)
						all[pop.pop_class] = all.get(pop.pop_class, 0.0) + weight
						result[pop.pop_class] += StandingMechanic.opinion_of(state, country, issue, pop) * weight
			for id: String in all:
				result[id] /= maxf(all[id], 0.001)
		"client":
			var views: Dictionary = state.client_rules.types[issue.plan.type].estates
			for id: String in result:
				result[id] = views.get(id, 0.0) + rules.habit
		"trade":
			result = TradePolicyMechanic.opinions(state, country, TradePolicyMechanic.wanted_by(country, issue))
		"granary", "subsidy":
			var policy: String = {"granary": "granary_open", "subsidy": "food_subsidy"}[issue.asks]
			var wanted: String = issue.get("level", "true")
			for id: String in result:
				var views: Dictionary = state.estate_rules.estates[id].policies.get(policy, {})
				result[id] = (views.get(wanted, 0.0) - views.get(str(country.get(policy)), 0.0)) * rules.policy
	for id: String in result:
		if result[id] < 0.0:
			result[id] *= EstateMechanic.trait_of(state, country.estates[id], "opposes", 1.0)
		result[id] = clampf(result[id], -100.0, 100.0)
	return result


static func is_poor(country: Country) -> bool:
	return RulerMechanic.months_saved(country) < 1.0


static func _average_tax(country: Country, but: String) -> float:
	var sum := 0.0
	for id: String in country.estates:
		if id != but:
			sum += country.tax_on(id)
	return sum / maxf(country.estates.size() - 1, 1.0)


static func topic(issue: Dictionary) -> String:
	## What an issue is about, whichever way it would go. After a vote the estates leave a topic alone for years.
	match issue.asks:
		"law":
			return "law %s" % issue.kind
		"taxes":
			return "tax %s" % issue.estate
		"privilege", "end_privilege":
			return "privilege %s" % issue.privilege
		"standing":
			return "standing %s" % issue.culture
	return issue.asks


static func tally(state: GameState, country: Country, issue: Dictionary) -> Dictionary:
	## How the vote would go today: {yes: share of all seats, estates: {id: {seats, opinion, trust, deal, yes}}}
	var rules: Dictionary = state.assembly_rules.rules
	var views := opinions(state, country, issue)
	var shares := seats(state, country)
	var result := {"yes": 0.0, "estates": {}}
	for id: String in shares:
		var estate: Dictionary = country.estates[id]
		var trust: float = (estate.satisfaction - 50.0) * issue.side
		var deal: float = rules.deal * EstateMechanic.trait_of(state, estate, "paid", 1.0) * issue.side if issue.deals.has(id) else 0.0
		var yes := clampf((100.0 + views[id] + trust + deal) / 200.0, 0.0, 1.0)
		result.estates[id] = {"seats": shares[id], "opinion": views[id], "trust": trust, "deal": deal, "yes": yes}
		result.yes += shares[id] * yes
	return result


static func passes(count: Dictionary) -> bool:
	return count.yes > 0.5


# --- Issues ---

static func rates_of(issue: Dictionary) -> Dictionary:
	return issue.rates if issue.asks == "rise" else {issue.estate: issue.rate}


static func title(state: GameState, issue: Dictionary) -> String:
	match issue.asks:
		"law":
			return "%s law: %s" % [state.laws.menu[issue.kind].name, state.laws[issue.kind][issue.law].name]
		"taxes":
			return "Cut the tax on %s to %d%%" % [EstateMechanic.name_of(state, issue.estate), roundi(issue.rate * 100.0)]
		"rise":
			var parts: Array[String] = []
			for id: String in issue.rates:
				parts.append("%s to %d%%" % [EstateMechanic.name_of(state, id), roundi(issue.rates[id] * 100.0)])
			return "Raise the tax on %s" % Chronicle.join_words(parts)
		"privilege":
			return "%s for the %s" % [state.estate_rules.estates[issue.estate].privileges[issue.privilege].name, EstateMechanic.name_of(state, issue.estate)]
		"end_privilege":
			return "End %s of the %s" % [state.estate_rules.estates[issue.estate].privileges[issue.privilege].name.to_lower(), EstateMechanic.name_of(state, issue.estate)]
		"trade":
			return TradePolicyMechanic.title(state, issue)
		"granary":
			return "Give bread from the state granaries to those who cannot pay"
		"subsidy":
			return "Food subsidy: %s" % state.food_rules.subsidies[issue.level].name.to_lower()
		"primary":
			return "The %s as the primary people" % state.cultures[issue.culture].name
		"standing":
			return "Standing of the %s: %s" % [state.cultures[issue.culture].name, state.standing.standings[issue.standing].name]
		"client":
			return "%s: %s" % [state.client_rules.types[issue.plan.type].name, issue.name]
	return "Change"


static func is_settled(state: GameState, country: Country, issue: Dictionary) -> bool:
	## Whether there is nothing left to vote on.
	match issue.asks:
		"privilege":
			return not country.estates.has(issue.estate) or country.estates[issue.estate].privileges.has(issue.privilege)
		"end_privilege":
			return not country.estates.has(issue.estate) or not country.estates[issue.estate].privileges.has(issue.privilege)
		"rise":
			return issue.rates.keys().all(func(id: String) -> bool: return country.tax_on(id) >= issue.rates[id] - 0.001)
		"law":
			return PoliticsMechanic.current(state, country, issue.kind) == issue.law
		"primary":
			return country.first_people == issue.culture
		"standing":
			return StandingMechanic.of(state, country.id, issue.culture) == issue.standing
		"trade":
			var policy := TradePolicyMechanic.wanted_by(country, issue)
			return TradePolicyMechanic.same(policy, TradePolicyMechanic.policy_of(country)) or TradePolicyMechanic.problem_with(state, country, policy) != ""
		"client":
			return false   ## Whether it is still possible is asked when it has passed.
	return EstateDeals.is_met(state, country, issue)


static func wishes(state: GameState, country: Country, id: String) -> Array[Dictionary]:
	## Everything an estate could raise, each with "points" of satisfaction.
	var rules: Dictionary = state.assembly_rules.rules
	var given: Dictionary = state.estate_rules.rules
	var result := EstateDeals.demands(state, country, id)
	var held: int = country.estates[id].privileges.size()
	for privilege: String in state.estate_rules.estates[id].privileges:
		var about: Dictionary = state.estate_rules.estates[id].privileges[privilege]
		if not about.has("law") and not country.estates[id].privileges.has(privilege):
			result.append({"asks": "privilege", "estate": id, "privilege": privilege,
				"points": given.privilege_first * pow(given.privilege_next, held) * rules.privilege_asked})
	for other: String in country.estates:
		for privilege: String in country.estates[other].privileges:
			var about: Dictionary = state.estate_rules.estates[other].privileges[privilege]
			if not about.has("law") and id in about.get("rivals", []):
				result.append({"asks": "end_privilege", "estate": other, "privilege": privilege,
					"points": given.privilege_first * given.rival_loses * rules.privilege_asked})
	return result


static func _choose_issues(state: GameState, country: Country) -> void:
	## The two issues with the most seats and anger behind them, from two estates.
	var rules: Dictionary = state.assembly_rules.rules
	var now := PoliticsMechanic.months(state)
	var shares := seats(state, country)
	var taken := {}
	for issue in issues_of(country):
		taken[topic(issue)] = true
	var all: Array[Dictionary] = []
	for id: String in shares:
		if country.assembly.issues.any(func(issue: Dictionary) -> bool: return issue.by == id):
			continue
		var anger: float = 1.0 + (rules.angry_weight - 1.0) * clampf((60.0 - country.estates[id].satisfaction) / 40.0, 0.0, 1.0)
		for wish in wishes(state, country, id):
			if wish.points < rules.least_points or now < country.assembly.rests.get(topic(wish), -INF) + rules.ask_again_years * 12.0:
				continue
			wish.by = id
			wish.weight = shares[id] * wish.points * anger
			if wish.asks == "trade" and TradePolicyMechanic.is_old(state, country):
				wish.weight *= state.trade_policy_rules.old_weight
			all.append(wish)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.weight > b.weight)
	var from := {}
	for wish in all:
		if country.assembly.issues.size() >= int(rules.floor):
			break
		var key := topic(wish)
		if from.has(wish.by) or taken.has(key):
			continue
		from[wish.by] = true
		taken[key] = true
		country.assembly.issues.append(with_votes(wish, 0))


static func with_votes(issue: Dictionary, side: int) -> Dictionary:
	issue.merge({"by": "", "side": side, "veto": false, "deals": {}})
	return issue


static func _drop_settled(state: GameState, country: Country) -> void:
	country.assembly.issues = country.assembly.issues.filter(func(issue: Dictionary) -> bool: return country.estates.has(issue.by) and not is_settled(state, country, issue))
	if not country.assembly.yours.is_empty() and is_settled(state, country, country.assembly.yours):
		country.assembly.yours = {}


# --- Each month ---

static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	if not exists(country) or country.provinces.is_empty() or country.estates.is_empty():
		return
	if country.assembly.is_empty():
		country.assembly = new_assembly(state)
	var rules: Dictionary = state.assembly_rules.rules
	var assembly := country.assembly
	var now := PoliticsMechanic.months(state)
	_end_war_taxes(state, country)
	_remember_dissolving(state, country)
	_drop_settled(state, country)
	if assembly.opened:
		if now >= assembly.until:
			_vote(state, country)
		elif now == assembly.until - 1:
			_look_ahead(state, country)
	elif assembly.next >= 0 and now >= assembly.next:
		_open(state, country)
	elif assembly.next >= 0 and now >= assembly.next - rules.notice_months and not assembly.planned:
		assembly.planned = true
		_choose_issues(state, country)


static func _open(state: GameState, country: Country) -> void:
	var assembly := country.assembly
	_choose_issues(state, country)   ## Fills the places of issues that were settled in the meantime.
	assembly.opened = true
	assembly.planned = true
	assembly.until = PoliticsMechanic.months(state) + int(state.assembly_rules.rules.sits_months)
	assembly.met = PoliticsMechanic.months(state)
	assembly.no_rises = false
	assembly.held = {}
	assembly.record = []
	var words: Array[String] = []
	for issue in issues_of(country):
		words.append("%s: %s." % ["You" if issue.by == "" else _named(state, issue.by), title(state, issue)])
	if words.is_empty():
		return
	state.log_event(country.id, "The %s has opened and votes in %d months.\n%s" % [country.assembly_name, int(state.assembly_rules.rules.sits_months), "\n".join(words)], "assembly")


static func _look_ahead(state: GameState, country: Country) -> void:
	## One month before the vote, the player hears of anything unwelcome that is about to pass.
	if country.id != state.player:
		return
	var words := about_to_pass(state, country)
	if not words.is_empty():
		state.log_event(country.id, "The %s votes in one month, and this is about to pass.\n%s" % [country.assembly_name, "\n".join(words)], "assembly_vote")


static func about_to_pass(state: GameState, country: Country) -> Array[String]:
	## The unwelcome issues that would pass if the vote were now, in words.
	var words: Array[String] = []
	for issue in country.assembly.issues:
		if not is_unwelcome(state, country, issue):
			continue
		var count := tally(state, country, issue)
		if passes(count):
			words.append("%s. Raised by the %s. Votes for it: %d%%." % [title(state, issue), EstateMechanic.name_of(state, issue.by), roundi(count.yes * 100.0)])
	return words


static func is_unwelcome(state: GameState, country: Country, issue: Dictionary) -> bool:
	## Whether the player should be asked before an estate's issue passes.
	var rules: Dictionary = state.assembly_rules.rules
	if issue.by == "" or issue.side == 1 or issue.veto:
		return false
	if issue.asks == "taxes":
		var all := 0.0
		for id: String in country.estates:
			all += country.estates[id].taxable * country.estates[id].control * country.tax_on(id)
		var estate: Dictionary = country.estates[issue.estate]
		if estate.taxable * estate.control * (country.tax_on(issue.estate) - issue.rate) < all * rules.small_tax_cut:
			return false
	return issue.asks in rules.stops_on and (issue.asks != "law" or issue.kind in rules.stops_on_laws)


static func _vote(state: GameState, country: Country) -> void:
	var rules: Dictionary = state.assembly_rules.rules
	var assembly := country.assembly
	assembly.opened = false
	assembly.planned = false
	var lines: Array[String] = []
	for issue in issues_of(country):
		if is_settled(state, country, issue):
			continue
		var count := tally(state, country, issue)
		var name := title(state, issue)
		var result := "Lost"
		if passes(count) and issue.veto:
			result = "Vetoed"
			for id: String in count.estates:
				if count.estates[id].opinion >= rules.backs_from:
					EstateMechanic.remember(state, country.estates[id], "You vetoed: %s" % name, rules.vetoed)
		elif passes(count):
			result = "Passed"
			_enact(state, country, issue)
		elif issue.by != "":
			EstateMechanic.shock(state, country.estates[issue.by], rules.lost)
			if issue.asks == "trade":
				TradePolicyMechanic.voted(state, country, issue, false)
		elif issue.asks == "trade":
			TradePolicyMechanic.voted(state, country, issue, false)
		else:
			EventMechanic.lost_vote(state, country, issue)
		assembly.rests[topic(issue)] = PoliticsMechanic.months(state)
		if result == "Passed" and issue.asks == "law":
			state.log_abroad(country.id, "The %s has voted. %s." % [country.assembly_name, name])
		assembly.record.append({"title": name, "yes": count.yes, "result": result, "by": issue.by})
		lines.append("%s: %s, with %d%% for it." % [name, result.to_lower(), roundi(count.yes * 100.0)])
	assembly.issues = []
	assembly.yours = {}
	plan_next(state, country)
	if lines.is_empty():
		return
	state.log_event(country.id, "The %s has voted and gone home. %s" % [country.assembly_name, " ".join(lines)], "assembly_news")


static func _enact(state: GameState, country: Country, issue: Dictionary) -> void:
	match issue.asks:
		"law":
			var pays: bool = issue.get("compensate", false) and country.treasury >= SlaveryMechanic.compensation(state, country.id)
			Commands.decree_law(state, country.id, issue.kind, issue.law, pays)
		"taxes", "rise":
			for id: String in rates_of(issue):
				country.assembly.war_taxes.erase(id)
				country.taxes[id] = snappedf(rates_of(issue)[id], 0.01)
			if issue.asks == "rise":
				RevoltMechanic.spark(state, country, "hunger")
		"trade":
			TradePolicyMechanic.voted(state, country, issue, true)
		"granary":
			Commands.set_granary(state, country.id, true)
			country.assembly.held.granary = true
		"subsidy":
			Commands.set_food_subsidy(state, country.id, issue.level)
			country.assembly.held.subsidy = true
		"privilege":
			EstateDeals.grant_privilege(state, country, issue.estate, issue.privilege)
		"end_privilege":
			EstateDeals.end_privilege(state, country, issue.estate, issue.privilege)
		"primary":
			StandingMechanic.make_primary(state, country, issue.culture)
		"standing":
			StandingMechanic.set_exception(state, country, issue.culture, issue.standing)
		"client":
			var problem := ClientMechanic.problem(state, country.id, issue.plan)
			if problem == "":
				ClientMechanic.found(state, country.id, issue.plan)
			else:
				state.log_event(country.id, "The %s has agreed to a new client, but it cannot be made now. %s" % [country.assembly_name, problem], "diplomacy")


static func plan_next(state: GameState, country: Country) -> void:
	## Sets the next meeting by the law on meetings.
	var years := int(state.laws.meetings[country.meeting_law].years)
	var now := PoliticsMechanic.months(state)
	country.assembly.next = -1 if years == 0 else maxi(now + 1, maxi(country.assembly.met, 0) + years * 12)
	if years > 0 and country.assembly.met < 0:
		country.assembly.next = now + mini(years * 12, int(state.assembly_rules.rules.first_in_months))
	country.assembly.planned = false


# --- Taxes ---

static func at_war(state: GameState, country: Country) -> bool:
	return not WarMechanic.wars_of(state, country.id).is_empty()


static func problem_with_rise(state: GameState, country: Country) -> String:
	## Why a tax cannot rise at once, or "".
	if not exists(country) or country.assembly.is_empty():
		return ""
	if country.assembly.no_rises:
		return "No tax can rise until the %s has met again." % country.assembly_name
	return "" if at_war(state, country) else "A higher tax needs the vote of the %s. Outside a war you can only bring it there." % country.assembly_name


static func _end_war_taxes(state: GameState, country: Country) -> void:
	if country.assembly.war_taxes.is_empty() or at_war(state, country):
		return
	for id: String in country.assembly.war_taxes:
		country.taxes[id] = minf(country.tax_on(id), country.assembly.war_taxes[id])
	country.assembly.war_taxes = {}
	state.log_event(country.id, "The war is over, and taxes are back to what they were before it.", "assembly_news")


# --- Dissolving ---

static func if_dissolved(state: GameState, country: Country) -> Dictionary:
	## {satisfaction: {id: [now, after]}, backers: [ids], militancy, chance: of a rebellion within a year, issue}
	var rules: Dictionary = state.assembly_rules.rules
	var costs: Dictionary = rules.dissolve
	var now := PoliticsMechanic.months(state)
	var times := 2.0 if country.assembly.dissolved.any(func(month: int) -> bool: return now - month < costs.twice_within_years * 12) else 1.0
	var backers := {}
	var issue := {}
	var most := 0.0
	for raised: Dictionary in country.assembly.issues:
		var count := tally(state, country, raised)
		if count.yes > most:
			most = count.yes
			issue = raised
		for id: String in count.estates:
			if count.estates[id].opinion >= rules.backs_from:
				backers[id] = true
	var result := {"satisfaction": {}, "backers": backers.keys(), "militancy": costs.militancy * times, "chance": 0.0, "issue": issue}
	var power := 0.0
	var angry := 0.0
	var people := 0.0
	for id: String in country.estates:
		var estate: Dictionary = country.estates[id]
		var after := clampf(estate.satisfaction + (costs.backers if backers.has(id) else costs.others) * times, 0.0, 100.0)
		result.satisfaction[id] = [estate.satisfaction, after]
		if backers.has(id):
			power += estate.power
			angry += estate.power * (100.0 - after) / 100.0
			people += estate.people
	var soldiers := 0.0
	for unit in state.units_of(country.id):
		soldiers += unit.pop.size
	result.chance = angry * (0.5 if soldiers > people * costs.raise_share else 1.0)
	return result


static func dissolve(state: GameState, country: Country) -> void:
	var costs: Dictionary = state.assembly_rules.rules.dissolve
	var effects := if_dissolved(state, country)
	var assembly := country.assembly
	var now := PoliticsMechanic.months(state)
	for id: String in effects.satisfaction:
		var lost: float = effects.satisfaction[id][1] - effects.satisfaction[id][0]
		country.estates[id].satisfaction = effects.satisfaction[id][1]
		EstateMechanic.remember(state, country.estates[id], "You dissolved the %s" % country.assembly_name, lost * 0.3)
		country.estates[id].satisfaction = effects.satisfaction[id][1]
	for province in country.provinces:
		for pop in province.pops:
			if not SlaveryMechanic.is_owned(state, pop):
				UnrestMechanic.stir(pop, effects.militancy)
	for issue in issues_of(country):
		assembly.rests[topic(issue)] = now
	if not effects.issue.is_empty() and effects.chance > 0.0:
		assembly.rebels = {"until": now + int(costs.rebels_months), "chance": effects.chance, "issue": effects.issue, "backers": effects.backers}
	assembly.dissolved.append(now)
	RevoltMechanic.spark(state, country, "rights")
	assembly.no_rises = true
	assembly.opened = false
	assembly.issues = []
	var brought: Dictionary = assembly.yours
	assembly.yours = {}
	EventMechanic.lost_vote(state, country, brought)
	plan_next(state, country)
	state.log_event(country.id, "The %s has been dissolved." % country.assembly_name, "assembly_news")
	state.log_abroad(country.id, "The ruler has dissolved the %s." % country.assembly_name)


static func _remember_dissolving(state: GameState, country: Country) -> void:
	var costs: Dictionary = state.assembly_rules.rules.dissolve
	var assembly := country.assembly
	var now := PoliticsMechanic.months(state)
	if assembly.no_rises and now > assembly.dissolved[-1] + costs.patience_months:
		for province in country.provinces:
			for pop in province.pops:
				if not SlaveryMechanic.is_owned(state, pop):
					UnrestMechanic.stir(pop, costs.angry_yearly / 12.0)
	if assembly.rebels.is_empty():
		return
	if now > assembly.rebels.until:
		assembly.rebels = {}
	elif state.rng.randf() < 1.0 - pow(1.0 - minf(assembly.rebels.chance, 0.99), 1.0 / costs.rebels_months):
		_rebel(state, country)


static func _rebel(state: GameState, country: Country) -> void:
	## The backers rise where most of them live, and want what the assembly was about to give them.
	var rebels: Dictionary = country.assembly.rebels
	country.assembly.rebels = {}
	var best: Province = null
	var most := 0.0
	for province in country.provinces:
		var here := 0.0
		for id: String in rebels.backers:
			here += province.people_in(id)
		if here > most and not state.revolts.has(province.id):
			most = here
			best = province
	if best != null:
		RevoltMechanic.gather(state, best, "estate", rebels.issue, rebels.backers)


static func _named(state: GameState, id: String) -> String:
	var name := EstateMechanic.name_of(state, id)
	return name.left(1).to_upper() + name.substr(1)


# --- Deals ---

static func deal_price(state: GameState, country: Country, id: String) -> float:
	## Coins that win an estate over on one issue.
	return maxf(50.0, country.estates[id].taxable * state.assembly_rules.rules.coins_of_income)


static func deal_promise(state: GameState, country: Country, id: String, issue: Dictionary) -> Dictionary:
	## What a promise to an estate would be about, or empty.
	if not country.estates[id].promise.is_empty() or country.estates[id].furious_until > PoliticsMechanic.months(state):
		return {}
	for demand in EstateDeals.demands(state, country, id):
		if PoliticsMechanic.demand_key(demand) != PoliticsMechanic.demand_key(issue):
			return demand
	return {}


# --- Computer-run countries ---

static func rule(state: GameState, country: Country, ruler: Dictionary) -> void:
	## One month before a vote, a computer ruler takes sides, buys what is within reach, and uses the veto or worse.
	if not is_sitting(country) or PoliticsMechanic.months(state) != country.assembly.until - 1:
		return
	for i in issues_of(country).size():
		var issue := issues_of(country)[i]
		var poor: bool = RulerMechanic.months_saved(country) < ruler.saves
		if issue.by != "":
			if (issue.asks == "taxes" and poor) or (issue.asks == "end_privilege" and state.rng.randf() > ruler.listens):
				issue.side = -1
			elif state.rng.randf() < ruler.listens:
				issue.side = 1
		var count := tally(state, country, issue)
		if issue.side != 0 and passes(count) != (issue.side > 0) and absf(count.yes - 0.5) < 0.08:
			for id: String in count.estates:
				if country.treasury > deal_price(state, country, id) * 4.0:
					Commands.make_deal(state, country.id, i, id, "coins")
			count = tally(state, country, issue)
		if issue.side < 0 and passes(count) and state.rng.randf() > ruler.listens:
			if country.veto:
				issue.veto = true
			elif state.rng.randf() < 0.1:
				dissolve(state, country)
				return
