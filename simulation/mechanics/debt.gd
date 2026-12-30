class_name DebtMechanic
extends RefCounted
## What states owe, and who lends to them. Every number is in data/debt.json.
##
## Country.debts is lender -> coins. A lender is an estate of the same country ("gentry"), a bank ("bank verhaven")
## or the hospital ("hospital"). Country.credit is described in new_credit().
## GameState.banks is country -> {coins, policy, closed_until, losses: [{month, coins}], earned}.
## The savings the hospital lends are GameState.hospital.chest.

const BANK := "bank "
const POLICIES := {"all": "Any sound nation", "friends": "Friends only", "nobody": "Nobody"}


static func new_credit() -> Dictionary:
	return {
		"income": -1.0,          ## Regular income in a usual month, or -1 before the first month is over.
		"officials": 1.0,        ## Share of their pay officials have had over about a year.
		"rate": 0.0,             ## Interest a year.
		"missed": [],            ## Months in which interest was not paid.
		"arrears": 0.0,          ## Interest that was added to the debt because it was not paid.
		"easy_until": -100000,   ## New terms: less interest and no new loans until then.
		"barred_until": -100000, ## It refused to pay, and nobody lends until then.
		"pledged": false,        ## Its tariffs and market dues go to the lenders.
		"next_visit": -100000,   ## Lenders do not come to the door again before then.
		"cover": false,          ## Borrows by itself when it cannot pay its officials.
		"paid": 0.0,             ## Interest paid last month, for display.
	}


static func begin(state: GameState) -> void:
	for id: String in state.debt_rules.banks.starts:
		if state.countries.has(id):
			state.banks[id] = {"coins": float(state.debt_rules.banks.starts[id]), "policy": "all", "closed_until": -100000, "losses": [], "earned": 0.0}
	state.hospital.chest = float(state.debt_rules.hospital.coins)
	state.hospital.interest = 0.0


# --- What a nation owes ---

static func owed(country: Country) -> float:
	var sum := 0.0
	for lender: String in country.debts:
		sum += country.debts[lender]
	return sum


static func income(country: Country) -> float:
	return maxf(country.credit.income, 0.0)


static func has_public_credit(state: GameState, country: Country) -> bool:
	return country.embraced.has(state.debt_rules.public_credit.institution)


static func most(state: GameState, country: Country) -> float:
	## The most it could owe with its income.
	var months: float = state.debt_rules.public_credit.without_months
	if has_public_credit(state, country):
		for band: String in state.debt_rules.bands:
			months = maxf(months, state.debt_rules.bands[band].months)
	return months * income(country)


static func rate_for(state: GameState, country: Country, debt: float) -> float:
	## Interest a year on a debt of this size.
	var rate := 0.0
	for band: String in state.debt_rules.bands:
		rate = state.debt_rules.bands[band].interest
		if debt <= state.debt_rules.bands[band].months * income(country) + 0.5:
			break
	if has_public_credit(state, country):
		rate += state.debt_rules.public_credit.interest
	rate *= country.effect("loan_interest")
	if now(state) < country.credit.easy_until:
		rate *= state.debt_rules.missed.new_terms.interest
	return maxf(rate, 0.0)


static func monthly(state: GameState, country: Country, debts: Dictionary, rate: float) -> float:
	## Interest due in a month.
	var due := 0.0
	for lender: String in debts:
		due += debts[lender] * _rate_of(state, country, lender, rate) / 12.0
	return due


static func _rate_of(state: GameState, country: Country, lender: String, rate: float) -> float:
	if lender != "hospital":
		return rate
	return state.debt_rules.hospital.interest * (state.debt_rules.missed.new_terms.interest if now(state) < country.credit.easy_until else 1.0)


static func now(state: GameState) -> int:
	return PoliticsMechanic.months(state)


static func lender_name(state: GameState, country: Country, lender: String) -> String:
	if lender == "hospital":
		return "Saint Orlane"
	if lender.begins_with(BANK):
		return bank_name(state, lender.trim_prefix(BANK))
	return EstateMechanic.name_of(state, lender).capitalize()


static func bank_name(state: GameState, bank: String) -> String:
	return "Bank of %s" % state.countries[bank].map_name.trim_suffix(" Company")   ## A bank is named after the place.


# --- Who lends ---

