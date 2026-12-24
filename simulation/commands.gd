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
	if AssemblyMechanic.exists(ruler):
		return "Only the %s can change this. Bring it there." % ruler.assembly_name
	var refusal := EstateDeals.refusal(state, ruler, kind)
	if refusal != "":
		return refusal
	var paid_to_owners := SlaveryMechanic.compensation(state, country) if compensate else 0.0
	if ruler.treasury < paid_to_owners:
		return "You need %d coins." % ceili(paid_to_owners)
	return decree_law(state, country, kind, law, compensate)


# --- The assembly ---

static func bring_issue(state: GameState, country: String, issue: Dictionary) -> String:
	## The one issue a ruler may bring to the next meeting: a law {asks: law, kind, law} or higher taxes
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
		if PoliticsMechanic.current(state, ruler, issue.kind) == issue.law:
			return "That is the law already."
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
	else:
		return "You cannot bring that."
	for raised: Dictionary in ruler.assembly.issues:
		if PoliticsMechanic.demand_key(raised) == PoliticsMechanic.demand_key(issue):
			return "The %s already raise this." % EstateMechanic.name_of(state, raised.by)
	ruler.assembly.yours = AssemblyMechanic.with_votes(issue, 1)
	return ""


static func withdraw_issue(state: GameState, country: String) -> String:
	var ruler: Country = state.countries[country]
	if ruler.assembly.get("yours", {}).is_empty():
		return "You have brought nothing."
	if not ruler.assembly.yours.deals.is_empty():
		return "You have already made deals for it."
	ruler.assembly.yours = {}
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
	var facts := PoliticsMechanic.context(state, country)
	var opinions := AssemblyMechanic.opinions(state, state.countries[country], {"asks": "law", "kind": kind, "law": law, "compensate": compensate})
	var before := PoliticsMechanic.feelings(state, facts, kind, law)
	if compensate:
		SlaveryMechanic.compensate(state, country)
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


static func answer_moment(state: GameState, country: String, choice: String) -> String:
	## Answers the hard choice that waits in Country.moment.
	var problem := MomentMechanic.problem_with(state, state.countries[country], choice)
	if problem == "":
		MomentMechanic.answer(state, state.countries[country], choice)
	return problem


static func break_answer(state: GameState, country: String, moment: String) -> String:
	## Goes back on an earlier answer, such as an oath.
	var owner: Country = state.countries[country]
	if not owner.answers.has(moment) or not state.moments.moments[moment].answers[owner.answers[moment].answer].has("breaks"):
		return "There is nothing to break."
	MomentMechanic.break_answer(state, owner, moment)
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


static func borrow(state: GameState, country: String, estate_id: String) -> String:
	var ruler: Country = state.countries[country]
	var estate: Dictionary = ruler.estates.get(estate_id, {})
	var coins := EstateDeals.loan_offer(state, estate_id, estate) if not estate.is_empty() else 0.0
	if coins < 1.0:
		return "They will not lend now."
	estate.purse -= coins
	estate.loan = coins * (1.0 + state.estate_rules.rules.loan_interest)
	estate.loan_payment = estate.loan / state.estate_rules.rules.loan_months
	ruler.note_money("Loans", coins)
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
	RevoltMechanic.settle(state, state.provinces[province])
	state.log_event(country, "The rising in %s has ended in terms." % state.provinces[province].name)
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


static func set_tariff(state: GameState, country: String, level: String) -> String:
	if not state.rules.tariffs.has(level):
		return "There is no tariff called %s." % level
	if level != state.countries[country].tariff and state.countries[country].assembly.get("held", {}).has("tariff"):
		return "The %s has settled the tariffs. They stay until it meets again." % state.countries[country].assembly_name
	state.countries[country].tariff = level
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


static func set_settlement(state: GameState, country: String, province: String) -> String:
	## An empty province stops the settlement policy.
	if province != "" and state.provinces[province].owner != country:
		return "You can only settle your own provinces."
	state.countries[country].settlement_province = province
	return ""


static func build(state: GameState, country: String, province: String, job: String) -> String:
	var place: Province = state.provinces[province]
	if place.owner != country:
		return "You can only build in your own provinces."
	if state.jobs[job].get("field", false):
		return "Fields are cleared, not built."
	if not can_build(state, place, job):
		return "%s cannot be built in %s." % [state.jobs[job].name, place.name]
	job = WorkMechanic.site(state, job)
	var cost := BuildingMechanic.cost(state, job, state.countries[country])
	if state.countries[country].treasury < cost:
		return "You need %d coins." % cost
	state.countries[country].note_money("Building", -cost)
	place.construction.append({"job": job, "days_left": BuildingMechanic.days(state, job)})
	return ""


static func can_build(state: GameState, province: Province, job: String) -> bool:
	## Works can go anywhere. Mines, pans and timber only expand where the land already supports them. Fields are
	## cleared, not built: see clear_land.
	if state.jobs[job].get("field", false):
		return false
	if state.jobs[job].has("needs_way"):
		return WaysMechanic.can_build(state, province, job)
	var building: String = state.jobs[job].building
	return building == "works" or (building == "land" and province.slots.has(job))


