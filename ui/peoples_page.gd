class_name PeoplesPage
extends VBoxContainer
## The peoples of the player's country: how the state treats each of them, and the charters they hold.
## Choosing a people opens its details, where the player can change its standing or draw up a charter.

signal order(action: Callable)

var state: GameState
var _chosen := ""
var _standing := ""          ## The standing the player is reading about.
var _drafting := false
var _province := ""          ## Of the charter being drawn up, like the rest here.
var _rights: Array = []
var _duty := ""
var _breaking := false
var _sending := false        ## Working out an order to send them to a province, like the next three.
var _to := ""
var _many := 500
var _forced := false
var _shares := {}


func refresh() -> void:
	Style.clear(self)
	var country: Country = state.countries[state.player]
	_shares = StandingMechanic.shares(state, country)
	if not _shares.has(_chosen):
		_choose("")
	var law: Dictionary = state.laws.peoples[country.peoples_law]
	add_child(Style.wrapped("The law of peoples is %s. %s It is changed on the Laws page. A people with %s can be given a standing of its own here." % [
		law.name, law.description, StandingMechanic.size_needed(state)], Style.TEXT))
	var grid := _table(["People", "Share", "Standing", "Militancy", "Charter"])
	var cultures := _shares.keys()
	cultures.sort_custom(func(a: String, b: String) -> bool: return _shares[a].people > _shares[b].people)
	var few := 0
	for culture: String in cultures:
		if _shares[culture].share < 0.005 and not country.charters.has(culture) and not country.exceptions.has(culture):
			few += 1
			continue
		_add_row(country, grid, culture)
	if few > 0:
		add_child(Style.wrapped("%d more peoples are under half a percent." % few))
	if _chosen != "":
		_show_people(country)


func _choose(culture: String) -> void:
	_chosen = culture
	_standing = ""
	_drafting = false
	_breaking = false
	_sending = false
	_to = ""
	_forced = false


func _table(titles: Array) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = titles.size()
	Style.ledger(grid)
	for title: String in titles:
		grid.add_child(Style.label(title))
	add_child(grid)
	return grid


func _add_row(country: Country, grid: GridContainer, culture: String) -> void:
	var button := Style.small(Style.button(state.cultures[culture].name, func() -> void:
		_choose(culture)
		refresh.call_deferred()))
	button.toggle_mode = true
	button.button_pressed = culture == _chosen
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	grid.add_child(button)
	grid.add_child(Style.label("%d%%" % roundi(_shares[culture].share * 100.0)))
	var standing := StandingMechanic.of(state, country.id, culture)
	grid.add_child(Style.label(_name(standing) + (", by name" if country.exceptions.has(culture) else ""), Style.GOOD if standing in ["accepted", "primary"] else (Style.TEXT if standing == "tolerated" else Style.BAD)))
	var anger := EffectMechanic.average_militancy(EffectMechanic.theirs(state, country, {"who": {"culture": culture}}))
	grid.add_child(Style.label("%.1f" % anger, Style.anger_color(anger)))
	grid.add_child(Style.label(CharterMechanic.area_name(state, country.charters[culture].province) if country.charters.has(culture) else "None"))


func _name(standing: String) -> String:
	return state.standing.standings[standing].name


func _add_lines(lines: PackedStringArray) -> void:
	for line in lines:
		add_child(Style.wrapped(line, Style.TEXT))


func _add_order(text: String, action: Callable, problem := "") -> void:
	var button := Style.button(text, func() -> void: order.emit(action))
	button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	button.disabled = problem != ""
	add_child(Style.seal(button))
	if problem != "":
		add_child(Style.wrapped(problem, Style.BAD))


func _add_choice(row: Container, text: String, on: bool, action: Callable, tip := "") -> void:
	var button := Style.small(Style.button(text, func() -> void:
		action.call()
		refresh.call_deferred()))
	button.toggle_mode = true
	button.button_pressed = on
	button.tooltip_text = tip
	row.add_child(button)


