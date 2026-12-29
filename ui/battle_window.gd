class_name BattleWindow
extends MapWindow
## A small window about one battle on land: who fights, how strong they are and what it has cost them so far.
## It follows the battle day by day, and shows the outcome once it is over.

signal troops_wanted(country: String, type: String)

const WIDTH := 430
const FACE := 80

var province := ""             ## Where the battle on show is.
var _corner := PRESET_BOTTOM_LEFT
var _battle := {}              ## The record in GameState.battles. Kept here to tell the outcome after the state has dropped it.
var _countries: Array = [[], []]   ## The two sides, the player's first.
var _faces: Array[TextureRect] = []
var _names: Array[Label] = []
var _shown: Array[ArmyUnit] = [null, null]   ## Whose faces they are.
var _balance := Control.new()
var _parts := [1.0, 1.0]       ## Strength of each side, for the bar.
var _table := GridContainer.new()
var _titles := {}              ## Row -> the label with its name.
var _figures := {}             ## Row -> its two labels.
var _note := Style.wrapped("")


func _init() -> void:
	super()
	custom_minimum_size.x = WIDTH
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	body.add_child(top)
	for side in 2:
		_faces.append(Style.portrait(FACE))
		_faces[side].texture_filter = TEXTURE_FILTER_LINEAR
		_faces[side].mouse_filter = MOUSE_FILTER_STOP
		_faces[side].mouse_default_cursor_shape = CURSOR_POINTING_HAND
		_faces[side].gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _shown[side] != null and state.countries.has(_shown[side].country):
				troops_wanted.emit(_shown[side].country, "company" if state.unit_types[_shown[side].type].has("society") else _shown[side].type))
		var label := Style.wrapped("", Style.TEXT)
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.size_flags_vertical = SIZE_SHRINK_CENTER
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		_names.append(label)
	for part: Control in [_faces[0], _names[0], _names[1], _faces[1]]:
		top.add_child(part)
	_balance.custom_minimum_size.y = 16
	_balance.tooltip_text = "Strength of the two sides today."
	_balance.draw.connect(_draw_balance)
	body.add_child(_balance)
	_table.columns = 3
	Style.ledger(_table, false)
	body.add_child(_table)
	_add_row("men", "Men fighting", "Soldiers, rebels and porters still in the battle.")
	_add_row("lost", "Men lost", "Since the battle began, and as a share of everyone who has joined it.")
	_add_row("strength", "Strength", "Men, what they carry, their supply and morale, the customs of their nation and the ground they stand on.")
	_add_row("morale", "Morale", "")
	body.add_child(_note)


func _add_row(row: String, title: String, help: String) -> void:
	_figures[row] = [Style.label(""), Style.label("")]
	_titles[row] = Style.label(title, Style.QUIET)
	for cell: Label in [_titles[row]] + _figures[row]:
		cell.tooltip_text = help
		cell.mouse_filter = MOUSE_FILTER_PASS
		_table.add_child(cell)


func open(id: String, to_the_right: bool) -> void:
	## Lies in a lower corner of the map, away from the battle.
	_corner = PRESET_BOTTOM_RIGHT if to_the_right else PRESET_BOTTOM_LEFT
	province = id
	_battle = {}
	_countries = [[], []]
	show()
	refresh()


func refresh() -> void:
	if not visible:
		return
	if state.battles.has(province):
		_battle = state.battles[province]
		_show_battle(state.provinces[province])
	elif _battle.is_empty() or _countries[1].is_empty():
		hide()
	else:
		_show_outcome()
	_settle.call_deferred()


func _settle() -> void:
	## Fits the window to its content, which changes with the number of lines.
	if visible:
		set_anchors_and_offsets_preset(_corner, PRESET_MODE_MINSIZE, 16)


