class_name Portraits
extends RefCounted
## Turns a pop's gene code into a painted portrait, following data/portraits.json.
## Every code has a man and a woman, and stands before the land where the pop lives.
## The pictures hold materials and tones. The colours are mixed here, from the genes.

const DATA := "res://data/portraits.json"
const PROVINCES := "res://data/provinces.json"
const FOLDER := "res://portraits/"
const SIZE := 160
const PER_ROW := 8           ## Pictures side by side on a sheet.
const ICON_SIZE := 32
const FRAME := [Color("33281d"), Color("a08250")]   ## Around each icon: a dark line, then a thin one of dull brass.
const ICON_VIEW := Rect2i(20, 6, 112, 112)   ## The part of a portrait an icon shows: the head.
const USUAL := -1            ## Instead of a pop's number: the usual haircut and beard of its people.
const STUDIO := "studio"     ## A plain backdrop, for a face that belongs to no place.
const KEPT := 300            ## Finished portraits kept in memory.
const TONES := 32            ## Room for this many steps in each material.

static var _data := {}
static var _parts := {}      ## Picture name -> Image
static var _places := {}     ## Picture name -> [sheet, number]
static var _sheets := {}     ## Sheet name -> Image
static var _grounds := {}    ## Province id -> its kind of land.
static var _finished := {}   ## See _key -> ImageTexture
static var _icons := {}      ## The same, for the small pictures in lists.
static var _swapped := {}    ## Portraits the player has turned over. Not saved: it changes nothing in the world.


static func of_pop(state: GameState, pop: Pop) -> ImageTexture:
	return texture(pop.genes, _hat_of(pop), is_woman(pop), pop.id, ground_of(pop.province), wardrobes_of(state, pop.culture, pop.genes))


static func icon_of_pop(state: GameState, pop: Pop) -> ImageTexture:
	return icon(pop.genes, _hat_of(pop), is_woman(pop), pop.id, ground_of(pop.province), wardrobes_of(state, pop.culture, pop.genes))


static func large_of_pop(state: GameState, pop: Pop, side: int) -> ImageTexture:
	## Bigger than it was painted, made in the screen's own pixels so that it stays smooth.
	var picture := draw(pop.genes, _hat_of(pop), is_woman(pop), pop.id, ground_of(pop.province), wardrobes_of(state, pop.culture, pop.genes))
	var pixels := roundi(side * Style.scale)
	picture.resize(pixels, pixels, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(picture)


static func of_culture(state: GameState, culture: String, pop_class := "") -> ImageTexture:
	## The typical look of a people. Without a class it has no hat.
	return texture(state.cultures[culture].genes, pop_class, culture_shows_woman(culture, pop_class), absi(hash(culture + pop_class)) if pop_class != "" else USUAL, STUDIO, wardrobes_of(state, culture))


static func icon_of_culture(state: GameState, culture: String) -> ImageTexture:
	return icon(state.cultures[culture].genes, "", culture_shows_woman(culture), USUAL, STUDIO, wardrobes_of(state, culture))


static func is_woman(pop: Pop) -> bool:
	## A pop is men and women alike. About half of the pops show a woman first, and soldiers show a man.
	return (pop.unit == 0 and hash(pop.id) % 2 == 0) != _swapped.has(pop.id)


static func culture_shows_woman(culture: String, pop_class := "") -> bool:
	return (hash(culture + pop_class) % 2 == 0) != _swapped.has(culture + "/" + pop_class)


static func swap(pop: Pop) -> void:
	_turn_over(pop.id)


static func swap_culture(culture: String, pop_class := "") -> void:
	_turn_over(culture + "/" + pop_class)


static func _turn_over(key: Variant) -> void:
	if not _swapped.erase(key):
		_swapped[key] = true


static func _hat_of(pop: Pop) -> String:
	return "soldier" if pop.unit != 0 else pop.pop_class


static func wardrobes_of(state: GameState, culture: String, genes := "") -> Array[String]:
	## Whose clothes a people may wear, best first: its own, then those of each family it belongs to.
	## A mixed people wears the clothes of the parent whose garments it took.
	var result: Array[String] = [culture]
	var entry: Dictionary = state.cultures[culture]
	var parents: Array = entry.get("parents", [])
	if not entry.has("family") and not parents.is_empty():
		var slot := Genes.slot_index(state, "garment")
		if genes == "":
			genes = entry.genes
		var parent: String = entry.get("dressed_by", parents[0])
		if state.cultures[parent].genes[slot] != genes[slot]:   ## Families that are not a people yet dress like either side.
			for other: String in parents:
				if state.cultures[other].genes[slot] == genes[slot]:
					parent = other
		result.append_array(wardrobes_of(state, parent, genes))
	for family: String in Ancestry.families_of(state, culture):
		if not family in result:
			result.append(family)
	return result


static func ground_of(province: String) -> String:
	## The kind of land in a province, which is the backdrop for everyone who lives there.
	if _grounds.is_empty():
		var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROVINCES))
		var provinces: Dictionary = parsed.get("provinces", parsed)
		for id: String in provinces:
			if provinces[id] is Dictionary:
				_grounds[id] = provinces[id].get("ground", STUDIO)
	return _grounds.get(province, STUDIO)