func _show_people(country: Country) -> void:
	var culture := _chosen
	var standing := StandingMechanic.of(state, country.id, culture)
	add_child(Style.heading("%s: %s" % [state.cultures[culture].name, _name(standing)]))
	add_child(Style.wrapped(state.standing.standings[standing].about, Style.TEXT))
	_show_marriage(country)
	_show_sending(country)
	if standing == "primary":
		add_child(Style.wrapped("The primary people changes when another people passes half of the population and you take the decision in the State tab, grant their request, or lose to their revolt."))
		return
	if AssimilationMechanic.is_mixed(state, culture):
		add_child(Style.wrapped("Mixed families have the lower standing of their parent peoples. The law on mixed ancestry sets the rest."))
		return
	if not StandingMechanic.can_be_named(state, _shares[culture], culture):
		add_child(Style.wrapped("They are too few to be named in the law or to hold a charter."))
		return
	_show_standing(country, standing)
	_show_wardship(country)
	_show_charter(country, standing)


func _show_marriage(country: Country) -> void:
	## Whether they marry other peoples, why not, and what would change it.
	var culture := _chosen
	if AssimilationMechanic.is_mixed(state, culture):
		return
	add_child(Style.heading("Marriage with other peoples"))
	var custom := BondsMechanic.custom_of(state, culture)
	add_child(Style.wrapped("%s. %s" % [custom.name, custom.about], Style.TEXT))
	_add_lines(BondsMechanic.neighbours(state, country, culture))
	add_child(Style.wrapped("What changes how often they marry others:", Style.TEXT))
	_add_lines(BondsMechanic.levers(state, country, culture))


func _show_sending(country: Country) -> void:
	var culture := _chosen
	add_child(Style.heading("Send them to a province"))
	if country.resettling.has(culture):
		add_child(Style.wrapped(ResettleMechanic.status(state, country, culture), Style.TEXT))
		_add_order("Stop sending them", func() -> String: return Commands.stop_sending(state, state.player, culture))
		return
	if not _sending:
		var button := Style.button("Choose a province", func() -> void:
			_sending = true
			refresh.call_deferred())
		button.size_flags_horizontal = SIZE_SHRINK_BEGIN
		add_child(button)
		return
	var places := _places_with_room(country, culture)
	if places.is_empty():
		add_child(Style.wrapped("None of your provinces has free land or work for them."))
		return
	if not places.any(func(place: Province) -> bool: return place.id == _to):
		_to = places[0].id
	add_child(Style.wrapped("Province, with the most room first"))
	var row := HFlowContainer.new()
	add_child(row)
	for place: Province in places:
		_add_choice(row, place.name, place.id == _to, func() -> void: _to = place.id)
	add_child(Style.wrapped("How many"))
	row = HFlowContainer.new()
	add_child(row)
	for many: int in [200, 500, 1000, 2000]:
		_add_choice(row, str(many), many == _many, func() -> void: _many = many)
	if ResettleMechanic.may_force(state, country, culture):
		add_child(Style.wrapped("How"))
		row = HFlowContainer.new()
		add_child(row)
		_add_choice(row, "Invite them", not _forced, func() -> void: _forced = false)
		_add_choice(row, "Move them by force", _forced, func() -> void: _forced = true)
	else:
		_forced = false
	var to := _to
	var many := _many
	var forced := _forced
	var problem := ResettleMechanic.problem_with(state, country, culture, to, many, forced)
	if problem == "":
		_add_lines(ResettleMechanic.lines(state, country, culture, to, many, forced))
	_add_order("Move them by force" if forced else "Send them", func() -> String:
		return Commands.send_people(state, state.player, culture, to, many, forced), problem)


func _one_for_each_area(places: Array) -> Array[Province]:
	## The first province of each area. A charter covers the whole area.
	var result: Array[Province] = []
	var seen := {}
	for place: Province in places:
		if not seen.has(place.area):
			seen[place.area] = true
			result.append(place)
	return result


