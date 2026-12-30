class_name Commands
extends RefCounted
## Every order a country can give. The interface uses these, and a computer player would too.
## Each returns "" when it worked, or the reason it did not.


static func set_tax(state: GameState, country: String, estate: String, rate: float) -> String:
	## Sets the share of its income that one estate pays, in whole points. Where there is an assembly,
	## a ruler alone can only cut taxes, or raise them until the end of a war.
	var rules: Dictionary = state.estate_rules.rules
	if not state.estate_rules.estates.has(estate):
		return "There is no estate called %s." % estate
	if rate < rules.tax_least - 0.001 or rate > rules.tax_most + 0.001:
		return "A tax can be from %d%% to %d%%." % [roundi(rules.tax_least * 100.0), roundi(rules.tax_most * 100.0)]
	if rate > 0.0 and OwnersMechanic.has(state, state.countries[country], estate, "no_tax"):
		return "The %s have a privilege: they pay no tax. Take that back first." % EstateMechanic.name_of(state, estate)
	var payer: Country = state.countries[country]
	if rate > payer.tax_on(estate) + 0.001 and AssemblyMechanic.exists(payer):
		var problem := AssemblyMechanic.problem_with_rise(state, payer)
		if problem != "":
			return problem
		if not payer.assembly.is_empty() and not payer.assembly.war_taxes.has(estate):
			payer.assembly.war_taxes[estate] = payer.tax_on(estate)
	if rate > payer.tax_on(estate) + 0.001:
		RevoltMechanic.spark(state, payer, "hunger")
	payer.taxes[estate] = snappedf(rate, 0.01)
	return ""


static func change_law(state: GameState, country: String, kind: String, law: String, compensate := false) -> String:
	## How a ruler without an assembly changes a law of the menu in laws.json. People react.
	## The set_ orders below change a law without any reaction.
	if not state.laws.menu.has(kind) or not state.laws[kind].has(law):
		return "There is no such law."
	var ruler: Country = state.countries[country]
	if PoliticsMechanic.current(state, ruler, kind) == law:
		return "That is the law already."
	var custom := PoliticsMechanic.problem_with_law(state, ruler, kind, law)
	if custom != "":
		return custom
	if PoliticsMechanic.is_by_order(state, kind):   ## The government sets it alone, whenever it likes.
		return decree_law(state, country, kind, law)
	if AssemblyMechanic.exists(ruler):
		return "Only the %s can change this. Bring it there." % ruler.assembly_name
	var refusal := EstateDeals.refusal(state, ruler, kind)
	if refusal != "":
		return refusal
	var paid_to_owners := SlaveryMechanic.compensation(state, country) if compensate else 0.0
	if ruler.treasury < paid_to_owners:
		return "You need %d coins." % ceili(paid_to_owners)
	return decree_law(state, country, kind, law, compensate)


static func call_company(state: GameState, country: String, at: int, province: String) -> String:
	## Pays the passage of a company that waits in the homeland. at: its place on the docks. province: where they will live.
	var problem := DocksMechanic.problem(state, state.countries[country], at, state.provinces.get(province))
	if problem == "":
		DocksMechanic.call_company(state, state.countries[country], at, state.provinces[province])
	return problem


static func embrace(state: GameState, country: String, institution: String) -> String:
	## Pays for an institution that enough people live with already.
	if not state.institution_rules.institutions.has(institution):
		return "There is no such institution."
	var problem := InstitutionMechanic.problem_with_embracing(state, state.countries[country], institution)
	if problem == "":
		InstitutionMechanic.embrace(state, state.countries[country], institution)
	return problem


static func set_scholars(state: GameState, country: String, work: String) -> String:
	## Whether the learned people the state pays teach or do research.
	if not state.research_rules.work.has(work):
		return "There is no such work."
	state.countries[country].scholars = work
	return ""


static func queue_tech(state: GameState, country: String, tech: String, first := false) -> String:
	## Puts a tech at the end of the line, or at the front of it.
	var learner: Country = state.countries[country]
	if not state.research_rules.techs.has(tech):
		return "There is no such tech."
	var problem := ResearchMechanic.problem(state, learner, tech, learner.queue)
	if problem != "":
		return problem
	if first:
		problem = ResearchMechanic.problem(state, learner, tech)
		if problem != "":
			return problem
		learner.queue.erase(tech)
	elif learner.queue.has(tech):
		return "It is in the queue already."
	if learner.queue.size() >= int(state.research_rules.costs.queue):
		return "%d techs can wait in the queue. Take one out first." % int(state.research_rules.costs.queue)
	if first:
		learner.queue.push_front(tech)
	else:
		learner.queue.append(tech)
	return ""


static func queue_path(state: GameState, country: String, tech: String, first := false) -> String:
	## Puts a tech in the line together with every tech before it, or moves them all to the front.
	## Techs that wait for an institution stay out.
	var learner: Country = state.countries[country]
	if not state.research_rules.techs.has(tech):
		return "There is no such tech."
	if learner.techs.has(tech):
		return "You know this already."
	var way := ResearchMechanic.reachable(state, learner, ResearchMechanic.path(state, learner, tech))
	if way.is_empty():
		return ResearchMechanic.problem(state, learner, tech)
	var line: Array[String] = []
	line.assign(way if first else learner.queue)
	for other in learner.queue if first else way:
		if not line.has(other):
			line.append(other)
	if line == learner.queue:
		return "It is in the queue already."
	var most := int(state.research_rules.costs.queue)
	if line.size() > most:
		return "%d techs can wait in the queue, and this makes %d. Take some out first." % [most, line.size()]
	learner.queue = line
	return ""


static func unqueue_tech(state: GameState, country: String, tech: String) -> String:
	## What was learned of it is kept. Techs that wait for it leave the queue too.
	var learner: Country = state.countries[country]
	learner.queue.erase(tech)
	ResearchMechanic.tidy_queue(state, learner)
	return ""


static func hire_masters(state: GameState, country: String, tech: String) -> String:
	## Foreigners who know a tech come and teach it.
	if not state.research_rules.techs.has(tech):
		return "There is no such tech."
	var problem := ResearchMechanic.problem_with_masters(state, state.countries[country], tech)
	if problem == "":
		ResearchMechanic.hire(state, state.countries[country], tech)
	return problem


# --- The assembly ---

static func problem_with_bringing(state: GameState, country: String) -> String:
	## Why the ruler cannot bring a new issue to the assembly now, or "".
	var ruler: Country = state.countries[country]
	if not AssemblyMechanic.exists(ruler) or ruler.assembly.is_empty():
		return "There is no assembly to bring it to."
	if ruler.assembly.opened and PoliticsMechanic.months(state) >= ruler.assembly.until - 1:
		return "It is too late for this meeting. Bring it when the vote is over."
	if not ruler.assembly.yours.is_empty():
		return "You already bring an issue to the next meeting: %s." % AssemblyMechanic.title(state, ruler.assembly.yours)
	return ""


static func bring_issue(state: GameState, country: String, issue: Dictionary) -> String:
	## The one issue a ruler may bring to the next meeting: a law {asks: law, kind, law}, a trade policy
	## {asks: trade, tariff, rules} or higher taxes
	## {asks: rise, rates: {estate: rate}}. Tax rises are gathered into one issue.
	var ruler: Country = state.countries[country]
	if not AssemblyMechanic.exists(ruler) or ruler.assembly.is_empty():
		return "There is no assembly to bring it to."
	if ruler.assembly.opened and PoliticsMechanic.months(state) >= ruler.assembly.until - 1:
		return "It is too late for this meeting. Bring it when the vote is over."
	var before: Dictionary = ruler.assembly.yours
	if not before.is_empty() and not before.deals.is_empty():
		return "You have already made deals for the issue you brought."
	if issue.asks == "law":
		if PoliticsMechanic.is_by_order(state, issue.kind):
			return "This needs no vote. Change it in the Laws tab."
		if PoliticsMechanic.current(state, ruler, issue.kind) == issue.law:
			return "That is the law already."
		var custom := PoliticsMechanic.problem_with_law(state, ruler, issue.kind, issue.law)
		if custom != "":
			return custom
		issue.from = PoliticsMechanic.current(state, ruler, issue.kind)
	elif issue.asks == "rise":
		if before.get("asks", "") == "rise":
			issue.rates.merge(before.rates)
		for estate: String in issue.rates.keys():
			if issue.rates[estate] <= ruler.tax_on(estate) + 0.001:
				issue.rates.erase(estate)
			elif issue.rates[estate] > state.estate_rules.rules.tax_most + 0.001 or OwnersMechanic.has(state, ruler, estate, "no_tax"):
				return "Their tax cannot rise to that."
		if issue.rates.is_empty():
			return "That is not a rise."
	elif issue.asks == "trade":
		if TradePolicyMechanic.same(issue, TradePolicyMechanic.policy_of(ruler)):
			return "That is the trade policy already."
		var wrong := TradePolicyMechanic.problem_with(state, ruler, issue)
		if wrong != "":
			return wrong
		if ruler.assembly.issues.any(func(raised: Dictionary) -> bool: return raised.asks == "trade" and not raised.deals.is_empty()):
			return "You have already made deals about the trade policy that an estate raised."
		ruler.assembly.issues = ruler.assembly.issues.filter(func(raised: Dictionary) -> bool: return raised.asks != "trade")   ## There is one vote on trade, about yours.
	elif not issue.asks in ["primary", "standing", "client"]:   ## Checked by change_standing, create_client, events and decisions.
		return "You cannot bring that."
	for raised: Dictionary in ruler.assembly.issues:
		if PoliticsMechanic.demand_key(raised) == PoliticsMechanic.demand_key(issue):
			return "The %s already raise this." % EstateMechanic.name_of(state, raised.by)
	ruler.assembly.yours = AssemblyMechanic.with_votes(issue, 1)
	EventMechanic.lost_vote(state, ruler, before)   ## What it replaces will not be voted on.
	return ""


static func withdraw_issue(state: GameState, country: String) -> String:
	var ruler: Country = state.countries[country]
	if ruler.assembly.get("yours", {}).is_empty():
		return "You have brought nothing."
	if not ruler.assembly.yours.deals.is_empty():
		return "You have already made deals for it."
	var brought: Dictionary = ruler.assembly.yours
	ruler.assembly.yours = {}
	EventMechanic.lost_vote(state, ruler, brought)
	return ""


static func take_side(state: GameState, country: String, index: int, side: int, veto := false) -> String:
	## Supports (1), opposes (-1) or leaves (0) an issue, by its place in AssemblyMechanic.issues_of.
	## With veto, the ruler stops it if it passes.
	var ruler: Country = state.countries[country]
	var issues := AssemblyMechanic.issues_of(ruler)
	if index >= issues.size() or issues[index].by == "":
		return "You cannot take a side in that."
	if side != issues[index].side and not issues[index].deals.is_empty():
		return "You have already made deals about it."
	if veto and not ruler.veto:
		return "Here the ruler has no veto."
	issues[index].side = side
	issues[index].veto = veto
	return ""


