class_name StatePanel
extends VBoxContainer
## The player's taxes, granary, budget and people. Laws have their own panel.

signal order(action: Callable)
signal estates_opened
signal ledger_opened
signal moment_opened   ## The player wants to see the hard choice that is waiting.

var state: GameState
var _title := Style.label("", Style.TEXT, 22)
var _decisions := VBoxContainer.new()
var _taxes := Style.wrapped("", Style.TEXT)
var _granary := CheckButton.new()
var _granary_note := Style.wrapped("")
var _settlement := Style.wrapped("", Style.TEXT)
var _control := Style.wrapped("", Style.TEXT)
var _odd_jobs := Style.wrapped("", Style.TEXT)
var _budget := GridContainer.new()
var _bar := CultureBar.new()
var _people := GridContainer.new()
var _breaking := ConfirmationDialog.new()
var _broken := ""    ## The answer the player may go back on.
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
	add_child(Style.heading("Granary"))
	_granary.text = "Store grain and feed the hungry"
	_granary.focus_mode = Control.FOCUS_NONE
	_granary.toggled.connect(func(on: bool) -> void:
		order.emit(func() -> String: return Commands.set_granary(state, state.player, on)))
	add_child(_granary)
	add_child(_granary_note)
	add_child(Style.heading("Settlement"))
	add_child(_settlement)
	add_child(Style.heading("Control"))
	add_child(_control)
	add_child(Style.heading("Work"))
	add_child(_odd_jobs)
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
	_breaking.confirmed.connect(func() -> void:
		var id := _broken
		order.emit(func() -> String: return Commands.break_answer(state, state.player, id)))
	add_child(_breaking)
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
	_granary.set_pressed_no_signal(country.granary_open)
	_granary_note.text = "%s grain in store. It buys only what the market can spare." % Style.number(country.granary)
	_settlement.text = "Attracting settlers to %s." % state.provinces[country.settlement_province].name \
		if country.settlement_province != "" else "Not attracting settlers. Choose a province to start."
	_control.text = _control_text(country)
	_show_odd_jobs(country)
	Style.clear(_budget)
	var total := 0.0
	for line: String in country.budget:
		total += country.budget[line]
		_budget.add_child(Style.label(line))
		_budget.add_child(Style.label(Style.number(country.budget[line]), Style.GOOD if country.budget[line] >= 0.0 else Style.BAD))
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


func _show_decisions(country: Country) -> void:
	## The hard choice that waits, then the answers given earlier.
	Style.clear(_decisions)
	if country.moment.is_empty() and country.answers.is_empty():
		return
	_decisions.add_child(Style.heading("Decisions"))
	if not country.moment.is_empty():
		var button := Style.button("Decide: %s" % MomentMechanic.title(state, country, country.moment), func() -> void: moment_opened.emit())
		button.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_decisions.add_child(Style.seal(button))
	for id: String in country.answers:
		var record: Dictionary = country.answers[id]
		_decisions.add_child(Style.wrapped("%s, %s: %s." % [MomentMechanic.title(state, country, record), record.date,
			MomentMechanic.label(state, country, record, record.answer)], Style.TEXT))
		var entry: Dictionary = state.moments.moments[id].answers[record.answer]
		if entry.has("breaks"):
			var button := Style.button(entry.breaks_label, func() -> void:
				_broken = id
				_breaking.title = entry.breaks_label
				_breaking.dialog_text = "\n".join(MomentMechanic.effect_lines(state, country, record, entry.breaks))
				_breaking.popup_centered())
			button.size_flags_horizontal = SIZE_SHRINK_BEGIN
			_decisions.add_child(button)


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
