class_name LawsPanel
extends VBoxContainer
## Two pages: the assembly, and every law of the player's country with who is for or against a change. Also petitions and risings.
## The list of laws comes from "menu" in laws.json, so a new law appears here by itself.

signal order(action: Callable)
signal province_chosen(province: String)

var state: GameState
var _petition := VBoxContainer.new()
var _petition_text := Style.wrapped("", Style.TEXT)
var _grant: Button
var _risings := VBoxContainer.new()
var _laws := VBoxContainer.new()
var _assembly := AssemblyPage.new()
var _pages := {}     ## Title -> what it shows.
var _page := "Laws"
var _page_buttons := HBoxContainer.new()
var _intro := Style.wrapped("")
var _rows := {}      ## kind -> {title, buttons, about, sides, compensate, enact}
var _looked_at := {} ## kind -> the setting the player is reading about


func _init() -> void:
	add_child(Style.label("Laws", Style.TEXT, 22))
	_petition.add_child(Style.heading("Petition"))
	_petition.add_child(_petition_text)
	var answers := HBoxContainer.new()
	_grant = Style.button("Grant it", func() -> void:
		order.emit(func() -> String: return Commands.answer_petition(state, state.player, true)))
	answers.add_child(Style.seal(_grant))
	answers.add_child(Style.button("Refuse", func() -> void:
		order.emit(func() -> String: return Commands.answer_petition(state, state.player, false))))
	_petition.add_child(answers)
	add_child(_petition)
	add_child(_risings)
	add_child(_page_buttons)
	var group := ButtonGroup.new()
	var laws := VBoxContainer.new()
	_pages = {"Laws": laws, "Assembly": _assembly}
	for title: String in _pages:
		var choice := Style.small(Style.button(title, open_page.bind(title)))
		choice.name = title
		choice.toggle_mode = true
		choice.button_group = group
		choice.size_flags_horizontal = SIZE_EXPAND_FILL
		_page_buttons.add_child(choice)
		add_child(_pages[title])
	_assembly.order.connect(func(action: Callable) -> void: order.emit(action))
	laws.add_child(_intro)
	_laws.add_theme_constant_override("separation", 10)
	laws.add_child(_laws)
	open_page("Laws")


func setup() -> void:
	Style.clear(_laws)
	_rows.clear()
	for kind: String in state.laws.menu:
		var box := VBoxContainer.new()
		var row := {"title": Style.heading(""), "buttons": HFlowContainer.new(), "about": Style.wrapped("", Style.TEXT),
			"sides": Style.wrapped(""), "compensate": CheckBox.new(), "enact": null, "box": box}
		row.enact = Style.button("", func() -> void:
			var law: String = _looked_at[kind]
			var pay: bool = row.compensate.visible and row.compensate.button_pressed
			order.emit(func() -> String: return _order_law(kind, law, pay)))
		Style.seal(row.enact)
		row.enact.size_flags_horizontal = SIZE_SHRINK_BEGIN
		row.compensate.focus_mode = FOCUS_NONE
		row.compensate.toggled.connect(func(_on: bool) -> void: refresh())
		for law: String in PoliticsMechanic.settings(state, kind):
			var button := Style.button(state.laws[kind][law].name, func() -> void:
				_looked_at[kind] = law
				refresh())
			button.toggle_mode = true
			button.name = law
			row.buttons.add_child(button)
		for part: String in ["title", "buttons", "about", "sides", "compensate", "enact"]:
			box.add_child(row[part])
		_laws.add_child(box)
		_rows[kind] = row


func open_page(title: String) -> void:
	_page = title
	for page: String in _pages:
		_pages[page].visible = page == title
		(_page_buttons.get_node(page) as Button).set_pressed_no_signal(page == title)
	if state != null:
		refresh()


