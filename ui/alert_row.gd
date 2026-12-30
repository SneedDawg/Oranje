class_name AlertRow
extends Control
## The stamps at the top of the map: what the player should know of right now. See Alerts and data/alerts.json.
## Right-click dismisses a stamp until the same thing happens somewhere else, or gets worse. Shift + right-click turns its kind off.
## What was dismissed is forgotten with the window. Which kinds are off is kept by NewsSettings.

signal place_chosen(province: String)
signal page_wanted(kind: String, item: Dictionary)   ## For alerts that have no place on the map.

const UNFOLDED := 6.0        ## Seconds a new stamp shows its words.
const NOTE_STAYS := 7.0
const DAILY_REFRESH := 500   ## Least milliseconds between two looks while days go by.
const HEIGHT := 36.0
const TIP_WIDTH := 390.0
const GAP := 5.0

var state: GameState
var settings: NewsSettings

var _row := HBoxContainer.new()
var _tip := PanelContainer.new()
var _tip_words := VBoxContainer.new()
var _note := PanelContainer.new()
var _note_text := Style.label("", Style.TEXT, 15)
var _note_time := 0.0
var _undo := ""            ## The kind that was just turned off.
var _stamps := {}          ## Kind -> its parts: {node, words, box, place, count, time}.
var _items := {}           ## Kind -> what Alerts found.
var _known := {}           ## Key -> level, of everything the player has been shown.
var _fresh := {}           ## Key -> true until the player has read it.
var _dismissed := {}       ## Key -> {level, month}: the month it was last seen.
var _turn := {}            ## Kind -> which of its places a click showed last.
var _over := ""            ## The kind under the pointer.
var _looked_at := 0
var _begun := false


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	_row.position = Vector2(8, 8)
	_row.mouse_filter = MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 5)
	add_child(_row)
	for panel: PanelContainer in [_tip, _note]:
		panel.visible = false
		panel.position = Vector2(8, 8 + HEIGHT + GAP)
		panel.add_theme_stylebox_override("panel", SkinBox.make("tip", Vector2(12, 12), Vector2(13, 9)))
		add_child(panel)
	_tip.mouse_filter = MOUSE_FILTER_IGNORE
	_tip_words.mouse_filter = MOUSE_FILTER_IGNORE
	_tip_words.custom_minimum_size.x = TIP_WIDTH
	_tip_words.add_theme_constant_override("separation", 3)
	_tip.add_child(_tip_words)
	var note := HBoxContainer.new()
	note.add_theme_constant_override("separation", 10)
	note.add_child(_note_text)
	note.add_child(Style.small(Style.button("Undo", func() -> void:
		_note.hide()
		settings.show_alert(_undo, true))))
	_note.add_child(note)


func setup() -> void:
	for kind: String in state.alert_rules.kinds:
		_stamps[kind] = _make_stamp(kind, state.alert_rules.kinds[kind])
	settings.alerts_changed.connect(func(kind: String, on: bool) -> void:
		if on:   ## What was dismissed of it shows again.
			for item: Dictionary in _items.get(kind, []):
				_dismissed.erase(item.key)
		_show_stamps())