static func make_deal(state: GameState, country: String, index: int, estate_id: String, kind: String, privilege := "") -> String:
	## Wins an estate over for one vote. kind: coins, promise or privilege. One deal for each estate and issue.
	var ruler: Country = state.countries[country]
	var issues := AssemblyMechanic.issues_of(ruler)
	if index >= issues.size() or issues[index].side == 0:
		return "Take a side first."
	var issue := issues[index]
	if issue.deals.has(estate_id) or not AssemblyMechanic.seats(state, ruler).has(estate_id):
		return "There is no deal to make with them."
	var estate: Dictionary = ruler.estates[estate_id]
	match kind:
		"coins":
			var price := AssemblyMechanic.deal_price(state, ruler, estate_id)
			if ruler.treasury < price:
				return "You need %d coins." % ceili(price)
			ruler.note_money("Deals before a vote", -price)
			estate.purse += price
		"promise":
			var demand := AssemblyMechanic.deal_promise(state, ruler, estate_id, issue)
			if demand.is_empty():
				return "There is nothing you could promise them."
			demand.until = PoliticsMechanic.months(state) + int(state.estate_rules.rules.promise_years) * 12
			estate.promise = demand
		"privilege":
			var problem := give_privilege(state, country, estate_id, privilege)
			if problem != "":
				return problem
		_:
			return "There is no such deal."
	issue.deals[estate_id] = true
	return ""


static func call_assembly(state: GameState, country: String) -> String:
	## Calls a meeting before its time.
	var ruler: Country = state.countries[country]
	if not AssemblyMechanic.exists(ruler) or ruler.assembly.is_empty():
		return "There is no assembly to call."
	var month := PoliticsMechanic.months(state) + int(state.assembly_rules.rules.call_months)
	if ruler.assembly.opened or (ruler.assembly.next >= 0 and ruler.assembly.next <= month):
		return "It meets soon already."
	ruler.assembly.next = month
	ruler.assembly.planned = false
	return ""


static func dissolve_assembly(state: GameState, country: String) -> String:
	## Sends a sitting assembly home before it votes. It costs a great deal of trust.
	var ruler: Country = state.countries[country]
	if not AssemblyMechanic.is_sitting(ruler):
		return "It is not sitting."
	AssemblyMechanic.dissolve(state, ruler)
	return ""


static func set_meeting_law(state: GameState, country: String, law: String) -> String:
	if not state.laws.meetings.has(law):
		return "There is no such law."
	var ruler: Country = state.countries[country]
	ruler.meeting_law = law
	if not ruler.assembly.is_empty() and not ruler.assembly.opened:
		AssemblyMechanic.plan_next(state, ruler)
	return ""


static func decree_law(state: GameState, country: String, kind: String, law: String, compensate := false) -> String:
	## Changes a law at once, as after a vote or when rebels force it. People and estates react.
	var custom := PoliticsMechanic.problem_with_law(state, state.countries[country], kind, law)
	if custom != "":
		return custom
	var facts := PoliticsMechanic.context(state, country)
	var opinions := AssemblyMechanic.opinions(state, state.countries[country], {"asks": "law", "kind": kind, "law": law, "compensate": compensate})
	var before := PoliticsMechanic.feelings(state, facts, kind, law)
	if compensate:
		SlaveryMechanic.compensate(state, country)
	elif kind == "slave_owners" and law == "state":
		StateSlaveryMechanic.note_seizure(state, state.countries[country])
	var orders: GDScript = load("res://simulation/commands.gd")
	var problem: String = orders.call("set_" + state.laws.menu[kind].field, state, country, law)
	if problem == "":
		PoliticsMechanic.react(state, facts, before, compensate)
		for id: String in opinions:
			EstateMechanic.shock(state, state.countries[country].estates[id], opinions[id] / 100.0 * state.assembly_rules.rules.law_shock)
	return problem


static func answer_petition(state: GameState, country: String, yes: bool) -> String:
	## Granting a petition calms its backers. Refusing it, or never answering, angers them and spreads the cause.
	var petition: Dictionary = state.countries[country].petition
	if petition.is_empty():
		return "There is no petition to answer."
	var rules: Dictionary = state.rules.petitions
	var backers := PoliticsMechanic.backers(state, PoliticsMechanic.context(state, country), petition)
	if yes:
		var problem := PoliticsMechanic.grant(state, state.countries[country], petition)
		if problem != "" and problem != "That is the law already.":
			return problem
	for pop in backers:
		if yes:
			UnrestMechanic.stir(pop, -rules.granted_calms)
		else:
			UnrestMechanic.stir(pop, rules.refused_angers, rules.refused_wakes)
	if not yes:
		state.countries[country].refused[PoliticsMechanic.demand_key(petition)] = PoliticsMechanic.months(state)
	if state.countries[country].estates.has(petition.get("sender", "")):
		var estate: Dictionary = state.countries[country].estates[petition.sender]
		var rules_of_estates: Dictionary = state.estate_rules.rules
		EstateMechanic.shock(state, estate, rules_of_estates["granted" if yes else "refused"])
		if petition.get("ultimatum", false) and not yes:
			EstateMechanic.shock(state, estate, rules_of_estates.ultimatum_refused)
			EstateMechanic.remember(state, estate, "You refused their ultimatum", rules_of_estates.memories.ultimatum_refused)
			EstateDeals.enrage(state, estate, int(rules_of_estates.furious_months))
			state.log_event(country, "The %s carry out their threat. %s" % [EstateMechanic.name_of(state, petition.sender), EstateDeals.threat_text(state, petition.sender)], "ultimatum")
	state.countries[country].petition = {}
	state.log_event(country, "The petition was %s." % ("granted" if yes else "refused"))
	return ""


static func answer_event(state: GameState, country: String, choice: String) -> String:
	## Answers the choice that waits in Country.event.
	var problem := EventMechanic.problem_with(state, state.countries[country], choice)
	if problem == "":
		EventMechanic.answer(state, state.countries[country], choice)
	return problem


static func take_decision(state: GameState, country: String, id: String, subject: String) -> String:
	## Takes a decision of data/decisions.json about one people or old custom.
	var owner: Country = state.countries[country]
	for scope in DecisionMechanic.listed(state, owner):
		if scope.id == id and DecisionMechanic.subject(scope) == subject:
			var problem := DecisionMechanic.problem_with(state, owner, scope)
			if problem == "":
				DecisionMechanic.take(state, owner, scope)
			return problem
	return "That is not open to you now."


# --- Peoples ---

static func change_standing(state: GameState, country: String, culture: String, standing: String) -> String:
	## Names one people in the law, above or below what the law of peoples gives it. An assembly has to vote on it.
	var owner: Country = state.countries[country]
	if not state.standing.standings.has(standing) or standing == "primary" or culture == owner.first_people:
		return "The primary people only changes through an event or a decision."
	if StandingMechanic.of(state, country, culture) == standing:
		return "That is their standing already."
	var about: Dictionary = StandingMechanic.shares(state, owner).get(culture, {})
	if about.is_empty() or not StandingMechanic.can_be_named(state, about, culture):
		return "They are too few to be named. A people needs %s." % StandingMechanic.size_needed(state)
	if AssemblyMechanic.exists(owner):
		var problem := problem_with_bringing(state, country)
		return problem if problem != "" else bring_issue(state, country, {"asks": "standing", "culture": culture, "standing": standing})
	StandingMechanic.set_exception(state, owner, culture, standing)
	return ""


static func grant_charter(state: GameState, country: String, culture: String, province: String, rights: Array, duty: String) -> String:
	var owner: Country = state.countries[country]
	var charter := CharterMechanic.draft(state, owner, culture, province, rights, duty)
	var problem := CharterMechanic.problem_with(state, owner, culture, charter)
	if problem == "":
		CharterMechanic.grant(state, owner, culture, charter)
	return problem


static func break_charter(state: GameState, country: String, culture: String) -> String:
	if not state.countries[country].charters.has(culture):
		return "They have no charter."
	CharterMechanic.break_it(state, state.countries[country], culture)
	return ""


static func send_people(state: GameState, country: String, culture: String, province: String, people: float, forced := false) -> String:
	## Sends farmers and labourers of one people to a province, by invitation or by force.
	var owner: Country = state.countries[country]
	var problem := ResettleMechanic.problem_with(state, owner, culture, province, people, forced)
	if problem == "":
		ResettleMechanic.begin(state, owner, culture, province, people, forced)
	return problem


static func stop_sending(state: GameState, country: String, culture: String) -> String:
	if not state.countries[country].resettling.erase(culture):
		return "They are not being sent anywhere."
	return ""


static func set_peoples_law(state: GameState, country: String, law: String) -> String:
	if not state.laws.peoples.has(law):
		return "There is no law of peoples called %s." % law
	StandingMechanic.set_law(state, state.countries[country], law)
	return ""


static func give_privilege(state: GameState, country: String, estate_id: String, privilege: String) -> String:
	## Pleases the estate for years and adds to its power for as long as it stands, at the price given in estates.json.
	var estate: Dictionary = state.countries[country].estates.get(estate_id, {})
	if estate.is_empty() or estate.privileges.has(privilege) or not state.estate_rules.estates[estate_id].privileges.has(privilege):
		return "They cannot be given that."
	if state.estate_rules.estates[estate_id].privileges[privilege].has("law"):
		return "This privilege comes with a land law. Change the law instead."
	EstateDeals.grant_privilege(state, state.countries[country], estate_id, privilege)
	return ""


static func take_privilege(state: GameState, country: String, estate_id: String, privilege: String) -> String:
	## An estate with more power than everyone else together can refuse.
	var estate: Dictionary = state.countries[country].estates.get(estate_id, {})
	if estate.is_empty() or not estate.privileges.has(privilege):
		return "They have no such privilege."
	var rules: Dictionary = state.estate_rules.rules
	if estate.power > rules.can_refuse_above:
		return "The %s hold %d%% of all power and refuse. You need them below %d%%." % [EstateMechanic.name_of(state, estate_id), roundi(estate.power * 100.0), roundi(rules.can_refuse_above * 100.0)]
	if state.estate_rules.estates[estate_id].privileges[privilege].has("law"):
		return "This privilege comes with the land law. Change the law instead."
	EstateDeals.end_privilege(state, state.countries[country], estate_id, privilege)
	return ""


static func strike_bargain(state: GameState, country: String, estate_id: String) -> String:
	## The estate pays now, and the ruler promises what it wants most within a few years.
	var ruler: Country = state.countries[country]
	var estate: Dictionary = ruler.estates.get(estate_id, {})
	if estate.is_empty() or not estate.promise.is_empty():
		return "They are still waiting for the last promise."
	if estate.furious_until > PoliticsMechanic.months(state):
		return "They no longer trust your word."
	var wanted := EstateDeals.demands(state, ruler, estate_id)
	if wanted.is_empty():
		return "They want nothing that you could promise."
	var demand := wanted[0]
	var coins := EstateDeals.bargain_worth(state, estate)
	estate.purse -= coins
	ruler.note_money("Bargains", coins)
	demand.until = PoliticsMechanic.months(state) + int(state.estate_rules.rules.promise_years) * 12
	demand.coins = coins
	estate.promise = demand
	state.log_event(country, "A bargain with the %s: %d coins now, for %s by %d." % [EstateMechanic.name_of(state, estate_id), roundi(coins),
		EstateDeals.demand_text(state, demand), state.calendar.year + int(state.estate_rules.rules.promise_years)], "estates")
	return ""


static func borrow(state: GameState, country: String, coins: float) -> String:
	var ruler: Country = state.countries[country]
	var problem := DebtMechanic.problem(state, ruler)
	if problem != "":
		return problem
	if DebtMechanic.available(state, ruler) < 1.0:
		return "Nobody will lend you more now."
	DebtMechanic.borrow(state, ruler, coins)
	return ""


