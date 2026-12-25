class_name ClientPanel
extends VBoxContainer
## Making a client state out of your own land, inside the Nations tab. While it is open, a click on the map marks or unmarks a province.

signal order(action: Callable)
signal land_changed()
signal place_wanted(province: String)
signal made()   ## The order succeeded, although it answers with words.

var state: GameState
var picking := false
var marked := {}          ## Province id -> true.
var _type := ""
var _origin := ""         ## The chosen one of ClientMechanic.identities, or empty for the first.
var _former := ""
var _name := ""           ## What the player typed.
var _name_box: LineEdit


func toggle(province: String) -> void:
	## A click on the map.
	if not marked.erase(province):
		if ClientMechanic.problem_with_province(state, state.player, province) != "":
			order.emit(func() -> String: return ClientMechanic.problem_with_province(state, state.player, province))
			return
		marked[province] = true
	_origin = ""
	_former = ""
	land_changed.emit()
	refresh.call_deferred()


func close() -> void:
	picking = false
	marked = {}
	_type = ""
	_name = ""
	_origin = ""
	_former = ""
	land_changed.emit()


func _plan() -> Dictionary:
	return {"provinces": marked.keys(), "type": _type, "origin": _origin, "former": _former, "name": _name}


func refresh() -> void:
	if _name_box != null and is_instance_valid(_name_box) and _name_box.has_focus():
		return   ## The player is typing.
	Style.clear(self)
	_name_box = null
	add_child(Style.heading("Client states"))
	if not picking:
		var open := Style.button("Create a client", func() -> void:
			picking = true
			refresh.call_deferred())
		open.tooltip_text = "Give some of your provinces a government of their own under your rule."
		open.alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_child(open)
		return
	for id: String in marked.keys():   ## Land may have been lost since.
		if ClientMechanic.problem_with_province(state, state.player, id) != "":
			marked.erase(id)
	add_child(Style.wrapped("Click your provinces on the map to mark them.", Style.TEXT))
	_show_formers()
	if not marked.is_empty():
		_show_land()
		_show_types()
		if _type != "":
			_show_plan()
	var leave := Style.button("Close", func() -> void:
		close()
		refresh.call_deferred())
	leave.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(leave)


func _show_formers() -> void:
	## Nations of the past whose land you hold. One click marks it all.
	var past := ClientMechanic.formers(state)
	var row := HFlowContainer.new()
	for id: String in past:
		var here: Array = past[id].land.keys().filter(func(province: String) -> bool: return ClientMechanic.problem_with_province(state, state.player, province) == "")
		if here.is_empty() or not ClientMechanic.is_remembered(state, past[id]):
			continue
		var fits: bool = ClientMechanic.identities(state, state.player, here).any(func(one: Dictionary) -> bool: return one.former == id)
		var button := Style.small(Style.button(past[id].name, func() -> void:
			marked = {}
			for province: String in here:
				marked[province] = true
			_origin = "restored" if fits else ""
			_former = id if fits else ""
			land_changed.emit()
			place_wanted.emit(here[0])
			refresh.call_deferred()))
		button.tooltip_text = "%s people. It ended in %d. You hold %d of its %d provinces." % [state.cultures[past[id].people].name, past[id].ended, here.size(), past[id].land.size()]
		if not fits:
			button.disabled = true
			button.tooltip_text += "\nThe %s are no longer the majority in the largest of them." % state.cultures[past[id].people].name
		row.add_child(button)
	if row.get_child_count() > 0:
		add_child(Style.label("Nations that once ruled your land", Style.ACCENT))
		add_child(row)


func _show_land() -> void:
	var land := ClientMechanic.places(state, marked.keys())
	var names := land.map(func(province: Province) -> String: return province.name)
	add_child(Style.wrapped("%s: %s. %s people. The capital is %s." % ["1 province" if land.size() == 1 else "%d provinces" % land.size(), Chronicle.join_words(names),
		Style.number(ClientMechanic.people_in(land)), ClientMechanic.seat_of(land).name], Style.TEXT))
	var who := ClientMechanic.identities(state, state.player, marked.keys())
	var now: Dictionary = who[0]
	var row := HFlowContainer.new()
	for one in who:
		if one.origin == _origin and one.former == _former:
			now = one
	for one in who:
		var button := Style.small(Style.button(one.name if one.origin == "restored" else state.client_rules.origins[one.origin].name, func() -> void:
			_origin = one.origin
			_former = one.former
			refresh.call_deferred()))
		button.toggle_mode = true
		button.set_pressed_no_signal(one == now)
		row.add_child(button)
	add_child(row)
	var origin: Dictionary = state.client_rules.origins[now.origin]
	var text: String = "%s: %s" % [origin.name, now.why]
	if origin.militancy != 0:
		text += " Militancy of its %s people %+d. Liberty Desire %+d." % [state.cultures[now.people].name, int(origin.militancy), int(origin.liberty)]
	add_child(Style.wrapped(text))