func _make_stamp(kind: String, about: Dictionary) -> Dictionary:
	var node := PanelContainer.new()
	node.visible = false
	node.custom_minimum_size = Vector2(HEIGHT, HEIGHT)
	node.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	node.add_theme_stylebox_override("panel", SkinBox.make("alert", Vector2(12, 12), Vector2(6, 3)))
	var inside := HBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 0)
	node.add_child(inside)
	var picture := Style.icon(about.icon + "_light", 24)
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	picture.modulate = Color(1.15, 0.9, 0.5) if about.urgent else Color.WHITE
	inside.add_child(picture)
	var words := Control.new()   ## Cut off at its own width, so that the stamp can fold.
	words.clip_contents = true
	words.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_child(words)
	var box := VBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.position = Vector2(7, -1)
	box.add_theme_constant_override("separation", -5)
	words.add_child(box)
	var name_line := Style.label(about.name, Style.GOLD.lightened(0.15) if about.urgent else Style.LIGHT, 14)
	name_line.add_theme_font_override("font", Style.title_font())
	var place := Style.label("", Style.LIGHT, 13)
	box.add_child(name_line)
	box.add_child(place)
	var over := Control.new()   ## Lets the count lie on the corner instead of taking room.
	over.mouse_filter = MOUSE_FILTER_IGNORE
	node.add_child(over)
	var count := Panel.new()
	count.mouse_filter = MOUSE_FILTER_IGNORE
	var square := StyleBoxFlat.new()
	square.bg_color = Color("4d1629")
	square.border_color = Style.LINE
	square.set_border_width_all(1)
	count.add_theme_stylebox_override("panel", square)
	count.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	count.offset_left = -6
	count.offset_top = -6
	count.offset_right = 10
	count.offset_bottom = 9
	var figure := Style.label("", Style.LIGHT, 12)
	figure.set_anchors_preset(PRESET_CENTER)
	figure.grow_horizontal = GROW_DIRECTION_BOTH
	figure.grow_vertical = GROW_DIRECTION_BOTH
	count.add_child(figure)
	over.add_child(count)
	node.gui_input.connect(_on_input.bind(kind))
	node.mouse_entered.connect(func() -> void:
		_over = kind
		_show_tip())
	node.mouse_exited.connect(func() -> void:
		if _over == kind:
			_leave(kind))
	_row.add_child(node)
	return {"node": node, "words": words, "box": box, "place": place, "count": count, "figure": figure, "time": 0.0}


func _process(delta: float) -> void:
	for kind: String in _stamps:
		var stamp: Dictionary = _stamps[kind]
		if stamp.time > 0.0:
			stamp.time -= delta
			if stamp.time <= 0.0:
				_fold(stamp)
	if _note.visible:
		_note_time -= delta
		_note.visible = _note_time > 0.0


# --- Looking at the world ---

func refresh() -> void:
	_look(state.alert_rules.kinds.keys())


func refresh_day() -> void:
	## At the higher speeds not every day.
	if Time.get_ticks_msec() - _looked_at >= DAILY_REFRESH:
		_look(Alerts.EVERY_DAY)


func _look(kinds: Array) -> void:
	_looked_at = Time.get_ticks_msec()
	var month := PoliticsMechanic.months(state)
	for kind: String in kinds:
		_items[kind] = Alerts.find(state, kind)
		var news := ""   ## The newest item.
		for item: Dictionary in _items[kind]:
			if _dismissed.has(item.key):
				if item.level > _dismissed[item.key].level:
					_dismissed.erase(item.key)
				else:
					_dismissed[item.key].month = month
			if not _known.has(item.key) or item.level > _known[item.key]:
				news = item.title
				if _begun:
					_fresh[item.key] = true
				_known[item.key] = item.level
		if news != "" and settings.shows_alert(kind):
			_unfold(kind, news)
	for key: String in _dismissed.keys():
		if month - _dismissed[key].month >= int(state.alert_rules.rules.forget_months):
			_dismissed.erase(key)
			_known.erase(key)
	_begun = true
	_show_stamps()


func _show_stamps() -> void:
	for kind: String in _stamps:
		var stamp: Dictionary = _stamps[kind]
		var items: Array = _items.get(kind, [])
		stamp.node.visible = settings.shows_alert(kind) and items.any(func(item: Dictionary) -> bool: return not _dismissed.has(item.key))
		stamp.figure.text = str(items.size())
		stamp.count.visible = items.size() > 1
		if not stamp.node.visible and _over == kind:
			_leave(kind)
	_show_tip()


# --- The words of a stamp ---

func _unfold(kind: String, place: String) -> void:
	var stamp: Dictionary = _stamps[kind]
	stamp.place.text = place
	stamp.time = UNFOLDED
	stamp.words.custom_minimum_size.x = stamp.box.get_combined_minimum_size().x + 11.0