static func texture(genes: String, hat: String, woman := false, who := USUAL, ground := STUDIO, wardrobes: Array[String] = []) -> ImageTexture:
	var key := _key(genes, hat, woman, who, ground, wardrobes)
	if not _finished.has(key):
		if _finished.size() >= KEPT:
			_finished.clear()
		var picture := draw(genes, hat, woman, who, ground, wardrobes)
		picture.generate_mipmaps()   ## So that it stays smooth where it is shown smaller.
		_finished[key] = ImageTexture.create_from_image(picture)
	return _finished[key]


static func icon(genes: String, hat: String, woman := false, who := USUAL, ground := STUDIO, wardrobes: Array[String] = []) -> ImageTexture:
	## Just the head, small and framed, for lists. It is made in the screen's own pixels, so that it stays sharp.
	var side := roundi(ICON_SIZE * Style.scale)
	var key := "%s@%d" % [_key(genes, hat, woman, who, ground, wardrobes), side]
	if not _icons.has(key):
		var picture := draw(genes, hat, woman, who, ground, wardrobes).get_region(ICON_VIEW)
		picture.resize(side, side, Image.INTERPOLATE_LANCZOS)
		_frame(picture)
		_icons[key] = ImageTexture.create_from_image(picture)
		_icons[key].set_size_override(Vector2i(ICON_SIZE, ICON_SIZE))
	return _icons[key]


static func _frame(picture: Image) -> void:
	## Covers the outermost pixels, so a framed icon takes no more room. The corners are cut like those of the panels.
	var last := picture.get_width() - 1
	for ring in FRAME.size():
		for i in range(ring, last - ring + 1):
			for spot: Vector2i in [Vector2i(i, ring), Vector2i(i, last - ring), Vector2i(ring, i), Vector2i(last - ring, i)]:
				picture.set_pixelv(spot, FRAME[ring])
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(last, 0), Vector2i(0, last), Vector2i(last, last)]:
		var inward := Vector2i(1 if corner.x == 0 else -1, 1 if corner.y == 0 else -1)
		picture.set_pixelv(corner, Color.TRANSPARENT)
		picture.set_pixelv(corner + inward, FRAME[0])


static func _key(genes: String, hat: String, woman: bool, who: int, ground: String, wardrobes: Array[String]) -> String:
	if problem_with(genes) != "":
		return genes
	var letters := _letters(genes, hat, woman, who)
	return "%s/%s/%s/%s/%s/%s/%s/%s" % [Genes.drawn(data().slots, genes), hat, woman, letters.haircut, letters.ornament, letters.tucked, ground, "+".join(wardrobes)]


