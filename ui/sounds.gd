class_name Sounds
extends Node
## Plays short sound effects for the interface and later for buildings, armies and other actions.
## There is one for the whole program, beside the game window, so that a click finishes even when
## a save is loaded. Any control plays ui_click unless given its own name with set_sound().

const FILE := "user://sounds.cfg"
const FOLDER := "res://sounds/"
const CLICK := "ui_click"
const SOUND_META := &"sound"
const _WIRED := &"_sounds_wired"
const VOICES := 6                    ## Simultaneous players so rapid clicks and overlapping effects do not cut off.
const PITCH_JITTER := 0.04           ## Slight ±4% variation keeps repeated clicks from sounding mechanical.

static var _player: Sounds

var loudness := 0.65                 ## 0 to 1, squared on playback to match Music.
var on := true

var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _streams: Dictionary = {}        ## Sound name -> AudioStream (or null when missing).
var _rng := RandomNumberGenerator.new()


static func player(tree: SceneTree) -> Sounds:
	if not is_instance_valid(_player):
		_player = Sounds.new()
		_player._watch(tree)
		tree.root.add_child.call_deferred(_player)
	return _player


static func play(sound_name := CLICK, pitch_jitter := PITCH_JITTER) -> void:
	## Plays a named sound from res://sounds/ (for example "ui_click", or later "building", "army").
	if is_instance_valid(_player):
		_player.play_sound(sound_name, pitch_jitter)


static func set_sound(control: Control, sound_name: String) -> Control:
	## Gives a control its own click sound instead of ui_click, or "" to keep it silent.
	control.set_meta(SOUND_META, sound_name)
	return control


func _init() -> void:
	name = "Sounds"
	_rng.randomize()
	var file := ConfigFile.new()
	file.load(FILE)   ## A missing file simply leaves the usual settings.
	loudness = clampf(file.get_value("sounds", "volume", loudness), 0.0, 1.0)
	on = file.get_value("sounds", "on", on)
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.name = "Voice%d" % i
		add_child(voice)
		_voices.append(voice)


func play_sound(sound_name := CLICK, pitch_jitter := PITCH_JITTER) -> void:
	if not on or loudness <= 0.0 or sound_name == "" or not is_inside_tree():
		return
	var stream := _load_stream(sound_name)
	if stream == null:
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = stream
	voice.pitch_scale = _rng.randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.0 else 1.0
	voice.volume_linear = loudness * loudness   ## Squared, like Music, because the ear hears it more evenly that way.
	voice.play()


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
	var sound_name: String = str(control.get_meta(SOUND_META, CLICK))
	if sound_name != "":
		play_sound(sound_name)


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