static func pay_back(state: GameState, country: String, coins: float) -> String:
	var ruler: Country = state.countries[country]
	if ruler.debts.is_empty():
		return "You owe nothing."
	if ruler.treasury < 1.0:
		return "The treasury is empty."
	DebtMechanic.repay(state, ruler, coins)
	return ""


static func cover_shortfalls(state: GameState, country: String, on: bool) -> String:
	state.countries[country].credit.cover = on
	return ""


static func set_bank_policy(state: GameState, country: String, policy: String) -> String:
	if not state.banks.has(country):
		return "You have no bank."
	state.banks[country].policy = policy
	return ""


static func offer_terms(state: GameState, country: String, province: String) -> String:
	## Ends a rising by giving the rebels what they ask for.
	if not state.revolts.has(province) or state.provinces[province].owner != country:
		return "There is no rising to settle there."
	var cost := RevoltMechanic.terms_cost(state, state.provinces[province])
	if state.countries[country].treasury < cost:
		return "You need %d coins." % ceili(cost)
	if cost > 0.0:
		state.countries[country].note_money("Paid to rebels", -cost)
	var name: String = state.provinces[province].name
	if state.revolts[province].demand.asks == "freedom":
		RevoltMechanic.settle(state, state.provinces[province])
		state.log_event(country, "The rising in %s has ended in terms." % name)
		return ""
	var party := RebellionMechanic.party_of(state, state.provinces[province])
	var prize := RebellionMechanic.prize_text(state, state.countries[country], party, party.scale, false)
	RevoltMechanic.settle(state, state.provinces[province])
	state.log_event(country, "The revolt in %s has ended in terms: %s." % [name, prize])
	return ""


static func end_liberties(state: GameState, country: String, province: String) -> String:
	## Takes back what rebels won for one province.
	var place: Province = state.provinces[province]
	if place.owner != country or place.liberties.is_empty():
		return "%s has no local liberties to end." % place.name
	RebellionMechanic.end_liberties(state, state.countries[country], place)
	state.log_event(country, "The state has ended the local liberties of %s." % place.name, "routine", province)
	return ""


static func set_marriage_law(state: GameState, country: String, law: String) -> String:
	if not state.laws.marriage.has(law):
		return "There is no marriage law called %s." % law
	state.countries[country].marriage_law = law
	return ""


static func set_land_law(state: GameState, country: String, law: String) -> String:
	## Every setting but "none" is a privilege of the estate it favours, which comes and goes with it.
	if not state.laws.land.has(law):
		return "There is no land law called %s." % law
	state.countries[country].land_law = law
	EstateDeals.follow_land_law(state, state.countries[country])
	return ""


static func set_border_law(state: GameState, country: String, law: String) -> String:
	## Whether people may settle land without a state. Trust beyond the border follows slowly.
	if not state.laws.border.has(law):
		return "There is no border law called %s." % law
	state.countries[country].border_law = law
	return ""


static func set_caste_law(state: GameState, country: String, law: String) -> String:
	if not state.laws.castes.has(law):
		return "There is no caste law called %s." % law
	state.countries[country].caste_law = law
	return ""


static func set_slavery_law(state: GameState, country: String, law: String) -> String:
	## Ending slavery frees everyone at once. Allowing it again enslaves nobody.
	if not state.laws.slavery.has(law):
		return "There is no slavery law called %s." % law
	state.countries[country].slavery_law = law
	if not SlaveryMechanic.is_allowed(state, country):
		SlaveryMechanic.free_everyone(state, country)
	return ""


static func set_slave_owners_law(state: GameState, country: String, law: String) -> String:
	## Says who may hold people as property, and moves them to an owner the law allows.
	if not state.laws.slave_owners.has(law):
		return "There is no such law."
	var ruler: Country = state.countries[country]
	ruler.slave_owners_law = law
	if not SlaveryMechanic.may_own(state, ruler, "gentry"):
		StateSlaveryMechanic.take_all(state, ruler)
	elif not SlaveryMechanic.may_own(state, ruler, "state"):
		StateSlaveryMechanic.sell_all(state, ruler)
	return ""


static func set_wardship_law(state: GameState, country: String, law: String) -> String:
	## Ending it releases every ward people. Allowing it again binds nobody until a people is named.
	var problem := _set_plain_law(state, country, "wardship", law)
	var ruler: Country = state.countries[country]
	if problem == "" and WardshipMechanic.law_of(state, ruler).serves == "nobody":
		for culture: String in ruler.wards.keys():
			WardshipMechanic.release(state, ruler, culture, true)
	return problem


static func set_wards(state: GameState, country: String, culture: String, bound: bool) -> String:
	## Makes one people wards, or releases it. The law was voted on, so naming a people is an order.
	var ruler: Country = state.countries[country]
	if bound:
		var problem := WardshipMechanic.problem_with(state, ruler, culture)
		if problem == "":
			WardshipMechanic.bind(state, ruler, culture)
		return problem
	if not ruler.wards.has(culture):
		return "They are not wards."
	WardshipMechanic.release(state, ruler, culture)
	return ""


static func set_slaves_wanted(state: GameState, country: String, people: int) -> String:
	## The state buys people until it holds this many. It never sells to get down to it.
	var ruler: Country = state.countries[country]
	if not SlaveryMechanic.may_own(state, ruler, "state"):
		return "The law does not let the state hold people."
	ruler.slaves_wanted = maxi(0, people)
	return ""


static func forbid_slavery_in(state: GameState, country: String, id: String, forbid: bool) -> String:
	## An order for one province, so no assembly votes on it. Nobody is freed: owners sell to other provinces.
	var province: Province = state.provinces[id]
	if province.owner != country:
		return "You can only do this in your own provinces."
	if not SlaveryMechanic.is_allowed(state, country):
		return "Slavery is already forbidden in the whole country."
	if province.no_slavery == forbid:
		return ""
	var ruler: Country = state.countries[country]
	if forbid and province.pops.any(func(pop: Pop) -> bool: return SlaveryMechanic.is_owned(state, pop)):
		if province.occupier != "" or state.revolts.has(id):
			return "%s must be at peace before its owners can sell." % province.name
		var by_gentry := province.pops.any(func(pop: Pop) -> bool: return pop.owner > 0)
		if by_gentry and SlaveTradeMechanic.buyer_elsewhere(ruler, province) == null:
			return "No gentry in your other provinces can take the enslaved people of %s." % province.name
		if province.pops.any(func(pop: Pop) -> bool: return pop.owner == SlaveryMechanic.STATE) and StateSlaveryMechanic.place_for(state, ruler, province) == null:
			return "No other province of yours can take the people the state holds in %s." % province.name
		var moved := StateSlaveryMechanic.move_out(state, ruler, province)
		if moved > 0.0:
			state.log_event(country, "Slavery is forbidden in %s. The state moved %d people to other provinces." % [province.name, roundi(moved)])
		if by_gentry:
			var people := SlaveTradeMechanic.sell_off(state, ruler, province)
			EstateMechanic.remember(state, ruler.estates.gentry, "Made to sell people in %s" % province.name, state.rules.slavery.ban_forced_sale)
			state.log_event(country, "Slavery is forbidden in %s. Its owners sold %d people to other provinces." % [province.name, roundi(people)])
	province.no_slavery = forbid
	return ""


static func set_faith_law(state: GameState, country: String, law: String) -> String:
	if not state.laws.faith.has(law):
		return "There is no faith law called %s." % law
	var ruler: Country = state.countries[country]
	if ruler.faith_law != law:
		ruler.faith_law = law
		RevoltMechanic.spark(state, ruler, "religious")
		RevoltMechanic.spark(state, ruler, "zealot")
		state.log_event(country, "The faith law is now: %s." % state.laws.faith[law].name, "faith")
	return ""


static func set_rank_law(state: GameState, country: String, law: String) -> String:
	return _set_plain_law(state, country, "rank", law)


static func set_press_law(state: GameState, country: String, law: String) -> String:
	return _set_plain_law(state, country, "press", law)


static func set_household_law(state: GameState, country: String, law: String) -> String:
	if state.laws.household.has(law) and state.countries[country].household_law != law:
		state.countries[country].household_since = PoliticsMechanic.months(state)
	return _set_plain_law(state, country, "household", law)


static func set_trade_law(state: GameState, country: String, law: String) -> String:
	return _set_plain_law(state, country, "trade", law)


static func _set_plain_law(state: GameState, country: String, kind: String, law: String) -> String:
	## For laws whose settings do everything through the keys that LawEffectMechanic reads.
	if not state.laws[kind].has(law):
		return "There is no such law."
	var ruler: Country = state.countries[country]
	var field: String = state.laws.menu[kind].field
	if ruler.get(field) != law:
		ruler.set(field, law)
		ruler.effects = EstateDeals.effects_of(state, ruler)
		state.log_event(country, "The %s law is now: %s." % [state.laws.menu[kind].name.to_lower(), state.laws[kind][law].name])
	return ""


static func set_mining_law(state: GameState, country: String, law: String) -> String:
	return _set_plain_law(state, country, "mining", law)


static func set_drink_law(state: GameState, country: String, law: String) -> String:
	return _set_plain_law(state, country, "drink", law)


static func set_works_law(state: GameState, country: String, law: String) -> String:
	return _set_plain_law(state, country, "works", law)


static func set_immigration_law(state: GameState, country: String, law: String) -> String:
	if not state.laws.immigration.has(law):
		return "There is no immigration law called %s." % law
	state.countries[country].immigration_law = law
	return ""


static func set_slave_trade_law(state: GameState, country: String, law: String) -> String:
	if not state.laws.slave_trade.has(law):
		return "There is no import law called %s." % law
	state.countries[country].slave_trade_law = law
	return ""


static func set_trade_policy(state: GameState, country: String, policy: Dictionary) -> String:
	## Orders a whole trade policy, {tariff, rules}. Where there is an assembly it votes on that: see bring_issue.
	var ruler: Country = state.countries[country]
	if AssemblyMechanic.exists(ruler):
		return "The %s votes on the trade policy." % ruler.assembly_name
	if TradePolicyMechanic.same(policy, TradePolicyMechanic.policy_of(ruler)):
		return "That is the trade policy already."
	var problem := TradePolicyMechanic.problem_with(state, ruler, policy)
	if problem != "":
		return problem
	var words := TradePolicyMechanic.differences(state, TradePolicyMechanic.policy_of(ruler), policy)
	TradePolicyMechanic.order(state, ruler, policy)
	state.log_event(country, "The trade policy has changed: %s." % Chronicle.join_words(words), "estates")
	return ""


static func set_embargo(state: GameState, country: String, other: String, on: bool) -> String:
	## Stops trade in both directions, whichever side ordered it.
	if other == country or not state.countries.has(other):
		return "Choose another nation."
	var embargoes: Dictionary = state.countries[country].embargoes
	if on == embargoes.has(other):
		return ""
	if on:
		embargoes[other] = true
		for pact in DiplomacyMechanic.pacts_between(state, country, other):
			if pact.kind == "trading_post":
				DiplomacyMechanic.end_pact(state, pact)
	else:
		embargoes.erase(other)
	state.log_event(other, "%s has %s its embargo against us." % [state.countries[country].name, "begun" if on else "lifted"])
	return ""