func refresh() -> void:
	var country: Country = state.countries[state.player]
	_intro.text = "Choose a setting to see what it does and who wants it. " + ("The %s votes on every change." % country.assembly_name if AssemblyMechanic.exists(country) else "You decide alone.")
	_assembly.state = state
	if _page == "Assembly":
		_assembly.refresh()
	_show_petition()
	_show_risings()
	for kind: String in _rows:
		_rows[kind].box.visible = PoliticsMechanic.matters(state, state.countries[state.player], kind)
		_show_law(kind)


func _show_petition() -> void:
	var country: Country = state.countries[state.player]
	_petition.visible = not country.petition.is_empty()
	if country.petition.is_empty():
		return
	var months: int = maxi(0, country.petition.until - PoliticsMechanic.months(state))
	_petition_text.text = "%s\nNo answer within %d months counts as a refusal." % [PoliticsMechanic.petition_text(state, country.petition), months]
	_grant.text = "Grant it"


func _show_risings() -> void:
	Style.clear(_risings)
	for province in state.provinces_of(state.player):
		if not state.revolts.has(province.id):
			continue
		if _risings.get_child_count() == 0:
			_risings.add_child(Style.heading("Risings"))
		var text := Style.wrapped("%s: %s" % [province.name, rising_text(state, province)], Style.BAD)
		_risings.add_child(text)
		var go := Style.button("Show %s" % province.name, func() -> void: province_chosen.emit(province.id))
		go.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_risings.add_child(go)


static func rising_text(state: GameState, province: Province) -> String:
	var revolt: Revolt = state.revolts[province.id]
	var both := RevoltMechanic.strength(state, province)
	var going := "Neither side is winning"
	if absf(revolt.progress) > state.rules.revolts.ends_at * 0.2:
		going = "The rebels are winning" if revolt.progress > 0.0 else "The rebels are losing"
	return "%s people have risen. They want %s. Their strength is %d against %d. %s." % [
		Style.number(RevoltMechanic.people_in(RevoltMechanic.rebels_in(state, province))),
		RevoltMechanic.demand_text(state, revolt.demand), roundi(both.rebels), roundi(both.defenders), going]


func _show_law(kind: String) -> void:
	var row: Dictionary = _rows[kind]
	var country: Country = state.countries[state.player]
	var now := PoliticsMechanic.current(state, country, kind)
	var law: String = _looked_at.get(kind, now)
	row.title.text = "%s: %s" % [state.laws.menu[kind].name, state.laws[kind][now].name]
	for button: Button in row.buttons.get_children():
		button.set_pressed_no_signal(button.name == law)
	row.about.text = state.laws[kind][law].description + _numbers(kind, country)
	row.enact.visible = law != now
	row.sides.visible = law != now
	row.compensate.visible = false
	if law == now:
		return
	var sides := PoliticsMechanic.sides(state, country.id, kind, law)
	row.sides.text = "For, %d%% of influence: %s\nAgainst, %d%%: %s" % [roundi(sides["for"] * 100.0), _names(sides.supporters),
		roundi(sides["against"] * 100.0), _names(sides.opponents)]
	var cost := 0.0
	var owed := SlaveryMechanic.compensation(state, country.id) if kind == "slavery" and not state.laws.slavery[law].allowed else 0.0
	if owed > 0.0:
		row.compensate.visible = true
		row.compensate.text = "Pay the owners %s coins, so that they are less angry" % Style.number(owed)
		if row.compensate.button_pressed:
			cost = owed
	var name: String = state.laws[kind][law].name
	if not AssemblyMechanic.exists(country):
		row.enact.text = "Enact: %s" % name
		row.enact.disabled = country.treasury < cost
		return
	var issue := AssemblyMechanic.with_votes({"asks": "law", "kind": kind, "law": law, "compensate": cost > 0.0}, 1)
	row.sides.text += "\nIn the %s: %d%% for it, if you bring it and it voted today." % [country.assembly_name, roundi(AssemblyMechanic.tally(state, country, issue).yes * 100.0)]
	var brought: Dictionary = country.assembly.get("yours", {})
	row.enact.text = "Bring to the %s: %s" % [country.assembly_name, name]
	if not brought.is_empty():
		row.sides.text += " You already bring: %s. This would replace it." % AssemblyMechanic.title(state, brought)