static func offers(state: GameState, country: Country) -> Dictionary:
	## Lender -> the coins it would lend now, in the order they are asked.
	var result := {}
	for id: String in country.estates:
		if state.estate_rules.estates[id].get("lends", false) and country.estates[id].satisfaction >= state.estate_rules.rules.helps_above:
			result[id] = country.estates[id].purse * state.debt_rules.estates.share
	if _hospital_lends_to(state, country):
		result.hospital = minf(state.hospital.chest, chest_worth(state) * state.debt_rules.hospital.of_all - country.debts.get("hospital", 0.0))
	for id: String in state.banks:
		if bank_problem(state, id, country) == "":
			result[BANK + id] = minf(state.banks[id].coins, bank_worth(state, id) * state.debt_rules.banks.of_all - country.debts.get(BANK + id, 0.0))
	for lender: String in result.keys():
		if result[lender] < 1.0:
			result.erase(lender)
	return result


static func missing_institutions(state: GameState, lender: Country, country: Country) -> Array:
	## What a native nation has yet to embrace before a lender among the colonizers trusts it with coins.
	if lender.style != "colonizer" or country.style != "native":
		return []
	return state.debt_rules.western.institutions.filter(func(id: String) -> bool: return not country.embraced.has(id))


static func institutions_asked(state: GameState) -> String:
	return Chronicle.join_words(state.debt_rules.western.institutions.map(func(id: String) -> String: return InstitutionMechanic.about(state, id).name))


static func shut_out(state: GameState, country: Country) -> String:
	## Which lenders wait for institutions, for the Debt part of the State tab, or "".
	var names: Array[String] = []
	for bank: String in state.banks:
		if not missing_institutions(state, state.countries[bank], country).is_empty():
			names.append("the " + bank_name(state, bank))
	var keeper := HospitalMechanic.country(state)
	if keeper != null and not missing_institutions(state, keeper, country).is_empty():
		names.append("Saint Orlane")
	if names.is_empty():
		return ""
	var missing := missing_institutions(state, keeper if keeper != null else state.countries[state.banks.keys()[0]], country)
	return "To borrow from %s, embrace %s in the Learning tab." % [Chronicle.join_words(names),
		Chronicle.join_words(missing.map(func(id: String) -> String: return InstitutionMechanic.about(state, id).name))]


static func bank_problem(state: GameState, bank: String, country: Country) -> String:
	## Why a bank does not lend to a country, or "".
	var entry: Dictionary = state.banks[bank]
	if state.countries[bank].provinces.is_empty() or now(state) < entry.closed_until:
		return "It is closed."
	if bank == country.id:
		return ""
	if not missing_institutions(state, state.countries[bank], country).is_empty():
		return "It lends to native nations once they have embraced %s." % institutions_asked(state)
	if entry.policy == "nobody":
		return "It lends to nobody abroad."
	if WarMechanic.at_war(state, bank, country.id) or state.rivals.get(bank, "") == country.id or state.countries[bank].embargoes.has(country.id):
		return "It does not lend to enemies, rivals or nations under embargo."
	if entry.policy == "friends" and DiplomacyMechanic.standing(state, bank, country.id) < state.debt_rules.banks.friends_from:
		return "It lends only to friends."
	return ""


static func bank_worth(state: GameState, bank: String) -> float:
	## What it holds and what others owe it.
	return state.banks[bank].coins + lent(state, BANK + bank)


static func chest_worth(state: GameState) -> float:
	return state.hospital.chest + lent(state, "hospital")


static func lent(state: GameState, lender: String) -> float:
	var sum := 0.0
	for country: Country in state.countries.values():
		sum += country.debts.get(lender, 0.0)
	return sum


static func _hospital_lends_to(state: GameState, country: Country) -> bool:
	## Never for a war of the borrower's own making, and never to those who attacked it or did not pay.
	var keeper := HospitalMechanic.country(state)
	if keeper == null or keeper == country or state.hospital.get("foes", {}).has(country.id) or not missing_institutions(state, keeper, country).is_empty():
		return false
	return not WarMechanic.wars_of(state, country.id).any(func(war: Dictionary) -> bool: return country.id in war.attackers)


# --- Borrowing and paying back ---

static func problem(state: GameState, country: Country) -> String:
	## Why nobody lends to it now, or "".
	var credit := country.credit
	if credit.income < 0.0:
		return "Lenders want to see your income of the first month."
	if now(state) < credit.barred_until:
		return "You refused to pay your debts. Nobody lends to you for another %d months." % (credit.barred_until - now(state))
	if now(state) < credit.easy_until:
		return "You asked for new terms. Nobody lends to you for another %d months." % (credit.easy_until - now(state))
	if credit.officials < state.debt_rules.officials_paid:
		return "Lenders want a state that pays its officials. Yours had %d%% of their pay over the last year. Lenders ask for %d%%." % [floori(credit.officials * 100.0), roundi(state.debt_rules.officials_paid * 100.0)]
	return ""


