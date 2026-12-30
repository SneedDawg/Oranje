class_name NewsSettings
extends PanelContainer
## What the player wants to hear about. Kept in the player's own settings file, not in the game being played.

signal changed
signal alerts_changed(kind: String, on: bool)

const FILE := "user://news.cfg"
const CHOICES := {"pause": "Pause and show", "show": "Show, keep running", "list": "News list only", "hide": "Hide"}

var state: GameState
var important_only := false
var _chosen := {}   ## kind -> one of CHOICES
var _pickers := {}  ## kind -> its OptionButton
var _rows := GridContainer.new()
var _alerts_off := {}   ## Kinds of alerts.json that never show.
var _alert_boxes := {}  ## kind -> its CheckBox
var _alert_rows := GridContainer.new()
var _pages := {}        ## Title -> its page.
var _page_buttons := {}


func _init() -> void:
	visible = false
	var column := VBoxContainer.new()
	add_child(column)
	column.add_child(Style.heading("Message settings"))
	var tabs := HBoxContainer.new()
	column.add_child(tabs)
	for title: String in ["Messages", "Alerts"]:
		var button := Style.button(title, open_page.bind(title))
		button.toggle_mode = true
		_page_buttons[title] = button
		tabs.add_child(button)
		_pages[title] = VBoxContainer.new()
		column.add_child(_pages[title])
	_pages.Messages.add_child(Style.wrapped("Choose what stops the game, what only shows a notice, and what you never want to read."))
	_rows.columns = 2
	var scroll := Style.scroller(_rows, "Kinds")
	scroll.custom_minimum_size = Vector2(500, 300)
	_pages.Messages.add_child(scroll)
	_pages.Alerts.add_child(Style.wrapped("Alerts are the stamps at the top of the map."))
	_alert_rows.columns = 3
	Style.ledger(_alert_rows, true, 3)
	var alerts := Style.scroller(_alert_rows, "Alerts")
	alerts.custom_minimum_size = Vector2(640, 340)
	_pages.Alerts.add_child(alerts)
	var all := Style.small(Style.button("Turn all on", func() -> void:
		for kind: String in _alerts_off.keys():
			show_alert(kind, true)))
	all.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_pages.Alerts.add_child(all)
	open_page("Messages")
	column.add_child(Style.button("Done", hide))
	add_theme_stylebox_override("panel", Style.card())
	custom_minimum_size.x = 460


func setup() -> void:
	var file := ConfigFile.new()
	file.load(FILE)   ## A missing file simply leaves the usual settings.
	important_only = file.get_value("list", "important_only", false)
	Style.clear(_rows)
	_pickers.clear()
	for kind: String in state.news:
		var setting: String = file.get_value("kinds", kind, state.news[kind].setting)
		_chosen[kind] = setting if CHOICES.has(setting) else "list"
		_rows.add_child(Style.label(state.news[kind].name, Style.on_paper(Color(state.news[kind].color))))
		var picker := OptionButton.new()
		picker.focus_mode = FOCUS_NONE
		for choice: String in CHOICES:
			picker.add_item(CHOICES[choice])
		picker.selected = CHOICES.keys().find(_chosen[kind])
		picker.item_selected.connect(func(index: int) -> void:
			_chosen[kind] = CHOICES.keys()[index]
			_save())
		_pickers[kind] = picker
		_rows.add_child(Style.small(picker))
	_setup_alerts(file)


func open_page(title: String) -> void:
	for page: String in _pages:
		_pages[page].visible = page == title
		_page_buttons[page].set_pressed_no_signal(page == title)
	reset_size.call_deferred()


func _setup_alerts(file: ConfigFile) -> void:
	Style.clear(_alert_rows)
	_alert_boxes.clear()
	_alerts_off.clear()
	for title: String in ["Alert", "Appears when", "Show"]:
		_alert_rows.add_child(Style.label(title))
	for kind: String in state.alert_rules.kinds:
		var about: Dictionary = state.alert_rules.kinds[kind]
		if not file.get_value("alerts", kind, true):
			_alerts_off[kind] = true
		_alert_rows.add_child(Style.label(about.name, Style.BAD if about.urgent else Style.TEXT))
		var words := Style.wrapped(about.when)
		words.custom_minimum_size.x = 330
		_alert_rows.add_child(words)
		var box := CheckBox.new()
		box.focus_mode = FOCUS_NONE
		box.text = "Off" if _alerts_off.has(kind) else "On"
		box.set_pressed_no_signal(not _alerts_off.has(kind))
		box.toggled.connect(func(on: bool) -> void: show_alert(kind, on))
		box.size_flags_vertical = SIZE_SHRINK_CENTER
		_alert_boxes[kind] = box
		_alert_rows.add_child(Style.small(box))


func shows_alert(kind: String) -> bool:
	return not _alerts_off.has(kind)


func show_alert(kind: String, on: bool) -> void:
	if on:
		_alerts_off.erase(kind)
	else:
		_alerts_off[kind] = true
	_alert_boxes[kind].set_pressed_no_signal(on)
	_alert_boxes[kind].text = "On" if on else "Off"
	_save()
	alerts_changed.emit(kind, on)


func setting(kind: String) -> String:
	return _chosen.get(kind, "list")


func choose(kind: String, choice: String) -> void:
	_chosen[kind] = choice
	_pickers[kind].selected = CHOICES.keys().find(choice)   ## This does not call item_selected.
	_save()


func lists(event: Dictionary) -> bool:
	## Whether this piece of news belongs in the news list.
	var kind: String = event.get("kind", "routine")
	return setting(kind) != "hide" and (not important_only or state.news.get(kind, {}).get("important", false))


func set_important_only(on: bool) -> void:
	important_only = on
	_save()


func _save() -> void:
	var file := ConfigFile.new()
	file.set_value("list", "important_only", important_only)
	for kind: String in _chosen:
		file.set_value("kinds", kind, _chosen[kind])
	for kind: String in _alerts_off:
		file.set_value("alerts", kind, false)
	file.save(FILE)
	changed.emit()
