class_name TradePolicyPage
extends VBoxContainer
## The trade policy of the player's nation: what holds now, a draft to change, what the draft would do and who is for it,
## and one button that brings it to the assembly or orders it.

signal order(action: Callable)

var state: GameState
var _draft := {}          ## The policy being drawn up, or empty while it is the one in force.
var _kind := "protect"    ## What is chosen in the lists for a new rule.
var _good := ""
var _shown := ""          ## What the page was last built from, so that nothing vanishes under the mouse.


func refresh() -> void:
	var country: Country = state.countries[state.player]
	var now := TradePolicyMechanic.policy_of(country)
	if not _draft.is_empty() and TradePolicyMechanic.same(_draft, now):
		_draft = {}
	var signature := str([state.player, PoliticsMechanic.months(state), now, _draft, _kind, _good, country.assembly.get("yours", {}), country.estates.size()])
	if signature == _shown:
		return
	_shown = signature
	Style.clear(self)
	_show(country, now, now if _draft.is_empty() else _draft)


func _show(country: Country, now: Dictionary, policy: Dictionary) -> void:
	var rules: Dictionary = state.trade_policy_rules
	add_child(Style.heading("Trade policy"))
	var assembly := AssemblyMechanic.exists(country)
	add_child(Style.wrapped(("One general tariff and up to %d special rules. The %s votes on the whole policy. After a vote the estates raise no change for %d years." % [int(rules.most_rules), country.assembly_name, int(rules.again_years)]) if assembly
		else "One general tariff and up to %d special rules. You decide alone. Estates that lose by it are angrier than after a vote." % int(rules.most_rules)))
	var row := HFlowContainer.new()
	add_child(row)
	row.add_child(Style.label("General tariff", Style.TEXT))
	for level: String in state.rules.tariffs:
		var button := Style.small(Style.button(TradePolicyMechanic.percent(state.rules.tariffs[level]), _change.bind({"do": "tariff", "level": level}))) as Button
		button.toggle_mode = true
		button.set_pressed_no_signal(policy.tariff == level)
		row.add_child(button)
	for rule: Dictionary in policy.rules:
		var line := HBoxContainer.new()
		add_child(line)
		var known := TradePolicyMechanic.find(now, rule.kind, rule.what)
		var text := "%s %s" % [TradePolicyMechanic.rule_name(state, rule), "(new)" if known.is_empty() else "(%d years)" % TradePolicyMechanic.years_of(state, known)]
		var label := Style.label(text, Style.TEXT)
		label.tooltip_text = rules.rules[rule.kind].about
		label.mouse_filter = MOUSE_FILTER_STOP
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(label)
		line.add_child(Style.small(Style.button("Remove", _change.bind({"do": "end", "kind": rule.kind, "what": rule.what}))))
	if policy.rules.size() < int(rules.most_rules):
		_show_adding(country, policy)
	for good: String in country.boycotts:
		add_child(Style.wrapped("Boycott of %s: purchases -%s for %d more months." % [TradePolicyMechanic.good_name(state, good), TradePolicyMechanic.percent(rules.trouble.boycott.share), country.boycotts[good] - PoliticsMechanic.months(state)], Style.BAD))
	if not _draft.is_empty():
		_show_effects(country, now, policy)
	_show_estates(country, policy, assembly)
	if not _draft.is_empty():
		_show_orders(country, policy, assembly)


func _show_adding(country: Country, policy: Dictionary) -> void:
	var rules: Dictionary = state.trade_policy_rules
	var row := HBoxContainer.new()
	add_child(row)
	row.add_child(_list(TradePolicyMechanic.KINDS.map(func(kind: String) -> Array: return [kind, rules.rules[kind].name]), _kind, func(kind: String) -> void:
		_kind = kind
		refresh.call_deferred()))
	var choices: Array = []
	if _kind == "free_port":
		for center: String in state.markets:
			if state.provinces[center].owner == country.id:
				choices.append([center, state.provinces[center].name])
	else:
		for good: String in rules.excise_goods if _kind == "excise" else state.goods.keys():
			choices.append([good, state.goods[good].name])
	if choices.is_empty():
		row.add_child(Style.label("No market center stands on your land."))
		return
	if not choices.any(func(choice: Array) -> bool: return choice[0] == _good):
		_good = choices[0][0]
	row.add_child(_list(choices, _good, func(good: String) -> void:
		_good = good
		refresh.call_deferred()))
	var change := {"do": "add", "kind": _kind, "what": _good}
	var button := Style.small(Style.button("Add", _change.bind(change))) as Button
	var doubled := not TradePolicyMechanic.find(policy, _kind, _good).is_empty()
	var problem := "There is already such a rule." if doubled else TradePolicyMechanic.problem_with(state, country, TradePolicyMechanic.changed(policy, change))
	button.disabled = problem != ""
	button.tooltip_text = problem
	row.add_child(button)
	add_child(Style.wrapped(rules.rules[_kind].about))