static func set_export_ban(state: GameState, country: String, good: String, on: bool) -> String:
	if not state.goods.has(good):
		return "There is no good called %s." % good
	if on:
		state.countries[country].export_bans[good] = true
	else:
		state.countries[country].export_bans.erase(good)
	return ""


static func rename_culture(state: GameState, culture: String, new_name: String) -> String:
	new_name = new_name.strip_edges()
	if new_name == "" or new_name.length() > 24:
		return "A name needs between 1 and 24 letters."
	for other: String in state.cultures:
		if other != culture and state.cultures[other].name == new_name:
			return "There is already a culture called %s." % new_name
	Chronicle.note(state, culture, "The %s became known as the %s." % [state.cultures[culture].name, new_name])
	state.cultures[culture].name = new_name
	return ""


static func set_granary(state: GameState, country: String, open: bool) -> String:
	if not open and state.countries[country].assembly.get("held", {}).has("granary"):
		return "The %s wants the granary open. It stays open until the next meeting." % state.countries[country].assembly_name
	state.countries[country].granary_open = open
	return ""


static func set_food_subsidy(state: GameState, country: String, level: String) -> String:
	## What the state pays towards the price of food. The levels are in food.json.
	var here: Country = state.countries[country]
	if not state.food_rules.subsidies.has(level):
		return "There is no food subsidy called %s." % level
	if level == "none" and here.assembly.get("held", {}).has("subsidy"):
		return "The %s wants a food subsidy. It stays until the next meeting." % here.assembly_name
	if level != here.food_subsidy:
		FoodMechanic.change_subsidy(state, here, level)
	return ""


static func set_spending(state: GameState, country: String, kind: String, amount: float) -> String:
	## Officials and soldiers as a share of the usual, learned people for each 1000 people. See SpendingMechanic.
	if not kind in SpendingMechanic.KINDS:
		return "There is no such spending."
	state.countries[country].spending[kind] = clampf(amount, SpendingMechanic.least(state, kind), SpendingMechanic.most(state, kind))
	return ""


static func set_war_pay(state: GameState, country: String, on: bool) -> String:
	## Whether soldiers get at least their usual pay in a war, whatever the slider says.
	state.countries[country].war_pay = on
	return ""


static func set_settlement(state: GameState, country: String, province: String) -> String:
	## An empty province stops the settlement policy.
	if province != "" and state.provinces[province].owner != country:
		return "You can only settle your own provinces."
	state.countries[country].settlement_province = province
	return ""


static func build(state: GameState, country: String, province: String, job: String, levels := 1) -> String:
	## levels: how many times 100 places. Only works can grow by more than one at once.
	var place: Province = state.provinces[province]
	if place.owner != country:
		return "You can only build in your own provinces."
	if RebellionMechanic.is_held(state, province):
		return "Rebels hold %s." % place.name
	if state.jobs[job].get("field", false):
		return "Fields are cleared, not built."
	if not can_build(state, place, job):
		var why := problem_with_site(state, state.countries[country], place, job)
		if why != "":
			return why
		if state.jobs[job].has("needs_way") and WaysMechanic.problem(state, place, job) != "":
			return WaysMechanic.problem(state, place, job)
		if MethodMechanic.problem_with_start(state, state.countries[country], place, WorkMechanic.site(state, job)) != "":
			return MethodMechanic.problem_with_start(state, state.countries[country], place, WorkMechanic.site(state, job))
		return "%s cannot be built in %s." % [state.jobs[job].name, place.name]
	job = WorkMechanic.site(state, job)
	levels = clampi(levels, 1, most_levels(state, place, job))
	var cost := BuildingMechanic.total(state, job, state.countries[country], place, levels)
	if state.countries[country].treasury < cost:
		return "You need %d coins." % cost
	state.countries[country].note_money("Building", -cost)
	BuildingMechanic.begin(state, state.countries[country], place, job, WorksOwnerMechanic.STATE, levels)
	return ""


static func build_farm(state: GameState, country: String, province: String, job: String, levels := 1) -> String:
	## Pays for new fields of one crop, on arable land that nobody uses yet. The state does not own them.
	var place: Province = state.provinces[province]
	var nation: Country = state.countries[country]
	if place.owner != country:
		return "You can only build in your own provinces."
	if RebellionMechanic.is_held(state, province):
		return "Rebels hold %s." % place.name
	job = WorkMechanic.site(state, job)
	var problem := FarmMechanic.problem(state, nation, place, job, levels)
	if problem != "":
		return problem
	var cost := FarmMechanic.price(state, place, job, levels)
	if nation.treasury < cost:
		return "You need %d coins." % ceili(cost)
	nation.note_money("Farms and plantations", -cost)
	FarmMechanic.begin(state, place, job, levels)
	return ""


static func build_state_farm(state: GameState, country: String, province: String, levels := 1) -> String:
	## The state clears land and runs the farm itself. A level is 100 places.
	var place: Province = state.provinces[province]
	var nation: Country = state.countries[country]
	if place.owner != country:
		return "You can only build in your own provinces."
	if RebellionMechanic.is_held(state, province):
		return "Rebels hold %s." % place.name
	levels = clampi(levels, 1, int(StateFarmMechanic.rules(state).most_levels))
	var problem := StateFarmMechanic.problem(state, nation, place, levels)
	if problem != "":
		return problem
	var cost := BuildingMechanic.cost(state, StateFarmMechanic.JOB, nation) * levels
	if nation.treasury < cost:
		return "You need %d coins." % ceili(cost)
	nation.note_money("Building", -cost)
	BuildingMechanic.begin(state, nation, place, StateFarmMechanic.JOB, WorksOwnerMechanic.STATE, levels)
	return ""


static func close_state_farm(state: GameState, country: String, province: String, levels := 1) -> String:
	## Its land becomes ordinary fields.
	var place: Province = state.provinces[province]
	if place.owner != country:
		return "You can only close your own farms."
	if not place.slots.has(StateFarmMechanic.JOB):
		return "The state has no farm in %s." % place.name
	StateFarmMechanic.close(state, place, levels)
	return ""


static func improve_works(state: GameState, country: String, province: String, job: String) -> String:
	## The state pays for the next working method of a whole trade in a province, and receives the owners' share.
	var nation: Country = state.countries[country]
	var place: Province = state.provinces[province]
	job = WorkMechanic.site(state, job)
	var problem := MethodMechanic.problem(state, nation, place, job)
	if problem != "":
		return problem
	var cost := MethodMechanic.price(state, nation, place, job, MethodMechanic.next(state, place, job))
	if nation.treasury < cost:
		return "You need %d coins." % cost
	nation.note_money("Building", -cost)
	MethodMechanic.begin(state, nation, place, job, "state")
	return ""


static func buy_out_works(state: GameState, country: String, province: String, site: String, payer: String) -> String:
	## The state pays an owner for its whole stake. The coins go to the purse of the estate, or of the merchants abroad.
	var nation: Country = state.countries[country]
	var place: Province = state.provinces[province]
	var problem := _problem_with_stake(state, country, place, site, payer)
	if problem != "":
		return problem
	var cost := WorksOwnerMechanic.price(state, nation, place, site, payer)
	if nation.treasury < cost:
		return "You need %d coins." % ceili(cost)
	nation.note_money("Works bought and sold", -cost)
	var purse := WorksOwnerMechanic.purse_of(state, nation, payer)
	if not purse.is_empty():
		purse.purse += cost
	WorksOwnerMechanic.hand_over(place, site, payer, WorksOwnerMechanic.STATE)
	return ""


static func problem_with_selling(state: GameState, country: String, province: String, site: String) -> String:
	var nation: Country = state.countries[country]
	var place: Province = state.provinces[province]
	if place.owner != country:
		return "You can only sell works in your own provinces."
	if not WorksOwnerMechanic.stakes(place, site).has(WorksOwnerMechanic.STATE):
		return "The state owns nothing here."
	if state.jobs[site].get("state_only", false):
		return "Only the state can own this."
	if RebellionMechanic.is_held(state, province):
		return "Rebels hold %s." % place.name
	var barred := WorksOwnerMechanic.problem(state, nation, "merchants")
	if barred != "":
		return barred
	if not nation.estates.has("merchants"):
		return "You have no merchants who could buy it."
	return "" if WorksOwnerMechanic.buyers_share(state, nation, place, site) >= 0.05 else "Your merchants have too few coins in their purse."


static func sell_works(state: GameState, country: String, province: String, site: String) -> String:
	## To the nation's merchants, who pay from their purse. If it holds too little, they buy a part.
	var problem := problem_with_selling(state, country, province, site)
	if problem != "":
		return problem
	var nation: Country = state.countries[country]
	var place: Province = state.provinces[province]
	var share := WorksOwnerMechanic.buyers_share(state, nation, place, site)
	var coins := WorksOwnerMechanic.price(state, nation, place, site, WorksOwnerMechanic.STATE) * share
	nation.estates.merchants.purse -= coins
	nation.note_money("Works bought and sold", coins)
	WorksOwnerMechanic.hand_over(place, site, WorksOwnerMechanic.STATE, "merchants", share)
	return ""


static func seize_works(state: GameState, country: String, province: String, site: String, payer: String) -> String:
	## Takes a stake without paying. The owners remember, and nobody else builds works here for years.
	var nation: Country = state.countries[country]
	var place: Province = state.provinces[province]
	var problem := _problem_with_stake(state, country, place, site, payer)
	if problem != "":
		return problem
	var rules := WorksOwnerMechanic.rules(state)
	var home := WorksOwnerMechanic.home_of(payer)
	if home != "":
		DiplomacyMechanic.remember(state, home, country, "Seized our merchants' works", -float(rules.seized_standing), float(rules.seized_standing))
		state.log_event(home, "%s has seized what your merchants owned in %s." % [nation.name, place.name], "diplomacy", province)
	elif nation.estates.has(payer):
		EstateMechanic.remember(state, nation.estates[payer], "Works seized in %s" % place.name, WorksOwnerMechanic.anger(state, nation, place, site, payer))
	nation.works_seized = PoliticsMechanic.months(state)
	WorksOwnerMechanic.hand_over(place, site, payer, WorksOwnerMechanic.STATE)
	return ""


static func _problem_with_stake(state: GameState, country: String, place: Province, site: String, payer: String) -> String:
	if place.owner != country:
		return "You can only do this in your own provinces."
	if payer == WorksOwnerMechanic.STATE or not WorksOwnerMechanic.stakes(place, site).has(payer):
		return "They own nothing here."
	return "Rebels hold %s." % place.name if RebellionMechanic.is_held(state, place.id) else ""


static func set_material(state: GameState, country: String, province: String, job: String, material: String) -> String:
	## Keeps a building to one material. material: one of the jobs that use it, or "" to let the workers choose.
	var place: Province = state.provinces[province]
	job = WorkMechanic.site(state, job)
	if place.owner != country:
		return "You can only direct works in your own provinces."
	if material != "" and (WorkMechanic.site(state, material) != job or not WorkMechanic.is_open(state, state.countries[country], state.jobs[material])):
		return "This building cannot use that."
	MethodMechanic.set_order(place, job, {"material": material})
	if material != "":
		for pop in place.pops:   ## They change at once.
			if pop.job != "" and WorkMechanic.site(state, pop.job) == job:
				pop.job = material
	return ""


