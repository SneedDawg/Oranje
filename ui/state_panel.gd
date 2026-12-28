class_name StatePanel
extends VBoxContainer
## The player's taxes, granary, budget and people. Laws have their own panel.

signal order(action: Callable)
signal estates_opened
signal ledger_opened
signal event_opened   ## The player wants to see the choice that is waiting.

var state: GameState
var _title := Style.label("", Style.TEXT, 22)
var _decisions := VBoxContainer.new()
var _taxes := Style.wrapped("", Style.TEXT)
var _granary := CheckButton.new()
var _granary_note := Style.wrapped("")
var _subsidies := HFlowContainer.new()
var _subsidy_buttons := {}   ## Level -> Button.
var _subsidy_note := Style.wrapped("")
var _debt := Style.wrapped("", Style.TEXT)
var _debt_problem := Style.wrapped("", Style.BAD)
var _coins := HSlider.new()   ## How much to borrow or pay back.
var _borrow: Button
var _repay: Button
var _terms := Style.wrapped("")
var _cover := CheckButton.new()
var _bank := VBoxContainer.new()
var _settlement := Style.wrapped("", Style.TEXT)
var _control := Style.wrapped("", Style.TEXT)
var _rails := VBoxContainer.new()
var _rails_on := CheckButton.new()
var _rails_note := Style.wrapped("", Style.TEXT)
var _odd_jobs := Style.wrapped("", Style.TEXT)
var _spending := SpendingBox.new()
var _budget := GridContainer.new()
var _bar := CultureBar.new()
var _people := GridContainer.new()
var _looked_at := ""  ## The decision the player is reading.
var _naming := ConfirmationDialog.new()
var _new_name := LineEdit.new()
var _renamed := ""   ## The culture being renamed.


func _init() -> void:
	add_child(_title)
	add_child(_decisions)
	add_child(Style.heading("Taxes"))
	add_child(_taxes)
	var estates := Style.button("Change taxes", func() -> void: estates_opened.emit())
	estates.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(estates)
	_add_debt()
	add_child(Style.heading("Food"))
	_granary.text = "State granaries give bread to those who cannot pay"
	_granary.focus_mode = Control.FOCUS_NONE
	_granary.toggled.connect(func(on: bool) -> void:
		order.emit(func() -> String: return Commands.set_granary(state, state.player, on)))
	add_child(_granary)
	add_child(_granary_note)
	add_child(Style.heading("Settlement"))
	add_child(_settlement)
	add_child(Style.heading("Control"))
	add_child(_control)
	_rails.add_child(Style.heading("Railways"))
	_rails_on.text = "Relay railways with steel"
	_rails_on.focus_mode = Control.FOCUS_NONE
	_rails_on.toggled.connect(func(on: bool) -> void:
		order.emit(func() -> String: return Commands.relay_railways(state, state.player, on)))
	_rails.add_child(_rails_on)
	_rails.add_child(_rails_note)
	add_child(_rails)
	add_child(Style.heading("Work"))
	add_child(_odd_jobs)
	add_child(Style.heading("Spending"))
	_spending.order.connect(func(action: Callable) -> void: order.emit(action))
	add_child(_spending)
	add_child(Style.label("Food subsidy", Style.TEXT))
	add_child(_subsidies)
	add_child(_subsidy_note)
	add_child(Style.heading("Last month's budget"))
	_budget.columns = 2
	Style.ledger(_budget, false)
	add_child(_budget)
	add_child(Style.heading("People"))
	add_child(_bar)
	_people.columns = 3
	Style.ledger(_people, false)
	add_child(_people)
	var ledger := Style.small(Style.button("Graphs of the country", func() -> void: ledger_opened.emit()))
	ledger.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(ledger)
	_naming.title = "Name this people"
	_new_name.max_length = 24
	_naming.add_child(_new_name)
	_naming.register_text_enter(_new_name)
	_naming.confirmed.connect(func() -> void:
		var culture := _renamed
		var chosen := _new_name.text
		order.emit(func() -> String: return Commands.rename_culture(state, culture, chosen)))
	add_child(_naming)


