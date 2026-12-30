class_name DevPanel
extends PanelContainer
## Shortcuts for trying things out. F12 opens it. What the buttons do is in simulation/dev_tools.gd.
## To add one, write a function there that answers with a sentence, and add a button to a page here.

signal order(action: Callable)      ## Something to do to the world.
signal run_wanted(months: int)      ## 0 stops.

const WIDTH := 520
const PAGES := ["Nation", "Learning", "Goods", "Province", "Trouble", "War", "Time"]

var state: GameState
var page := "Nation"
var place := ""          ## The province chosen on the map.
var country := ""        ## The nation the buttons act on.
var _picked := {}        ## Which choice each list stands at.
var _page_buttons := {}
var _shown := ""         ## The page on show.
var _nations := HBoxContainer.new()
var _answer := Style.wrapped("", Style.ACCENT)
var _body := VBoxContainer.new()


func _init() -> void:
	visible = false
	add_theme_stylebox_override("panel", Style.card())
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = WIDTH
	add_child(column)
	column.add_child(Style.heading("Dev tools"))
	column.add_child(_nations)
	var tabs := HFlowContainer.new()
	var group := ButtonGroup.new()
	for title: String in PAGES:
		var button := Style.small(Style.button(title, func() -> void:
			page = title
			refresh()))
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = title == page
		_page_buttons[title] = button
		tabs.add_child(button)
	column.add_child(tabs)
	_answer.custom_minimum_size.y = 24
	_answer.max_lines_visible = 3
	_answer.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_answer)
	var scroll := Style.scroller(_body, "Page")
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(scroll)
	column.add_child(Style.button("Close (F12)", hide))


func open(at := "") -> void:
	if at != "":
		page = at
	_page_buttons[page].button_pressed = true
	show()
	refresh()


func tell(text: String) -> void:
	_answer.text = text


func choose_place(id: String) -> void:
	place = id
	if visible:
		refresh()


func refresh() -> void:
	if not state.countries.has(country) or state.countries[country].provinces.is_empty():
		country = state.player
	Style.clear(_nations)
	_nations.add_child(Style.label("Nation"))
	var list := _nation_list("nation", country)
	list.item_selected.connect(func(index: int) -> void:
		country = list.get_item_metadata(index)
		refresh.call_deferred())
	_nations.add_child(list)
	_nations.add_child(Style.small(Style.button("Yours", func() -> void:
		country = state.player
		refresh.call_deferred())))
	_nations.add_child(Style.small(Style.button("Owner of the province", func() -> void:
		if _province().owner != "":
			country = _province().owner
		refresh.call_deferred())))
	var scroll := _body.get_parent() as ScrollContainer
	var down := scroll.scroll_vertical if _shown == page else 0   ## So that a list of techs stays where it was.
	_shown = page
	Style.clear(_body)
	scroll.set_deferred("scroll_vertical", down)
	match page:
		"Nation": _show_nation()
		"Learning": _show_learning()
		"Goods": _show_goods()
		"Province": _show_province()
		"Trouble": _show_trouble()
		"War": _show_war()
		"Time": _show_time()


# --- Pages ---

func _show_nation() -> void:
	_row("Treasury: %s coins" % Style.number(_country().treasury), [
		_does("+1,000", func() -> String: return DevTools.add_coins(state, _country(), 1000.0)),
		_does("+10,000", func() -> String: return DevTools.add_coins(state, _country(), 10000.0)),
		_does("+100,000", func() -> String: return DevTools.add_coins(state, _country(), 100000.0)),
		_does("Empty", func() -> String: return DevTools.add_coins(state, _country(), -_country().treasury))])
	_row("Debts: %s coins" % Style.number(DebtMechanic.owed(_country())), [_does("Pay all", func() -> String: return DevTools.clear_debts(state, _country()))])
	for what: String in ["militancy", "consciousness"]:
		_row("Set %s of everyone" % what, [0, 3, 6, 9].map(func(value: int) -> Button:
			return _does(str(value), func() -> String: return DevTools.set_people(state, _country(), what, value))))
	_row("Set literacy", [0, 25, 50, 100].map(func(value: int) -> Button:
		return _does("%d%%" % value, func() -> String: return DevTools.set_people(state, _country(), "literacy", value / 100.0))))
	_row("Whole nation", [
		_does("100% control", func() -> String: return DevTools.full_control(_country())),
		_does("Finish all building", func() -> String: return DevTools.finish_all(state, _country()))])
	_row("Peoples of low standing", ["none", "state", "gentry"].map(func(law: String) -> Button:
		return _does(state.laws.wardship[law].name, func() -> String: return DevTools.make_wards(state, _country(), law))))
	var play := _does("Play as this nation", func() -> String:
		NationMechanic.guide(state, country)
		return "You now guide %s." % _country().name)
	play.disabled = country == state.player
	_row("The computer takes over your nation", [play])
	_row("Figures as text", [Style.small(Style.button("Copy a report", func() -> void:
		DisplayServer.clipboard_set(DevTools.report(state, _country()))
		tell("Copied. Paste it into a message to Claude.")))])
	_row("Figures of all nations and markets, as CSV files", [
		Style.small(Style.button("Save", func() -> void:
			var record := TestLog.new(state, "own game", TestLog.OWN)
			record.note()
			tell(record.problem if record.problem != "" else "Saved two files, marked version %s." % GameVersion.number()))),
		Style.small(Style.button("Open the folder", func() -> void:
			DirAccess.make_dir_recursive_absolute(TestLog.OWN)
			OS.shell_open(ProjectSettings.globalize_path(TestLog.OWN))))])