static func hold_method(state: GameState, country: String, province: String, job: String, hold: bool) -> String:
	## While a trade is held at its working method, private owners may not pay for a better one.
	var place: Province = state.provinces[province]
	job = WorkMechanic.site(state, job)
	if place.owner != country:
		return "You can only direct works in your own provinces."
	MethodMechanic.set_order(place, job, {"hold": hold})
	return ""


static func sink_shafts(state: GameState, country: String, province: String, job: String) -> String:
	## The state pays for deep shafts in a deep deposit, and gains a stake as large as their price.
	var nation: Country = state.countries[country]
	var place: Province = state.provinces[province]
	var problem := MineMechanic.problem_with_shafts(state, nation, place, job)
	if problem != "":
		return problem
	var cost := MineMechanic.shaft_price(state, nation, place, job)
	if nation.treasury < cost:
		return "You need %d coins." % ceili(cost)
	nation.note_money("Building", -cost)
	MineMechanic.sink(state, nation, place, job, WorksOwnerMechanic.STATE)
	return ""


static func most_levels(state: GameState, province: Province, job: String, payer := "state") -> int:
	## How many levels can be begun at once.
	match state.jobs[job].building:
		"mine":
			return 1 if state.jobs[job].has("needs_way") else MineMechanic.most_levels(state, state.countries[province.owner], province, job, payer)
		"works":
			var most := int(state.method_rules.owners.most_levels)
			return mini(most, FishingMechanic.harbour_room(state, province) - MineMechanic.begun(province, job)) if state.jobs[job].get("harbour", false) else most
	return 1


static func problem_with_site(state: GameState, country: Country, province: Province, job: String, payer := "state") -> String:
	## What the ground or the harbour has against more places, or "".
	if state.jobs[job].building == "mine":
		return MineMechanic.problem(state, country, province, job, payer)
	return FishingMechanic.problem(state, province) if state.jobs[WorkMechanic.site(state, job)].get("harbour", false) else ""


static func can_build(state: GameState, province: Province, job: String, payer := "state") -> bool:
	## Works can go anywhere. Mines, pans and timber only expand where the land already supports them. Fields are
	## cleared, not built: see clear_land.
	if state.jobs[job].get("field", false):
		return false
	if province.owner == "" or not WorkMechanic.is_open(state, state.countries[province.owner], state.jobs[job]):
		return false
	if problem_with_site(state, state.countries[province.owner], province, job, payer) != "":
		return false
	if state.jobs[job].has("needs_way"):
		return WaysMechanic.can_build(state, province, job)
	var building: String = state.jobs[job].building
	if building == "works" and MethodMechanic.problem_with_start(state, state.countries[province.owner], province, WorkMechanic.site(state, job)) != "":
		return false
	return building in ["works", "mine"] or (building == "land" and province.slots.has(job))


static func build_road(state: GameState, country: String, from: String, to: String) -> String:
	## Begins a road to a neighbouring province, or the next level of the one that is there.
	return _begin_work(state, country, from, "road", to)


static func relay_railways(state: GameState, country: String, on: bool) -> String:
	## One order for the whole nation: every railway is laid again in steel, and new ones are laid in steel from the start.
	var owner: Country = state.countries[country]
	if on and SteelMechanic.problem(state, owner) != "":
		return SteelMechanic.problem(state, owner)
	owner.steel_rails = on
	return ""


static func build_harbour(state: GameState, country: String, province: String) -> String:
	## Begins harbour works, or their next level.
	return _begin_work(state, country, province, "harbour")


static func build_defences(state: GameState, country: String, province: String) -> String:
	## Begins the next step of a province's defences: stockade, blockhouses, fort.
	return _begin_work(state, country, province, "defences")


static func build_granary(state: GameState, country: String, province: String) -> String:
	## Begins a granary, or its next level.
	return _begin_work(state, country, province, "granary")


static func build_trade_work(state: GameState, country: String, province: String, kind: String) -> String:
	## Begins a market center, market hall, warehouse, trading post or exchange, or its next level.
	if not state.market_rules.works.has(kind):
		return "There is no such building."
	return _begin_work(state, country, province, kind)


static func coin_silver(state: GameState, country: String, on: bool) -> String:
	## Whether the mint coins the state's share of the silver, or sells it raw at the market.
	if not MintMechanic.has_mint(state, state.countries[country]):
		return "You have no mint."
	state.countries[country].coins_silver = on
	return ""


static func add_contract(state: GameState, country: String, good: String, from: String) -> String:
	## Merchants bring this good from another market before others, and the treasury covers what they lose on it.
	var buyer: Country = state.countries[country]
	if not state.goods.has(good) or not state.markets.has(from):
		return "Choose a good and a market."
	var home := state.home_market(buyer)
	if home == null or not state.markets.has(home.center):
		return "Your nation has no market."
	if home.center == from:
		return "Your capital already buys at that market."
	if buyer.contracts.any(func(other: Dictionary) -> bool: return other.good == good and other.from == from):
		return "You already have this contract."
	if buyer.contracts.size() >= int(state.market_rules.contracts.most):
		return "You can have %d contracts at a time. End one first." % int(state.market_rules.contracts.most)
	buyer.contracts.append({"good": good, "from": from, "brought": 0.0, "cost": 0.0})
	return ""


static func end_contract(state: GameState, country: String, index: int) -> String:
	var buyer: Country = state.countries[country]
	if index < 0 or index >= buyer.contracts.size():
		return "There is no such contract."
	buyer.contracts.remove_at(index)
	return ""


static func set_garrison(state: GameState, country: String, unit_id: int, on: bool) -> String:
	## Sends a unit into the fort of the province it stands in, or out of it. Out of a surrounded fort it comes out fighting.
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country:
		return "That unit is not yours."
	if on:
		var problem := FortMechanic.problem_with_garrison(state, unit)
		if problem != "":
			return problem
	elif BattleMechanic.in_battle(state, unit):
		return "%s is in battle." % unit.name
	unit.garrison = on
	return ""


static func storm_fort(state: GameState, country: String, province: String) -> String:
	## Everyone outside attacks the garrison. It ends when one side's morale breaks.
	var place: Province = state.provinces[province]
	var problem := FortMechanic.problem_with_storm(state, country, place)
	if problem == "":
		place.storm_by = country
	return problem


static func clear_land(state: GameState, country: String, province: String, kind := "clear") -> String:
	## Pays for one great work on the land at once: clear, or one of LandMechanic.COSTLY. Local people then do the work over several years.
	var place: Province = state.provinces[province]
	var owner: Country = state.countries[country]
	if place.owner != country:
		return "You can only clear your own provinces."
	if RebellionMechanic.is_held(state, province):
		return "Rebels hold %s." % place.name
	var problem := LandMechanic.problem_with_clearing(state, owner, place, kind)
	if problem != "":
		return problem
	var work := LandMechanic.plan(state, place, kind)
	if owner.treasury < work.coins:
		return "You need %d coins." % ceili(work.coins)
	owner.note_money("Clearing land" if kind == "clear" else "Costly land works", -work.coins)
	place.public_work = PublicWorksMechanic.plan(state, place, "land", kind)
	return ""


static func found_governor(state: GameState, country: String, province: String) -> String:
	return _begin_work(state, country, province, "governor")


static func _begin_work(state: GameState, country: String, province: String, kind: String, to := "") -> String:
	var place: Province = state.provinces[province]
	var owner: Country = state.countries[country]
	if place.owner != country:
		return "You can only build in your own provinces."
	if RebellionMechanic.is_held(state, province):
		return "Rebels hold %s." % place.name
	if not place.public_work.is_empty():
		return "%s can only work on one building, road, clearing or governor's seat at a time." % place.name
	if kind == "governor":
		var problem := GovernorMechanic.problem_with_seat(state, owner, place)
		if problem != "":
			return problem
	elif kind == "harbour":
		var problem := PublicWorksMechanic.problem_with_harbour(state, place)
		if problem != "":
			return problem
	elif kind == "granary":
		var problem := FoodMechanic.problem_with_granary(state, owner, place)
		if problem != "":
			return problem
	elif kind == "defences":
		var problem := FortMechanic.problem_with_defences(state, place)
		if problem != "":
			return problem
	elif state.market_rules.works.has(kind):
		var problem := TradeWorksMechanic.problem(state, owner, place, kind)
		if problem != "":
			return problem
		if kind == "center" and TradeWorksMechanic.preview(state, owner, place).people < state.market_rules.founding.people:
			return "At least %d of your people must live nearer to the new market than to their present one." % int(state.market_rules.founding.people)
	else:
		var problem := PublicWorksMechanic.problem_with_road(state, place, to)
		if problem != "":
			return problem
	var project := PublicWorksMechanic.plan(state, place, kind, to)
	var fee: float = PublicWorksMechanic.rules_of(state, project).get("fee", 0.0)
	if owner.treasury < fee:
		return "You need %d coins to begin." % fee
	if fee > 0.0:
		owner.note_money("Building", -fee)
	place.public_work = project
	return ""


static func start_water_work(state: GameState, country: String, kind: String, river: String, area: String, payer: String) -> String:
	## Begins a great project on a river. area is "" for boats, which open the whole river.
	if not state.water_rules.projects.has(kind) or not state.rivers.has(river) or not state.water_rules.payers.has(payer):
		return "There is no such project."
	var owner: Country = state.countries[country]
	var project := WaterMechanic.plan(state, owner, kind, river, area)
	var problem := WaterMechanic.problem(state, owner, project, payer)
	if problem == "":
		WaterMechanic.start(state, owner, project, payer)
	return problem


static func stop_water_work(state: GameState, country: String) -> String:
	## What was already spent is lost.
	if state.countries[country].water_work.is_empty():
		return "You are not building anything on a river."
	state.countries[country].water_work = {}
	return ""


static func close_water_work(state: GameState, country: String, river: String, number: int) -> String:
	## Gives up a finished project and frees its water.
	var projects: Array = state.water.get(river, [])
	if number < 0 or number >= projects.size() or projects[number].by != country:
		return "That is not one of your projects."
	WaterMechanic.give_up(state, projects[number])
	WaterMechanic.settle(state)
	return ""


static func stop_public_work(state: GameState, country: String, province: String) -> String:
	## What was already spent is lost.
	if state.provinces[province].owner != country:
		return "That province is not yours."
	EstateProjects.stopped(state, state.countries[country], state.provinces[province].public_work)
	state.provinces[province].public_work = {}
	return ""


static func close_governor(state: GameState, country: String, province: String) -> String:
	## The household goes back to ordinary life. The building is lost.
	var place: Province = state.provinces[province]
	if place.owner != country or not place.has_seat:
		return "You have no governor there."
	place.has_seat = false
	var governor := GovernorMechanic.household(place)
	if governor != null:
		governor.governs = false
	state.log_event(country, "The governor of %s has been dismissed." % place.name)
	return ""


static func open_factor(state: GameState, country: String, province: String) -> String:
	## Leaves the area of a distant province to a factor.
	var problem := FactorMechanic.problem(state, state.countries[country], state.provinces[province])
	if problem != "":
		return problem
	FactorMechanic.open(state, state.countries[country], state.provinces[province])
	return ""


static func close_factor(state: GameState, country: String, province: String) -> String:
	## Direct rule returns.
	var place: Province = state.provinces[province]
	if place.owner != country or place.factor == "":
		return "No factor holds this land."
	FactorMechanic.close(state, state.countries[country], place)
	return ""


