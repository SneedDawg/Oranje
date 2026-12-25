class_name FileCheck
extends RefCounted
## Checks the data files and pictures without playing: everything DataLoader checks, and what it cannot see.

const SIZES := "res://tests/picture_sizes.json"
const FOLDERS := ["res://ui/skin/ledger/", "res://ui/skin/ledger/icons/", "res://portraits/", "res://map/"]
const EVENT_PICTURE := Vector2i(900, 600)
const TAB_ICON := Vector2i(144, 144)


static func run() -> Array[String]:
	var problems: Array[String] = []
	for file in DirAccess.get_files_at(DataLoader.FOLDER):
		if file.ends_with(".json"):
			for key in repeated_keys(FileAccess.get_file_as_string(DataLoader.FOLDER + file)):
				problems.append("%s: %s. Only the last one counts, so the others are lost." % [file, key])
	var loader := DataLoader.new()
	loader.new_game()
	problems.append_array(loader.problems)
	_check_event_pictures(problems)
	_check_sounds(problems)
	_check_sizes(problems)
	return problems


static func pictures() -> Array[String]:
	var result: Array[String] = []
	for folder: String in FOLDERS:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".png"):
				result.append(folder + file)
	return result


static func size_of(path: String) -> Vector2i:
	## Read from the first bytes of a PNG file. (0, 0) if it is not one, whatever its name says.
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 24:
		return Vector2i.ZERO
	file.big_endian = true
	if file.get_32() != 0x89504E47:
		return Vector2i.ZERO
	file.seek(16)
	return Vector2i(file.get_32(), file.get_32())


static func repeated_keys(text: String) -> Array[String]:
	## Names that stand twice in the same { }. Godot keeps the last one and says nothing.
	var result: Array[String] = []
	var open: Array[Dictionary] = []   ## The names met so far in every { } that is still open.
	var finder := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"(\\s*:)?|[{}]")
	for found in finder.search_all(text):
		var piece := found.get_string()
		if piece == "{":
			open.append({})
		elif piece == "}":
			open.pop_back()
		elif found.get_start(1) >= 0 and not open.is_empty():
			var name := piece.get_slice("\"", 1)
			if open.back().has(name):
				result.append("\"%s\" stands twice in the same { }, the second time on line %d" % [name, text.count("\n", 0, found.get_start()) + 1])
			open.back()[name] = true
	return result


static func _check_event_pictures(problems: Array[String]) -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataLoader.FOLDER + "events.json"))
	if not data is Dictionary or not data.get("events") is Dictionary:
		return
	for id: String in data.events:
		if not data.events[id] is Dictionary:
			continue
		var entries: Array = [data.events[id]]
		if data.events[id].get("wordings") is Dictionary:
			entries.append_array(data.events[id].wordings.values())
		for entry: Variant in entries:
			if not entry is Dictionary or not entry.get("picture") is String:
				continue
			var path: String = Notices.PICTURES + entry.picture + ".png"
			if not FileAccess.file_exists(path):
				problems.append("events.json: \"%s\" has the picture \"%s\", but there is no %s." % [id, entry.picture, path.trim_prefix("res://")])
			elif size_of(path) != EVENT_PICTURE:
				problems.append(_wrong_size(path, EVENT_PICTURE))


static func _check_sounds(problems: Array[String]) -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataLoader.FOLDER + "sounds.json"))
	if not data is Dictionary or not data.get("sounds") is Dictionary:
		return
	for action: String in data.sounds:
		var name: Variant = data.sounds[action].get("file") if data.sounds[action] is Dictionary else ""
		if name is String and name != "" and not [".wav", ".ogg"].any(func(ending: String) -> bool: return FileAccess.file_exists(Sounds.FOLDER + name + ending)):
			problems.append("sounds.json: \"%s\" has the file \"%s\", but there is no such .wav or .ogg in the sounds folder." % [action, name])


static func _check_sizes(problems: Array[String]) -> void:
	var sizes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SIZES))
	for file: String in sizes:
		var path := "res://" + file
		if not FileAccess.file_exists(path):
			problems.append("%s is missing." % file)
		elif size_of(path) != Vector2i(sizes[file][0], sizes[file][1]):
			problems.append(_wrong_size(path, Vector2i(sizes[file][0], sizes[file][1])))
	for path in pictures():
		if path.contains("/icons/") and not sizes.has(path.trim_prefix("res://")) and size_of(path) != TAB_ICON:
			problems.append(_wrong_size(path, TAB_ICON))


static func _wrong_size(path: String, wanted: Vector2i) -> String:
	var size := size_of(path)
	if size == Vector2i.ZERO:
		return "%s is not a real PNG file." % path.trim_prefix("res://")
	return "%s is %d by %d pixels, but should be %d by %d." % [path.trim_prefix("res://"), size.x, size.y, wanted.x, wanted.y]
