class_name StartScreen
extends Control
## What the game opens with: a picture of Merrow and the choices to begin, load or leave. Reports what the player
## wants and leaves the rest to the main window.

signal new_wanted
signal load_wanted(name: String)

const PICTURE := "res://ui/start_picture.jpg"   ## The game's own map, 2560 by 1440 pixels.

var _message := Style.wrapped("", Style.BAD)
var _saves := SavePanel.new()
var _help := HelpCard.new()
var _credits := CreditsCard.new()
var _menu := PanelContainer.new()


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	var picture := TextureRect.new()
	picture.texture = load(PICTURE) if ResourceLoader.exists(PICTURE) else null
	picture.set_anchors_preset(PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.texture_filter = TEXTURE_FILTER_LINEAR
	add_child(picture)
	_menu.add_theme_stylebox_override("panel", Style.card())
	_menu.custom_minimum_size.x = 380
	_menu.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	_menu.grow_vertical = GROW_DIRECTION_BOTH
	_menu.offset_left = 70
	add_child(_menu)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_menu.add_child(column)
	var title := Style.label("Project Hughes", Style.ACCENT, 32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var version := Style.label("%s, version %s" % ["Demo" if OS.has_feature("demo") else "Work in progress", GameVersion.number()], Style.QUIET, 15)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(version)
	column.add_child(HSeparator.new())
	var last := _last_save()
	if not last.is_empty():
		var go_on := Style.button("Continue: %s, %s" % [last.country, last.date], func() -> void: _begin(load_wanted.emit.bind(last.name)))
		go_on.clip_text = true
		go_on.tooltip_text = "Loads \"%s\", your newest save." % last.name
		column.add_child(go_on)
	column.add_child(Style.button("New game as Merrow", func() -> void: _begin(new_wanted.emit)))
	column.add_child(Style.button("Load a game", func() -> void: _saves.open_to_load()))
	column.add_child(Style.button("How to play", func() -> void: _help.show()))
	column.add_child(Style.button("Credits and licences", func() -> void: _credits.show()))
	column.add_child(Style.button("Quit", func() -> void: get_tree().quit()))
	column.add_child(_message)
	_message.visible = false
	var middle := CenterContainer.new()
	middle.set_anchors_preset(PRESET_FULL_RECT)
	middle.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(middle)
	for card: Control in [_saves, _help, _credits]:
		middle.add_child(card)
		card.visibility_changed.connect(func() -> void: _menu.visible = not (_saves.visible or _help.visible or _credits.visible))
	_saves.load_wanted.connect(func(name: String) -> void: _begin(load_wanted.emit.bind(name)))


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and event.keycode == KEY_ESCAPE:
		for card: Control in [_saves, _help, _credits]:
			card.hide()


func tell(text: String) -> void:
	## What went wrong, on whichever card is open.
	_message.text = text
	_message.add_theme_color_override("font_color", Style.BAD)
	_message.visible = text != ""
	_saves.tell(text)


func _begin(order: Callable) -> void:
	## Setting up the world takes a few seconds, so the player is told before it starts.
	if _message.text == "Setting up the world...":
		return
	tell("Setting up the world...")
	_message.add_theme_color_override("font_color", Style.QUIET)
	for i in 2:
		await get_tree().process_frame
	order.call()


static func _last_save() -> Dictionary:
	for save in SaveGame.list():
		if save.version == SaveGame.VERSION:
			return save
	return {}
