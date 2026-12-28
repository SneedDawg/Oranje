class_name MapModes
extends HFlowContainer
## The row of map modes under the map. It shows only the pinned ones, the one in use, and a + that opens the sheet with all of
## them by category. The pins belong to the player, not to a game, so they are kept in a file of their own.

signal chosen(mode: String)

const FILE := "user://map_modes.cfg"
const FIRST_PINS := ["Nations", "Terrain", "Population", "Markets"]   ## Until the player pins others.
const STAR_SIDE := 24.0

var sheet := PanelContainer.new()   ## Lies over the map. The game window puts it there.
var _mode := ""
var _pinned: Array[String] = []
var _all := {}      ## Mode -> its button on the sheet.
var _stars := {}    ## Mode -> the star that pins it.


func setup(mode: String) -> void:
	var file := ConfigFile.new()
	file.load(FILE)   ## A missing file simply leaves the usual pins.
	for pin: Variant in file.get_value("modes", "pinned", FIRST_PINS):
		if pin is String and pin not in _pinned and about(pin) != "":
			_pinned.append(pin)
	_fill_sheet()
	show_mode(mode)


func show_mode(mode: String) -> void:
	_mode = mode
	_refresh()


func close() -> void:
	sheet.hide()
	_refresh()


static func about(mode: String) -> String:
	## What its colours mean, or "" when there is no such map.
	for category: String in MapView.MODES:
		if MapView.MODES[category].has(mode):
			return MapView.MODES[category][mode]
	return ""


func _fill_sheet() -> void:
	sheet.visible = false
	sheet.add_theme_stylebox_override("panel", Style.card())
	sheet.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT, PRESET_MODE_MINSIZE, 8)
	sheet.grow_vertical = GROW_DIRECTION_BEGIN
	var column := VBoxContainer.new()
	sheet.add_child(column)
	var table := GridContainer.new()
	table.columns = 2
	table.add_theme_constant_override("v_separation", 6)
	column.add_child(table)
	for category: String in MapView.MODES:
		table.add_child(Style.label(category, Style.ACCENT))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		table.add_child(row)
		for mode: String in MapView.MODES[category]:
			var pair := HBoxContainer.new()
			pair.add_theme_constant_override("separation", 0)
			_all[mode] = _mode_button(mode)
			_stars[mode] = _star(mode)
			pair.add_child(_all[mode])
			pair.add_child(_stars[mode])
			row.add_child(pair)
	column.add_child(Style.label("A star keeps a map in the row below.", Style.QUIET, 15))


func _refresh() -> void:
	Style.clear(self)
	add_child(Style.label("Map", Style.LIGHT_QUIET))
	for mode in _pinned:
		add_child(_mode_button(mode))
	if _mode not in _pinned:
		add_child(_mode_button(_mode))
	var more := Style.small(Style.button("−" if sheet.visible else "+", func() -> void:
		sheet.visible = not sheet.visible
		_refresh.call_deferred()))
	more.tooltip_text = "Close the list of maps" if sheet.visible else "Show all maps"
	more.custom_minimum_size.x = 36
	add_child(more)
	for mode: String in _all:
		_all[mode].set_pressed_no_signal(mode == _mode)
		_stars[mode].tooltip_text = "Unpin %s" % mode if mode in _pinned else "Pin %s" % mode
		_stars[mode].queue_redraw()


func _mode_button(mode: String) -> Button:
	var button := Style.small(Style.button(mode, func() -> void: chosen.emit.call_deferred(mode)))   ## Later, because the row is then built anew.
	button.toggle_mode = true
	button.set_pressed_no_signal(mode == _mode)
	button.tooltip_text = about(mode)
	return button


func _star(mode: String) -> Button:
	var star := Style.button("", func() -> void:
		if mode in _pinned:
			_pinned.erase(mode)
		else:
			_pinned.append(mode)
		var file := ConfigFile.new()
		file.set_value("modes", "pinned", _pinned)
		file.save(FILE)
		_refresh.call_deferred())
	for look: String in ["normal", "hover", "pressed", "hover_pressed"]:
		star.add_theme_stylebox_override(look, StyleBoxEmpty.new())
	star.custom_minimum_size = Vector2(STAR_SIDE, STAR_SIDE)
	star.draw.connect(func() -> void:
		var points := PackedVector2Array()
		for i in 10:
			points.append(star.size / 2.0 + Vector2.UP.rotated(TAU * i / 10.0) * (8.0 if i % 2 == 0 else 3.6))
		if mode in _pinned:
			star.draw_colored_polygon(points, Style.ACCENT)
		points.append(points[0])
		star.draw_polyline(points, Style.ACCENT if mode in _pinned or star.is_hovered() else Style.QUIET, 1.4, true))
	return star