static func available(state: GameState, country: Country) -> float:
	## Coins it could borrow now.
	if problem(state, country) != "":
		return 0.0
	var sum := 0.0
	var from := offers(state, country)
	for lender: String in from:
		sum += from[lender]
	return maxf(0.0, minf(sum, most(state, country) - owed(country)))


static func after_borrowing(state: GameState, country: Country, coins: float) -> Dictionary:
	## The debts it would have.
	var debts := country.debts.duplicate()
	var from := offers(state, country)
	for lender: String in from:
		var part := minf(coins, from[lender])
		if part <= 0.0:
			continue
		debts[lender] = debts.get(lender, 0.0) + part
		coins -= part
	return debts


static func borrow(state: GameState, country: Country, coins: float) -> void:
	coins = minf(coins, available(state, country))
	if coins < 1.0:
		return
	var debts := after_borrowing(state, country, coins)
	for lender: String in debts:
		_move(state, country, lender, -(debts[lender] - country.debts.get(lender, 0.0)))
	country.debts = debts
	country.note_money("Loans", coins)
	country.credit.rate = rate_for(state, country, owed(country))


static func repay(state: GameState, country: Country, coins: float) -> void:
	## Everyone gets back the same share.
	var all := owed(country)
	coins = minf(minf(coins, all), maxf(0.0, country.treasury))
	if coins <= 0.0:
		return
	for lender: String in country.debts.keys():
		var part: float = country.debts[lender] * coins / all
		_move(state, country, lender, part)
		country.debts[lender] -= part
		if country.debts[lender] < 0.5:
			country.debts.erase(lender)
	country.note_money("Debt paid back", -coins)
	country.credit.arrears = maxf(0.0, country.credit.arrears - coins)
	if country.credit.arrears <= 0.0:
		country.credit.pledged = false
	country.credit.rate = rate_for(state, country, owed(country))


static func _move(state: GameState, country: Country, lender: String, coins: float) -> void:
	## Gives a lender coins, or takes them if below 0.
	if lender == "hospital":
		state.hospital.chest += coins
	elif lender.begins_with(BANK):
		if state.banks.has(lender.trim_prefix(BANK)):
			state.banks[lender.trim_prefix(BANK)].coins += coins
	elif country.estates.has(lender):
		country.estates[lender].purse += coins


# --- Each month ---

static func hand_over_tariffs(state: GameState) -> void:
	## Runs once the merchants have paid, and before the state can spend it.
	for country: Country in state.countries.values():
		if not country.credit.pledged:
			continue
		var coins := minf(minf(country.budget.get("Tariffs", 0.0) + country.budget.get("Export duties", 0.0) + country.budget.get("Market dues", 0.0), country.credit.arrears), maxf(0.0, country.treasury))
		if coins > 0.0:
			repay(state, country, coins)


static func cover(state: GameState, country: Country, cost: float) -> void:
	## The standing order to borrow for officials. It never goes above the lowest band.
	if not country.credit.cover or country.treasury >= cost:
		return
	var room: float = state.debt_rules.bands.values()[0].months * income(country) - owed(country)
	borrow(state, country, minf(cost - maxf(0.0, country.treasury), room))


static func pay(state: GameState) -> void:
	## Runs after the state has paid everyone else.
	for bank: String in state.banks:
		state.banks[bank].earned = 0.0
	state.hospital.interest = 0.0
	for country: Country in state.countries.values():
		if country.debts.is_empty():
			country.credit.paid = 0.0
		elif country.provinces.is_empty():
			_lose(state, country)
		else:
			_pay_interest(state, country)


