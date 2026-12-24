class_name ClassPage
extends VBoxContainer
## The encyclopedia's entry for a class: which peoples belong to it and where they live, whatever their people.

var state: GameState
var selected := ""
var _list := HFlowContainer.new()
var _title := Style.label("", Style.TEXT, 22)
var _summary := Style.wrapped("")
var _bar := CultureBar.new()
var _peoples := GridContainer.new()
var _homes := HomesTable.new()


func _init() -> void:
	_peoples.columns = 3
	Style.ledger(_peoples)
	for part: Control in [_list, HSeparator.new(), _title, _summary, Style.heading("Peoples among them"), _bar, _peoples, Style.heading("Where they live"), _homes]:
		add_child(part)


func refresh() -> void:
	if not state.classes.has(selected):
		selected = state.classes.keys()[0]
	Style.clear(_list)
	for pop_class: String in state.classes:
		var button := Style.button(state.classes[pop_class].name, func() -> void:
			selected = pop_class
			refresh())
		button.toggle_mode = true
		button.button_pressed = pop_class == selected
		_list.add_child(button)
	var pops: Array[Pop] = []
	for province: Province in state.provinces.values():
		pops.append_array(state.everyone_in(province).filter(func(pop: Pop) -> bool: return pop.pop_class == selected))
	var people := {}
	for pop in pops:
		people[pop.culture] = people.get(pop.culture, 0.0) + pop.size
	var total := DriftMechanic.people_in(pops)
	_title.text = state.classes[selected].name
	_summary.text = "%s people in the world, %s of everyone." % [Style.number(total), Style.share(total, state.total_population())]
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
	_homes.show_homes(state, pops, "Of all " + state.classes[selected].name.to_lower(), "culture")
