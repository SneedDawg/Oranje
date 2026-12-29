class_name MapObjects
extends Node2D
## The towns, fields, woods, mines, harbours and ships that stand on the map, in map units.
## Where each may stand was worked out beforehand (map/places.json). This only decides which of them are there, from the
## state of each province: houses follow its people, fields its cleared land, trees its woods. It changes nothing in the game.

const DRAWN_AT := 1.0          ## Map units for one unit of the drawings. S divided by K in tools/map/places.py.
const PLOT := 51.0             ## Map area that one drawn plot stands for.
const PER_HOUSE := 280.0       ## People for one house.
const WOODED := 0.7            ## How much of a province is drawn under trees when all of it is wooded.
const CHUNK := 125.0           ## The map is drawn in squares of this size, so that only what is in view is drawn.
const CROPS := {"grain": ["grain", "stooks"], "fiber": ["flax"], "cotton": ["cotton"], "tobacco": ["tobacco"], "dyes": ["indigo"], "sugar_cane": ["cane"], "wine": ["vines"]}
const WORKS := {"iron_ore": "iron", "coal": "iron", "copper": "iron", "minor_metals": "iron", "silver": "silver", "salt": "salt", "timber": "logs", "saltpetre": "saltpetre", "canal": "canal"}
const PLANTS := ["tree", "pine", "jungle", "palm", "reeds", "scrub", "tuft", "cactus", "bush"]   ## By their number in places.json.
## How the families of peoples build. Everyone else builds houses.
const HOMES := {"woodland": ["longhouse", "wigwam"], "northern": ["wigwam", "longhouse"], "great_river": ["hut"], "southern": ["hut"], "salt_shore": ["hut"], "far_coast": ["hut"], "forest_coast": ["hut"], "high_country": ["adobe"], "clay_towns": ["adobe"], "sunrise": ["adobe", "hut"], "outer_sea": ["hut"]}
const TEMPLES := ["great_river", "high_country", "salt_shore"]
const FLAT := ["grain", "stooks", "plough", "flax", "maize", "cotton", "tobacco", "indigo", "cane", "vines"]   ## Drawn below what stands.
const SQUARE := 100            ## In places.json a tree gives way to a plot (1 and up), the town square (100) or a house (101 and up).

var state: GameState

var _places: Dictionary
var _pictures: Dictionary      ## Name -> list of [x, y, width, height, foot x, foot y, casts a shadow] in the atlas.
var _size: float               ## Map units for one dot of the atlas.
var _objects: Texture2D = load("res://map/objects.png")
var _shadows: Texture2D = load("res://map/shadows.png")
var _known := {}               ## Province id -> what it looked like when its things were last placed.
var _chunks := {}              ## Vector2i -> {items: {province id -> list}, under, over}
var _under := Node2D.new()     ## Shadows and fields, below everything that stands.
var _over := Node2D.new()


func _init() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_under)
	add_child(_over)
	_places = JSON.parse_string(FileAccess.get_file_as_string("res://map/places.json"))
	var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map/objects.json"))
	_pictures = atlas.pictures
	_size = DRAWN_AT / float(atlas.dots)


func update() -> void:
	## Places things again in the provinces that have changed enough to look different.
	var roads := {}
	for road: Dictionary in state.roads.values():
		for end: Array in [[road.from, road.to], [road.to, road.from]]:
			roads[end[0]] = roads.get(end[0], []) + [end[1]]
	var changed := {}
	for province: Province in state.provinces.values():
		if not _places.has(province.id):
			continue
		var home := _home_of(province)
		var look := [home, province.known_for.has("gold"), _houses(province), _plots(province), roundi(province.land.trees * 20.0), province.harbour, province.granary, province.defences, province.owner != "", province.has_seat, roads.get(province.id, []), _is_capital(province)]
		if _known.get(province.id) != look:
			_known[province.id] = look
			_place(province, home, roads.get(province.id, []), changed)
	for spot: Vector2i in changed:
		_chunks[spot].under.queue_redraw()
		_chunks[spot].over.queue_redraw()


func anchor_of(province: String) -> Vector2:
	## Where the furthest ship off a coast lies, or Vector2.INF.
	var anchors: Array = _places[province].anchors if _places.has(province) else []
	return Vector2.INF if anchors.is_empty() else Vector2(anchors[-1][0], anchors[-1][1])