func _show_learning() -> void:
	_row("Techs of all ages", [
		_does("Learn up to %d" % state.calendar.year, func() -> String: return DevTools.learn(state, _country(), DevTools.techs_until(state, state.calendar.year))),
		_does("Learn all", func() -> String: return DevTools.learn(state, _country(), state.research_rules.techs.keys()))])
	_row("Institutions", [_does("Embrace all", func() -> String: return DevTools.embrace(state, _country(), state.institution_rules.institutions.keys()))])
	_body.add_child(Style.heading("Institutions"))
	for institution: String in state.institution_rules.institutions:
		var embrace := _does("Embrace", func() -> String: return DevTools.embrace(state, _country(), [institution]))
		if _country().embraced.has(institution):
			embrace.text = "Embraced"
			embrace.disabled = true
		_row(InstitutionMechanic.about(state, institution).name, [embrace])
	for age in state.research_rules.ages.size():
		_body.add_child(Style.heading(state.research_rules.ages[age].name))
		var here: Array = state.research_rules.techs.keys().filter(func(tech: String) -> bool: return int(ResearchMechanic.about(state, tech).age) == age + 1)
		_row("Whole age", [_does("Learn", func() -> String: return DevTools.learn(state, _country(), here))])
		for tech: String in here:
			var entry := ResearchMechanic.about(state, tech)
			var button := _does("Forget", func() -> String: return DevTools.forget(state, _country(), tech)) if _country().techs.has(tech) \
				else _does("Learn", func() -> String: return DevTools.learn(state, _country(), [tech]))
			if entry.has("waits_for"):
				button.text = "Not in the game yet"
				button.disabled = true
			_row("%s (%d)" % [entry.name, entry.year], [button])


func _show_goods() -> void:
	var market := state.market_at(_province())
	if not state.markets.has(market.center):
		_note("%s has no market. Choose a province that belongs to a nation." % _province().name)
		return
	_note("The market of %s, which serves the chosen province." % state.provinces[market.center].name)
	var goods := _list("good", state.goods.keys().map(func(id: String) -> Array: return [id, state.goods[id].name]))
	_row("Good", [goods])
	var good: String = _picked.good
	_row("In stock: %s. Price: %.2f" % [Style.number(market.stock[good]), market.prices[good]], [
		_does("+100", func() -> String: return DevTools.add_goods(state, market, [good], 100.0)),
		_does("+1,000", func() -> String: return DevTools.add_goods(state, market, [good], 1000.0)),
		_does("+10,000", func() -> String: return DevTools.add_goods(state, market, [good], 10000.0)),
		_does("Empty", func() -> String: return DevTools.empty_stock(state, market, good))])
	_row(OrdersMechanic.text(state, market, good), [_does("Full orders", func() -> String: return DevTools.fill_orders(state, market, good))])
	_row("Trade rule of %s on this good" % _country().map_name, ["protect", "exempt", "export_duty", "excise"].map(func(kind: String) -> Button:
		var on := not TradePolicyMechanic.find(TradePolicyMechanic.policy_of(_country()), kind, good).is_empty()
		return _does("%s %s" % ["End" if on else "+", state.trade_policy_rules.rules[kind].name], func() -> String:
			return DevTools.set_trade_policy(state, _country(), TradePolicyMechanic.changed(TradePolicyMechanic.policy_of(_country()), {"do": "end" if on else "add", "kind": kind, "what": good})))))
	_row("Trade trouble over this good in %s" % _country().map_name, [["Riot", "riot"], ["Boycott", "boycott"], ["Destroyed cargo", "cargo"]].map(func(what: Array) -> Button:
		return _does(what[0], func() -> String: return DevTools.trade_trouble(state, _country(), what[1], good))))
	_row("Trade policy of %s" % _country().map_name, [_does("Ten years older", func() -> String: return DevTools.trade_trouble(state, _country(), "age", good))])
	_row("Every good", [_does("+1,000", func() -> String: return DevTools.add_goods(state, market, state.goods.keys(), 1000.0))])
	_row("Every price", [_does("Back to base price", func() -> String: return DevTools.usual_prices(state, market))])