static func tax_text(state: GameState, country: Country) -> String:
	## Such as "All estates 10%" or "Gentry 5%, farmers 12%".
	var rates := {}
	for id: String in country.estates:
		rates.get_or_add(roundi(country.tax_on(id) * 100.0), []).append(EstateMechanic.name_of(state, id))
	if rates.size() == 1:
		return "All estates %d%%" % rates.keys()[0]
	var parts: Array[String] = []
	for rate: int in rates:
		parts.append("%s %d%%" % [Chronicle.join_words(rates[rate]), rate])
	return ". ".join(parts.map(func(part: String) -> String: return part.left(1).to_upper() + part.substr(1)))


func refresh() -> void:
	var country: Country = state.countries[state.player]
	_title.text = country.name
	_show_decisions(country)
	_taxes.text = tax_text(state, country)
	_show_debt(country)
	_granary.set_pressed_no_signal(country.granary_open)
	var grain := FoodMechanic.state_grain_of(country)
	_granary_note.text = "%s grain in %d granaries, food for everyone for %.1f months. They buy while grain costs its usual price or less, and sell when it runs short or costs %d%% of that. The Buildings page of a province builds them, one for each area." % [
		Style.number(grain), country.provinces.filter(func(place: Province) -> bool: return place.granary > 0).size(), grain / maxf(state.population_of(country.id), 1.0), roundi(state.food_rules.stores.state_sells_above * 100.0)]
	_show_subsidies(country)
	_spending.state = state
	_spending.refresh()
	_settlement.text = "Attracting settlers to %s." % state.provinces[country.settlement_province].name \
		if country.settlement_province != "" else "Not attracting settlers. Choose a province to start."
	_settlement.text += "\nIn the last year %s people settled new land in your provinces and %s beyond the border. Border law: %s." % [
		Style.number(country.settled.get("home", 0.0)), Style.number(country.settled.get("beyond", 0.0)), state.laws.border[country.border_law].name]
	_control.text = _control_text(country)
	_show_rails(country)
	_show_odd_jobs(country)
	Style.clear(_budget)
	var total := 0.0
	for line: String in country.books():
		total += country.books()[line]
		_budget.add_child(Style.label(line))
		_budget.add_child(Style.label(Style.number(country.books()[line]), Style.GOOD if country.books()[line] >= 0.0 else Style.BAD))
	_budget.add_child(Style.label("Total", Style.QUIET))
	_budget.add_child(Style.label(Style.number(total)))

	var people := {}
	for province in state.provinces_of(state.player):
		var here := province.people_by("culture")
		for culture: String in here:
			people[culture] = people.get(culture, 0.0) + here[culture]
	for unit in state.units_of(state.player):
		people[unit.pop.culture] = people.get(unit.pop.culture, 0.0) + unit.pop.size
	_bar.show_people(people, state.cultures)
	Style.clear(_people)
	var everyone := state.population_of(state.player)
	for culture: String in people:
		_people.add_child(_culture_name(culture) if state.cultures[culture].has("born") else Style.label(state.cultures[culture].name, Style.on_paper(Color(state.cultures[culture].color))))
		_people.add_child(Style.label(Style.number(people[culture])))
		_people.add_child(Style.label("%d%%" % roundi(100.0 * people[culture] / everyone)))


func _add_debt() -> void:
	add_child(Style.heading("Debt"))
	add_child(_debt)
	add_child(_debt_problem)
	_coins.min_value = 0
	_coins.step = 50
	_coins.focus_mode = Control.FOCUS_NONE
	_coins.value_changed.connect(func(_value: float) -> void: _show_terms(state.countries[state.player]))
	add_child(_coins)
	var row := HFlowContainer.new()
	_borrow = Style.button("Borrow", func() -> void:
		order.emit(func() -> String: return Commands.borrow(state, state.player, _coins.value)))
	_repay = Style.button("Pay back", func() -> void:
		order.emit(func() -> String: return Commands.pay_back(state, state.player, _coins.value)))
	row.add_child(_borrow)
	row.add_child(_repay)
	add_child(row)
	add_child(_terms)
	_cover.text = "Borrow automatically when officials cannot be paid"
	_cover.focus_mode = Control.FOCUS_NONE
	_cover.toggled.connect(func(on: bool) -> void:
		order.emit(func() -> String: return Commands.cover_shortfalls(state, state.player, on)))
	add_child(_cover)
	add_child(_bank)