static func _letters(genes: String, hat: String, woman: bool, who: int) -> Dictionary:
	## Which picture this pop gets for each trait. Pops of one people wear their hair and beards differently.
	if hat == TribeMechanic.CLASS:   ## They wear what their people wear in the fields.
		hat = data().everyday_dress
	var letters := {"class": hat, "dress": hat if hat != "" else data().everyday_dress, "tucked": data().tucked[0]}
	var slots: Array = data().slots
	for i in slots.size():
		letters[slots[i].name] = genes[i]
	if who != USUAL:
		letters.tucked = _pick(data().tucked, who, "tucked")
	var done := {}
	for fashion: Dictionary in data().fashions:
		if done.has(fashion.slot) or not letters.garment in fashion.garment:
			continue
		if not letters.skin in fashion.get("skin", [letters.skin]) or not letters.ornament in fashion.get("ornament", [letters.ornament]):
			continue
		done[fashion.slot] = true
		var choices: Array = fashion.get("women" if woman else "men", [])
		var may_change: bool = not fashion.has("instead_of") or letters[fashion.slot] in fashion.instead_of
		if who != USUAL and may_change and not choices.is_empty() and _luck(who, fashion.slot + " own") >= fashion.own:
			letters[fashion.slot] = _pick(choices, who, fashion.slot)
		if not woman:
			letters[fashion.slot] = fashion.get("not_on_men", {}).get(letters[fashion.slot], letters[fashion.slot])
	return letters


static func _luck(who: int, what: String) -> float:
	## A number from 0 to 1 that is always the same for the same pop. It never touches the dice of the simulation.
	return float(rand_from_seed(hash("%s %d" % [what, who]))[0] % 1000) / 1000.0


static func _pick(choices: Array, who: int, what: String) -> String:
	return choices[int(_luck(who, what) * choices.size())]


static func draw(genes: String, hat: String, woman := false, who := USUAL, ground := STUDIO, wardrobes: Array[String] = []) -> Image:
	## A code with mistakes gives a plain grey picture. See "problem_with".
	var canvas := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	if problem_with(genes) != "":
		canvas.fill(Color.DIM_GRAY)
		return canvas
	var letters := _letters(genes, hat, woman, who)
	letters.ground = ground
	var chosen := _choose(letters, woman, wardrobes)
	var whole := Rect2i(0, 0, SIZE, SIZE)
	for layer: Dictionary in data().layers:
		var name: String = chosen.get(layer.picture, "")
		if name == "":
			continue
		if chosen.press != "" and layer.picture in ["haircut", "haircut_back"]:
			canvas.blend_rect_mask(_part(name), _part(chosen.press), whole, Vector2i.ZERO)
		else:
			canvas.blend_rect(_part(name), whole, Vector2i.ZERO)
	var picture := _colored(canvas, _mix_colors(genes))
	var shade: String = chosen.get("hat", "").replace("hat_", "shade_")
	if has_picture(shade):   ## The shadow a brim throws on the face.
		picture.blend_rect(_part(shade), whole, Vector2i.ZERO)
	return picture


static func _choose(letters: Dictionary, woman: bool, wardrobes: Array[String]) -> Dictionary:
	## The picture for each layer. "press" is the mask of a hat that flattens the hair, or empty.
	var chosen := {"press": ""}
	for layer: Dictionary in data().layers:
		for name in _names_for(layer, letters, woman, wardrobes, chosen):
			if has_picture(name):
				chosen[layer.picture] = name
				break
	for layer: Dictionary in data().layers:
		var name: String = chosen.get(layer.picture, "")
		if name in layer.get("tucks_hair", []):
			chosen.erase("haircut_back")
			chosen.haircut = "haircut_" + letters.tucked
		if layer.get("presses_hair", {}).has(name):
			chosen.press = layer.presses_hair[name]
	return chosen


static func _colored(canvas: Image, colors: PackedInt32Array) -> Image:
	## Swaps each material and tone for its colour.
	var pixels := canvas.get_data().to_int32_array()
	for i in pixels.size():
		pixels[i] = colors[pixels[i] & 0xFFFF]
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, pixels.to_byte_array())