static func claim_land(state: GameState, country: String, province: String, terms: String, how: String) -> String:
	## Begins a claim on land without a state. terms and how are named in data/claims.json.
	if not state.claims_rules.terms.has(terms) or not state.claims_rules.how.has(how):
		return "There is no such way to claim land."
	var place: Province = state.provinces[province]
	var owner: Country = state.countries[country]
	var problem := ClaimMechanic.problem(state, owner, place)
	if problem == "" and how == "settlers":
		problem = ClaimMechanic.settlers_problem(state, owner, place)
	if problem == "":
		ClaimMechanic.begin(state, owner, place, terms, how)
	return problem


static func give_gifts(state: GameState, country: String, kind := "gift") -> String:
	## Orders jewelry for the people of the land being claimed. kind: gift, or amends for squatters and broken treaties.
	if not state.claims.has(country):
		return "You are not claiming any land."
	var claim: Dictionary = state.claims[country]
	var problem := ClaimGiftMechanic.problem(state, state.countries[country], claim, kind)
	if problem == "":
		ClaimGiftMechanic.place_order(state, state.countries[country], claim, kind)
	return problem


static func abandon_claim(state: GameState, country: String) -> String:
	if not state.claims.has(country):
		return "You are not claiming any land."
	state.log_event(country, "We have given up our claim to %s." % state.provinces[state.claims[country].province].name)
	ClaimMechanic.stop(state, state.countries[country])
	return ""


static func break_treaty(state: GameState, country: String, province: String) -> String:
	var place: Province = state.provinces[province]
	if place.owner != country or place.treaty.is_empty():
		return "You have no treaty there."
	ClaimMechanic.break_treaty(state, state.countries[country], place)
	return ""


static func raise_unit(state: GameState, country: String, pop_id: int, type := "company", own_weapons := false) -> String:
	## Takes 100 people out of work. They need time to muster before they can move.
	if type == "company":
		type = ArmyMechanic.foot_of(state, country)
	if not state.unit_types.has(type) or not ArmyMechanic.can_have(state, country, type):
		return "You cannot raise %s." % (state.unit_types[type].name if state.unit_types.has(type) else type)
	var kind: Dictionary = state.unit_types[type]
	var pop: Pop = null
	for province in state.provinces_of(country):
		for candidate in province.pops:
			if candidate.id == pop_id:
				pop = candidate
	if pop == null:
		return "That pop is not available."
	if pop.revolt != 0:
		return "They have risen against you."
	if not state.classes[pop.pop_class].can_serve:
		return "%s do not serve as soldiers." % state.classes[pop.pop_class].name
	if kind.get("society", "") not in ["", state.countries[country].society]:
		if pop.pop_class != TribeMechanic.CLASS:
			return "Only Tribesmen serve as %s." % kind.name
		if pop.militancy >= state.tribe_rules.war.serves_below:
			return "They are too angry to fight for you. Militancy must be below %d." % int(state.tribe_rules.war.serves_below)
	if CharterMechanic.refuses_service(state, pop):
		return "Their charter frees them from army service."
	if kind.weapons_per_man > 0 and WaysMechanic.refuses_weapons(state, pop):
		return "They will not carry weapons for anyone. They would go as porters."
	if kind.has("tech") and not state.countries[country].techs.has(kind.tech):
		return "You must first learn a tech: %s." % String(state.research_rules.techs[kind.tech].name).to_lower()
	var men := float(ArmyMechanic.men_in(state, type))
	var home: Province = state.provinces[pop.province]
	if home.harbour < kind.get("harbour", 0) or kind.has("harbour") and not Routes.is_coast(state, home.id):
		return "%s can only be %s where there are %s." % [kind.name, "built" if kind.category == "ships" else "raised", state.public_works.harbours[kind.harbour].name.to_lower()]
	if home.factor != "":
		return "A factor holds %s. No soldiers can be raised there." % home.name
	if home.control < state.public_works.control.to_raise_soldiers:
		return "You control only %d%% of %s. Raising soldiers takes %d%%." % [
			roundi(home.control * 100.0), home.name, roundi(state.public_works.control.to_raise_soldiers * 100.0)]
	var matching := pop.size
	for other in home.pops:
		if other != pop and other.matches(pop):
			matching += other.size
	if matching < men:
		return "A unit needs %d people of the same culture and class." % men
	var owner: Country = state.countries[country]
	var market := state.market_at(home)
	var carried: Dictionary = {} if own_weapons else EquipmentMechanic.goods_to_arm(state, owner, type)
	var weapons: float = men * carried.get("weapons", 0.0)
	var cost: float = weapons * market.prices.weapons * owner.effect("weapons")
	if market.stock.weapons < weapons:
		market.demand.weapons += weapons
		return "The market has only %d small arms. A unit needs %d." % [market.stock.weapons, weapons]
	if owner.treasury < cost:
		return "You need %d coins for small arms." % cost

	var goods := ArmyMechanic.goods_to_raise(state, type, owner)
	goods.erase("weapons")   ## Bought above.
	if own_weapons:
		goods.erase("copper")
	for good: String in goods:
		if market.stock[good] < goods[good]:
			market.demand[good] += goods[good]
			return "The market has only %d %s. This needs %d." % [market.stock[good], state.goods[good].name.to_lower(), goods[good]]
	var materials := market.cost_of(goods)
	if owner.treasury < cost + materials:
		return "You need %d coins." % (cost + materials)
	for good: String in goods:
		market.take(good, goods[good], country)
	if materials > 0.0:
		owner.note_money("Shipbuilding" if kind.category == "ships" else "Army supplies", -materials)
	market.take("weapons", weapons, country)
	if cost > 0.0:
		owner.note_money("Weapons", -cost)
	_make_exact_size(state, home, pop, men)
	ArmyMechanic.take_into_service(state, owner, pop, type)
	return ""


static func call_militia(state: GameState, country: String, out: bool) -> String:
	## Calls out the militia of every province, or sends all of it home.
	if out == MilitiaMechanic.is_out(state, country):
		return "The militia is out already." if out else "The militia is at home."
	if not out:
		MilitiaMechanic.send_home(state, country)
		return ""
	MilitiaMechanic.call_out(state, state.countries[country])
	return "" if MilitiaMechanic.is_out(state, country) else "No province has enough free farmers and artisans to call out."


static func set_equipment(state: GameState, country: String, setting: String) -> String:
	## Whether units receive new patterns, or only have worn weapons replaced. See EquipmentMechanic.
	if not setting in [EquipmentMechanic.NEW, EquipmentMechanic.REPAIRS]:
		return "There is no such setting."
	state.countries[country].equipment = setting
	return ""


static func _make_exact_size(state: GameState, home: Province, pop: Pop, men: float) -> void:
	## Swaps people with matching pops so the unit starts with exactly the right number.
	if pop.size > men:
		pop.split_off(pop.size - men, state.add_pop(pop.culture, pop.genes, pop.pop_class, home.id, 0.0))
	for other: Pop in home.pops.duplicate():
		if pop.size >= men:
			break
		if other != pop and other.matches(pop):
			Looks.join(state, pop, other, minf(men - pop.size, other.size))
			pop.absorb(other, minf(men - pop.size, other.size))
			if other.size <= 0.0:
				home.pops.erase(other)


static func move_unit(state: GameState, country: String, unit_id: int, target: String, known := {}) -> String:
	## known: province -> the ways from it, for orders to many units on one day.
	## The way may go by road, by sea or both. A unit still mustering sets out when it is ready.
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country:
		return "That unit is not yours."
	if NavyMechanic.is_ship(state, unit):
		if Seas.port(state, target) == "":
			return "%s has no coast." % state.provinces[target].name
		var problem := sail(state, country, unit_id, Seas.port(state, target))
		if problem == "" and state.provinces[target].owner == country and state.provinces[target].harbour >= ArmyMechanic.kind(state, unit).harbour:
			unit.patrol = false   ## Into port.
		return problem
	if ArmyMechanic.kind(state, unit).get("stays", false):
		return "The militia does not leave its province."
	if unit.retreating or BattleMechanic.in_battle(state, unit):
		return "%s is %s." % [unit.name, "retreating" if unit.retreating else "in battle"]
	if FortMechanic.is_surrounded(state, unit):
		return "%s is surrounded in the fort of %s. Order it out to fight first." % [unit.name, state.provinces[unit.province()].name]
	if not MarchingMechanic.may_enter(state, country, target):
		return "%s belongs to %s. Their land is closed to our army." % [state.provinces[target].name, state.countries[state.provinces[target].owner].name]
	if unit.at_sea and unit.tile != "":
		return MarchingMechanic.turn_ship(state, unit, target)
	var key := unit.province() + "|" + unit.entered_from
	if not known.has(key):
		known[key] = MarchingMechanic.ways_from(state, country, unit.province(), unit.entered_from)
	var answer := _send(state, unit, target, known[key])
	if answer != "" and not FortMechanic.hostile_zoc(state, country).is_empty():
		var zoc := FortMechanic.hostile_zoc(state, country)
		if zoc.has(unit.province()):
			return "The fort of %s blocks the way. Take the fort or fall back first." % state.provinces[zoc[unit.province()][0]].name
		if zoc.has(target):
			return "The fort of %s guards the approaches to %s." % [state.provinces[zoc[target][0]].name, state.provinces[target].name]
	return answer


static func sail(state: GameState, country: String, unit_id: int, tile: String) -> String:
	## Sends a warship to patrol a sea tile. Troops can only sail to a coast.
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country:
		return "That unit is not yours."
	if not NavyMechanic.is_ship(state, unit):
		return "Only ships can stay at sea. Right-click a province to land there."
	if unit.laid_up:
		return "%s is %s." % [unit.name, "being fitted out" if unit.mustering > 0 else "mothballed. Return it to service first"]
	if unit.mustering > 0:
		return "%s is still being built." % unit.name
	if not NavyMechanic.can_reach(state, unit, tile):
		return "%s cannot leave home waters." % unit.name
	if NavyMechanic.problem_with_fuel(state, unit) != "":
		return NavyMechanic.problem_with_fuel(state, unit)
	NavyMechanic.order(state, unit, tile)
	unit.patrol = true
	return ""


static func go_into_port(state: GameState, country: String, unit_id: int) -> String:
	## Sends a warship to the nearest harbour of its own nation, where it cannot be attacked.
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country or not NavyMechanic.is_ship(state, unit):
		return "That ship is not yours."
	if unit.laid_up or unit.mustering > 0:
		return ""   ## It is in port already.
	var tile := NavyMechanic.nearest_port(state, unit)
	if tile == "":
		return "%s needs a harbour with %s that it can reach." % [unit.name, state.public_works.harbours[ArmyMechanic.kind(state, unit).harbour].name.to_lower()]
	NavyMechanic.order(state, unit, tile)
	unit.patrol = false
	return ""


static func mothball(state: GameState, country: String, unit_id: int) -> String:
	## Sends most of a ship's crew ashore, so that it costs little.
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country or not NavyMechanic.is_ship(state, unit):
		return "That ship is not yours."
	var problem := NavyMechanic.problem_with_mothballing(state, unit)
	if problem == "":
		NavyMechanic.lay_up(state, unit)
	return problem