func _show_debt(country: Country) -> void:
	var owed := DebtMechanic.owed(country)
	var free := DebtMechanic.available(state, country)
	var lines := PackedStringArray()
	if owed < 1.0:
		lines.append("You owe nothing.")
	else:
		lines.append("You owe %s coins at %s%% a year: %s coins a month." % [Style.number(owed), String.num(country.credit.rate * 100.0, 1),
			Style.number(DebtMechanic.monthly(state, country, country.debts, country.credit.rate))])
		for lender: String in country.debts:
			lines.append("%s: %s coins" % [DebtMechanic.lender_name(state, country, lender), Style.number(country.debts[lender])])
	if not country.credit.missed.is_empty():
		lines.append("Missed payments in the last year: %d. At %d the lenders come to your door." % [country.credit.missed.size(), int(state.debt_rules.missed.in_a_year)])
	if country.credit.pledged:
		lines.append("Tariffs and market dues go to your lenders until %s coins of missed interest are paid." % Style.number(country.credit.arrears))
	if free >= 1.0:
		lines.append("Lenders offer up to %s coins more. A nation with your income of %s coins a month can owe %s." % [
			Style.number(free), Style.number(DebtMechanic.income(country)), Style.number(DebtMechanic.most(state, country))])
	var shut_out := DebtMechanic.shut_out(state, country)
	if shut_out != "":
		lines.append(shut_out)
	_debt.text = "\n".join(lines)
	_debt_problem.text = DebtMechanic.problem(state, country)
	if _debt_problem.text == "" and free < 1.0 and DebtMechanic.most(state, country) - owed < 1.0:
		_debt_problem.text = "You owe as much as lenders allow with your income."
	elif _debt_problem.text == "" and free < 1.0:
		_debt_problem.text = "No lender has coins for you now. Your own estates lend at %d satisfaction or more." % int(state.estate_rules.rules.helps_above)
	_debt_problem.visible = _debt_problem.text != ""
	_coins.max_value = maxf(ceilf(maxf(free, minf(owed, country.treasury)) / _coins.step) * _coins.step, _coins.step)
	_coins.visible = free >= 1.0 or owed >= 1.0
	_cover.set_pressed_no_signal(country.credit.cover)
	_show_terms(country)
	_show_bank(country)


func _show_terms(country: Country) -> void:
	## What borrowing the chosen amount would cost.
	var owed := DebtMechanic.owed(country)
	var coins := minf(_coins.value, DebtMechanic.available(state, country))
	var back := minf(_coins.value, minf(owed, maxf(0.0, country.treasury)))
	_borrow.text = "Borrow %s coins" % Style.number(coins)
	_borrow.disabled = coins < 1.0
	_borrow.visible = _coins.visible
	_repay.text = "Pay back %s coins" % Style.number(back)
	_repay.disabled = back < 1.0
	_repay.visible = owed >= 1.0
	_terms.visible = coins >= 1.0
	if coins >= 1.0:
		var after := DebtMechanic.after_borrowing(state, country, coins)
		var rate := DebtMechanic.rate_for(state, country, owed + coins)
		_terms.text = "Borrowing changes your interest from %s to %s coins a month, at %s%% a year on the whole debt. The debt stays until you pay it back." % [
			Style.number(DebtMechanic.monthly(state, country, country.debts, country.credit.rate)), Style.number(DebtMechanic.monthly(state, country, after, rate)), String.num(rate * 100.0, 1)]


func _show_bank(country: Country) -> void:
	## Only for a nation with a bank, and for the hospital.
	Style.clear(_bank)
	if state.banks.has(country.id):
		var bank: Dictionary = state.banks[country.id]
		_bank.add_child(Style.heading(DebtMechanic.bank_name(state, country.id)))
		_bank.add_child(Style.wrapped("It holds %s coins and has lent %s. It earned %s coins last month, half for the treasury and half for the bank." % [
			Style.number(bank.coins), Style.number(DebtMechanic.lent(state, DebtMechanic.BANK + country.id)), Style.number(bank.earned)], Style.TEXT))
		_add_borrowers(DebtMechanic.BANK + country.id)
		if bank.closed_until > PoliticsMechanic.months(state):
			_bank.add_child(Style.wrapped("It is closed for another %d months." % (bank.closed_until - PoliticsMechanic.months(state)), Style.BAD))
		var row := HFlowContainer.new()
		_bank.add_child(Style.label("It lends to", Style.TEXT))
		_bank.add_child(row)
		for policy: String in DebtMechanic.POLICIES:
			var button := Style.small(Style.button(DebtMechanic.POLICIES[policy], func() -> void:
				order.emit.call_deferred(func() -> String: return Commands.set_bank_policy(state, state.player, policy))))
			button.toggle_mode = true
			button.set_pressed_no_signal(bank.policy == policy)
			row.add_child(button)
	var keeper := HospitalMechanic.country(state)
	if keeper == country:
		_bank.add_child(Style.heading("The chest of the sailors"))
		_bank.add_child(Style.wrapped("It holds %s coins and has lent %s. Interest paid %s coins last month, all for the light and the wards." % [
			Style.number(state.hospital.chest), Style.number(DebtMechanic.lent(state, "hospital")), Style.number(state.hospital.interest)], Style.TEXT))
		_add_borrowers("hospital")