func _fold(stamp: Dictionary) -> void:
	create_tween().tween_property(stamp.words, "custom_minimum_size:x", 0.0, 0.3)


func _show_tip() -> void:
	_tip.visible = _over != "" and _stamps[_over].node.visible
	if not _tip.visible:
		return
	_note.hide()
	Style.clear(_tip_words)
	var title := Style.label(state.alert_rules.kinds[_over].name, Style.ACCENT, 17)
	title.add_theme_font_override("font", Style.title_font())
	_tip_words.add_child(title)
	for item in _in_order(_over):
		_tip_words.add_child(_thin_line())
		var head := HBoxContainer.new()
		var place := Style.label(item.title, Style.TEXT, 15)
		place.add_theme_font_override("font", Style.title_font())
		head.add_child(place)
		if _fresh.has(item.key) and _items[_over].size() > 1:
			head.add_child(Style.label("New", Style.BAD, 15))
		_tip_words.add_child(head)
		_tip_words.add_child(_small_print(item.text, Style.TEXT, 15))
	_tip_words.add_child(_thin_line())
	_tip_words.add_child(_small_print("Click: %s.\nRight-click: dismiss until it happens again.\nShift + right-click: turn off this kind of alert." % (
		"show each place in turn" if _items[_over].size() > 1 else "show it"), Style.QUIET, 13))
	for part: Control in _tip_words.get_children():
		part.mouse_filter = MOUSE_FILTER_IGNORE
	_place_tip.call_deferred()


func _thin_line() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(Style.LINE, 0.4)
	line.custom_minimum_size.y = 1
	return line


func _small_print(text: String, color: Color, font_size: int) -> Label:
	var node := Style.wrapped(text, color)
	node.add_theme_font_size_override("font_size", font_size)
	return node


func _place_tip() -> void:
	if _over == "":
		return
	_tip.reset_size()
	_tip.position.x = clampf(_row.position.x + _stamps[_over].node.position.x, 0.0, maxf(0.0, size.x - _tip.size.x - 4.0))


func _in_order(kind: String) -> Array:
	## The new ones first.
	var items: Array = _items.get(kind, [])
	return items.filter(func(item: Dictionary) -> bool: return _fresh.has(item.key)) + items.filter(func(item: Dictionary) -> bool: return not _fresh.has(item.key))


# --- The player's hand ---

func _on_input(event: InputEvent, kind: String) -> void:
	var node: Control = _stamps[kind].node
	if not event is InputEventMouseButton:
		return
	node.accept_event()   ## The map below must not see it.
	if event.pressed or not Rect2(Vector2.ZERO, node.size).has_point(event.position):
		return   ## On release, so that the end of the click does not reach the map once the stamp is gone.
	if event.button_index == MOUSE_BUTTON_LEFT:
		_go(kind)
	elif event.button_index == MOUSE_BUTTON_RIGHT and event.shift_pressed:
		_undo = kind
		settings.show_alert(kind, false)
		_note_text.text = "%s: alerts are off. Message settings turns them on again." % state.alert_rules.kinds[kind].name
		_note_time = NOTE_STAYS
		_note.show()
		_note.reset_size()
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		var month := PoliticsMechanic.months(state)
		for item: Dictionary in _items[kind]:
			_dismissed[item.key] = {"level": item.level, "month": month}
			_fresh.erase(item.key)
		_show_stamps()


func _go(kind: String) -> void:
	var items := _in_order(kind)
	if items.is_empty():
		return
	_turn[kind] = (_turn.get(kind, -1) + 1) % items.size()
	var item: Dictionary = items[_turn[kind]]
	if item.province != "":
		place_chosen.emit(item.province)
	else:
		page_wanted.emit(kind, item)


func _leave(kind: String) -> void:
	_over = ""
	_tip.hide()
	for item: Dictionary in _items.get(kind, []):
		_fresh.erase(item.key)
	_turn.erase(kind)