static func return_to_service(state: GameState, country: String, unit_id: int) -> String:
	## Gives a mothballed ship new materials and a full crew from its port. It is ready after some days.
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country or not unit.laid_up:
		return "That ship is not mothballed."
	if unit.mustering > 0:
		return "%s is being fitted out already." % unit.name
	var port: Province = state.provinces[unit.province()]
	var men := float(ArmyMechanic.men_in(state, unit.type))
	var crew: Pop = null
	for pop in port.pops:
		if pop.revolt != 0 or pop.owner != 0 or not state.classes[pop.pop_class].can_serve or CharterMechanic.refuses_service(state, pop) or WaysMechanic.refuses_weapons(state, pop):
			continue
		var matching := 0.0
		for other in port.pops:
			if other == pop or other.matches(pop):
				matching += other.size
		if matching >= men and (crew == null or pop.culture == unit.pop.culture and crew.culture != unit.pop.culture):
			crew = pop
	if crew == null:
		return "The crew needs %d people of the same culture and class in %s." % [men, port.name]
	var owner: Country = state.countries[country]
	var market := state.market_at(port)
	var goods := NavyMechanic.refit_goods(state, unit)
	for good: String in goods:
		if market.stock[good] < goods[good]:
			market.demand[good] += goods[good]
			return "The market has only %d %s. This needs %d." % [market.stock[good], state.goods[good].name.to_lower(), goods[good]]
	var cost := market.cost_of(goods)
	if owner.treasury < cost:
		return "You need %d coins." % cost
	for good: String in goods:
		market.take(good, goods[good], country)
	owner.note_money("Shipbuilding", -cost)
	_make_exact_size(state, port, crew, men)
	NavyMechanic.change_crew(state, unit, crew)
	unit.mustering = NavyMechanic.refit_days(state, unit)
	return ""


static func set_patrol(state: GameState, country: String, unit_id: int, on: bool) -> String:
	## A patrol raises presence and blockades enemies. A ship at rest where there is a port lies in it. See NavyMechanic.in_port.
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country:
		return "That unit is not yours."
	if unit.laid_up:
		return "%s is not in service." % unit.name
	if on and NavyMechanic.problem_with_fuel(state, unit) != "":
		return NavyMechanic.problem_with_fuel(state, unit)
	unit.patrol = on
	return ""


static func declare_war(state: GameState, country: String, other: String, aim: String, province := "", break_truce := false) -> String:
	var problem := WarMechanic.problem(state, country, other, break_truce)
	if problem != "":
		return problem
	if aim == "province" and not WarMechanic.targets(state, country, other).any(func(place: Province) -> bool: return place.id == province):
		return "That province is out of your reach."
	WarMechanic.begin(state, country, other, aim, province if aim == "province" else "")
	return ""


static func set_conduct(state: GameState, country: String, war_id: int, conduct: String) -> String:
	## How its soldiers treat the people of enemy land in one war: spare, loot or captives. See LootingMechanic.
	var war: Dictionary = state.wars.get(war_id, {})
	if war.is_empty() or WarMechanic.side_of(war, country) == "" or not conduct in LootingMechanic.ORDERS:
		return "You are not in that war."
	var problem := LootingMechanic.problem(state, country, conduct)
	if problem == "":
		war.get_or_add("conduct", {})[country] = conduct
	return problem


static func offer_peace(state: GameState, country: String, war_id: int, terms: Dictionary) -> String:
	## Ends the war at once if the terms can be imposed or the other side agrees. A player is asked. See PeaceMechanic.
	var war: Dictionary = state.wars.get(war_id, {})
	if war.is_empty() or not WarMechanic.leads(war, country):
		return "Only the leader of a side can make peace for it."
	var other := WarMechanic.foe(war, country)
	var problem := PeaceMechanic.problem(state, war, terms, terms.winner == other)
	if problem != "":
		return problem
	if PeaceMechanic.can_impose(state, war, country, terms):
		PeaceMechanic.end(state, war, terms)
	elif other == state.player:
		if war.offer.is_empty() and PoliticsMechanic.months(state) >= war.get("quiet_until", 0):
			war.offer = {"from": country, "terms": terms, "month": PoliticsMechanic.months(state)}
			state.log_event(other, "%s offers peace: %s. Answer in the Nations tab." % [state.countries[country].name, PeaceMechanic.terms_text(state, terms)], "peace")
	elif PeaceMechanic.would_accept(state, war, other, terms):
		PeaceMechanic.end(state, war, terms)
	else:
		return "%s will not agree to that yet." % state.countries[other].name
	return ""


static func answer_peace(state: GameState, country: String, war_id: int, yes: bool) -> String:
	var war: Dictionary = state.wars.get(war_id, {})
	if war.is_empty() or war.offer.is_empty() or war.offer.from == country or not WarMechanic.leads(war, country):
		return "There is no offer to answer."
	if yes and PeaceMechanic.problem(state, war, war.offer.terms, true) == "":
		PeaceMechanic.end(state, war, war.offer.terms)
		return ""
	war.offer = {}
	war.quiet_until = PoliticsMechanic.months(state) + 6
	return "The war has moved on and the offer no longer stands." if yes else ""


static func leave_war(state: GameState, country: String, war_id: int) -> String:
	## An ally makes its own peace. The leader of a side has to make peace for everyone.
	var war: Dictionary = state.wars.get(war_id, {})
	if war.is_empty() or WarMechanic.side_of(war, country) == "" or WarMechanic.leads(war, country):
		return "Only an ally can leave a war on its own."
	PeaceMechanic.leave(state, war, country)
	return ""


# --- Diplomacy ---

static func offer_agreement(state: GameState, country: String, other: String, kind: String, good := "", target := "") -> String:
	## Signs at once if a computer nation agrees. A player finds the offer in the Nations tab.
	var problem := DiplomacyMechanic.problem(state, country, other, kind, good, target)
	if problem != "":
		return problem
	if other == state.player and not state.diplomacy_rules.pacts[kind].get("free", false):
		if not state.offers.any(func(offer: Dictionary) -> bool: return offer.from == country and offer.kind == kind):
			state.offers.append({"id": state.next_pact, "from": country, "kind": kind, "good": good, "target": target, "month": PoliticsMechanic.months(state)})
			state.next_pact += 1
			state.log_event(other, "%s offers us %s. The offer stands for %d months in the Nations tab." % [state.countries[country].name, state.diplomacy_rules.pacts[kind].words, state.diplomacy_rules.rulers.offer_months], "diplomacy", String(state.countries[country].capital))
		return ""
	if not DiplomacyMechanic.agrees(state, country, other, kind, good, target):
		return "%s will not agree to that." % state.countries[other].name
	DiplomacyMechanic.sign_pact(state, kind, country, other, good, target)
	return ""


static func answer_offer(state: GameState, country: String, offer_id: int, yes: bool) -> String:
	for offer: Dictionary in state.offers:
		if offer.id != offer_id or country != state.player:
			continue
		state.offers.erase(offer)
		if not yes:
			state.refusals["%s>%s>%s" % [offer.from, country, offer.kind]] = PoliticsMechanic.months(state)
			return ""
		var problem := DiplomacyMechanic.problem(state, offer.from, country, offer.kind, offer.good, offer.target)
		if problem != "":
			return "This can no longer be signed."
		DiplomacyMechanic.sign_pact(state, offer.kind, offer.from, country, offer.good, offer.target)
		return ""
	return "That offer is gone."


static func end_agreement(state: GameState, country: String, pact_id: int, at_once: bool) -> String:
	## Giving notice costs nothing. Ending it at once costs trust.
	var pact: Dictionary = state.pacts.get(pact_id, {})
	if pact.is_empty() or not country in [pact.a, pact.b]:
		return "You have no such agreement."
	var kind: Dictionary = state.diplomacy_rules.pacts[pact.kind]
	var other := DiplomacyMechanic.partner(pact, country)
	if kind.get("subject", false):
		return "An overlord sets a subject free, and a subject demands its freedom."
	if kind.notice == 0 or at_once:
		DiplomacyMechanic.end_pact(state, pact)
		if kind.breaks > 0:
			DiplomacyMechanic.lose_trust(state, country, kind.breaks, "broke %s with %s" % [kind.words, state.countries[other].name])
			DiplomacyMechanic.remember(state, other, country, "Broken agreement", -state.diplomacy_rules.standing.ended_early)
		else:
			state.log_event(other, "%s has ended %s with us." % [state.countries[country].name, kind.words], "diplomacy")
		return ""
	if pact.ends >= 0:
		return "Notice has been given already."
	pact.ends = PoliticsMechanic.months(state) + int(kind.notice)
	state.log_event(other, "%s will end %s with us in %d months." % [state.countries[country].name, kind.words, kind.notice], "diplomacy")
	return ""


static func create_client(state: GameState, country: String, plan: Dictionary) -> String:
	## Makes a client state out of its own provinces. See ClientMechanic for what a plan holds.
	## Where there is an assembly, the plan goes to its next meeting.
	var problem := ClientMechanic.problem(state, country, plan)
	if problem != "":
		return problem
	if not AssemblyMechanic.exists(state.countries[country]):
		ClientMechanic.found(state, country, plan)
		return ""
	problem = problem_with_bringing(state, country)
	if problem != "":
		return problem
	return bring_issue(state, country, {"asks": "client", "plan": plan.duplicate(true), "name": ClientMechanic.identity(state, country, plan).name})


static func change_client(state: GameState, country: String, pact_id: int, type: String) -> String:
	## Turns a client into another type.
	var problem := _not_a_client(state, country, pact_id)
	if problem == "":
		problem = ClientMechanic.problem_with_change(state, state.pacts[pact_id], type)
	if problem == "":
		ClientMechanic.set_type(state, state.pacts[pact_id], type)
	return problem


static func take_back_client(state: GameState, country: String, pact_id: int, by_force := false) -> String:
	## Its land returns to the overlord. by_force: it is too early, so this ends the bond and begins a war for its capital.
	var problem := _not_a_client(state, country, pact_id)
	if problem != "":
		return problem
	var pact: Dictionary = state.pacts[pact_id]
	problem = ClientMechanic.problem_with_taking_back(state, pact)
	if problem == "":
		ClientMechanic.take_back(state, pact)
		return ""
	if not by_force:
		return problem
	if not WarMechanic.wars_of(state, country).is_empty() or not WarMechanic.wars_of(state, pact.b).is_empty():
		return "Wait until the war is over."
	DiplomacyMechanic.end_pact(state, pact)
	WarMechanic.begin(state, country, pact.b, "province", state.countries[pact.b].capital)
	return ""


static func _not_a_client(state: GameState, country: String, pact_id: int) -> String:
	var pact: Dictionary = state.pacts.get(pact_id, {})
	return "" if not pact.is_empty() and pact.a == country and ClientMechanic.is_client_kind(state, pact.kind) else "That is not your client."


static func propose_union(state: GameState, country: String, other: String) -> String:
	## Two nations become one at once if the other government agrees. See NationMechanic.
	var problem := NationMechanic.union_problem(state, country, other)
	if problem == "" and not NationMechanic.wants_union(state, other, country):
		problem = "%s refuses." % state.countries[other].name
	if problem == "":
		NationMechanic.unite(state, country, other)
	return problem


static func demand_freedom(state: GameState, country: String) -> String:
	## A tributary stops paying. A protectorate is let go or goes to war with its overlord.
	var pact := SubjectMechanic.bond(state, country)
	if pact.is_empty():
		return "You have no overlord."
	if not WarMechanic.wars_of(state, country).is_empty():
		return "Wait until your war is over."
	SubjectMechanic.demand_freedom(state, pact)
	return ""


