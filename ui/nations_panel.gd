class_name NationsPanel
extends VBoxContainer
## Every country on the map: who lives there, its laws and what it has been doing.

signal country_chosen(country: String)
signal history_wanted(country: String)
signal order(action: Callable)
signal war_chosen(id: int)

var state: GameState
var selected := ""
var _list := GridContainer.new()
var _title := Style.label("", Style.TEXT, 22)
var _about := Style.wrapped("")
var _bar := CultureBar.new()
var _legend := Style.wrapped("", Style.TEXT)
var _hospital := VBoxContainer.new()   ## Only for the nation that keeps the light.
var _hospital_facts := Style.wrapped("", Style.TEXT)
var _gift := Style.button("", func() -> void: order.emit(func() -> String: return Commands.give_to_hospital(state, state.player)))
var _war := WarPanel.new()
var _diplomacy := DiplomacyPanel.new()
var clients := ClientPanel.new()   ## Only for your own nation.
var _facts := GridContainer.new()
var _moves := Style.wrapped("", Style.TEXT)
var _news := Style.wrapped("", Style.TEXT)


func _init() -> void:
	_list.columns = 2
	add_child(_list)
	add_child(HSeparator.new())
	add_child(_title)
	add_child(_about)
	add_child(Style.button("History of this nation", func() -> void: history_wanted.emit(selected)))
	add_child(_bar)
	add_child(_legend)
	add_child(_diplomacy)
	_diplomacy.order.connect(func(action: Callable) -> void: order.emit(action))
	_diplomacy.country_chosen.connect(func(country: String) -> void:
		selected = country
		country_chosen.emit(country)
		refresh.call_deferred())
	add_child(clients)
	clients.order.connect(func(action: Callable) -> void: order.emit(action))
	add_child(_war)
	_war.order.connect(func(action: Callable) -> void: order.emit(action))
	_war.war_chosen.connect(func(id: int) -> void: war_chosen.emit(id))
	add_child(_hospital)
	for part: Control in [Style.heading("The light and the hospital"), _hospital_facts, _gift]:
		_hospital.add_child(part)
	_facts.columns = 2
	Style.ledger(_facts, false)
	add_child(_facts)
	add_child(Style.heading("People coming and going last year"))
	add_child(_moves)
	add_child(Style.heading("Recent news"))
	add_child(_news)


func setup() -> void:
	selected = state.player
	_fill_list()


func _fill_list() -> void:
	## One button for each nation that holds land.
	Style.clear(_list)
	for id: String in state.countries:
		var country: Country = state.countries[id]
		if country.provinces.is_empty() and id != state.player:
			continue
		var button := Style.button(country.name, func() -> void:
			selected = id
			country_chosen.emit(id)
			refresh.call_deferred())
		button.icon = swatch(country)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.name = id
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		_list.add_child(button)


static func swatch(country: Country) -> ImageTexture:
	## A small square painted the way the country is painted on the map.
	var picture := Image.create_empty(14, 14, false, Image.FORMAT_RGBA8)
	for x in 14:
		for y in 14:
			picture.set_pixel(x, y, country.color if country.style != "native" or (x + y) % 7 < 3 else Color("ece2c0"))
	return ImageTexture.create_from_image(picture)


func _listed() -> Array:
	## The names on the buttons, to notice when a nation is born, falls or is renamed.
	return _list.get_children().map(func(button: Button) -> String: return button.text)