func _add_borrowers(lender: String) -> void:
	for other: Country in state.countries.values():
		if other.debts.get(lender, 0.0) >= 1.0:
			_bank.add_child(Style.wrapped("%s owes %s coins." % [other.name, Style.number(other.debts[lender])]))


func _show_subsidies(country: Country) -> void:
	if _subsidy_buttons.is_empty():
		var group := ButtonGroup.new()
		for level: String in state.food_rules.subsidies:
			var button := Style.small(Style.button(state.food_rules.subsidies[level].name, func() -> void:
				order.emit(func() -> String: return Commands.set_food_subsidy(state, state.player, level))))
			button.toggle_mode = true
			button.button_group = group
			_subsidy_buttons[level] = button
			_subsidies.add_child(button)
	for level: String in _subsidy_buttons:
		var entry: Dictionary = state.food_rules.subsidies[level]
		_subsidy_buttons[level].set_pressed_no_signal(level == country.food_subsidy)
		_subsidy_buttons[level].tooltip_text = entry.text
		if entry.share > 0.0:
			_subsidy_buttons[level].tooltip_text += "\nCost at today's prices: about %s coins a month." % Style.number(FoodMechanic.subsidy_cost(state, country, level))
	_subsidy_note.text = state.food_rules.subsidies[country.food_subsidy].text
	if country.food_subsidy != "none":
		_subsidy_note.text += " It cost %s coins last month. Those who lose it stay angry for up to %d months." % [Style.number(country.food_aid), int(state.food_rules.cut.months)]
	if country.aid_paid < 0.99:
		_subsidy_note.text += " The treasury could pay only %d%% of it." % roundi(country.aid_paid * 100.0)


func _show_decisions(country: Country) -> void:
	## The event that waits, the decisions that are open, then the answers given earlier.
	Style.clear(_decisions)
	if not country.event.is_empty():
		_decisions.add_child(Style.heading("An event waits"))
		var button := Style.button("Decide: %s" % EventMechanic.title(state, country, country.event), func() -> void: event_opened.emit())
		button.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_decisions.add_child(Style.seal(button))
	if not country.customs.is_empty():
		_decisions.add_child(Style.heading("Old customs"))
	for custom in country.customs:
		_decisions.add_child(Style.wrapped(CustomMechanic.text(state, custom), Style.TEXT))
	var listed := DecisionMechanic.listed(state, country)
	if not listed.is_empty():
		_decisions.add_child(Style.heading("Decisions"))
	for scope in listed:
		_show_decision(country, scope)
	if not country.answers.is_empty():
		_decisions.add_child(Style.heading("Your answers to events"))
	for key: String in country.answers:
		var record: Dictionary = country.answers[key]
		_decisions.add_child(Style.wrapped("%s, %s: %s." % [EventMechanic.title(state, country, record), record.date,
			EventMechanic.label(state, country, record, record.answer)], Style.TEXT))


func _show_decision(country: Country, scope: Dictionary) -> void:
	var key := EventMechanic.key_of(scope)
	var problem := DecisionMechanic.problem_with(state, country, scope)
	var button := Style.small(Style.button(DecisionMechanic.title(state, country, scope), func() -> void:
		_looked_at = "" if _looked_at == key else key
		refresh.call_deferred()))
	button.toggle_mode = true
	button.button_pressed = _looked_at == key
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_decisions.add_child(button)
	if _looked_at != key:
		return
	_decisions.add_child(Style.wrapped(DecisionMechanic.text(state, country, scope), Style.TEXT))
	for need in DecisionMechanic.needs(state, country, scope):
		_decisions.add_child(Style.wrapped("Needs: %s" % need.text, Style.GOOD if need.holds else Style.BAD))
	for line in DecisionMechanic.effect_lines(state, country, scope):
		_decisions.add_child(Style.wrapped(line, Style.TEXT))
	if problem != "" and not problem.begins_with("Needs:"):
		_decisions.add_child(Style.wrapped(problem, Style.BAD))
	var take := Style.button("Decide", func() -> void:
		order.emit(func() -> String: return Commands.take_decision(state, state.player, scope.id, DecisionMechanic.subject(scope))))
	take.disabled = problem != ""
	take.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_decisions.add_child(Style.seal(take))