static func _names_for(layer: Dictionary, letters: Dictionary, woman: bool, wardrobes: Array[String], chosen: Dictionary) -> Array[String]:
	## The pictures that could fill a layer, best first.
	var ending: String = "_" + letters[layer.slot] if layer.has("slot") else ""
	if layer.has("follows"):
		return _following(layer, chosen.get(layer.follows, ""), ending)
	var plain: Array[String] = []
	if layer.has("styles"):
		for style: String in wardrobes + layer.styles.get(letters[layer.styles.slot], []):
			plain.append("%s_%s%s" % [layer.picture, style, ending])
	plain.append(layer.picture + ending)
	var names: Array[String] = []
	for name in plain:
		if woman and name in layer.get("men_only", []):
			continue
		if woman:
			names.append(name + "_woman")
		names.append(name)
	return names


static func _following(layer: Dictionary, leader: String, ending: String) -> Array[String]:
	## The hem of one outfit: outfit_farmers_woman leads to trim_farmers_b_woman.
	var name := leader.trim_suffix("_woman").replace(layer.follows + "_", layer.picture + "_") + ending
	return [name + "_woman" if leader.ends_with("_woman") else name]


static func problem_with(genes: String) -> String:
	## Empty if the code is fine, otherwise what is wrong with it in plain words.
	return Genes.problem_with(data().get("slots", []), genes)


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if parsed is Dictionary:
			_data = parsed
	return _data


static func _mix_colors(genes: String) -> PackedInt32Array:
	## This pop's own colour for every tone of every material. The place in the list is material + 256 * tone.
	var own := {}
	var slots: Array = data().slots
	for i in slots.size():
		if not slots[i].has("colors"):
			continue
		var index := Genes.color_index(slots[i], genes[i])
		own[slots[i].name] = Color(slots[i].colors[index])
		if slots[i].has("trims"):
			own["trim"] = Color(slots[i].trims[index])
	var colors := PackedInt32Array()
	colors.resize(256 * TONES)
	for ramp: Dictionary in data().ramps:
		var stops: Array = ramp.colors.map(func(recipe: Variant) -> Color: return _mix(recipe, own))
		var steps := int(ramp.steps)
		for tone in steps:
			var at := float(tone) / (steps - 1) * (stops.size() - 1)
			var from := mini(int(at), stops.size() - 2)
			var color: Color = stops[from].lerp(stops[from + 1], at - from)
			colors[int(ramp.number) + 256 * tone] = color.to_abgr32()
	return colors


static func _mix(recipe: Variant, own: Dictionary) -> Color:
	if recipe is String:
		return Color(recipe)
	var color: Color = own[recipe.of]
	if recipe.has("toward"):
		color = color.lerp(Color(recipe.toward), recipe.by)
	if recipe.has("times"):
		color = Color(color.r * recipe.times[0], color.g * recipe.times[1], color.b * recipe.times[2])
	return color


static func has_picture(name: String) -> bool:
	if _places.is_empty():
		for sheet: String in data().sheets:
			var names: Array = data().sheets[sheet]
			for i in names.size():
				_places[names[i]] = [sheet, i]
	return _places.has(name)


static func _part(name: String) -> Image:
	## One picture, cut from its sheet the first time it is needed.
	if not _parts.has(name):
		var sheet: String = _places[name][0]
		var number: int = _places[name][1]
		if not _sheets.has(sheet):
			var path := FOLDER + sheet + ".png"
			## A sheet that the Godot editor has not imported yet is read straight from its file.
			_sheets[sheet] = load(path).get_image() if ResourceLoader.exists(path) else Image.load_from_file(path)
			_sheets[sheet].convert(Image.FORMAT_RGBA8)
		_parts[name] = _sheets[sheet].get_region(Rect2i(number % PER_ROW * SIZE, floori(float(number) / PER_ROW) * SIZE, SIZE, SIZE))
	return _parts[name]
