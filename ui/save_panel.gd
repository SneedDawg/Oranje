class_name SavePanel
extends PanelContainer
## The list of saved games. Reports what the player wants and leaves the saving itself to the main window.

signal save_wanted(name: String)
signal load_wanted(name: String)
signal closed
signal leave_wanted   ## To the start screen.
signal quit_wanted

var _name := LineEdit.new()
var _save := Style.button("Save", _on_save)
var _naming := HBoxContainer.new()   ## The name of a new save.
var _leaving := HBoxContainer.new()
var _message := Style.wrapped("", Style.ACCENT)
var _rows := GridContainer.new()
var _names: Array[String] = []   ## Saves in the list, in lower case, because Windows does not tell "A" from "a".


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(900, 480)
	add_theme_stylebox_override("panel", Style.card())
	var column := VBoxContainer.new()
	add_child(column)
	column.add_child(Style.label("Saved games", Style.ACCENT, 24))
	column.add_child(Style.label("This is version %s of the game." % GameVersion.number(), Style.QUIET, 13))
	_name.size_flags_horizontal = SIZE_EXPAND_FILL
	_name.max_length = 60
	_name.placeholder_text = "Name of the save"
	_name.text_changed.connect(func(_text: String) -> void: _show_whether_new())
	_name.text_submitted.connect(func(_text: String) -> void: _on_save())
	_naming.add_child(_name)
	_naming.add_child(_save)
	column.add_child(_naming)
	column.add_child(_message)
	_rows.columns = 5
	Style.ledger(_rows, false, 9)
	var scroll := Style.scroller(_rows, "Saves")
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(scroll)
	var buttons := HBoxContainer.new()
	buttons.add_child(Style.button("Open the folder", func() -> void:
		DirAccess.make_dir_recursive_absolute(SaveGame.FOLDER)
		OS.shell_open(ProjectSettings.globalize_path(SaveGame.FOLDER))))
	buttons.add_child(Style.button("Close", close))
	_leaving.size_flags_horizontal = SIZE_EXPAND_FILL
	_leaving.alignment = BoxContainer.ALIGNMENT_END
	for leave: Button in [Style.button("Start screen", leave_wanted.emit), Style.button("Quit", quit_wanted.emit)]:
		leave.tooltip_text = "Saves your game first, as an autosave."
		_leaving.add_child(leave)
	buttons.add_child(_leaving)
	column.add_child(buttons)


func open(suggested_name: String) -> void:
	_name.text = suggested_name
	_message.text = ""
	show()
	refresh()


func open_to_load() -> void:
	## On the start screen, where there is no game to save.
	_naming.hide()
	_leaving.hide()
	open("")


func close() -> void:
	hide()
	closed.emit()


func tell(text: String) -> void:
	_message.text = text


func refresh() -> void:
	Style.clear(_rows)
	_names.clear()
	var minutes_from_utc: int = Time.get_time_zone_from_system().bias
	for save in SaveGame.list():
		_names.append(save.name.to_lower())
		var title := Style.label(save.name)
		title.size_flags_horizontal = SIZE_EXPAND_FILL
		title.clip_text = true
		title.tooltip_text = save.name
		title.mouse_filter = MOUSE_FILTER_STOP
		_rows.add_child(title)
		_rows.add_child(Style.label("%s, %s people%s" % [save.date, Style.number(save.people), ", dev tools" if save.get("dev_tools", false) else ""], Style.QUIET))
		var made_by := ", version %s" % save.game if save.has("game") else ""
		_rows.add_child(Style.label("saved " + Time.get_datetime_string_from_unix_time(save.saved_at + minutes_from_utc * 60, true).left(16) + made_by, Style.QUIET, 13))
		_rows.add_child(Style.button("Load", func() -> void: load_wanted.emit(save.name)))
		_rows.add_child(_delete_button(save.name))
	if _names.is_empty():
		_rows.add_child(Style.label("No saved games yet.", Style.QUIET))
	_show_whether_new()


func _delete_button(save: String) -> Button:
	## Asks once more before deleting.
	var button := Button.new()
	button.text = "Delete"
	button.focus_mode = FOCUS_NONE
	button.pressed.connect(func() -> void:
		if button.text == "Delete":
			button.text = "Really delete?"
			return
		SaveGame.delete(save)
		refresh())
	return button


func _show_whether_new() -> void:
	var name := _name.text.strip_edges().validate_filename()
	_save.disabled = name == ""
	_save.text = "Replace" if name.to_lower() in _names else "Save"


func _on_save() -> void:
	if not _save.disabled:
		save_wanted.emit(_name.text)
