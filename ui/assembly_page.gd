class_name AssemblyPage
extends VBoxContainer
## The assembly of the player's country: when it meets, what it will vote on, how the vote would go today,
## and what the ruler can do about it.

signal order(action: Callable)

var state: GameState
var _chosen := 0        ## Which issue is open.
var _dissolving := false


func refresh() -> void:
	Style.clear(self)
	var country: Country = state.countries[state.player]
	if not AssemblyMechanic.exists(country):
		add_child(Style.wrapped("There is no assembly here. The ruler changes laws and taxes alone, and each estate's satisfaction moves with its opinion.", Style.TEXT))
		return
	if country.assembly.is_empty():
		add_child(Style.wrapped("The %s has not been called yet. The first date is set within a month." % country.assembly_name, Style.TEXT))
		return
	add_child(Style.wrapped(_when(country), Style.TEXT))
	_show_seats(country)
	var issues := AssemblyMechanic.issues_of(country)
	_chosen = clampi(_chosen, 0, maxi(issues.size() - 1, 0))
	add_child(Style.heading("Issues"))
	if issues.is_empty():
		add_child(Style.wrapped("The estates have not said what they will raise. They do so a year before a meeting.", Style.TEXT))
	else:
		_show_issues(country, issues)
	if country.assembly.yours.is_empty():
		add_child(Style.wrapped("You may bring one issue. Choose a law on the Laws page, a higher tax in the Estates tab, or a trade policy in the Trade tab."))
	if not issues.is_empty():
		_show_issue(country, issues[_chosen])
	if country.assembly.opened:
		_show_dissolving(country)
	elif country.assembly.next < 0 or country.assembly.next > PoliticsMechanic.months(state) + int(state.assembly_rules.rules.call_months):
		_add_order(self, "Call a meeting in %d months" % int(state.assembly_rules.rules.call_months), func() -> String: return Commands.call_assembly(state, state.player))
	_show_record(country)


func _when(country: Country) -> String:
	var assembly := country.assembly
	var now := PoliticsMechanic.months(state)
	var text := "The %s meets %s. " % [country.assembly_name, state.laws.meetings[country.meeting_law].name.to_lower()]
	if assembly.opened:
		text += "It is sitting now and votes in %s." % _months(assembly.until - now)
	elif assembly.next < 0:
		text += "No meeting is planned."
	else:
		text += "The next meeting opens in %s, in %s." % [_months(assembly.next - now), _date(assembly.next)]
	if assembly.no_rises:
		text += " No tax can rise until it has met again."
	return text


func _months(count: int) -> String:
	if count >= 24:
		return "%d years" % (count / 12) + (" and %d months" % (count % 12) if count % 12 > 1 else "")
	return "1 month" if count == 1 else "%d months" % maxi(count, 0)


func _date(month: int) -> String:
	## Months are counted from 1, so December is the last of its year.
	return str((month - 1) / 12)


func _table(titles: Array, figures_from := 1) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = titles.size()
	Style.ledger(grid, true, figures_from)
	for title: String in titles:
		grid.add_child(Style.label(title))
	add_child(grid)
	return grid


func _show_seats(country: Country) -> void:
	add_child(Style.heading("Seats"))
	add_child(Style.wrapped("%s has seats." % state.assembly_rules.seats[country.seats].name if country.seats == "householders" else "%s have seats." % state.assembly_rules.seats[country.seats].name))
	var shares := AssemblyMechanic.seats(state, country)
	var colors := {}
	for id: String in shares:
		colors[id] = state.estate_rules.estates[id]
	var bar := CultureBar.new()
	add_child(bar)
	bar.show_people(shares, colors)
	var grid := _table(["Estate", "Seats", "Satisfaction"])
	var ids := shares.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return shares[a] > shares[b])
	for id: String in ids:
		grid.add_child(EstatesPanel._named(_title(id), Color(state.estate_rules.estates[id].color)))
		grid.add_child(Style.label("%d%%" % roundi(shares[id] * 100.0)))
		grid.add_child(Style.label(str(roundi(country.estates[id].satisfaction)), EstatesPanel._color_of(country.estates[id].satisfaction)))


func _show_issues(country: Country, issues: Array[Dictionary]) -> void:
	var grid := _table(["Issue", "From", "For", "Your side"], 2)
	for i in issues.size():
		var issue := issues[i]
		var count := AssemblyMechanic.tally(state, country, issue)
		var button := Style.small(Style.button(AssemblyMechanic.title(state, issue), func() -> void:
			_chosen = i
			refresh.call_deferred()))
		button.toggle_mode = true
		button.button_pressed = i == _chosen
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.x = 270
		grid.add_child(button)
		grid.add_child(Style.label("You" if issue.by == "" else _title(issue.by)))
		grid.add_child(Style.label("%d%%" % roundi(count.yes * 100.0)))
		grid.add_child(Style.label("Veto" if issue.veto else ["Against", "None", "For"][issue.side + 1]))


