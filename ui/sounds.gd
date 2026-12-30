class_name Sounds
extends Node
## Plays short sound effects for the interface and later for buildings, armies and other actions.
## There is one for the whole program, beside the game window, so that a click finishes even when
## a save is loaded. data/sounds.json says which file belongs to which action. Any control plays "click" unless
## given another action with set_sound(). Volume is kept in the player's own settings file, not in the game being played.

const FILE := "user://sounds.cfg"
const FOLDER := "res://sounds/"
const LIST := "res://data/sounds.json"
const CLICK := "click"
const SOUND_META := &"sound"
const _WIRED := &"_sounds_wired"
const VOICES := 6                    ## Simultaneous players so rapid clicks and overlapping effects do not cut off.
const PITCH_JITTER := 0.04           ## Usual change of pitch, up or down. "pitch" in data/sounds.json replaces it for one action.

static var _player: Sounds

var loudness := 0.65                 ## 0 to 1, squared on playback to match Music.
var on := true

var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _files := {}                     ## Action -> name of its file, or "" when it is silent.
var _pitches := {}                   ## Action -> how far its pitch can go up or down, where the list says so.
var _last_pitch := 1.0
var _streams: Dictionary = {}        ## File name -> AudioStream (or null when missing).
var _rng := RandomNumberGenerator.new()


static func player(tree: SceneTree) -> Sounds:
	if not is_instance_valid(_player):
		_player = Sounds.new()
		_player._watch(tree)
		tree.root.add_child.call_deferred(_player)
	return _player


static func play(action := CLICK) -> void:
	## Plays the sound of an action in data/sounds.json, such as "open" or "refused".
	if is_instance_valid(_player):
		_player.play_sound(action)


static func play_if_done(problem: String, action: String) -> String:
	## Plays the sound of an action when an order was carried out, so when there is no problem. Hands the problem on.
	if problem == "":
		play(action)
	return problem


static func set_sound(control: Control, action: String) -> Control:
	## Gives a control the sound of another action instead of "click", or "" to keep it silent.
	control.set_meta(SOUND_META, action)
	return control


static func watch(window: Control, open := "open", close := "close") -> void:
	## Plays a sound whenever this window is shown or hidden.
	window.visibility_changed.connect(func() -> void:
		if window.is_inside_tree():
			play(open if window.visible else close))


func _init() -> void:
	name = "Sounds"
	_rng.randomize()
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	if list is Dictionary and list.get("sounds") is Dictionary:   ## DataLoader tells the player about mistakes in it.
		for action: String in list.sounds:
			if list.sounds[action] is Dictionary:
				_files[action] = str(list.sounds[action].get("file", ""))
				_pitches[action] = float(list.sounds[action].get("pitch", PITCH_JITTER))
	var file := ConfigFile.new()
	file.load(FILE)   ## A missing file simply leaves the usual settings.
	loudness = clampf(file.get_value("sounds", "volume", loudness), 0.0, 1.0)
	on = file.get_value("sounds", "on", on)
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.name = "Voice%d" % i
		add_child(voice)
		_voices.append(voice)


func play_sound(action := CLICK) -> void:
	var sound_name: String = _files.get(action, "")
	if not on or loudness <= 0.0 or sound_name == "" or not is_inside_tree():
		return
	var stream := _load_stream(sound_name)
	if stream == null:
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = stream
	voice.pitch_scale = _next_pitch(_pitches.get(action, PITCH_JITTER))
	voice.volume_linear = loudness * loudness   ## Squared, like Music, because the ear hears it more evenly that way.
	voice.play()


func _next_pitch(reach: float) -> float:
	## Never close to the one before, so that each of several quick clicks sounds different.
	var pitch := _rng.randf_range(1.0 - reach, 1.0 + reach)
	if absf(pitch - _last_pitch) < reach / 3.0:
		pitch += reach if pitch < 1.0 else -reach
	_last_pitch = pitch
	return pitch


func set_on(value: bool) -> void:
	on = value
	save()


func set_loudness(value: float) -> void:
	loudness = clampf(value, 0.0, 1.0)


func save() -> void:
	var file := ConfigFile.new()
	file.set_value("sounds", "volume", loudness)
	file.set_value("sounds", "on", on)
	file.save(FILE)


func _watch(tree: SceneTree) -> void:
	if not tree.node_added.is_connected(_wire):
		tree.node_added.connect(_wire)
	_walk(tree.root)


func _walk(node: Node) -> void:
	_wire(node)
	for child in node.get_children():
		_walk(child)


func _wire(node: Node) -> void:
	if not node is Control or node.has_meta(_WIRED):
		return
	var control := node as Control
	var wired := false
	if control is BaseButton:
		(control as BaseButton).pressed.connect(_play_for.bind(control))
		wired = true
	if control is OptionButton:
		(control as OptionButton).item_selected.connect(func(_index: int) -> void: _play_for(control))
		wired = true
	elif control is TabBar:
		(control as TabBar).tab_clicked.connect(func(_tab: int) -> void: _play_for(control))
		wired = true
	elif control is Tree:
		(control as Tree).item_mouse_selected.connect(func(_pos: Vector2, button_index: int) -> void:
			if button_index == MOUSE_BUTTON_LEFT:
				_play_for(control))
		wired = true
	elif control is RichTextLabel:
		(control as RichTextLabel).meta_clicked.connect(func(_meta: Variant) -> void: _play_for(control))
		wired = true
	if wired:
		control.set_meta(_WIRED, true)


func _play_for(control: Control) -> void:
	play_sound(str(control.get_meta(SOUND_META, CLICK)))


func _load_stream(sound_name: String) -> AudioStream:
	if _streams.has(sound_name):
		return _streams[sound_name]
	var stream: AudioStream = null
	for ext: String in [".wav", ".ogg"]:
		var path := FOLDER + sound_name + ext
		if ResourceLoader.exists(path):
			stream = load(path)
			break
	_streams[sound_name] = stream
	return stream