static func answer_freedom(state: GameState, country: String, pact_id: int, free: bool) -> String:
	## An overlord sets a subject free, asked or not, or refuses a demand.
	var pact: Dictionary = state.pacts.get(pact_id, {})
	if pact.is_empty() or pact.a != country or not SubjectMechanic.is_subject_kind(state, pact.kind):
		return "That is not your subject."
	if not free and not pact.has("demand"):
		return "It has not asked for its freedom."
	SubjectMechanic.answer(state, pact, free)
	return ""


static func ask_for_help(state: GameState, country: String, war_id: int, friend: String) -> String:
	## The leader of a side asks an ally to join.
	var war: Dictionary = state.wars.get(war_id, {})
	if war.is_empty() or not WarMechanic.leads(war, country) or not DiplomacyMechanic.has_pact(state, country, friend, "alliance"):
		return "Only the leader of a side can ask its allies for help."
	var problem := DiplomacyMechanic.call_problem(state, war, country, friend)
	if problem != "":
		return problem
	if friend != state.player and not DiplomacyMechanic.joins(state, war, country, friend):
		return "%s will not join now." % state.countries[friend].name
	DiplomacyMechanic.call_up(state, war, country, friend)
	return ""


static func answer_call(state: GameState, country: String, war_id: int, yes: bool) -> String:
	for call: Dictionary in state.calls:
		if call.war == war_id and call.friend == country:
			DiplomacyMechanic.answer_call(state, call, yes)
			return ""
	return "Nobody is calling you to that war."


static func send_gift(state: GameState, country: String, other: String) -> String:
	var amount: float = state.diplomacy_rules.actions.gift
	if country == other or WarMechanic.at_war(state, country, other):
		return "You cannot send gifts there."
	if state.countries[country].treasury < amount:
		return "You need %d coins." % int(amount)
	state.countries[country].note_money("Gifts", -amount)
	state.countries[other].note_money("Gifts from nations", amount)
	DiplomacyMechanic.remember(state, other, country, "Gifts", state.diplomacy_rules.standing.gift, state.diplomacy_rules.standing.gifts_most)
	state.log_event(other, "%s sent us a gift of %d coins." % [state.countries[country].name, int(amount)], "diplomacy")
	return ""


static func send_jewelry(state: GameState, country: String, other: String) -> String:
	## A gift for a native nation, bought at the home market. It counts for more than coins.
	var problem := DiplomacyMechanic.jewelry_problem(state, country, other)
	if problem != "":
		return problem
	var giver: Country = state.countries[country]
	var market := state.home_market(giver)
	var amount: float = state.diplomacy_rules.actions.jewelry
	giver.note_money("Gifts", -market.take("jewelry", amount, country) * market.prices.jewelry)
	DiplomacyMechanic.remember(state, other, country, "Gifts", state.diplomacy_rules.standing.jewelry, state.diplomacy_rules.standing.gifts_most)
	state.log_event(other, "%s sent us %d pieces of jewelry." % [giver.name, int(amount)], "diplomacy")
	return ""


static func threaten(state: GameState, country: String, other: String, demand: Dictionary) -> String:
	## Asks for a province or a payment under threat of war. Demands are described in PeaceMechanic.
	var problem := DiplomacyMechanic.threat_problem(state, country, other)
	if problem != "":
		return problem
	state.threats[country + ">" + other] = PoliticsMechanic.months(state)
	var points: float = state.diplomacy_rules.standing.threat
	DiplomacyMechanic.remember(state, other, country, "Threats", -points)
	if not DiplomacyMechanic.gives_in(state, country, other, demand):
		return "%s refuses. Its standing with you falls by %d." % [state.countries[other].name, int(points)]
	var text := "%s has given in to a threat from %s: %s." % [state.countries[other].name, state.countries[country].name, PeaceMechanic.demand_text(state, demand, country)]
	if demand.kind == "province":
		var worth := PeaceMechanic.province_cost(state, {}, country, state.provinces[demand.province])
		PeaceMechanic.apply(state, country, demand)
		DiplomacyMechanic.alarm(state, country, other, worth)
	else:
		PeaceMechanic.apply(state, country, demand)
	state.truces[WarMechanic.pair(country, other)] = PoliticsMechanic.months(state) + int(state.war_rules.peace.truce_years) * 12
	for id: String in [country, other]:
		state.log_event(id, text, "diplomacy")
	return ""


static func buy_province(state: GameState, country: String, province_id: String) -> String:
	var province: Province = state.provinces[province_id]
	var problem := DiplomacyMechanic.sale_problem(state, country, province)
	if problem != "":
		return problem
	var owner: String = province.owner
	if DiplomacyMechanic.total(DiplomacyMechanic.sale_parts(state, country, province)) < state.diplomacy_rules.actions.sale_needs:
		return "%s will not sell %s." % [state.countries[owner].name, province.name]
	var price := DiplomacyMechanic.price_of(state, province)
	state.countries[country].note_money("Land bought and sold", -price)
	state.countries[owner].note_money("Land bought and sold", price)
	PeaceMechanic.hand_over(state, province, country, owner)
	province.lost_by.erase(owner)   ## Sold, so it leaves no grievance.
	for id: String in [country, owner]:
		state.log_event(id, "%s has bought %s from %s for %d coins." % [state.countries[country].name, province.name, state.countries[owner].name, price], "diplomacy", province_id)
	return ""


static func give_up_claims(state: GameState, country: String, other: String) -> String:
	## Accepts the loss of every province the other nation took.
	var given := 0
	for province in state.countries[other].provinces:
		given += int(province.lost_by.erase(country))
	if given == 0:
		return "They hold nothing that was yours."
	DiplomacyMechanic.remember(state, other, country, "Claim given up", state.diplomacy_rules.standing.claim_dropped)
	state.log_event(other, "%s has given up its claim to land we hold." % state.countries[country].name, "diplomacy")
	return ""


static func mediate(state: GameState, country: String, war_id: int) -> String:
	var war: Dictionary = state.wars.get(war_id, {})
	if war.is_empty():
		return "That war is over."
	var problem := DiplomacyMechanic.mediation_problem(state, country, war)
	if problem != "":
		return problem
	for id: String in [war.attacker, war.defender]:
		DiplomacyMechanic.remember(state, id, country, "Made peace for us", state.diplomacy_rules.standing.mediated)
	PeaceMechanic.end(state, war, PeaceMechanic.even())
	return ""


static func _send(state: GameState, unit: ArmyUnit, target: String, ways: Dictionary) -> String:
	var route := MarchingMechanic.route_to(ways, target)
	if route.is_empty() and target != unit.province():
		return "There is no way there."
	if route != unit.route:
		MarchingMechanic.cancel_ship(unit)
	unit.route = route
	unit.days_left = 0
	unit.waiting = ""
	if not route.is_empty():
		unit.garrison = false
	return ""


static func _cannot_order(state: GameState, country: String, unit_id: int) -> String:
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country:
		return "That unit is not yours."
	if unit.at_sea and not NavyMechanic.is_ship(state, unit):
		return "%s is at sea. It can take new orders when it lands." % unit.name
	if unit.retreating or BattleMechanic.in_battle(state, unit):
		return "%s is %s." % [unit.name, "retreating" if unit.retreating else "in battle"]
	if FortMechanic.is_surrounded(state, unit):
		return "%s is surrounded." % unit.name
	return ""


static func set_rally_point(state: GameState, country: String, province: String, on: bool) -> String:
	## New units go to the nearest rally point as soon as they are ready.
	var points: Array[String] = state.countries[country].rally_points
	if on and state.provinces[province].owner != country:
		return "Rally points must be in your own provinces."
	points.erase(province)
	if on:
		points.append(province)
	return ""


static func rally_unit(state: GameState, country: String, unit_id: int) -> String:
	## Sends a unit to the rally point it can reach soonest.
	var problem := _cannot_order(state, country, unit_id)
	if problem != "":
		return problem
	if NavyMechanic.is_ship(state, state.units[unit_id]):
		return "Rally points are for the army."
	var points: Array[String] = state.countries[country].rally_points
	if points.is_empty():
		return "There is no rally point. Choose a province and set one."
	var unit: ArmyUnit = state.units[unit_id]
	var ways := MarchingMechanic.ways_from(state, country, unit.province())
	var nearest := ""
	for point in points:
		if ways.has(point) and (nearest == "" or ways[point].days < ways[nearest].days):
			nearest = point
	return _send(state, unit, nearest, ways) if nearest != "" else "No rally point can be reached from here."


static func rally_everyone(state: GameState, country: String) -> String:
	if state.countries[country].rally_points.is_empty():
		return "There is no rally point. Choose a province and set one."
	for unit in state.units_of(country):
		if not unit.garrison and not ArmyMechanic.kind(state, unit).get("stays", false):
			rally_unit(state, country, unit.id)   ## Units at sea carry on.
	return ""


static func merge_units(state: GameState, country: String, unit_ids: Array[int]) -> String:
	## Joins units into stacks, one for each place they are in. Soldiers and ships never share one.
	var places := {}   ## Place -> units
	var last := 0
	for unit: ArmyUnit in state.units.values():
		last = maxi(last, unit.stack)
		if unit.id in unit_ids and unit.country == country and unit.mustering <= 0 and not unit.laid_up:
			var place := "ships " + unit.tile if NavyMechanic.is_ship(state, unit) else unit.province() + " " + unit.tile
			places.get_or_add(place, []).append(unit)
	var merged := false
	for units: Array in places.values():
		if units.size() < 2:
			continue
		last += 1
		merged = true
		for unit: ArmyUnit in units:
			unit.stack = last
	return "" if merged else "A stack needs two or more units in the same place, all soldiers or all ships. Units still mustering cannot join."


static func split_units(state: GameState, country: String, unit_ids: Array[int]) -> String:
	for id in unit_ids:
		var unit: ArmyUnit = state.units.get(id)
		if unit != null and unit.country == country:
			unit.stack = 0
	return ""


static func set_foraging(state: GameState, country: String, unit_id: int, on: bool) -> String:
	## A foraging unit lives off the province it stands in, at the cost of the people there.
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country:
		return "That unit is not yours."
	unit.foraging = on
	return ""


static func disband_unit(state: GameState, country: String, unit_id: int) -> String:
	var problem := _cannot_order(state, country, unit_id)
	if problem != "":
		return problem
	var unit: ArmyUnit = state.units[unit_id]
	if state.provinces[unit.province()].owner != country:
		return "Units can only disband on your own land."
	ArmyMechanic.break_up(state, unit)
	return ""


static func give_to_hospital(state: GameState, country: String) -> String:
	## A gift to the nation that keeps the light. See HospitalMechanic.
	var keeper := HospitalMechanic.country(state)
	var amount: float = state.hospital_rules.gift
	if keeper == null:
		return "Nobody keeps the light any more."
	if keeper.id == country:
		return "You cannot give to yourself."
	if state.countries[country].treasury < amount:
		return "You need %d coins." % int(amount)
	state.countries[country].note_money("Gifts", -amount)
	keeper.note_money("Gifts from nations", amount)
	state.log_event(keeper.id, "%s gave %d coins for the light and the hospital." % [state.countries[country].name, int(amount)])
	return ""