func _show_issue(country: Country, issue: Dictionary) -> void:
	add_child(Style.heading(AssemblyMechanic.title(state, issue)))
	add_child(Style.wrapped(_about(country, issue), Style.TEXT))
	var count := AssemblyMechanic.tally(state, country, issue)
	var grid := _table(["Estate", "Seats", "Opinion", "Trust", "Deal", "For"])
	for id: String in count.estates:
		var part: Dictionary = count.estates[id]
		grid.add_child(EstatesPanel._named(_title(id), Color(state.estate_rules.estates[id].color)))
		grid.add_child(Style.label("%d%%" % roundi(part.seats * 100.0)))
		grid.add_child(_signed(part.opinion))
		grid.add_child(_signed(part.trust))
		grid.add_child(_signed(part.deal))
		grid.add_child(Style.label("%d%%" % roundi(part.yes * 100.0)))
	for text: String in ["All", "100%", "", "", "", "%d%%" % roundi(count.yes * 100.0)]:
		grid.add_child(Style.label(text))
	add_child(Style.wrapped("If the vote were today, it would %s. %s" % ["pass" if AssemblyMechanic.passes(count) else "fail",
		"Trust is their satisfaction above or below 50. It counts because you have taken a side." if issue.side != 0 else "Take a side, and their satisfaction above or below 50 counts too."]))
	var index := _chosen
	if issue.by == "":
		if issue.deals.is_empty():
			_add_order(self, "Withdraw it", func() -> String: return Commands.withdraw_issue(state, state.player))
	else:
		var row := HFlowContainer.new()
		add_child(row)
		for choice: Array in [["Support it", 1, false], ["Take no side", 0, false], ["Oppose it", -1, false], ["Veto it if it passes", -1, true]]:
			if choice[2] and not country.veto:
				continue
			var button := _add_order(row, choice[0], func() -> String: return Commands.take_side(state, state.player, index, choice[1], choice[2]))
			button.toggle_mode = true
			button.set_pressed_no_signal(issue.side == choice[1] and issue.veto == choice[2])
			button.disabled = not issue.deals.is_empty() and issue.side != choice[1]
		if country.veto:
			add_child(Style.wrapped("A veto costs its backers %d satisfaction." % absi(int(state.assembly_rules.rules.vetoed * 1.5))))
	if issue.side != 0:
		_show_deals(country, issue, index, count)


func _about(country: Country, issue: Dictionary) -> String:
	## What passing it would do.
	match issue.asks:
		"law":
			return "%s It is now: %s." % [state.laws[issue.kind][issue.law].description, state.laws[issue.kind][PoliticsMechanic.current(state, country, issue.kind)].name]
		"taxes", "rise":
			var lines: Array[String] = []
			var rates := AssemblyMechanic.rates_of(issue)
			for id: String in rates:
				var estate: Dictionary = country.estates[id]
				var before := country.tax_on(id)
				var coins: float = estate.taxable * estate.control * (rates[id] - before)
				lines.append("Tax on %s %+d%%: %d%% → %d%%. Income %s%s coins a month." % [EstateMechanic.name_of(state, id), roundi((rates[id] - before) * 100.0),
					roundi(before * 100.0), roundi(rates[id] * 100.0), "+" if coins > 0.0 else "", Style.number(coins)])
			if issue.asks == "rise" and AssemblyMechanic.is_poor(country):
				lines.append("The treasury is nearly empty. Every opinion %+d." % int(state.assembly_rules.rules.empty_treasury))
			return "\n".join(lines)
		"privilege", "end_privilege":
			var about: Dictionary = state.estate_rules.estates[issue.estate].privileges[issue.privilege]
			var text: String = about.description
			var sign := 1.0 if issue.asks == "privilege" else -1.0
			for effect: String in about.effects:
				text += " %s %+d%%." % [state.estate_rules.effect_words[effect], roundi(about.effects[effect] * 100.0 * sign)]
			return text
		"client":
			var land: Array = issue.plan.provinces.map(func(id: String) -> String: return state.provinces[id].name)
			return "It would hold %s. %s" % [Chronicle.join_words(land), state.client_rules.types[issue.plan.type].effect]
		"trade":
			var policy := TradePolicyMechanic.wanted_by(country, issue)
			var words := Chronicle.join_words(TradePolicyMechanic.differences(state, TradePolicyMechanic.policy_of(country), policy))
			return "Changes: %s.\n%s" % [words, "\n".join(TradePolicyMechanic.effect_lines(state, country, policy))]
		"granary":
			return "State granaries give bread to those who cannot pay. This lasts until the next meeting."
		"subsidy":
			return "%s It stays until the next meeting." % state.food_rules.subsidies[issue.level].text
	return ""