func _show_types() -> void:
	add_child(Style.label("Type", Style.ACCENT))
	var row := HFlowContainer.new()
	for type: String in state.client_rules.types:
		var entry: Dictionary = state.client_rules.types[type]
		var problem := ClientMechanic.problem_with_type(state, state.player, marked.keys(), type)
		if problem != "":
			if _type == type:
				_type = ""
		var button := Style.small(Style.button(entry.name, func() -> void:
			_type = type
			refresh.call_deferred()))
		button.toggle_mode = true
		button.set_pressed_no_signal(_type == type)
		button.disabled = problem != ""
		button.tooltip_text = entry.effect if problem == "" else "%s\n%s" % [problem, entry.effect]
		row.add_child(button)
	add_child(row)
	add_child(Style.wrapped("Point at a type to read what it does. Grey types do not fit this land, and pointing at one says why."))


func _show_plan() -> void:
	var plan := _plan()
	var type: Dictionary = state.client_rules.types[_type]
	add_child(Style.wrapped(type.effect, Style.TEXT))
	var payer := ClientTypeMechanic.payer(state, state.player, _type)
	var effects := ClientMechanic.preview(state, state.player, plan)
	var grid := GridContainer.new()
	grid.columns = 2
	Style.ledger(grid, false)
	for line: Array in [
			["Your income from this land", "%s → %s coins a month" % [Style.signed(effects.income[0]), Style.signed(effects.income[1])]],
			["Control there", "%d%% → %d%%" % [roundi(effects.control[0] * 100.0), roundi(effects.control[1] * 100.0)]],
			["Soldiers who stay with it", Style.number(effects.soldiers)],
			["Liberty Desire at the start", "about %d of 100" % roundi(effects.liberty)],
			["Price", "%s coins%s" % [Style.number(effects.price), ", paid by the %s" % EstateMechanic.name_of(state, payer) if payer != "" else ""]]]:
		grid.add_child(Style.label(line[0], Style.QUIET))
		grid.add_child(Style.label(line[1]))
	add_child(grid)
	add_child(Style.wrapped("It also receives a share of your treasury and stores: %d%%, the same as its share of your people." % roundi(100.0 * effects.our_people / maxf(state.population_of(state.player), 1.0))))
	var row := HBoxContainer.new()
	row.add_child(Style.label("Name", Style.QUIET))
	_name_box = LineEdit.new()
	_name_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_name_box.max_length = 40
	_name_box.text = _name
	var unnamed := plan.duplicate()
	unnamed.name = ""
	_name_box.placeholder_text = ClientMechanic.identity(state, state.player, unnamed).name
	_name_box.text_changed.connect(func(text: String) -> void: _name = text)
	_name_box.text_submitted.connect(func(_text: String) -> void: _name_box.release_focus())
	row.add_child(_name_box)
	add_child(row)
	var country: Country = state.countries[state.player]
	var voted := AssemblyMechanic.exists(country)
	var problem := ClientMechanic.problem(state, state.player, plan)
	if voted:
		if problem == "":
			problem = Commands.problem_with_bringing(state, state.player)
		var issue := AssemblyMechanic.with_votes({"asks": "client", "plan": plan, "name": ""}, 1)
		var count := AssemblyMechanic.tally(state, country, issue)
		add_child(Style.wrapped("The %s votes on it at its next meeting. Votes for it today: %d%%. The price is paid when it passes." % [country.assembly_name, roundi(count.yes * 100.0)]))
	var go := Style.button("Bring it to the %s" % country.assembly_name if voted else "Create it", func() -> void:
		order.emit(func() -> String:
			var result := Commands.create_client(state, state.player, _plan())
			if result != "":
				return result
			close()
			made.emit()
			return "The plan goes to the next meeting of the %s." % country.assembly_name if voted else "Your new client is made."))
	go.disabled = problem != ""
	add_child(Style.seal(go))
	if problem != "":
		add_child(Style.wrapped(problem, Style.BAD))