static func _pay_interest(state: GameState, country: Country) -> void:
	var credit := country.credit
	if state.calendar.month == 1 or credit.rate <= 0.0:
		credit.rate = rate_for(state, country, owed(country))
	var due := {}
	var sum := 0.0
	for lender: String in country.debts:
		if lender.begins_with(BANK) and WarMechanic.at_war(state, country.id, lender.trim_prefix(BANK)):
			continue   ## Nobody pays an enemy. It goes on after the war.
		due[lender] = country.debts[lender] * _rate_of(state, country, lender, credit.rate) / 12.0
		sum += due[lender]
	var paid := clampf(country.treasury, 0.0, sum)
	credit.paid = paid
	if sum <= 0.0:
		return
	country.note_money("Interest", -paid)
	for lender: String in due:
		_receive_interest(state, country, lender, due[lender] * paid / sum)
		country.debts[lender] += due[lender] * (1.0 - paid / sum)
	var month := now(state)
	credit.missed = credit.missed.filter(func(when: int) -> bool: return month - when < 12)
	if paid < sum * 0.99:
		credit.arrears += sum - paid
		credit.missed.append(month)
		if credit.missed.size() == 1:
			state.log_event(country.id, "The treasury could not pay the interest on its debts. %d missed payments in a year bring the lenders to the door." % int(state.debt_rules.missed.in_a_year), "debt", country.capital)
	if credit.missed.size() >= int(state.debt_rules.missed.in_a_year) and month >= credit.next_visit:
		credit.next_visit = month + int(state.debt_rules.missed.again_months)
		credit.missed = []
		EventMechanic.fire(state, country, "cannot_pay", country.first_people, country.capital, {"debt": roundi(owed(country))})


static func _receive_interest(state: GameState, country: Country, lender: String, coins: float) -> void:
	if lender == "hospital":
		var keeper := HospitalMechanic.country(state)
		if keeper == null:
			return
		keeper.note_money("Interest received", coins)
		state.hospital.interest += coins
	elif lender.begins_with(BANK):
		var bank := lender.trim_prefix(BANK)
		var share: float = state.debt_rules.banks.treasury
		state.countries[bank].note_money("Interest received", coins * share)
		state.banks[bank].coins += coins * (1.0 - share)
		state.banks[bank].earned += coins
	else:
		_move(state, country, lender, coins)


static func count_income(state: GameState) -> void:
	## At the end of the month: what lenders look at.
	for country: Country in state.countries.values():
		var sum := 0.0
		for line: String in state.debt_rules.regular:
			sum += maxf(0.0, country.budget.get(line, 0.0))
		country.credit.income = sum if country.credit.income < 0.0 else lerpf(country.credit.income, sum, 1.0 / 12.0)
		country.credit.officials = lerpf(country.credit.officials, country.officials_paid, 1.0 / 12.0)


# --- When a nation cannot pay ---

static func settle(state: GameState, country: Country, answer: String) -> void:
	## Its choice when the lenders stand at the door.
	var rules: Dictionary = state.debt_rules.missed
	match answer:
		"terms":
			country.credit.easy_until = now(state) + int(rules.new_terms.years) * 12
			country.credit.rate = rate_for(state, country, owed(country))
			DiplomacyMechanic.lose_trust(state, country.id, rules.new_terms.trust, "asked its lenders for new terms")
		"pledge":
			country.credit.pledged = true
		"refuse":
			country.credit.barred_until = now(state) + int(rules.refused.years) * 12
			DiplomacyMechanic.lose_trust(state, country.id, rules.refused.trust, "refused to pay its debts")
			_lose(state, country)


static func _lose(state: GameState, country: Country) -> void:
	## Its lenders never see their coins again.
	var alive := not country.provinces.is_empty()
	var refused: Dictionary = state.debt_rules.missed.refused
	for lender: String in country.debts:
		if lender == "hospital":
			if alive:
				state.hospital.get_or_add("foes", {})[country.id] = true
		elif lender.begins_with(BANK):
			var bank := lender.trim_prefix(BANK)
			if alive:
				DiplomacyMechanic.remember(state, bank, country.id, "Refused to pay its debts", -float(refused.standing))
			_bank_loses(state, bank, country.debts[lender])
		elif alive and country.estates.has(lender):
			EstateMechanic.remember(state, country.estates[lender], "You refused to pay your debts", refused.estates)
			EstateDeals.enrage(state, country.estates[lender], int(state.estate_rules.rules.furious_months))
	country.debts = {}
	country.credit.arrears = 0.0
	country.credit.pledged = false
	country.credit.missed = []
	country.credit.rate = 0.0


