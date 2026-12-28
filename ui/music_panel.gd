class_name MusicPanel
extends PanelContainer
## The music player: volume, list of tracks and credits, and the volume of the interface sounds. Opened with the note in the top bar.

const WIDTH := 540

var _music: Music
var _now := Style.label("", Style.ACCENT)
var _play := Style.button("", func() -> void: _music.set_on(not _music.on))
var _volume := HSlider.new()
var _percent := Style.label("")
var _sounds_on := CheckBox.new()
var _sound_volume := HSlider.new()
var _sound_percent := Style.label("")
var _rows := GridContainer.new()
var _list := Style.scroller(_rows, "Tracks")
var _credits := RichTextLabel.new()
var _buttons: Array[Button] = []


func _init() -> void:
	visible = false
	add_theme_stylebox_override("panel", Style.card())
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = WIDTH
	add_child(column)
	column.add_child(Style.heading("Music"))
	_now.clip_text = true
	column.add_child(_now)

	var row := HBoxContainer.new()
	column.add_child(row)
	_play.custom_minimum_size.x = 92
	row.add_child(_play)
	row.add_child(Style.button("Next", func() -> void: _music.choose(_music.current + 1)))
	row.add_child(Style.label("Volume"))
	dress(_volume)
	row.add_child(_volume)
	_percent.custom_minimum_size.x = 46
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_percent)

	var sound_row := HBoxContainer.new()
	column.add_child(sound_row)
	_sounds_on.text = "Interface sounds"
	_sounds_on.focus_mode = FOCUS_NONE
	_sounds_on.size_flags_horizontal = SIZE_EXPAND_FILL
	sound_row.add_child(_sounds_on)
	sound_row.add_child(Style.label("Volume"))
	dress(_sound_volume)
	sound_row.add_child(_sound_volume)
	_sound_percent.custom_minimum_size.x = 46
	_sound_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sound_row.add_child(_sound_percent)

	_rows.columns = 4
	Style.ledger(_rows, true, 3)
	_list.custom_minimum_size.y = 330
	column.add_child(_list)
	_credits.bbcode_enabled = true
	_credits.custom_minimum_size.y = 330
	_credits.add_theme_font_override("bold_font", Style.title_font())
	_credits.focus_mode = FOCUS_NONE
	_credits.visible = false
	_credits.meta_clicked.connect(func(link: Variant) -> void: OS.shell_open(str(link)))
	column.add_child(_credits)

	var below := HBoxContainer.new()
	column.add_child(below)
	var credits := Style.button("Credits and licences", func() -> void: pass)
	credits.toggle_mode = true
	credits.toggled.connect(func(pressed: bool) -> void:
		_credits.visible = pressed
		_list.visible = not pressed)
	below.add_child(credits)
	below.add_child(Style.button("Close", hide))


func setup(music: Music) -> void:
	_music = music
	_volume.value = roundf(music.loudness * 100.0)
	_percent.text = "%d%%" % _volume.value
	_volume.value_changed.connect(func(value: float) -> void:
		_percent.text = "%d%%" % value
		_music.set_loudness(value / 100.0))
	_volume.drag_ended.connect(func(_moved: bool) -> void: _music.save())
	for title: String in ["", "Track", "Artist", "Length"]:
		_rows.add_child(Style.label(title))
	_rows.get_child(0).size_flags_horizontal = SIZE_FILL
	for i in music.tracks.size():
		var track := music.tracks[i]
		var button := Style.small(Style.button("", _choose.bind(i)))
		_buttons.append(button)
		_rows.add_child(button)
		button.size_flags_horizontal = SIZE_SHRINK_CENTER   ## After it is in the table, which widens the first column.
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		var title := Style.wrapped(track.title, Style.TEXT)
		title.size_flags_horizontal = SIZE_EXPAND_FILL
		_rows.add_child(title)
		var artist := Style.wrapped(track.artist)
		artist.custom_minimum_size.x = 190
		_rows.add_child(artist)
		_rows.add_child(Style.label("%d:%02d" % [int(track.seconds) / 60, int(track.seconds) % 60]))
	_credits.text = credits(music.tracks)
	music.changed.connect(_refresh)
	_refresh()


static func credits(tracks: Array[Dictionary]) -> String:
	var lines: Array[String] = ["Every track was converted to Ogg Vorbis and set to the same loudness."]
	for track in tracks:
		lines.append("[b]%s[/b], %s\n%s\nLicence: [url=%s]%s[/url]. Source: [url=%s]%s[/url]" % [track.title, track.artist,
			track.credit, track.licence_link, track.licence, track.source, track.source.get_slice("/", 2)])
	return "\n\n".join(lines)


func setup_sounds(sounds: Sounds) -> void:
	_sounds_on.button_pressed = sounds.on
	_sounds_on.toggled.connect(sounds.set_on)
	_sound_volume.value = roundf(sounds.loudness * 100.0)
	_sound_percent.text = "%d%%" % _sound_volume.value
	_sound_volume.value_changed.connect(func(value: float) -> void:
		_sound_percent.text = "%d%%" % value
		sounds.set_loudness(value / 100.0))
	_sound_volume.drag_ended.connect(func(_moved: bool) -> void:
		sounds.save()
		Sounds.play())   ## So that the player hears the new volume.


static func dress(slider: HSlider) -> void:
	slider.max_value = 100
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.focus_mode = FOCUS_NONE
	slider.add_theme_stylebox_override("slider", SkinBox.make("track", Vector2(4, 4), Vector2(6, 6)))
	for area: String in ["grabber_area", "grabber_area_highlight"]:
		slider.add_theme_stylebox_override(area, StyleBoxEmpty.new())
	for knob: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(knob, Style.sized("knob", Vector2i(22, 22)))


func _choose(index: int) -> void:
	## The button beside the track that is playing pauses it.
	if index == _music.current and _music.stream != null:
		_music.set_on(not _music.on)
	else:
		_music.choose(index)


func _refresh() -> void:
	var small := Vector2i(14, 14)
	_play.text = "Pause" if _music.on else "Play"
	_play.icon = Style.sized("icons/pause" if _music.on else "icons/play", Vector2i(18, 18))
	_play.disabled = _music.tracks.is_empty()
	_now.text = "No music files found." if _music.tracks.is_empty() else "%s, %s" % [_music.tracks[_music.current].title, _music.tracks[_music.current].artist]
	for i in _buttons.size():
		_buttons[i].icon = Style.sized("icons/pause" if _music.on and i == _music.current else "icons/play", small)
