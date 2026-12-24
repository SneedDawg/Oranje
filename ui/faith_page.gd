class_name FaithPage
extends VBoxContainer
## The encyclopedia's entry for a faith: what it teaches, which peoples follow it, and where they live.

var state: GameState
var selected := ""
var _list := HFlowContainer.new()
var _title := Style.label("", Style.TEXT, 22)
var _summary := Style.wrapped("")
var _about := Style.wrapped("", Style.TEXT)
var _bar := CultureBar.new()
var _peoples := GridContainer.new()
var _homes := HomesTable.new()


func _init() -> void:
	_peoples.columns = 3
	Style.ledger(_peoples)
	for part: Control in [_list, HSeparator.new(), _title, _summary, _about, Style.heading("Peoples who follow it"), _bar, _peoples, Style.heading("Where they live"), _homes]:
		add_child(part)


func refresh() -> void:
	if not state.faith_rules.faiths.has(selected):
		selected = state.faith_rules.faiths.keys()[0]
	Style.clear(_list)
	for faith: String in state.faith_rules.faiths:
		var button := Style.button(state.faith_rules.faiths[faith].name, func() -> void:
			selected = faith
			refresh())
		button.toggle_mode = true
		button.button_pressed = faith == selected
		_list.add_child(button)
	var pops: Array[Pop] = []
	for province: Province in state.provinces.values():
		pops.append_array(state.everyone_in(province).filter(func(pop: Pop) -> bool: return pop.faith == selected))
	var people := {}
	for pop in pops:
		people[pop.culture] = people.get(pop.culture, 0.0) + pop.size
	var total := DriftMechanic.people_in(pops)
	_title.text = state.faith_rules.faiths[selected].name
	_summary.text = "%s people in the world, %s of everyone." % [Style.number(total), Style.share(total, state.total_population())]
	var states: Array[String] = []
	for country: Country in state.countries.values():
		if country.faith == selected and not country.provinces.is_empty():
			states.append(country.name)
	if not states.is_empty():
		_summary.text += " The faith of the state in %s." % ", ".join(states)
	_about.text = state.faith_rules.faiths[selected].about
	_bar.show_people(people, state.cultures)
	Style.clear(_peoples)
	for title: String in ["People", "Number", "Share"]:
		_peoples.add_child(Style.label(title))
	var order := people.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return people[a] > people[b])
	for culture: String in order:
		_peoples.add_child(Style.swatch(Color(state.cultures[culture].color), state.cultures[culture].name))
		_peoples.add_child(Style.label(Style.number(people[culture])))
		_peoples.add_child(Style.label(Style.share(people[culture], total)))
	_homes.show_homes(state, pops, "Of all followers of the " + FaithMechanic.name_of(state, selected), "culture")