func _show_province() -> void:
	var province := _province()
	_note("%s, chosen on the map. Owner: %s." % [province.name, state.countries[province.owner].name if province.owner != "" else "nobody"])
	var area: Array[Province] = []
	for id: String in state.provinces:
		if state.provinces[id].area == province.area:
			area.append(state.provinces[id])
	_row("Give to %s" % _country().map_name, [
		_does("This province", func() -> String: return DevTools.give_land(state, [province] as Array[Province], country)),
		_does("Its whole area (%d)" % area.size(), func() -> String: return DevTools.give_land(state, area, country))])
	_row("Leave without a state", [_does("This province", func() -> String: return DevTools.give_land(state, [province] as Array[Province], ""))])
	_row("People: %s" % Style.number(province.population()), [
		_does("Half", func() -> String: return DevTools.scale_people(province, 0.5)),
		_does("Double", func() -> String: return DevTools.scale_people(province, 2.0)),
		_does("Times 10", func() -> String: return DevTools.scale_people(province, 10.0))])
	_row("Mixed people of its two largest peoples, by origin", state.mixing_rules.origins.keys().map(func(origin: String) -> Button:
		return _does(state.mixing_rules.origins[origin].name, func() -> String: return DevTools.mix_peoples(state, province, origin))))
	_row("Familiarity between its peoples", [0, 100].map(func(value: int) -> Button:
		return _does("%d%%" % value, func() -> String: return DevTools.set_familiarity(province, value / 100.0))))
	_row("Militancy", [0, 3, 6, 9].map(func(value: int) -> Button:
		return _does(str(value), func() -> String: return DevTools.set_anger(province, value))))
	_row("Tribesmen: %s" % Style.number(TribeMechanic.people(province)), [
		_does("Farmers take it up", func() -> String: return DevTools.make_tribesmen(state, province)),
		_does("A Brannoch clan lands", func() -> String: return DevTools.land_clan(state, province)),
		_does("Hunting ground card", func() -> String: return DevTools.spoil_hunting_ground(state, province))])
	_body.add_child(Style.heading("Building"))
	_row("What is being built here", [_does("Finish now", func() -> String: return DevTools.finish_here(state, province))])
	var jobs := state.jobs.keys().filter(func(job: String) -> bool: return state.jobs[job].building in ["works", "mine"] and WorkMechanic.site(state, job) == job)
	_row("Works", [_list("works", jobs.map(func(job: String) -> Array: return [job, MethodMechanic.building_name(state, job)]))])
	_row("Levels", [1, 5].map(func(levels: int) -> Button:
		return _does("+%d" % levels, func() -> String: return DevTools.add_works(state, province, _picked.works, levels))))
	_row("Fort, granary and harbour", [_does("Highest level", func() -> String: return DevTools.best_public_works(state, province))])


func _show_trouble() -> void:
	var province := _province()
	_note("%s, chosen on the map." % province.name)
	_row("Disease", [_does("Start here", func() -> String: return DevTools.outbreak(state, province))])
	_row("Barns and granary", [_does("Empty", func() -> String: return DevTools.empty_barns(state, province))])
	_row("Dry year in the region", [_does("Start", func() -> String: return DevTools.drought(state, province))])
	_body.add_child(Style.heading("Revolt"))
	_row("Kind", [_list("revolt", state.revolt_rules.kinds.keys().map(func(kind: String) -> Array: return [kind, state.revolt_rules.kinds[kind].name]))])
	_row("Sets militancy here to %d" % int(DevTools.ANGRY), [
		_does("Prepare", func() -> String: return DevTools.revolt(state, province, _picked.revolt, false)),
		_does("Break out now", func() -> String: return DevTools.revolt(state, province, _picked.revolt, true))])
	_body.add_child(Style.heading("Event for %s" % _country().map_name))
	_row("Event", [_list("event", DevTools.events(state).map(func(id: String) -> Array: return [id, id.capitalize()]))])
	_row("", [_does("Bring it about", func() -> String: return DevTools.event(state, _country(), province, _picked.event))])