func _places_with_room(country: Country, culture: String) -> Array[Province]:
	## The provinces they could go to, those with the most room first.
	var rooms := {}
	for place in country.provinces:
		if ResettleMechanic.stopped_by(state, country, culture, place.id) == "":
			rooms[place] = ResettleMechanic.room(state, country, place, culture)
	var places: Array[Province] = []
	places.assign(rooms.keys())
	places.sort_custom(func(a: Province, b: Province) -> bool: return rooms[a] > rooms[b])
	return places.slice(0, 10)


func _show_standing(country: Country, standing: String) -> void:
	var culture := _chosen
	add_child(Style.heading("Change their standing"))
	var row := HFlowContainer.new()
	add_child(row)
	for other: String in StandingMechanic.scale(state):
		if other != "primary":
			_add_choice(row, _name(other), other == (_standing if _standing != "" else standing), func() -> void: _standing = other, state.standing.standings[other].about)
	if _standing in ["", standing]:
		return
	var wanted := _standing
	add_child(Style.wrapped(state.standing.standings[wanted].about, Style.TEXT))
	var exceptions := country.exceptions.duplicate()
	exceptions[culture] = wanted
	_add_lines(EffectMechanic.standing_lines(state, country, [culture], country.first_people, country.peoples_law, exceptions))
	var problem := ""
	if AssemblyMechanic.exists(country):
		problem = Commands.problem_with_bringing(state, country.id)
		_add_lines(EffectMechanic.vote_line(state, country, {"asks": "standing", "culture": culture, "standing": wanted}))
	_add_order("Bring to the %s: %s" % [country.assembly_name, _name(wanted)] if AssemblyMechanic.exists(country) else "Enact: %s" % _name(wanted),
		func() -> String: return Commands.change_standing(state, state.player, culture, wanted), problem)


func _show_wardship(country: Country) -> void:
	var culture := _chosen
	var law := WardshipMechanic.law_of(state, country)
	var bound: bool = country.wards.has(culture)
	if not bound and (law.serves == "nobody" or not WardshipMechanic.low_enough(state, country, culture)):
		return
	add_child(Style.heading("Wardship"))
	if bound:
		add_child(Style.wrapped("They are %s. %s of them serve." % [String(law.name).to_lower(), Style.number(WardshipMechanic.people_of(state, country, culture))], Style.TEXT))
	_add_lines(WardshipMechanic.effect_lines(state, law))
	if bound:
		var lines := PackedStringArray(["Releasing them: their militancy %+.1f at once." % -state.rules.wardship.release_calms])
		if law.serves == "gentry":
			lines.append("Satisfaction of the gentry %+d, fading over the years." % int(state.rules.wardship.release_satisfaction))
		_add_lines(lines)
		_add_order("Release them", func() -> String: return Commands.set_wards(state, state.player, culture, false))
		return
	_add_lines(PackedStringArray(["Binding them: their militancy %+.1f at once, and a revolt is likelier for a year." % state.rules.wardship.bound_angers]))
	_add_order("Make them %s" % String(law.name).to_lower(), func() -> String: return Commands.set_wards(state, state.player, culture, true))