static func build_road(state: GameState, country: String, from: String, to: String) -> String:
	## Begins a road to a neighbouring province, or the next level of the one that is there.
	return _begin_work(state, country, from, "road", to)


static func build_harbour(state: GameState, country: String, province: String) -> String:
	## Begins harbour works, or their next level.
	return _begin_work(state, country, province, "harbour")


static func clear_land(state: GameState, country: String, province: String) -> String:
	## Pays for one great clearing at once. Local people then do the work over several years.
	var place: Province = state.provinces[province]
	var owner: Country = state.countries[country]
	if place.owner != country:
		return "You can only clear your own provinces."
	var problem := LandMechanic.problem_with_clearing(state, owner, place)
	if problem != "":
		return problem
	var work := LandMechanic.plan(state, place)
	if owner.treasury < work.coins:
		return "You need %d coins." % ceili(work.coins)
	owner.note_money("Clearing land", -work.coins)
	place.public_work = PublicWorksMechanic.plan(state, place, "land")
	return ""


static func found_governor(state: GameState, country: String, province: String) -> String:
	return _begin_work(state, country, province, "governor")


static func _begin_work(state: GameState, country: String, province: String, kind: String, to := "") -> String:
	var place: Province = state.provinces[province]
	var owner: Country = state.countries[country]
	if place.owner != country:
		return "You can only build in your own provinces."
	if not place.public_work.is_empty():
		return "%s can only work on one road, harbour, clearing or governor's seat at a time." % place.name
	if kind == "governor":
		var problem := GovernorMechanic.problem_with_seat(state, owner, place)
		if problem != "":
			return problem
	elif kind == "harbour":
		var problem := PublicWorksMechanic.problem_with_harbour(state, place)
		if problem != "":
			return problem
	else:
		var problem := PublicWorksMechanic.problem_with_road(state, place, to)
		if problem != "":
			return problem
	var project := PublicWorksMechanic.plan(state, place, kind, to)
	var fee: float = state.public_works.governor.fee if kind == "governor" else 0.0
	if owner.treasury < fee:
		return "You need %d coins to begin." % fee
	if fee > 0.0:
		owner.note_money("Building", -fee)
	place.public_work = project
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


static func gift_price(state: GameState, province: Province) -> float:
	return RevoltMechanic.people_in(ClaimMechanic.inhabitants(province)) * state.claims_rules.welcome.gift_coins_per_person


static func give_gifts(state: GameState, country: String) -> String:
	## Makes the people of the land being claimed more welcoming.
	if not state.claims.has(country):
		return "You are not claiming any land."
	var claim: Dictionary = state.claims[country]
	if claim.gifts >= state.claims_rules.welcome.most_gifts:
		return "More gifts would not change their minds."
	var price := gift_price(state, state.provinces[claim.province])
	if state.countries[country].treasury < price:
		return "You need %d coins." % ceili(price)
	state.countries[country].note_money("Claims", -price)
	claim.gifts += 1
	return ""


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


static func raise_unit(state: GameState, country: String, pop_id: int, type := "company") -> String:
	## Takes 100 people out of work. They need time to muster before they can move.
	var rules: Dictionary = state.rules.armies
	if not state.unit_types.has(type):
		return "There is no unit called %s." % type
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
	if kind.weapons_per_man > 0 and WaysMechanic.refuses_weapons(state, pop):
		return "They will not carry weapons for anyone. They would go as porters."
	var men: float = rules.men
	var home: Province = state.provinces[pop.province]
	if home.harbour < kind.get("harbour", 0) or kind.has("harbour") and not Routes.is_coast(state, home.id):
		return "%s can only be built where there are %s." % [kind.name, state.public_works.harbours[kind.harbour].name.to_lower()]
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
	var weapons: float = men * kind.weapons_per_man
	var cost: float = weapons * owner.market.prices.weapons * owner.effect("weapons")
	if owner.market.stock.weapons < weapons:
		owner.market.demand.weapons += weapons
		return "The market has only %d weapons. A unit needs %d." % [owner.market.stock.weapons, weapons]
	if owner.treasury < cost:
		return "You need %d coins for weapons." % cost

	var goods: Dictionary = kind.get("goods", {})
	for good: String in goods:
		if owner.market.stock[good] < goods[good]:
			owner.market.demand[good] += goods[good]
			return "The market has only %d %s. This needs %d." % [owner.market.stock[good], state.goods[good].name.to_lower(), goods[good]]
	var materials := owner.market.cost_of(goods)
	if owner.treasury < cost + materials:
		return "You need %d coins." % (cost + materials)
	for good: String in goods:
		owner.market.take(good, goods[good])
	if materials > 0.0:
		owner.note_money("Shipbuilding", -materials)
	owner.market.take("weapons", weapons)
	if cost > 0.0:
		owner.note_money("Weapons", -cost)
	_make_exact_size(state, home, pop, men)
	home.pops.erase(pop)
	pop.job = ""
	var unit := ArmyUnit.new()
	unit.id = state.new_unit_id()
	unit.type = type
	unit.name = "%s %s %d" % [state.cultures[pop.culture].name, kind.name, unit.id]
	unit.mustering = roundi(kind.get("muster_days", rules.muster_days) * owner.effect("muster"))
	unit.country = country
	unit.pop = pop
	pop.unit = unit.id
	state.units[unit.id] = unit
	return ""