# --- What a province looks like ---

func _home_of(province: Province) -> String:
	## The family that sets how houses look: that of the largest people here.
	var groups := province.people_by("culture")
	var largest := ""
	for culture: String in groups:
		if largest == "" or groups[culture] > groups[largest]:
			largest = culture
	if largest != "":
		for family in Ancestry.families_of(state, largest):
			if HOMES.has(family):
				return family
	return ""


func _houses(province: Province) -> int:
	return ceili(province.population() / PER_HOUSE)


func _plots(province: Province) -> int:
	if province.population() <= 0.0:
		return 0
	return ceili(province.land.fields * province.land.size * state.land_rules.fields.typical_size / PLOT - 0.3)


func _is_capital(province: Province) -> bool:
	return province.owner != "" and state.countries[province.owner].capital == province.id


# --- Placing ---

func _place(province: Province, home: String, roads: Array, changed: Dictionary) -> void:
	for spot: Vector2i in _chunks:
		if _chunks[spot].items.erase(province.id):
			changed[spot] = true
	var place: Dictionary = _places[province.id]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(province.id)
	var put := func(name: String, x: float, y: float) -> void: _put(province.id, name, x, y, dice, changed)
	var ways: Array = roads.map(func(to: String) -> PackedVector2Array: return MapView.way(province, state.provinces[to]))

	var houses := mini(_houses(province), place.lots.size())
	var styles: Array = HOMES.get(home, ["house"])
	var square := false
	if home == "":
		square = houses >= 6
		if square:
			put.call("church", place.town[0], place.town[1])
	elif home in TEMPLES and (houses >= 9 or _is_capital(province)) and (province.owner == "" or state.countries[province.owner].style == "native"):
		square = true
		put.call("temple", place.town[0], place.town[1])
	var store := maxi(houses - 1, 0) if province.granary > 0 and not place.lots.is_empty() else -1   ## The granary takes the last lot of the town.
	if store >= 0:
		put.call("granary_%d" % province.granary, place.lots[store][0], place.lots[store][1])
	for i in houses:
		if i == store:
			continue
		var style: String = styles[0] if i % 3 != 2 else styles[-1]
		if home == "" and houses >= 14 and i < 5:
			style = "gable"
		if _clear_of(ways, place.lots[i], 1.1):
			put.call(style, place.lots[i][0], place.lots[i][1])

	var plots := mini(_plots(province), place.plots.size())
	var crops: Array = ["maize"] if home != "" else ["grain", "stooks", "plough"]
	var special: Array = []
	for thing in province.known_for:
		if (home == "" or thing != "grain") and (thing != "dyes" or province.slots.has("indigo_field")):
			special.append_array(CROPS.get(thing, []))
	for i in plots:
		put.call((special[i / 2 % special.size()] if not special.is_empty() and i % 2 == 0 else crops[dice.randi() % crops.size()]), place.plots[i][0], place.plots[i][1])

	for site: Array in place.sites:
		match site[0]:
			"wool":
				for i in 7:
					put.call("sheep", site[1] + dice.randf_range(-5.0, 5.0), site[2] - dice.randf_range(0.0, 4.3))
			"mill":
				if home == "" and plots >= 5:
					put.call("mill", site[1], site[2])
			"fort":
				if province.defences > 0 or province.has_seat:
					put.call("fort", site[1], site[2])
			_:
				put.call(WORKS[site[0]], site[1], site[2])
	if province.known_for.has("gold"):   ## It may be found long after the places were worked out.
		var spot: Array = [place.peaks[-1][0], place.peaks[-1][1] + 5.0] if not place.peaks.is_empty() else [place.town[0] + 9.0, place.town[1] - 6.0]
		put.call("silver", spot[0], spot[1])
	for peak: Array in place.peaks:
		put.call("mountain" if peak[2] == 1 else "crag", peak[0], peak[1])

	var wooded: float = province.land.trees * 100.0 * WOODED
	var trees: Array = place.trees
	for i in range(0, trees.size(), 6):
		var gives_way: int = trees[i + 5]
		if (gives_way > 0 and gives_way <= plots) or (gives_way == SQUARE and square) or (gives_way > SQUARE and gives_way - SQUARE <= houses):
			continue
		var plant := -1
		if trees[i + 2] < wooded:
			plant = trees[i + 3]
		elif int(trees[i + 2]) % 5 == 0:
			plant = trees[i + 4]
		if plant >= 0 and _clear_of(ways, [trees[i], trees[i + 1]], 1.6):
			put.call(PLANTS[plant], trees[i], trees[i + 1])
	_place_harbour(province, place, home, put)