func _show_charter(country: Country, standing: String) -> void:
	var culture := _chosen
	add_child(Style.heading("Charter"))
	if country.charters.has(culture):
		var charter: Dictionary = country.charters[culture]
		add_child(Style.wrapped("Held in %s since %d. %s" % [CharterMechanic.place_name(state, charter.province), (int(charter.since) - 1) / 12, CharterMechanic.covered(state, charter.province)], Style.TEXT))
		for right: String in charter.rights:
			add_child(Style.wrapped("%s. %s" % [state.standing.rights[right].name, CharterMechanic.right_text(state, charter, right)], Style.TEXT))
		add_child(Style.wrapped("Their ways are protected. They keep their faith and customs, and the faith law does not touch them.", Style.TEXT))
		if PoliticsMechanic.months(state) < charter.home_by and not CharterMechanic.lives_in(state, state.provinces[charter.province], culture):
			add_child(Style.wrapped("They have until %d to settle there." % ((int(charter.home_by) - 1) / 12), Style.TEXT))
		add_child(Style.wrapped("In return: %s" % CharterMechanic.duty_text(state, country, culture, charter), Style.TEXT))
		if not _breaking:
			var button := Style.button("Break the charter", func() -> void:
				_breaking = true
				refresh.call_deferred())
			button.size_flags_horizontal = SIZE_SHRINK_BEGIN
			add_child(button)
			return
		var scope := {"id": "end_charter", "source": "decisions", "who": {"culture": culture}, "culture": culture, "province": charter.province}
		_add_lines(DecisionMechanic.effect_lines(state, country, scope))
		_add_order("Yes, break it", func() -> String: return Commands.break_charter(state, state.player, culture))
		return
	if not standing in ["tolerated", "accepted"]:
		add_child(Style.wrapped("Only a Tolerated or Accepted people can hold a charter."))
		return
	if not _drafting:
		var button := Style.button("Draw up a charter", func() -> void:
			var usual := CharterMechanic.propose(state, country, culture)
			_province = usual.province
			_rights = usual.rights
			_duty = usual.duty
			_drafting = true
			refresh.call_deferred())
		button.size_flags_horizontal = SIZE_SHRINK_BEGIN
		add_child(button)
		return
	_show_draft(country)


func _show_draft(country: Country) -> void:
	var culture := _chosen
	var places: Array = country.provinces.filter(func(place: Province) -> bool:
		return CharterMechanic.lives_in(state, place, culture))
	places.sort_custom(func(a: Province, b: Province) -> bool: return a.people_by("culture").get(culture, 0.0) > b.people_by("culture").get(culture, 0.0))
	add_child(Style.wrapped("They serve the state, and the state protects them and their ways. The more rights they hold, the more they owe."))
	add_child(Style.wrapped("The area where they live"))
	var row := HFlowContainer.new()
	add_child(row)
	for place: Province in _one_for_each_area(places).slice(0, 6):
		_add_choice(row, CharterMechanic.area_name(state, place.id), place.area == state.provinces[_province].area, func() -> void: _province = place.id)
	var new_homes := _places_with_room(country, culture).filter(func(place: Province) -> bool:
		return not CharterMechanic.lives_in(state, place, culture) and ResettleMechanic.room(state, country, place, culture) >= CharterMechanic.new_home_people(state, country, culture, place.id))
	if not new_homes.is_empty():
		add_child(Style.wrapped("Or a new home, with room for them"))
		row = HFlowContainer.new()
		add_child(row)
		for place: Province in _one_for_each_area(new_homes).slice(0, 6):
			_add_choice(row, CharterMechanic.area_name(state, place.id), place.area == state.provinces[_province].area, func() -> void: _province = place.id)
	var charter := CharterMechanic.draft(state, country, culture, _province, _rights, _duty)
	add_child(Style.wrapped(CharterMechanic.covered(state, _province), Style.TEXT))
	add_child(Style.wrapped("Rights, one to %d" % int(state.standing.charters.most_rights)))
	row = HFlowContainer.new()
	add_child(row)
	for right: String in state.standing.rights:
		if state.standing.rights[right].get("needs_trade", false) and charter.trade == "":
			continue
		_add_choice(row, state.standing.rights[right].name, right in _rights, func() -> void:
			if right in _rights:
				_rights.erase(right)
			else:
				_rights.append(right), CharterMechanic.right_text(state, charter, right))
	add_child(Style.wrapped("What they owe"))
	row = HFlowContainer.new()
	add_child(row)
	for duty: String in state.standing.duties:
		if not state.standing.duties[duty].get("needs_coast", false) or CharterMechanic.has_coast(state, state.provinces[_province]):
			_add_choice(row, state.standing.duties[duty].name, duty == _duty, func() -> void: _duty = duty)
	var problem := CharterMechanic.problem_with(state, country, culture, charter)
	if problem == "":
		_add_lines(CharterMechanic.lines(state, country, culture, charter))
	var province := _province
	var rights := _rights.duplicate()
	var owed := _duty
	_add_order("Grant the charter", func() -> String: return Commands.grant_charter(state, state.player, culture, province, rights, owed), problem)
