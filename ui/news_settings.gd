class_name NewsSettings
extends PanelContainer
## What the player wants to hear about. Kept in the player's own settings file, not in the game being played.

signal changed

const FILE := "user://news.cfg"
const CHOICES := {"pause": "Pause and show", "show": "Show, keep running", "list": "News list only", "hide": "Hide"}

var state: GameState
var important_only := false
var _chosen := {}   ## kind -> one of CHOICES
var _pickers := {}  ## kind -> its OptionButton
var _rows := GridContainer.new()


func _init() -> void:
	visible = false
	var column := VBoxContainer.new()
	add_child(column)
	column.add_child(Style.heading("Message settings"))
	column.add_child(Style.wrapped("Choose what stops the game, what only shows a notice, and what you never want to read."))
	_rows.columns = 2
	var scroll := Style.scroller(_rows, "Kinds")
	scroll.custom_minimum_size = Vector2(500, 300)
	column.add_child(scroll)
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
	file.save(FILE)
	changed.emit()