static func _bank_loses(state: GameState, bank: String, coins: float) -> void:
	if not state.banks.has(bank):
		return
	var rules: Dictionary = state.debt_rules.banks
	var entry: Dictionary = state.banks[bank]
	var month := now(state)
	entry.losses = entry.losses.filter(func(loss: Dictionary) -> bool: return month - loss.month < rules.losses_years * 12)
	entry.losses.append({"month": month, "coins": coins})
	var lost := 0.0
	for loss: Dictionary in entry.losses:
		lost += loss.coins
	## Called while the debt still stands, so its worth includes the coins that are lost now.
	if month >= entry.closed_until and lost >= rules.fails * (bank_worth(state, bank) - coins + lost):
		entry.closed_until = month + int(rules.closed_years) * 12
		entry.losses = []
		var text := "The %s has closed. Its borrowers did not pay back %d coins, and nobody can borrow there for %d years." % [bank_name(state, bank), roundi(lost), int(rules.closed_years)]
		state.log_event(bank, text, "debt", state.countries[bank].capital)
		if bank != state.player:
			state.log_event(state.player, text, "debt", state.countries[bank].capital)


static func answer_lines(state: GameState, country: Country, answer: String) -> PackedStringArray:
	## What each choice does, for the card.
	var rules: Dictionary = state.debt_rules.missed
	var result := PackedStringArray()
	var trust: float = state.trust[country.id]
	match answer:
		"terms":
			var due := monthly(state, country, country.debts, country.credit.rate)
			result.append("Interest %d%% for %d years. %d → %d coins a month." % [roundi((rules.new_terms.interest - 1.0) * 100.0), int(rules.new_terms.years), roundi(due), roundi(due * rules.new_terms.interest)])
			result.append("No new loans for %d years." % int(rules.new_terms.years))
			result.append("Trust in your word -%d. %d → %d." % [int(rules.new_terms.trust), roundi(trust), roundi(maxf(0.0, trust - rules.new_terms.trust))])
		"pledge":
			result.append("Tariffs and market dues go to the lenders until the %d coins of missed interest are paid. They came to %d coins last month." % [
				roundi(country.credit.arrears), roundi(country.budget.get("Tariffs", 0.0) + country.budget.get("Export duties", 0.0) + country.budget.get("Market dues", 0.0))])
		"refuse":
			result.append("Debt %d → 0 coins. No new loans for %d years." % [roundi(owed(country)), int(rules.refused.years)])
			result.append("Trust in your word -%d. %d → %d." % [int(rules.refused.trust), roundi(trust), roundi(maxf(0.0, trust - rules.refused.trust))])
			for lender: String in country.debts:
				if lender == "hospital":
					result.append("The physicians of Saint Orlane no longer visit you.")
				elif lender.begins_with(BANK):
					var bank: Country = state.countries[lender.trim_prefix(BANK)]
					if bank != country:
						result.append("%s has a just cause for war. Standing -%d." % [bank.name, int(rules.refused.standing)])
				else:
					result.append("The %s harm you for %d months." % [EstateMechanic.name_of(state, lender), int(state.estate_rules.rules.furious_months)])
	return result


# --- When nations split and join ---

static func share_out(from: Country, to: Country, share: float) -> void:
	## A new nation takes its share of what was owed abroad. Estates lent to the old state.
	for lender: String in from.debts.keys():
		if from.estates.has(lender):
			continue
		to.debts[lender] = to.debts.get(lender, 0.0) + from.debts[lender] * share
		from.debts[lender] *= 1.0 - share


static func join(from: Country, to: Country) -> void:
	for lender: String in from.debts:
		to.debts[lender] = to.debts.get(lender, 0.0) + from.debts[lender]
	from.debts = {}


# --- Computer nations ---

static func rule(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Once a month: borrow for a war, for hunger or to build, and pay back what is left over.
	var rules: Dictionary = state.debt_rules.rulers
	var costs := RulerMechanic.monthly_costs(country)
	var saved := RulerMechanic.months_saved(country)
	if not WarMechanic.wars_of(state, country.id).is_empty():
		if saved < rules.war_months:
			borrow(state, country, costs * rules.war_months - country.treasury)
		return
	if saved < rules.hunger_months and FoodMechanic.aid_is_wanted(state, country):
		borrow(state, country, costs * rules.hunger_months - country.treasury)
		return
	if country.debts.is_empty():
		var spare := income(country) - costs
		if state.calendar.month == 1 and saved >= 1.0 and income(country) >= costs * rules.invests and ruler.saves * costs - country.treasury > spare * rules.patience_months:
			borrow(state, country, income(country) * rules.invest_months)
	elif saved > ruler.saves * rules.repays_above:
		repay(state, country, country.treasury - costs * ruler.saves * rules.repays_above)