func _show_effects(country: Country, now: Dictionary, policy: Dictionary) -> void:
	add_child(Style.heading("What this draft changes"))
	var words := Chronicle.join_words(TradePolicyMechanic.differences(state, now, policy))
	add_child(Style.wrapped("%s." % (words.left(1).to_upper() + words.substr(1)), Style.TEXT))
	for line in TradePolicyMechanic.effect_lines(state, country, policy):
		add_child(Style.wrapped(line, Style.TEXT))


func _show_estates(country: Country, policy: Dictionary, assembly: bool) -> void:
	if country.trade_stakes.is_empty():
		add_child(Style.wrapped("The estates give their views once the first month of trade is over."))
		return
	add_child(Style.heading("The estates"))
	var draft := not _draft.is_empty()
	var issue := AssemblyMechanic.with_votes({"asks": "trade", "tariff": policy.tariff, "rules": policy.rules}, 1)
	var count := AssemblyMechanic.tally(state, country, issue) if assembly and draft else {}
	var titles: Array = ["Estate", "Opinion", "For"] if not count.is_empty() else (["Estate", "Opinion"] if draft else ["Estate", "Wants", "Wants ended"])
	var grid := GridContainer.new()
	grid.columns = titles.size()
	Style.ledger(grid, true, 1 if draft else 9)
	add_child(grid)
	for title: String in titles:
		grid.add_child(Style.label(title))
	var views := TradePolicyMechanic.opinions(state, country, policy) if draft else {}
	for id: String in EstateMechanic.by_power(country):
		var name := EstateMechanic.name_of(state, id)
		grid.add_child(EstatesPanel._named(name.left(1).to_upper() + name.substr(1), Color(state.estate_rules.estates[id].color)))
		if draft:
			var opinion := roundi(clampf(views[id], -100.0, 100.0))
			grid.add_child(Style.label("%+d" % opinion if opinion != 0 else "0", Style.GOOD if opinion > 0 else (Style.BAD if opinion < 0 else Style.TEXT)))
			if not count.is_empty():
				grid.add_child(Style.label("%d%%" % roundi(count.estates[id].yes * 100.0) if count.estates.has(id) else "No seats"))
			continue
		var wants := TradePolicyMechanic.requests(state, country, id)
		for which: String in ["add", "end"]:
			var text := ""
			if not wants[which].is_empty():
				var change: Dictionary = wants[which].change
				text = "Tariff of %s" % TradePolicyMechanic.percent(state.rules.tariffs[change.level]) if change["do"] == "tariff" else TradePolicyMechanic.rule_name(state, change)
			var label := Style.wrapped(text, Style.TEXT)
			label.custom_minimum_size.x = 185
			grid.add_child(label)
	var sides := TradePolicyMechanic.sides(state, country)
	var what := "seats" if assembly else "power"
	var parts: Array[String] = []
	for side: Array in [["Protectionists", sides.protect, sides.protectors], ["Free traders", sides.free, sides.traders]]:
		if not side[2].is_empty():
			parts.append("%s: %d%% of %s (%s)." % [side[0], roundi(side[1] * 100.0), what, Chronicle.join_words(side[2].map(func(id: String) -> String: return EstateMechanic.name_of(state, id)))])
	if not parts.is_empty():
		add_child(Style.wrapped(" ".join(parts)))
	if not count.is_empty():
		add_child(Style.wrapped("If the vote were today, %d%% would be for it and it would %s." % [roundi(count.yes * 100.0), "pass" if AssemblyMechanic.passes(count) else "fail"], Style.TEXT))


func _show_orders(country: Country, policy: Dictionary, assembly: bool) -> void:
	var row := HFlowContainer.new()
	add_child(row)
	var wanted := policy.duplicate(true)
	var problem := TradePolicyMechanic.problem_with(state, country, policy)
	var button: Button
	if assembly:
		wanted.asks = "trade"
		problem = Commands.problem_with_bringing(state, state.player) if problem == "" else problem
		button = Style.button("Bring it to the %s" % country.assembly_name, func() -> void: order.emit(func() -> String: return Commands.bring_issue(state, state.player, wanted)))
	else:
		button = Style.button("Order this policy", func() -> void: order.emit(func() -> String: return Commands.set_trade_policy(state, state.player, wanted)))
	Style.seal(button)
	button.disabled = problem != ""
	row.add_child(button)
	row.add_child(Style.button("Drop the draft", func() -> void:
		_draft = {}
		refresh.call_deferred()))
	if problem != "":
		add_child(Style.wrapped(problem))


func _change(change: Dictionary) -> void:
	var country: Country = state.countries[state.player]
	_draft = TradePolicyMechanic.changed(TradePolicyMechanic.policy_of(country) if _draft.is_empty() else _draft, change)
	refresh.call_deferred()


func _list(choices: Array, chosen: String, choose: Callable) -> OptionButton:
	var list := Style.small(OptionButton.new()) as OptionButton
	list.focus_mode = FOCUS_NONE
	list.fit_to_longest_item = false
	list.custom_minimum_size.x = 170
	for choice: Array in choices:
		list.add_item(choice[1])
		if choice[0] == chosen:
			list.select(list.item_count - 1)
	list.item_selected.connect(func(index: int) -> void: choose.call(choices[index][0]))
	return list
