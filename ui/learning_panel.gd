class_name LearningPanel
extends VBoxContainer
## Two pages: techs (see TechsPage) and the institutions, with how many of the player's people live with each, where it comes from, and what embracing it costs and does.

signal order(action: Callable)
signal map_wanted(institution: String)
signal techs_wanted

const ROUTES_SHOWN := 3

var state: GameState
var _shown := VBoxContainer.new()
var _techs := TechsPage.new()
var _pages := {}          ## Name -> its button.


func _init() -> void:
	add_child(Style.label("Learning", Style.TEXT, 22))
	var row := HBoxContainer.new()
	var group := ButtonGroup.new()
	for page: String in ["Techs", "Institutions"]:
		_pages[page] = Style.button(page, func() -> void: refresh.call_deferred())
		_pages[page].toggle_mode = true
		_pages[page].button_group = group
		row.add_child(_pages[page])
	_pages.Techs.set_pressed_no_signal(true)
	add_child(row)
	_techs.order.connect(func(action: Callable) -> void: order.emit(action))
	_techs.window_wanted.connect(func() -> void: techs_wanted.emit())
	add_child(_techs)
	_shown.add_theme_constant_override("separation", 6)
	add_child(_shown)


func refresh() -> void:
	Style.clear(_shown)
	_techs.visible = _pages.Techs.button_pressed
	_shown.visible = not _techs.visible
	if _techs.visible:
		_techs.state = state
		_techs.refresh()
		return
	var country: Country = state.countries[state.player]
	var embracing: Dictionary = state.institution_rules.embracing
	_shown.add_child(Style.wrapped("Institutions spread from area to area by land and by sea. Once %d%% of your people live with one, the state can embrace it for %s coins for each person who does not. Naval thought counts coastal people only." % [
		roundi(embracing.from * 100.0), String.num(embracing.price, 2)]))
	var known: Array = state.institution_rules.institutions.keys().filter(func(id: String) -> bool: return state.began.has(id))
	known.sort_custom(func(a: String, b: String) -> bool: return _rank(country, a) > _rank(country, b))
	for institution: String in known:
		_show(country, institution)
	var later: Array = state.institution_rules.institutions.keys().filter(func(id: String) -> bool: return not state.began.has(id))
	if later.is_empty():
		return
	_shown.add_child(Style.heading("Still to begin"))
	for institution: String in later:
		var entry := InstitutionMechanic.about(state, institution)
		_shown.add_child(Style.wrapped("%s, from %d. It can begin in %s." % [entry.name, int(entry.from), entry.born]))


static func _rank(country: Country, institution: String) -> float:
	## Those that can still be embraced come first, the best known on top.
	return InstitutionMechanic.share(country, institution) - (10.0 if country.embraced.has(institution) else 0.0)


func _show(country: Country, institution: String) -> void:
	var entry := InstitutionMechanic.about(state, institution)
	var embraced := country.embraced.has(institution)
	_shown.add_child(Style.heading("%s: embraced" % entry.name if embraced else entry.name))
	_shown.add_child(Style.wrapped(entry.about, Style.TEXT))
	_shown.add_child(TechsPage.bar(InstitutionMechanic.share(country, institution)))
	_shown.add_child(Style.wrapped(_spread_text(country, institution), Style.TEXT))
	var effects := InstitutionMechanic.effect_text(state, country, institution)
	if effects != "":
		_shown.add_child(Style.wrapped(effects, Style.TEXT if embraced else Style.QUIET))
	if not embraced and entry.has("objects"):
		_shown.add_child(Style.wrapped("The %s object, and hold %d%% of all power. Embracing it moves their satisfaction by %d at first." % [EstateMechanic.name_of(state, entry.objects),
			roundi(InstitutionMechanic.objection(state, country, institution) * 100.0), int(state.institution_rules.embracing.objection)]))
	var row := HBoxContainer.new()
	if not embraced:
		var problem := InstitutionMechanic.problem_with_embracing(state, country, institution)
		var button := Style.button("Embrace for %s coins" % Style.number(ceilf(InstitutionMechanic.price(state, country, institution))), func() -> void:
			order.emit.call_deferred(func() -> String: return Commands.embrace(state, state.player, institution)))
		button.disabled = problem != ""
		Style.seal(button)
		row.add_child(button)
		if problem != "":
			_shown.add_child(Style.wrapped(problem))
	row.add_child(Style.button("Show on the map", func() -> void: map_wanted.emit(institution)))
	_shown.add_child(row)


func _spread_text(country: Country, institution: String) -> String:
	## Such as "31% of your people live with it. It comes from Karsholm by sea: +1.9 points a year."
	var text := "%d%% of your %s live with it." % [floori(InstitutionMechanic.share(country, institution) * 100.0), InstitutionMechanic.people_word(state, institution)]
	if InstitutionMechanic.share(country, institution) >= 0.995:
		return text
	var routes := InstitutionMechanic.routes(state, country, institution)
	if routes.is_empty():
		return text + " It does not reach your land yet. It passes on faster where there are many %s." % InstitutionMechanic.about(state, institution).feeds_text
	for route in routes.slice(0, ROUTES_SHOWN):
		var from := "Your own state teaches it" if route.how == "state" else "It passes on between your own areas" if route.place == country.id \
			else "It comes from %s by %s" % [InstitutionMechanic.place_name(state, route.place), route.how]
		text += "\n%s: %+.1f points a year." % [from, route.points * 100.0]
	return text
