class_name TroopsWindow
extends MapWindow
## A typical soldier of each kind a nation has, what they carry and lack, and how their weapons changed over the years.
## A second nation can stand beside the first.

const FACE := 160

var country := ""
var type := "company"          ## For peoples who live by custom, "company" shows their warriors.
var other := ""                ## The nation to compare with, or empty.
var _countries := OptionButton.new()
var _others := OptionButton.new()
var _types := HFlowContainer.new()
var _people := HBoxContainer.new()
var _table := GridContainer.new()
var _years := VBoxContainer.new()


func _init() -> void:
	super()
	custom_minimum_size = Vector2(760, 0)
	_heading.text = "Typical troops"
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	for list: OptionButton in [_countries, _others]:
		list.focus_mode = FOCUS_NONE
		list.size_flags_horizontal = SIZE_EXPAND_FILL
		list.clip_text = true
		Style.small(list)
	_countries.item_selected.connect(func(index: int) -> void:
		country = _countries.get_item_metadata(index)
		refresh())
	_others.item_selected.connect(func(index: int) -> void:
		other = _others.get_item_metadata(index)
		refresh())
	top.add_child(_countries)
	top.add_child(Style.label("Compare with", Style.QUIET))
	top.add_child(_others)
	body.add_child(top)
	body.add_child(_types)
	_people.add_theme_constant_override("separation", 20)
	body.add_child(_people)
	body.add_child(_table)
	body.add_child(_years)
	body.add_theme_constant_override("separation", 10)
	Style.ledger(_table, false)


func open(id: String, kind := "company") -> void:
	country = id
	type = kind
	if other == id:
		other = ""
	show()
	refresh()


func refresh() -> void:
	if not visible:
		return
	if not state.countries.has(country) or state.countries[country].provinces.is_empty():
		country = state.player
	if other != "" and state.countries[other].provinces.is_empty():
		other = ""
	_fill(_countries, country, false)
	_fill(_others, other, true)
	_show_types()
	var shown: Array[Dictionary] = [_typical(country)]
	if other != "":
		shown.append(_typical(other))
	Style.clear(_people)
	for man in shown:
		_people.add_child(_face(man))
	_show_table(shown)
	Style.clear(_years)
	if shown.size() == 2 and _arms(shown[0]) == _arms(shown[1]):
		_show_years(shown)
	else:
		for man in shown:
			_show_years([man])
	reset_size.call_deferred()


func _fill(list: OptionButton, chosen: String, with_nobody: bool) -> void:
	## The player's nation and every nation it has met.
	list.clear()
	if with_nobody:
		list.add_item("Nobody")
		list.set_item_metadata(0, "")
	var known: Array = [state.player] + state.countries[state.player].contacts
	for war in WarMechanic.wars_of(state, state.player):
		known.append_array(WarMechanic.foes(war, state.player) + WarMechanic.friends(war, state.player))
	for id: String in [country, other]:
		if id != "":
			known.append(id)
	var seen := {}
	for id: String in known:
		if seen.has(id) or state.countries[id].provinces.is_empty() or with_nobody and id == country:
			continue
		seen[id] = true
		list.add_item(state.countries[id].name)
		list.set_item_metadata(list.item_count - 1, id)
	for i in list.item_count:
		if list.get_item_metadata(i) == chosen:
			list.select(i)


func _show_types() -> void:
	Style.clear(_types)
	for each: String in state.unit_types:
		var kind: Dictionary = state.unit_types[each]
		if kind.category != "soldiers" or each == "rebels" or kind.has("society"):
			continue
		var title: String = state.unit_types[_kind_in(country, each)].name
		if other != "" and _kind_in(other, each) != _kind_in(country, each):
			title += " / " + String(state.unit_types[_kind_in(other, each)].name)
		var button := Style.small(Style.button(title, func() -> void:
			type = each
			refresh.call_deferred()))   ## This button goes away in it.
		button.toggle_mode = true
		button.button_pressed = each == type
		_types.add_child(button)


func _kind_in(id: String, kind: String) -> String:
	return ArmyMechanic.foot_of(state, id) if kind == "company" else kind