func _place_harbour(province: Province, place: Dictionary, home: String, put: Callable) -> void:
	var level := province.harbour
	if level == 0 or place.wharf.is_empty():
		for spot: Array in (place.canoes if province.population() > 0.0 else []):
			put.call("canoe" if home != "" else "boat", spot[0], spot[1])
		return
	var picture: String = place.wharf[0]
	if level == 1 or home != "":
		picture = picture.replace("wharf", "pier")
	put.call(picture, place.wharf[1], place.wharf[2])
	for i in mini(level + 1, place.anchors.size()):
		var kind := "boat" if i == level or home != "" else ("moored" if i == 0 else "ship")
		put.call(kind, place.anchors[i][0], place.anchors[i][1])


func _clear_of(ways: Array, spot: Array, room: float) -> bool:
	var point := Vector2(spot[0], spot[1])
	for way: PackedVector2Array in ways:
		for i in way.size() - 1:
			if absf(way[i].x - point.x) < 14.0 and Geometry2D.get_closest_point_to_segment(point, way[i], way[i + 1]).distance_to(point) < room:
				return false
	return true


func _put(province: String, name: String, x: float, y: float, dice: RandomNumberGenerator, changed: Dictionary) -> void:
	var choices: Array = _pictures[name]
	var picture: Array = choices[dice.randi() % choices.size()]
	var spot := Vector2i(floori(x / CHUNK), floori(y / CHUNK))
	if not _chunks.has(spot):
		_add_chunk(spot)
	changed[spot] = true
	var items: Dictionary = _chunks[spot].items
	if not items.has(province):
		items[province] = []
	items[province].append([y, picture, Rect2(x - picture[4] * _size, y - picture[5] * _size, picture[2] * _size, picture[3] * _size), name in FLAT])


# --- Drawing ---

func _add_chunk(spot: Vector2i) -> void:
	var chunk := {"items": {}, "under": Node2D.new(), "over": Node2D.new()}
	_chunks[spot] = chunk
	for layer: String in ["under", "over"]:
		var node: Node2D = chunk[layer]
		(_under if layer == "under" else _over).add_child(node)
		node.set_meta("row", spot.y)
		node.draw.connect(_draw_chunk.bind(spot, layer == "over"))
	# Nearer rows are drawn later, over the ones behind them.
	for parent: Node2D in [_under, _over]:
		var nodes := parent.get_children()
		nodes.sort_custom(func(a: Node, b: Node) -> bool: return a.get_meta("row") < b.get_meta("row"))
		for i in nodes.size():
			parent.move_child(nodes[i], i)


func _draw_chunk(spot: Vector2i, standing: bool) -> void:
	var chunk: Dictionary = _chunks[spot]
	var all := []
	for list: Array in chunk.items.values():
		all.append_array(list)
	var order := PackedInt64Array()   ## From far to near. Whole numbers sort much faster than lists.
	for i in all.size():
		order.append(int((all[i][0] + 100.0) * 16.0) << 24 | i)
	order.sort()
	var node: Node2D = chunk.over if standing else chunk.under
	if not standing:
		for key in order:
			var item: Array = all[key & 0xFFFFFF]
			if item[3]:
				node.draw_texture_rect_region(_objects, item[2], Rect2(item[1][0], item[1][1], item[1][2], item[1][3]))
	for key in order:
		var item: Array = all[key & 0xFFFFFF]
		if standing and not item[3]:
			node.draw_texture_rect_region(_objects, item[2], Rect2(item[1][0], item[1][1], item[1][2], item[1][3]))
		elif not standing and item[1][6] == 1:
			node.draw_texture_rect_region(_shadows, item[2], Rect2(item[1][0], item[1][1], item[1][2], item[1][3]))