func _show_battle(place: Province) -> void:
	var assault := _battle.values().any(func(record: Dictionary) -> bool: return record.has("assault"))
	_heading.text = ("Assault on the fort of %s" if assault else "Battle of %s") % place.name
	var sides := BattleMechanic.sides_of(state, province)
	if sides[1].is_empty():   ## They made peace today, so the battle ends tomorrow.
		return
	_countries = sides
	var rules: Dictionary = state.war_rules.land
	_titles.morale.tooltip_text = "A side gives way below %d%%." % roundi(rules.retreat_below * 100.0)
	var ground := ""
	for side in 2:
		var units := BattleMechanic.fighters(state, place, _countries[side])
		_parts[side] = BattleMechanic.power_of(state, units, place)
		_name_side(side, units)
		var men := FortMechanic.men_in(units)
		var morale := 0.0
		for unit in units:
			morale += unit.morale * unit.pop.size / maxf(men, 1.0)
		_figures.men[side].text = Style.number(men)
		_figures.strength[side].text = Style.number(_parts[side])
		_figures.morale[side].text = "%d%%" % roundi(morale * 100.0)
		_figures.morale[side].add_theme_color_override("font_color", Style.BAD if morale < rules.retreat_below * 1.6 else Style.TEXT)
		var better: float = rules.ground.get(place.ground, 1.0) - 1.0
		if place.storm_by == "" and better > 0.0 and units.any(func(unit: ArmyUnit) -> bool: return RevoltMechanic.holds_ground(state, unit, place)):
			ground = "%s: strength of %s %+d%%." % [place.ground.replace("_", " ").capitalize(), _side_name(side).replace("The", "the"), roundi(better * 100.0)]
		elif place.storm_by != "" and units.any(func(unit: ArmyUnit) -> bool: return FortMechanic.in_fort(state, unit)):
			ground = "Fort: strength of %s %+d%%." % [_side_name(side).replace("The", "the"), roundi((FortMechanic.walls(state, place) - 1.0) * 100.0)]
	var notes: Array[String] = []
	if ground != "":
		notes.append(ground)
	if place.storm_by == "":
		for side in 2:
			var units := BattleMechanic.fighters(state, place, _countries[side])
			if units.any(func(unit: ArmyUnit) -> bool: return unit.crossed_river and not RevoltMechanic.holds_ground(state, unit, place)):
				var lost := roundi((1.0 - float(rules.river_crossing)) * 100.0)
				notes.append("River crossing: strength of %s -%d%%." % [_side_name(side).replace("The", "the"), lost])
	_show_losses()
	_note.text = " ".join(notes)
	_note.visible = not notes.is_empty()
	_show_strength(true)
	_balance.queue_redraw()


func _show_outcome() -> void:
	## The faces and names stay as they were.
	_show_losses()
	var held: Array[String] = []
	var fled := false
	for side in 2:
		if _countries[side].all(func(country: String) -> bool: return _battle[country].fled):
			fled = true
		else:
			held.append(_side_name(side))
	_note.text = "The battle is over. " + ("%s held the field." % held[0] if fled and held.size() == 1 else "Neither side was beaten." if not fled else "Both sides fell back.")
	_note.show()
	_show_strength(false)


func _show_strength(on: bool) -> void:
	## Once the battle is over, only the losses are left to tell.
	_balance.visible = on
	for row: String in _figures:
		if row != "lost":
			for cell: Label in [_titles[row]] + _figures[row]:
				cell.visible = on


func _show_losses() -> void:
	for side in 2:
		var lost := 0.0
		var joined := 0.0
		for country: String in _countries[side]:
			lost += _battle[country].lost
			joined += _battle[country].men
		_figures.lost[side].text = "%s (%s)" % [Style.number(lost), Style.share(lost, joined)]


func _name_side(side: int, units: Array[ArmyUnit]) -> void:
	_names[side].text = _side_name(side)
	var largest: ArmyUnit = null
	for unit in units:
		if largest == null or unit.pop.size > largest.pop.size:
			largest = unit
	if largest != null:
		_faces[side].texture = Portraits.of_pop(state, largest.pop)
		_shown[side] = largest
		_faces[side].tooltip_text = "Click to see how they are equipped." if state.countries.has(largest.country) and ArmyMechanic.kind(state, largest).category == "soldiers" else ""


func _side_name(side: int) -> String:
	return Chronicle.join_words(_countries[side].map(func(country: String) -> String:
		return "The rebels" if RevoltMechanic.is_rising(country) else String(state.countries[country].map_name)))


func _draw_balance() -> void:
	var whole := maxf(_parts[0] + _parts[1], 1.0)
	var middle := roundf(_balance.size.x * _parts[0] / whole)
	_balance.draw_rect(Rect2(0, 0, middle, _balance.size.y), _color(0))
	_balance.draw_rect(Rect2(middle, 0, _balance.size.x - middle, _balance.size.y), _color(1))
	_balance.draw_line(Vector2(middle, 0), Vector2(middle, _balance.size.y), Style.LIGHT, 2.0)
	_balance.draw_rect(Rect2(Vector2.ZERO, _balance.size), Style.LINE, false, 2.0)


func _color(side: int) -> Color:
	if _countries[side].is_empty():
		return Style.LINE
	var country: String = _countries[side][0]
	return MapTroops.REBEL if RevoltMechanic.is_rising(country) else state.countries[country].color