func _show_war() -> void:
	var province := _province()
	var types := state.unit_types.keys().filter(func(type: String) -> bool: return ArmyMechanic.can_have(state, country, type))
	_body.add_child(Style.heading("Units of %s" % _country().map_name))
	_row("Kind", [_list("unit", types.map(func(type: String) -> Array: return [type, state.unit_types[type].name]))])
	_row("Raise in %s" % province.name, [1, 5, 20].map(func(count: int) -> Button:
		return _does("+%d" % count, func() -> String: return DevTools.raise_units(state, _country(), province, _picked.unit, count))))
	_row("Men, morale, weapons and hulls", [_does("Restore", func() -> String: return DevTools.refit(state, _country()))])
	_body.add_child(Style.heading("Second nation"))
	var other := _nation_list("other", _picked.get("other", ""))
	_row("Nation", [other])
	_row("%s declares war" % _country().map_name, [_does("On the second nation", func() -> String: return DevTools.war(state, _country(), state.countries[_picked.other]))])
	_row("Land an army in %s" % province.name, [[5, 2], [20, 2], [20, 0]].map(func(sizes: Array) -> Button:
		return _does("%d companies, %d frigates" % sizes, func() -> String: return DevTools.land_army(state, _country(), province, sizes[0], sizes[1]))))
	_row("End all wars of %s" % _country().map_name, [_does("Peace", func() -> String: return DevTools.peace(state, _country()))])
	_row("What the second thinks of %s" % _country().map_name, [-50, 50].map(func(points: int) -> Button:
		return _does("%+d" % points, func() -> String: return DevTools.opinion(state, _country(), state.countries[_picked.other], points))))


func _show_time() -> void:
	_note("Runs the world ahead as fast as this computer can, then pauses. Choices you leave open get their usual answer. The news is in the list below the map.")
	_row("Run ahead", [
		Style.small(Style.button("1 month", func() -> void: run_wanted.emit(1))),
		Style.small(Style.button("6 months", func() -> void: run_wanted.emit(6))),
		Style.small(Style.button("1 year", func() -> void: run_wanted.emit(12)))])
	_row("", [
		Style.small(Style.button("5 years", func() -> void: run_wanted.emit(60))),
		Style.small(Style.button("10 years", func() -> void: run_wanted.emit(120))),
		Style.small(Style.button("25 years", func() -> void: run_wanted.emit(300)))])
	_row("", [Style.small(Style.button("Stop", func() -> void: run_wanted.emit(0)))])
	_note("To see how your nation does under the computer, play as another one before you run ahead.")


# --- Parts ---

func _country() -> Country:
	return state.countries[country]


func _province() -> Province:
	return state.provinces[place] if state.provinces.has(place) else state.countries[state.player].provinces[0]


func _does(text: String, action: Callable) -> Button:
	return Style.small(Style.button(text, func() -> void: order.emit(action)))


func _note(text: String) -> void:
	_body.add_child(Style.wrapped(text))


func _row(title: String, parts: Array) -> void:
	var row := HBoxContainer.new()
	var label := Style.wrapped(title, Style.TEXT)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(label)
	for part: Control in parts:
		row.add_child(part)
	_body.add_child(row)


func _list(key: String, choices: Array) -> OptionButton:
	## choices: [value, text]. What is chosen is kept in _picked.
	var list := Style.small(OptionButton.new()) as OptionButton
	list.focus_mode = FOCUS_NONE
	list.fit_to_longest_item = false
	list.custom_minimum_size.x = 230
	for choice: Array in choices:
		list.add_item(choice[1])
		list.set_item_metadata(list.item_count - 1, choice[0])
		if choice[0] == _picked.get(key, ""):
			list.select(list.item_count - 1)
	_picked[key] = list.get_selected_metadata()
	list.item_selected.connect(func(index: int) -> void:
		_picked[key] = list.get_item_metadata(index)
		if key == "good":
			refresh.call_deferred())
	return list


func _nation_list(key: String, chosen: String) -> OptionButton:
	_picked[key] = chosen
	var living := state.countries.values().filter(func(nation: Country) -> bool: return not nation.provinces.is_empty() and (key == "nation" or nation.id != country))
	living.sort_custom(func(a: Country, b: Country) -> bool: return a.map_name.naturalnocasecmp_to(b.map_name) < 0)
	return _list(key, living.map(func(nation: Country) -> Array: return [nation.id, nation.map_name]))
