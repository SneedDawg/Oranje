class_name NationPage
extends VBoxContainer
## The encyclopedia's entry for a nation: how it came to be before the game, and what has happened since.
## The past comes from data/histories.json.

signal culture_chosen(culture: String)
signal war_chosen(id: int)

const NOTABLE_SHARE := 0.02   ## Peoples below this share of a nation are left out.

var state: GameState
var selected := ""
var _list := HFlowContainer.new()
var _title := Style.label("", Style.TEXT, 22)
var _summary := Style.wrapped("")
var _peoples := HFlowContainer.new()
var _entry := VBoxContainer.new()


func _init() -> void:
	for part: Control in [_list, HSeparator.new(), _title, _summary, _peoples, _entry]:
		add_child(part)


func refresh() -> void:
	if not state.countries.has(selected):
		selected = state.player
	var country: Country = state.countries[selected]
	var history: Dictionary = state.histories.get(selected, country.founding)   ## A nation made during play brings its own.
	_show_list()
	_title.text = country.name
	_summary.text = _summary_of(country, history)
	_show_peoples()
	Style.clear(_entry)
	_section("How it came to be", history.get("story", ""))
	_section("Who rules", history.get("government", ""))
	if not country.provinces.is_empty() and country.faith != "":
		_section("Faith", "The state follows the %s. Its law on faith: %s." % [FaithMechanic.name_of(state, country.faith), String(state.laws.faith[country.faith_law].name).to_lower()])
	if not country.provinces.is_empty():
		_section("Old customs", "\n".join(country.customs.map(func(custom: String) -> String: return CustomMechanic.text(state, custom))))
	_show_timeline("Before %d" % int(state.rules.start.year), _past(history))
	_show_wars()
	_show_timeline("Since %d" % int(state.rules.start.year), _since(country))
	_show_neighbours(history.get("neighbours", {}))


func _show_list() -> void:
	Style.clear(_list)
	for id: String in state.countries:
		var country: Country = state.countries[id]
		var button := Style.button(country.map_name, func() -> void:
			selected = id
			refresh())
		button.icon = NationsPanel.swatch(country)
		button.toggle_mode = true
		button.button_pressed = id == selected
		_list.add_child(button)


func _summary_of(country: Country, history: Dictionary) -> String:
	var text := ""
	if history.has("called"):
		text = "Also called %s. " % history.called
	if country.provinces.is_empty():
		return text + "It no longer holds any land."
	var land := "1 province" if country.provinces.size() == 1 else "%d provinces" % country.provinces.size()
	text += "%s people in %s." % [Style.number(state.population_of(country.id)), land]
	if state.provinces.has(country.capital):
		text += " Its capital is %s." % state.provinces[country.capital].name
	return text


func _show_peoples() -> void:
	## A button for each people living there now, largest first.
	Style.clear(_peoples)
	var people := {}
	var total := 0.0
	for province: Province in state.countries[selected].provinces:
		var here := province.people_by("culture")
		for culture: String in here:
			people[culture] = people.get(culture, 0.0) + here[culture]
			total += here[culture]
	var order := people.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return people[a] > people[b])
	for culture: String in order:
		if people[culture] < total * NOTABLE_SHARE:
			continue
		var button := Style.button("%s %d%%" % [state.cultures[culture].name, roundi(100.0 * people[culture] / total)],
			func() -> void: culture_chosen.emit(culture))
		button.icon = Portraits.icon_of_culture(state, culture)
		_peoples.add_child(button)


func _section(title: String, text: String) -> void:
	if text == "":
		return
	_entry.add_child(Style.heading(title))
	_entry.add_child(Style.wrapped(text, Style.TEXT))


func _past(history: Dictionary) -> Array:
	return history.get("timeline", []).map(func(event: Dictionary) -> Array: return [str(int(event.year)), event.text])


func _since(country: Country) -> Array:
	var lines := []
	for event in country.events:
		if state.news.get(event.get("kind", ""), {}).get("important", false):
			lines.append([event.date, event.text])
	return lines


func _show_timeline(title: String, lines: Array) -> void:
	_entry.add_child(Style.heading(title))
	if lines.is_empty():
		_entry.add_child(Style.wrapped("Nothing worth recording yet."))
		return
	var grid := GridContainer.new()
	grid.columns = 2
	Style.ledger(grid, false, 9)
	for line: Array in lines:
		var date := Style.label(line[0], Style.ACCENT)
		date.size_flags_vertical = SIZE_SHRINK_BEGIN
		grid.add_child(date)
		var text := Style.wrapped(line[1], Style.TEXT)
		text.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(text)
	_entry.add_child(grid)


func _show_wars() -> void:
	## One line for each war it took part in, newest first.
	var wars := WarRecordMechanic.all(state).filter(func(record: Dictionary) -> bool: return record.losses.has(selected))
	if wars.is_empty():
		return
	_entry.add_child(Style.heading("Wars"))
	for record: Dictionary in wars:
		var losses: Dictionary = record.losses[selected]
		_entry.add_child(WarsPage.open_button("%s, %s" % [record.name, record.start.get_slice(" ", 2)], record.id, war_chosen))
		_entry.add_child(Style.wrapped("%s. It lost %s soldiers and %s civilians." % ["Still going on" if record.end == "" else "Peace: %s" % record.result,
			Style.number(WarRecordMechanic.sum(losses, WarRecordMechanic.LOST_AS_SOLDIERS)), Style.number(WarRecordMechanic.sum(losses, WarRecordMechanic.LOST_AS_CIVILIANS))], Style.TEXT))


func _show_neighbours(views: Dictionary) -> void:
	if views.is_empty():
		return
	_entry.add_child(Style.heading("What they say of others"))
	for other: String in views:
		if state.countries.has(other):
			_entry.add_child(Style.wrapped("On %s: “%s”" % [state.countries[other].map_name, views[other]], Style.TEXT))