func _order_law(kind: String, law: String, pay: bool) -> String:
	var country: Country = state.countries[state.player]
	if AssemblyMechanic.exists(country):
		return Commands.bring_issue(state, country.id, {"asks": "law", "kind": kind, "law": law, "compensate": pay})
	return Commands.change_law(state, country.id, kind, law, pay)


static func _names(groups: Dictionary) -> String:
	## The heaviest groups first.
	if groups.is_empty():
		return "nobody"
	var names := groups.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return groups[a] > groups[b])
	return ", ".join(names.slice(0, 5)) + (" and others" if names.size() > 5 else "")


func _numbers(kind: String, country: Country) -> String:
	## Who the law as it stands now holds down.
	match kind:
		"land":
			return _land_grants(country)
		"meetings":
			var law: String = _looked_at.get("meetings", country.meeting_law)
			return " %s %+d%%. Satisfaction of every estate %+d." % [state.estate_rules.effect_words.control, roundi(state.laws.meetings[law].control * 100.0),
				roundi(state.laws.views.meetings.farmers.get(law, 0.0) * state.estate_rules.rules.law_points)]
		"slavery":
			var enslaved := 0.0
			for province in country.provinces:
				for pop in province.pops:
					if SlaveryMechanic.is_owned(state, pop):
						enslaved += pop.size
			return " %s people here are enslaved." % Style.number(enslaved) if enslaved > 0.0 else ""
		"slave_trade":
			return _captives(country)
		"castes":
			return _limits(country)
	return ""


func _land_grants(country: Country) -> String:
	## Whose privilege the setting on show is.
	var law: Dictionary = state.laws.land[_looked_at.get("land", country.land_law)]
	if not law.has("estate"):
		return " It is nobody's privilege."
	var privilege: Dictionary = state.estate_rules.estates[law.estate].privileges[law.privilege]
	var text := " It counts as a privilege of the %s, who gain weight for as long as it lasts." % EstateMechanic.name_of(state, law.estate)
	for effect: String in privilege.effects:
		text += " %s %+d%%." % [state.estate_rules.effect_words[effect], roundi(privilege.effects[effect] * 100.0)]
	text += " Speed at which people clear land %+d%%." % roundi((law.clearing - 1.0) * 100.0) if law.clearing != 1.0 else ""
	text += " Speed at which they improve fields %+d%%." % roundi((law.improving - 1.0) * 100.0) if law.improving != 1.0 else ""
	return text


func _captives(country: Country) -> String:
	var text := " A buyer pays about %d coins for each person here now." % roundi(SlaveTradeMechanic.price_in(state, country))
	for year: Array in [[country.movement, "This year"], [country.movement_last_year, "Last year"]]:
		var landed := 0.0
		var died := 0.0
		for culture: String in year[0].by_force:
			landed += year[0].by_force[culture]
			died += year[0].died_crossing[culture]
		if landed > 0.0:
			text += "\n%s %s captives were landed. %s more died on the crossing." % [year[1], Style.number(landed), Style.number(died)]
	return text


func _limits(country: Country) -> String:
	## Lists which groups the law holds back, and the highest class each can rise to.
	var held := {}
	var seen := {}
	for province in country.provinces:
		for pop in province.pops:
			if seen.has(pop.culture):
				continue
			seen[pop.culture] = true
			var highest := ""
			for pop_class: String in state.classes:
				if not state.classes[pop_class].get("owned", false) and CasteMechanic.may_enter(state, country.id, pop.culture, state.classes.keys()[0], pop_class):
					highest = pop_class
			if state.classes[highest].rank < ContactMechanic.top_rank(state):
				held.get_or_add(highest, []).append(state.cultures[pop.culture].name)
	var text := ""
	for pop_class: String in held:
		text += "\nToday these can rise no higher than %s: %s." % [state.classes[pop_class].name.to_lower(), Chronicle.join_words(held[pop_class])]
	return text
