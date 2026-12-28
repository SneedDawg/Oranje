class_name Music
extends AudioStreamPlayer
## Plays the tracks in data/music.json, one after another. There is one for the whole program, beside the game
## window, so that the music goes on when a save is loaded. Volume and last track are kept in the player's own
## settings file, not in the game being played.

signal changed

const FILE := "user://music.cfg"
const LIST := "res://data/music.json"
const FOLDER := "res://music/"

static var _player: Music

var tracks: Array[Dictionary] = []   ## Only those whose file is there.
var current := 0
var loudness := 0.5                  ## 0 to 1, as on the slider.
var on := true


static func player(tree: SceneTree) -> Music:
	if not is_instance_valid(_player):
		_player = Music.new()
		tree.root.add_child.call_deferred(_player)
	return _player


func _init() -> void:
	name = "Music"
	tracks = listed()
	var file := ConfigFile.new()
	file.load(FILE)   ## A missing file simply leaves the usual settings.
	loudness = clampf(file.get_value("music", "volume", loudness), 0.0, 1.0)
	on = file.get_value("music", "on", on)
	var last: String = file.get_value("music", "track", "")
	for i in tracks.size():
		if tracks[i].file == last:
			current = i
	finished.connect(func() -> void: choose(current + 1))


static func listed() -> Array[Dictionary]:
	## The tracks in data/music.json whose file is there.
	var result: Array[Dictionary] = []
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	if list is Array:
		for track: Dictionary in list:
			if ResourceLoader.exists(FOLDER + track.file):
				result.append(track)
	else:
		push_warning("There is a mistake in data/music.json, so there is no music.")
	return result


func _ready() -> void:
	_set_volume()
	if on:
		choose(current)


func choose(index: int) -> void:
	## Plays this track from the beginning. After the last comes the first.
	if tracks.is_empty():
		return
	current = posmod(index, tracks.size())
	stream = load(FOLDER + tracks[current].file)
	stream_paused = false
	play()
	on = true
	save()
	changed.emit()


func set_on(value: bool) -> void:
	on = value
	if on and stream == null:
		choose(current)
		return
	stream_paused = not on
	save()
	changed.emit()


func set_loudness(value: float) -> void:
	loudness = value
	_set_volume()


func save() -> void:
	var file := ConfigFile.new()
	file.set_value("music", "volume", loudness)
	file.set_value("music", "on", on)
	if not tracks.is_empty():
		file.set_value("music", "track", tracks[current].file)
	file.save(FILE)


func _set_volume() -> void:
	volume_linear = loudness * loudness   ## Squared, because the ear hears it more evenly that way.