func _typical(id: String) -> Dictionary:
	## {country, type, units, men, unit, pop}. unit is null when it has none, and pop is then someone who could serve.
	var nation: Country = state.countries[id]
	var kind := _kind_in(id, type)
	var units := state.units_of(id).filter(func(unit: ArmyUnit) -> bool: return unit.type == kind)
	var peoples := {}
	for unit: ArmyUnit in units:
		peoples[unit.pop.culture] = peoples.get(unit.pop.culture, 0.0) + unit.pop.size
	var result := {"country": nation, "type": kind, "units": units, "men": FortMechanic.men_in(units), "unit": null, "pop": null}
	for unit: ArmyUnit in units:
		if result.unit == null or [peoples[unit.pop.culture], unit.pop.size] > [peoples[result.unit.pop.culture], result.unit.pop.size]:
			result.unit = unit
			result.pop = unit.pop
	if result.pop == null:
		var places: Array[Province] = [state.provinces[nation.capital]]
		places.append_array(nation.provinces)
		for place in places:
			for pop in place.pops:
				if pop.pop_class == "farmers" and pop.owner == 0 and (result.pop == null or pop.size > result.pop.size):
					result.pop = pop
			if result.pop != null:
				break
	return result


func _face(man: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	var kind: Dictionary = state.unit_types[man.type]
	var text := Style.wrapped("", Style.TEXT)
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	if man.pop != null:
		var pop: Pop = man.pop
		var picture := Style.portrait(FACE)
		var home: String = man.unit.raised_in if man.unit != null and man.unit.raised_in != "" else pop.province
		picture.texture = Portraits.texture(pop.genes, "soldier", false, pop.id, Portraits.ground_of(home), Portraits.wardrobes_of(state, pop.culture, pop.genes))
		row.add_child(picture)
		text.text = "%s from %s, once one of its %s. About %d cm tall.\n" % [state.cultures[pop.culture].name, state.provinces[home].name,
			state.classes[pop.pop_class].name.to_lower(), roundi(BodyMechanic.height(state, pop))]
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_child(_title("%s of %s" % [kind.name, man.country.map_name]))
	text.text += _outfit(man)
	column.add_child(text)
	row.add_child(column)
	return row


func _title(words: String) -> Label:
	var title := Style.wrapped(words, Style.TEXT)
	title.add_theme_font_size_override("font_size", 18)
	return title


func _outfit(man: Dictionary) -> String:
	## What the typical man carries and lacks, in words.
	var unit: ArmyUnit = man.unit
	if unit == null:
		return "%s has none now. This is who would serve." % man.country.map_name
	var kind: Dictionary = state.unit_types[man.type]
	var lines: Array[String] = []
	if kind.has("arms"):
		lines.append(EquipmentMechanic.about(state, EquipmentMechanic.pattern_of(state, unit)).about)
	elif man.type == "militia":
		lines.append("He brought his own weapon from home.")
	if kind.get("uniform", false):
		lines.append("He wears the uniform of %s." % man.country.map_name if unit.uniforms >= 0.5 else "He has no uniform and wears his own clothes.")
	if kind.get("keeps", {}).has("horses") and EquipmentMechanic.share_of(unit, "horses") < 0.8:
		lines.append("His unit is short of horses.")
	if unit.weapons < 0.8:
		lines.append("Many of his comrades have no usable weapon.")
	if unit.pop.food < 0.8:
		lines.append("He is hungry.")
	if unit.paid < 0.8:
		lines.append("He is owed pay.")
	return " ".join(lines)


func _average(man: Dictionary, value: Callable) -> float:
	## Over all men of this kind.
	var sum := 0.0
	for unit: ArmyUnit in man.units:
		sum += value.call(unit) * unit.pop.size
	return sum / maxf(man.men, 1.0)


func _strength(man: Dictionary) -> float:
	var kind: Dictionary = state.unit_types[man.type]
	var base: float = state.war_rules.land.charge if kind.has("open_ground") else kind.get("fights_at_home", kind.get("fights", 1.0))
	var weapon := _average(man, func(unit: ArmyUnit) -> float: return EquipmentMechanic.blend(state, unit, "strength"))
	if man.units.is_empty():
		weapon = EquipmentMechanic.about(state, EquipmentMechanic.first_pattern(state, man.country, man.type)).strength if kind.has("arms") else 1.0
	return base * weapon * man.country.effect("fights") * SpendingMechanic.strength(state, man.country.id)


func _show_table(shown: Array[Dictionary]) -> void:
	Style.clear(_table)
	_table.columns = shown.size() + 1
	var share := func(value: Callable) -> Callable:
		return func(man: Dictionary) -> String: return "–" if man.units.is_empty() else "%d%%" % roundi(_average(man, value) * 100.0)
	_row(shown, "Units and men", "", func(man: Dictionary) -> String: return "none" if man.units.is_empty() else "%d %s, %s men" % [man.units.size(), "unit" if man.units.size() == 1 else "units", Style.number(man.men)])
	_row(shown, "Strength of each man", "At full supply and morale, with the laws and customs of the nation. Horse: on open ground against men with pikes. Battery: with Foot beside it. Militia: at home.",
		func(man: Dictionary) -> String: return "%.2f" % _strength(man))
	if shown.any(func(man: Dictionary) -> bool: return state.unit_types[man.type].has("arms")):
		_row(shown, "Weapon", "The newest pattern that the nation knows.", func(man: Dictionary) -> String:
			var arms: String = state.unit_types[man.type].get("arms", "")
			return "" if arms == "" else String(EquipmentMechanic.about(state, _best(man)).name))
		_row(shown, "Men who have it", "The others still carry an older pattern.", share.call(func(unit: ArmyUnit) -> float: return _has_best(unit)))
	_row(shown, "Usable weapons", "", share.call(func(unit: ArmyUnit) -> float: return unit.weapons))
	for good: String in state.unit_types[_kind_in(country, type)].get("keeps", {}):
		_row(shown, state.goods[good].name, "Share of what the units need.", share.call(func(unit: ArmyUnit) -> float: return EquipmentMechanic.share_of(unit, good)))
	if state.unit_types[_kind_in(country, type)].get("uniform", false):
		_row(shown, "Men in uniform", "Uniforms come with standing armies. They prevent %d%% of deaths from sickness and weather." % roundi(EquipmentMechanic.rules(state).uniform_saves * 100.0),
			share.call(func(unit: ArmyUnit) -> float: return unit.uniforms))
	_row(shown, "Supply", "The lowest of pay, food, gunpowder, weapons, horses and cannon.", share.call(func(unit: ArmyUnit) -> float: return unit.supply))


func _best(man: Dictionary) -> String:
	return EquipmentMechanic.newest(state, man.country, state.unit_types[man.type].arms)


func _has_best(unit: ArmyUnit) -> float:
	var arms: String = ArmyMechanic.kind(state, unit).get("arms", "")
	if arms == "":
		return 1.0
	var best := EquipmentMechanic.newest(state, state.countries[unit.country], arms)
	return 1.0 if EquipmentMechanic.pattern_of(state, unit) == best else unit.swapped if unit.next_pattern == best else 0.0


func _row(shown: Array[Dictionary], title: String, help: String, words: Callable) -> void:
	var cells: Array[Label] = [Style.label(title, Style.QUIET)]
	for man in shown:
		cells.append(Style.label(words.call(man)))
	for cell in cells:
		cell.tooltip_text = help
		cell.mouse_filter = MOUSE_FILTER_PASS
		_table.add_child(cell)


func _arms(man: Dictionary) -> String:
	return state.unit_types[man.type].get("arms", "")


func _when(man: Dictionary, pattern: String) -> String:
	if man.country.patterns_since.has(pattern):
		return str(int(man.country.patterns_since[pattern]))
	var entry := EquipmentMechanic.about(state, pattern)
	return "Known, no unit has it" if not entry.has("tech") or man.country.techs.has(entry.tech) else "Tech not known"


func _show_years(men: Array) -> void:
	## One box for each weapon, from the oldest. Those that nobody has yet are pale.
	var arms := _arms(men[0])
	if arms == "":
		return
	_years.add_child(Style.label("Weapons of %s over the years" % " and ".join(men.map(func(man: Dictionary) -> String: return man.country.map_name)), Style.QUIET))
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 6)
	for pattern in EquipmentMechanic.patterns_of(state, arms):
		var entry := EquipmentMechanic.about(state, pattern)
		var when := _when(men[0], pattern)
		if men.size() == 2:
			when = "\n".join(men.map(func(man: Dictionary) -> String: return "%s: %s" % [man.country.map_name, _when(man, pattern) if man.country.patterns_since.has(pattern) else "not yet"]))
		var carried := men.any(func(man: Dictionary) -> bool: return man.country.patterns_since.has(pattern))
		var name_label := Style.wrapped(entry.name, Style.TEXT)
		var year := Style.wrapped(when)
		for label: Label in [name_label, year]:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var column := VBoxContainer.new()
		column.add_child(name_label)
		column.add_child(year)
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", SkinBox.make("box", Vector2(12, 12), Vector2(8, 6)))
		box.add_child(column)
		box.size_flags_horizontal = SIZE_EXPAND_FILL
		box.size_flags_stretch_ratio = 1.0
		box.modulate.a = 1.0 if carried else 0.5
		box.tooltip_text = "%s\nStrength %+d%% next to the oldest weapon." % [entry.about, roundi((entry.strength / EquipmentMechanic.about(state, EquipmentMechanic.patterns_of(state, arms)[0]).strength - 1.0) * 100.0)]
		strip.add_child(box)
	_years.add_child(strip)
