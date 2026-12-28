class_name CreditsCard
extends PanelContainer
## Who made what, and the licences that must go with the game: the music, the typeface and Godot.

const FONT_LICENCE := "res://ui/fonts/LICENSE-ledger.txt"


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(860, 640)
	add_theme_stylebox_override("panel", Style.card())
	var column := VBoxContainer.new()
	add_child(column)
	column.add_child(Style.label("Credits and licences", Style.ACCENT, 24))
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.size_flags_vertical = SIZE_EXPAND_FILL
	text.focus_mode = FOCUS_NONE
	text.add_theme_font_override("bold_font", Style.title_font())
	text.meta_clicked.connect(func(link: Variant) -> void: OS.shell_open(str(link)))
	column.add_child(text)
	column.add_child(Style.button("Close", hide))
	visibility_changed.connect(func() -> void:   ## Several pages, so they are only written when wanted.
		if visible and text.text == "":
			text.text = pages())


static func pages() -> String:
	var parts: Array[String] = ["[b]Music[/b]", MusicPanel.credits(Music.listed()),
		"[b]Typeface[/b]", _plain(FileAccess.get_file_as_string(FONT_LICENCE)),
		"[b]Godot Engine[/b]", "This game uses Godot Engine, available under the following licence:", _plain(Engine.get_license_text()),
		"[b]Parts of Godot made by others[/b]"]
	var lines: Array[String] = []
	for part: Dictionary in Engine.get_copyright_info():
		for piece: Dictionary in part.parts:
			lines.append(_plain("%s: © %s. Licence: %s" % [part.name, ", ".join(piece.copyright), piece.license]))
	parts.append("\n".join(lines))
	var licences := Engine.get_license_info()
	for name: String in licences:
		parts.append("[b]%s[/b]\n%s" % [_plain(name), _plain(licences[name])])
	return "\n\n".join(parts)


static func _plain(text: String) -> String:
	return text.strip_edges().replace("[", "[lb]")