static func _make_exact_size(state: GameState, home: Province, pop: Pop, men: float) -> void:
	## Swaps people with matching pops so the unit starts with exactly the right number.
	if pop.size > men:
		pop.split_off(pop.size - men, state.add_pop(pop.culture, pop.genes, pop.pop_class, home.id, 0.0))
	for other: Pop in home.pops.duplicate():
		if pop.size >= men:
			break
		if other != pop and other.matches(pop):
			pop.absorb(other, min(men - pop.size, other.size))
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
		return sail(state, country, unit_id, Seas.port(state, target))
	if unit.retreating or BattleMechanic.in_battle(state, unit):
		return "%s is %s." % [unit.name, "retreating" if unit.retreating else "in battle"]
	if not MarchingMechanic.may_enter(state, country, target):
		return "%s belongs to %s. Their land is closed to our army." % [state.provinces[target].name, state.countries[state.provinces[target].owner].name]
	if unit.at_sea and unit.tile != "":
		return MarchingMechanic.turn_ship(state, unit, target)
	if not known.has(unit.province()):
		known[unit.province()] = MarchingMechanic.ways_from(state, country, unit.province())
	return _send(state, unit, target, known[unit.province()])


static func sail(state: GameState, country: String, unit_id: int, tile: String) -> String:
	## Sends a frigate to a sea tile. Troops can only sail to a coast.
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country:
		return "That unit is not yours."
	if not NavyMechanic.is_ship(state, unit):
		return "Only ships can stay at sea. Right-click a province to land there."
	if unit.mustering > 0:
		return "%s is still being built." % unit.name
	NavyMechanic.order(state, unit, tile)
	return ""


static func set_patrol(state: GameState, country: String, unit_id: int, on: bool) -> String:
	## A patrol raises presence and blockades enemies. A ship at rest in a tile with docks is repaired.
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country:
		return "That unit is not yours."
	unit.patrol = on
	return ""


static func declare_war(state: GameState, country: String, other: String, aim: String, province := "") -> String:
	var problem := WarMechanic.problem(state, country, other)
	if problem != "":
		return problem
	if aim == "province" and not WarMechanic.targets(state, country, other).any(func(place: Province) -> bool: return place.id == province):
		return "That province is out of your reach."
	WarMechanic.begin(state, country, other, aim, province if aim == "province" else "")
	return ""


static func offer_peace(state: GameState, country: String, war_id: int, terms: String) -> String:
	## Ends the war at once if the terms can be imposed or the other side agrees. A player is asked.
	var war: Dictionary = state.wars.get(war_id, {})
	if war.is_empty() or not country in [war.attacker, war.defender]:
		return "You are not in that war."
	var other := WarMechanic.foe(war, country)
	if WarMechanic.can_dictate(state, war, country, terms):
		WarMechanic.end(state, war, terms)
	elif other == state.player:
		if war.offer.is_empty() and PoliticsMechanic.months(state) >= war.get("quiet_until", 0):
			war.offer = {"from": country, "terms": terms, "month": PoliticsMechanic.months(state)}
			state.log_event(other, "%s offers peace: %s. Answer in the Nations tab." % [state.countries[country].name, WarMechanic.terms_text(state, war, terms)], "peace")
	elif WarMechanic.would_accept(state, war, other, terms):
		WarMechanic.end(state, war, terms)
	else:
		return "%s will not agree to that yet." % state.countries[other].name
	return ""


static func answer_peace(state: GameState, country: String, war_id: int, yes: bool) -> String:
	var war: Dictionary = state.wars.get(war_id, {})
	if war.is_empty() or war.offer.is_empty() or war.offer.from == country:
		return "There is no offer to answer."
	if yes:
		WarMechanic.end(state, war, war.offer.terms)
	else:
		war.offer = {}
		war.quiet_until = PoliticsMechanic.months(state) + 6
	return ""


static func _send(state: GameState, unit: ArmyUnit, target: String, ways: Dictionary) -> String:
	var route := MarchingMechanic.route_to(ways, target)
	if route.is_empty() and target != unit.province():
		return "There is no way there."
	unit.route = route
	unit.days_left = 0
	unit.waiting = ""
	return ""


static func _cannot_order(state: GameState, country: String, unit_id: int) -> String:
	var unit: ArmyUnit = state.units.get(unit_id)
	if unit == null or unit.country != country:
		return "That unit is not yours."
	if unit.at_sea and not NavyMechanic.is_ship(state, unit):
		return "%s is at sea. It can take new orders when it lands." % unit.name
	if unit.retreating or BattleMechanic.in_battle(state, unit):
		return "%s is %s." % [unit.name, "retreating" if unit.retreating else "in battle"]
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
		rally_unit(state, country, unit.id)   ## Units at sea carry on.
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