func _show_odd_jobs(country: Country) -> void:
	var needing := 0.0
	var people := 0.0
	var worst := country.provinces[0] if not country.provinces.is_empty() else null
	for province in country.provinces:
		needing += province.odd_jobs_share * province.population()
		people += province.population()
		if province.odd_jobs_share > worst.odd_jobs_share:
			worst = province
	var share := needing / maxf(people, 1.0)
	_odd_jobs.text = "%d%% of your people depend on odd jobs." % roundi(share * 100.0)
	if worst != null and worst.odd_jobs_share > state.rules.work.odd_jobs_for_share:
		_odd_jobs.text += " It is worst in %s, where so many need them that they pay only %.2f coins a month. New farms and works there would help." % [worst.name, worst.odd_jobs_pay]
	_odd_jobs.add_theme_color_override("font_color", Style.BAD if share > state.rules.work.odd_jobs_for_share else Style.TEXT)


func _control_text(country: Country) -> String:
	var held := 0.0
	var people := 0.0
	for province in country.provinces:
		held += province.control * province.population()
		people += province.population()
	var text := "The state holds %d%% of its people from %s. Weak control cost %s coins of tax last month." % [
		roundi(100.0 * held / maxf(people, 1.0)), state.provinces[country.capital].name, Style.number(country.untaxed)]
	if country.officials_paid < 0.95:
		text += "\nOfficials have lately had only %d%% of their pay. They kept %s coins of tax for themselves last month, and control is slipping." % [
			roundi(country.officials_paid * 100.0), Style.number(country.pocketed)]
	text += "\nGovernors: %d. The country has %s gentry, enough for %d." % [GovernorMechanic.count(country),
		Style.number(GovernorMechanic.gentry_of(country)), GovernorMechanic.allowed(state, country)]
	return text


func _culture_name(culture: String) -> Button:
	## Cultures born during the game can be renamed.
	var button := Style.button(state.cultures[culture].name, func() -> void:
		_renamed = culture
		_new_name.text = state.cultures[culture].name
		_naming.popup_centered(Vector2i(320, 100))
		_new_name.grab_focus())
	button.tooltip_text = "Emerged in %d. Click to rename." % state.cultures[culture].born
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return button


func _show_rails(country: Country) -> void:
	## One order for every railway, with its whole price and when it would be done.
	_rails.visible = SteelMechanic.problem(state, country) == ""
	if not _rails.visible:
		return
	_rails_on.set_pressed_no_signal(country.steel_rails)
	var steel: Dictionary = state.public_works.roads[SteelMechanic.level(state) - 1]
	var iron: Dictionary = state.public_works.roads[SteelMechanic.level(state) - 2]
	var text := "Travel speed on railways %+d%%. %d → %d times that of open country.\nUpkeep %+d%%. %d → %d coins a month for each stretch.\nNew railways are laid in steel from the start: %s steel in place of %s bar iron." % [
		roundi((steel.speed / iron.speed - 1.0) * 100.0), iron.speed, steel.speed, roundi((steel.upkeep / iron.upkeep - 1.0) * 100.0), iron.upkeep, steel.upkeep,
		Style.number(steel.goods.steel), Style.number(iron.goods.bar_iron)]
	var plan := SteelMechanic.forecast(state, country)
	if plan.count == 0:
		text += "\nYou have no iron railways to relay."
	else:
		text += "\nIron railways to relay: %d. This takes about %s coins and %s steel, the busiest stretch first." % [plan.count, Style.number(plan.price), Style.number(plan.steel)]
		if plan.months < 0:
			text += "\nNo steel reaches your markets now. Work begins once it does."
		else:
			text += "\nAt the steel made and brought in now, done in about %s." % ("%d months" % plan.months if plan.months < 24 else "%d years" % roundi(plan.months / 12.0))
		if country.steel_rails:
			text += "\nStretches under way: %d." % SteelMechanic.under_way(country)
	_rails_note.text = text