func refresh() -> void:
	if _listed() != state.countries.values().filter(func(one: Country) -> bool: return not one.provinces.is_empty() or one.id == state.player).map(func(one: Country) -> String: return one.name):
		_fill_list()
	for button: Button in _list.get_children():
		button.set_pressed_no_signal(button.name == selected)
	var country: Country = state.countries[selected]
	_title.text = country.name
	_about.text = "You guide this country."
	if selected != state.player and state.rulers.has(country.ruler):
		var ruler: Dictionary = state.rulers[country.ruler]
		_about.text = "%s. %s" % [ruler.name, ruler.description]

	var people := {}
	for province in country.provinces:
		var here := province.people_by("culture")
		for culture: String in here:
			people[culture] = people.get(culture, 0.0) + here[culture]
	var total := 0.0
	for culture: String in people:
		total += people[culture]
	_bar.show_people(people, state.cultures)
	var parts: Array[String] = []
	for culture: String in state.cultures:
		if people.get(culture, 0.0) >= total * 0.01:
			parts.append("%s %d%%" % [state.cultures[culture].name, roundi(100.0 * people[culture] / maxf(total, 1.0))])
	_legend.text = "   ".join(parts)

	_diplomacy.state = state
	_diplomacy.country = selected
	_diplomacy.refresh()
	clients.state = state
	clients.visible = selected == state.player
	if clients.visible:
		clients.refresh()
	_war.state = state
	_war.country = selected
	_war.refresh()
	_show_hospital()
	Style.clear(_facts)
	_fact("People", Style.number(state.population_of(selected)))
	_fact("Provinces", str(country.provinces.size()))
	_fact("Capital", state.provinces[country.capital].name if state.provinces.has(country.capital) else "None")
	_fact("Governors", str(GovernorMechanic.count(country)))
	_fact("Treasury", "%s coins" % Style.number(country.treasury))
	_fact("Debt", "%s coins" % Style.number(DebtMechanic.owed(country)))
	_fact("Taxes", StatePanel.tax_text(state, country))
	for kind: String in state.laws.menu:
		if not PoliticsMechanic.matters(state, country, kind):
			continue
		_fact("%s law" % state.laws.menu[kind].name, state.laws[kind][PoliticsMechanic.current(state, country, kind)].name)
	var militancy := 0.0
	var consciousness := 0.0
	for province in country.provinces:
		for pop in province.pops:
			militancy += pop.militancy * pop.size / maxf(total, 1.0)
			consciousness += pop.consciousness * pop.size / maxf(total, 1.0)
	_fact("Militancy", "%.1f of 10" % militancy)
	_fact("Consciousness", "%.1f of 10" % consciousness)
	var strongest: Array[String] = []
	for id: String in EstateMechanic.by_power(country).slice(0, 3):
		strongest.append("%s %d%%" % [EstateMechanic.name_of(state, id).capitalize(), roundi(country.estates[id].power * 100.0)])
	_fact("Strongest estates", "\n".join(strongest) if not strongest.is_empty() else "None")
	_fact("Granary", "%s grain, %s" % [Style.number(FoodMechanic.state_grain_of(country)), "open" if country.granary_open else "closed"])
	_fact("Tariff", "%d%%" % roundi(state.rules.tariffs[country.tariff] * 100.0))
	if not country.trade_rules.is_empty():
		_fact("Trade rules", ". ".join(country.trade_rules.map(func(rule: Dictionary) -> String: return TradePolicyMechanic.rule_name(state, rule))))
	_moves.text = _movement(country)
	var lines: Array[String] = []
	for i in range(country.events.size() - 1, maxi(-1, country.events.size() - 13), -1):
		lines.append("%s: %s" % [country.events[i].date, country.events[i].text])
	_news.text = "\n".join(lines) if not lines.is_empty() else "Nothing yet."


func _show_hospital() -> void:
	var keeper := HospitalMechanic.country(state)
	_hospital.visible = keeper != null and keeper.id == selected
	if not _hospital.visible:
		return
	var rules: Dictionary = state.hospital_rules
	var visits := "1 outbreak" if state.hospital.visits == 1 else "%d outbreaks" % state.hospital.visits
	_hospital_facts.text = "The light is %s. Ships that steer by it pay %d%% of their cargo's value, which came to %s coins last month. Without the light, freight on those voyages %s %d%% more.\nIts staff are %s. Its physicians have treated %s abroad since %d." % [
		"burning" if state.hospital.lit else "out", roundi(rules.dues * 100.0), Style.number(state.hospital.last_dues),
		"would cost" if state.hospital.lit else "costs", roundi((rules.dark_freight - 1.0) * 100.0),
		"paid in full" if state.hospital.funding > 0.95 else "paid only %d%% of their wages" % roundi(state.hospital.funding * 100.0),
		visits, int(state.rules.start.year)]
	_gift.text = "Give %d coins" % int(rules.gift)
	_gift.visible = selected != state.player
	_gift.disabled = state.countries[state.player].treasury < rules.gift


func _movement(country: Country) -> String:
	var lines: Array[String] = []
	for side: Array in [["by_ship", "From the Old World"], ["came", "From other nations"], ["left", "Left the country"], ["by_force", "Brought by force and sold"], ["died_crossing", "Died on the crossing"]]:
		var parts: Array[String] = []
		for culture: String in country.movement_last_year[side[0]]:
			parts.append("%s %s" % [Style.number(country.movement_last_year[side[0]][culture]), state.cultures[culture].name])
		if not parts.is_empty():
			lines.append("%s: %s." % [side[1], Chronicle.join_words(parts)])
	return "\n".join(lines) if not lines.is_empty() else "Nobody crossed the border."


func _fact(title: String, value: String) -> void:
	_facts.add_child(Style.label(title, Style.QUIET))
	_facts.add_child(Style.label(value))