func _show_deals(country: Country, issue: Dictionary, index: int, count: Dictionary) -> void:
	add_child(Style.heading("Deals"))
	add_child(Style.wrapped("A deal moves an estate %d points towards your side in this vote. One for each estate." % int(state.assembly_rules.rules.deal)))
	for id: String in count.estates:
		add_child(Style.label(_title(id), Style.TEXT))
		if issue.deals.has(id):
			add_child(Style.wrapped("The deal is made.", Style.GOOD))
			continue
		var row := HFlowContainer.new()
		add_child(row)
		var price := AssemblyMechanic.deal_price(state, country, id)
		var pay := _small_order(row, "Pay %s coins" % Style.number(price), func() -> String: return Commands.make_deal(state, state.player, index, id, "coins"))
		pay.disabled = country.treasury < price
		var promise := AssemblyMechanic.deal_promise(state, country, id, issue)
		if not promise.is_empty():
			var button := _small_order(row, "Promise: %s" % EstateDeals.demand_text(state, promise), func() -> String: return Commands.make_deal(state, state.player, index, id, "promise"))
			button.tooltip_text = "You have %d years to keep it. A broken promise costs %d satisfaction." % [int(state.estate_rules.rules.promise_years), absi(int(state.estate_rules.rules.promise_broken))]
		for privilege: String in state.estate_rules.estates[id].privileges:
			var about: Dictionary = state.estate_rules.estates[id].privileges[privilege]
			if about.has("law") or country.estates[id].privileges.has(privilege) or (issue.get("privilege", "") == privilege and issue.estate == id):
				continue
			var button := _small_order(row, "Give: %s" % about.name, func() -> String: return Commands.make_deal(state, state.player, index, id, "privilege", privilege))
			button.tooltip_text = about.description


func _show_dissolving(country: Country) -> void:
	add_child(Style.heading("Dissolve the %s" % country.assembly_name))
	if not _dissolving:
		var open := Style.button("What would it cost?", func() -> void:
			_dissolving = true
			refresh.call_deferred())
		open.size_flags_horizontal = SIZE_SHRINK_BEGIN
		add_child(open)
		return
	var effects := AssemblyMechanic.if_dissolved(state, country)
	var grid := _table(["Effect", "Change", "Now", "After"])
	for id: String in effects.satisfaction:
		var both: Array = effects.satisfaction[id]
		for text: String in ["%s satisfaction" % _title(id), "%d" % (roundi(both[1]) - roundi(both[0])), str(roundi(both[0])), str(roundi(both[1]))]:
			grid.add_child(Style.label(text, Style.BAD if text.begins_with("-") else Style.TEXT))
	for cell: Array in [["Militancy of all free people", "%+.1f" % effects.militancy], ["Chance of a rebellion within a year", "%+d%%" % roundi(effects.chance * 100.0)]]:
		grid.add_child(Style.label(cell[0]))
		grid.add_child(Style.label(cell[1], Style.BAD))
		grid.add_child(Style.label(""))
		grid.add_child(Style.label(""))
	add_child(Style.wrapped("Every issue falls. No tax can rise until it meets again. If that takes more than %d years, militancy rises by %.1f a year." % [
		int(state.assembly_rules.rules.dissolve.patience_months / 12.0), state.assembly_rules.rules.dissolve.angry_yearly]))
	var button := Style.button("Dissolve the %s" % country.assembly_name, func() -> void:
		_dissolving = false
		order.emit.call_deferred(func() -> String: return Commands.dissolve_assembly(state, state.player)))
	button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(Style.seal(button))


func _show_record(country: Country) -> void:
	if country.assembly.record.is_empty():
		return
	add_child(Style.heading("Last meeting"))
	var grid := _table(["Issue", "Result", "For"])
	for line: Dictionary in country.assembly.record:
		grid.add_child(Style.label(line.title))
		grid.add_child(Style.label(line.result))
		grid.add_child(Style.label("%d%%" % roundi(line.yes * 100.0)))


# --- Small helpers ---

func _add_order(to: Container, text: String, action: Callable) -> Button:
	## Deferred, because the order rebuilds the page that holds the button.
	var button := Style.button(text, func() -> void: order.emit.call_deferred(action))
	button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	to.add_child(button)
	return button


func _small_order(to: Container, text: String, action: Callable) -> Button:
	return Style.small(_add_order(to, text, action))


func _title(id: String) -> String:
	var name := EstateMechanic.name_of(state, id)
	return name.left(1).to_upper() + name.substr(1)


static func _signed(value: float) -> Label:
	var shown := roundi(value)
	return Style.label("%+d" % shown if shown != 0 else "0", Style.TEXT if shown == 0 else (Style.GOOD if shown > 0 else Style.BAD))
