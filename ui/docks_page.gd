class_name DocksPage
extends VBoxContainer
## The docks of the homeland, at the top of the Trade tab: who waits for a passage, what it costs and where they would live.
## The rules are in DocksMechanic.

signal order(action: Callable)

var state: GameState
var _year := Style.wrapped("", Style.TEXT)
var _fleet := Style.wrapped("", Style.ACCENT)
var _choice := HBoxContainer.new()
var _places := OptionButton.new()
var _place_note := Style.wrapped("")
var _price_note := Style.wrapped("")
var _cards: Array[Dictionary] = []   ## Each: {card, portrait, name, about, text, lines, button}.
var _listed: Array[String] = []      ## Provinces in the menu, in its order.
var _chosen := ""


func _init() -> void:
	add_child(Style.heading("The docks"))
	add_child(_year)
	add_child(_fleet)
	_choice.add_child(Style.label("Send them to"))
	_places.focus_mode = Control.FOCUS_NONE
	_places.size_flags_horizontal = SIZE_EXPAND_FILL
	_places.item_selected.connect(func(at: int) -> void:
		_chosen = _listed[at]
		refresh())
	_choice.add_child(_places)
	add_child(_choice)
	add_child(_place_note)


func setup() -> void:
	## Cards are made once, so that a button never vanishes under the mouse.
	for i in int(state.docks_rules.rules.waiting):
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.card())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var portrait := Style.portrait(72)
		portrait.size_flags_vertical = SIZE_SHRINK_BEGIN
		row.add_child(portrait)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		var parts := {"card": card, "portrait": portrait, "name": Style.wrapped("", Style.ACCENT), "text": Style.wrapped(""), "lines": Style.wrapped("", Style.TEXT)}
		for key: String in ["name", "text", "lines"]:
			column.add_child(parts[key])
		parts.button = Style.button("Bring them over", func() -> void:
			var at := i
			var place := _chosen
			order.emit(func() -> String: return Commands.call_company(state, state.player, at, place)))
		column.add_child(parts.button)
		row.add_child(column)
		card.add_child(row)
		add_child(card)
		_cards.append(parts)
	add_child(_price_note)


func refresh() -> void:
	var country: Country = state.countries[state.player]
	visible = country.homeland and not country.docks.is_empty()
	if not visible:
		return
	var docks := country.docks
	_year.text = "These people wait in the homeland until you pay their passage. "
	_year.text += "The homeland is quiet." if docks.year == "" else "%s %s" % [state.docks_rules.years[docks.year].says, DocksMechanic.year_effects(state, docks.year)]
	_fleet.visible = not docks.fleet.is_empty()
	if _fleet.visible:
		_fleet.text = "At sea: %s, %d people. They land in about %d months and go to %s." % [DocksMechanic.name_of(state, docks.fleet).to_lower(), roundi(docks.fleet.people),
			maxi(1, docks.fleet.lands - PoliticsMechanic.months(state)), state.provinces[docks.fleet.province].name]
	_list_places(country)
	var place: Province = state.provinces.get(_chosen)
	if place != null:
		_place_note.text = "Land in %s for %s more farmers, counting what is left to clear." % [place.name, Style.number(SettlingMechanic.free_land(state, place))]
	for i in _cards.size():
		_show(country, i, place)
	_price_note.text = "Each call raises the price of the next by %d points. This fades over %d years. Your calls so far %+d%%. Your good name in the homeland %+d%%. Good lives for working people lower the price." % [
		roundi(state.docks_rules.rules.dearer_per_call * 100.0), int(state.docks_rules.rules.call_fades_months) / 12,
		roundi((DocksMechanic.dearer(state, country) - 1.0) * 100.0), roundi((DocksMechanic.good_name(state, country) - 1.0) * 100.0)]


func _show(country: Country, i: int, place: Province) -> void:
	var parts := _cards[i]
	var waiting: Array = country.docks.waiting
	parts.card.visible = i < waiting.size()
	if not parts.card.visible:
		return
	var company: Dictionary = waiting[i]
	var classes: Dictionary = state.docks_rules.companies[company.kind].classes
	var portrait_key := "%s %s" % [company.culture, classes.keys()[0]]
	if parts.get("shown", "") != portrait_key:
		parts.shown = portrait_key
		parts.portrait.texture = Portraits.of_culture(state, company.culture, classes.keys()[0])
	parts.name.text = "%s. %d %s." % [DocksMechanic.name_of(state, company), DocksMechanic.people_of(state, country, company), state.cultures[company.culture].name]
	parts.text.text = DocksMechanic.text_of(state, country, company)
	parts.lines.text = "\n".join(DocksMechanic.lines(state, country, company, place))
	var problem := DocksMechanic.problem(state, country, i, place)
	parts.button.disabled = problem != ""
	parts.button.tooltip_text = problem


func _list_places(country: Country) -> void:
	## Provinces with the most land first. Left alone while the menu is open.
	if _places.get_popup().visible:
		return
	var room := {}
	for province in country.provinces:
		room[province.id] = SettlingMechanic.free_land(state, province)
	var ids: Array[String] = []
	ids.assign(room.keys())
	ids.sort_custom(func(a: String, b: String) -> bool: return room[a] > room[b])
	if not _chosen in ids:
		_chosen = ids[0] if not ids.is_empty() else ""
	_listed = ids
	_places.clear()
	for id in ids:
		_places.add_item("%s, %s people, land for %s more" % [state.provinces[id].name, Style.number(state.provinces[id].population()), Style.number(room[id])])
	_places.selected = ids.find(_chosen)
