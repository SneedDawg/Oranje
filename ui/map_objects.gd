class_name MapObjects
extends Node2D
## The towns, fields, woods, mines, harbours and ships that stand on the map, in map units.
## Where each may stand was worked out beforehand (map/places.json). This only decides which of them are there, from the
## state of each province: houses follow its people, fields its cleared land, trees its woods. It changes nothing in the game.

const DRAWN_AT := 1.0          ## Map units for one unit of the drawings. S divided by K in tools/map/places.py.
const PLOT := 51.0             ## Map area that one drawn plot stands for.
const PER_HOUSE := 220.0       ## People for one house.
const WOODED := 0.7            ## How much of a province is drawn under trees when all of it is wooded.
const CHUNK := 125.0           ## The map is drawn in squares of this size, so that only what is in view is drawn.
const CROPS := {"grain": ["grain", "stooks"], "fiber": ["flax"], "cotton": ["cotton"], "tobacco": ["tobacco"], "dyes": ["indigo"], "sugar_cane": ["cane"], "wine": ["vines"]}
const WORKS := {"iron_ore": "iron", "coal": "iron", "copper": "iron", "minor_metals": "iron", "silver": "silver", "salt": "salt", "timber": "logs", "saltpetre": "saltpetre", "canal": "canal"}
const PLANTS := ["tree", "pine", "jungle", "palm", "reeds", "scrub", "tuft", "cactus", "bush"]   ## By their number in places.json.
## How the families of peoples build. Everyone else builds houses.
const HOMES := {"woodland": ["longhouse", "wigwam"], "northern": ["wigwam", "longhouse"], "great_river": ["hut"], "southern": ["hut"], "salt_shore": ["hut"], "far_coast": ["hut"], "forest_coast": ["hut"], "high_country": ["adobe"], "clay_towns": ["adobe"], "sunrise": ["adobe", "hut"], "outer_sea": ["hut"]}
const TEMPLES := ["great_river", "high_country", "salt_shore"]
const FLAT := ["grain", "stooks", "plough", "flax", "maize", "cotton", "tobacco", "indigo", "cane", "vines"]   ## Drawn below what stands.
const PUBLIC := ["market", "courthouse", "university", "school", "barracks", "mission"]   ## State buildings with a picture for each stage, from the middle of town outwards.
const STAGE := [1, 1, 2, 3, 3]     ## Which of their three pictures belongs to each age.
const AGE_FROM := 3            ## Techs of an age that a nation knows before its towns look that way.
const MOST_HOUSES := 80        ## In one town. More people live in taller houses.
const BUILT := 0.72            ## Size of houses and other buildings next to their drawings, which are as large as trees.
const LARGER := {"fort": 0.9, "temple": 0.85, "lighthouse": 0.85, "wharf": 1.0, "wharf_west": 1.0, "pier": 1.0, "pier_west": 1.0, "jetty": 1.0, "jetty_west": 1.0, "ship": 0.85, "moored": 0.85, "steam_3": 0.85, "steam_4": 0.85, "boat": 0.85}
const FRONT := 2.15            ## Width of a house with the gap beside it, in map units.
const ROW := 3.5               ## From one street of a town to the next.
const SLANT := 1.16            ## How far the cross streets lean to the right for each unit up. All drawings share this.
const BLOCK := 5               ## Houses between two cross streets.
const CROWDED := [2500.0, 14000.0]   ## People at which tall houses begin in the middle of a town, and at which they fill it.
const POOR := [14.0, 4.0]      ## Living standard, 1 to 99, at which the first and the last house of a town is a shack.
const FINE := [18.0, 45.0]     ## The same for fine houses.
const SQUARE := 100            ## In places.json a tree gives way to a plot (1 and up), the town square (100) or a house (101 and up).

var state: GameState

var _places: Dictionary
var _pictures: Dictionary      ## Name -> list of [x, y, width, height, foot x, foot y, casts a shadow] in the atlas.
var _size: float               ## Map units for one dot of the atlas.
var _objects: Texture2D = load("res://map/objects.png")
var _shadows: Texture2D = load("res://map/shadows.png")
var _ages := {}                ## Country id -> the age its towns look like.
var province_at: Callable      ## Point in map units -> province id. Set by MapView.
var _dry: Image = (load("res://map/dry.png") as Texture2D).get_image()   ## White where neither sea, lake nor stream runs.
var _tracks := {}              ## Province id -> those it has a track to.
var _settled := {}             ## Provinces with people and a state when the tracks were last worked out.
var _known := {}               ## Province id -> what it looked like when its things were last placed.
var _chunks := {}              ## Vector2i -> {items: {province id -> list}, under, over}
var _paths := Node2D.new()     ## Streets and tracks, below everything else.
var _under := Node2D.new()     ## Shadows and fields, below everything that stands.
var _over := Node2D.new()


func _init() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_paths)
	add_child(_under)
	add_child(_over)
	_places = JSON.parse_string(FileAccess.get_file_as_string("res://map/places.json"))
	var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map/objects.json"))
	_pictures = atlas.pictures
	_size = DRAWN_AT / float(atlas.dots)


func update() -> void:
	## Places things again in the provinces that have changed enough to look different.
	_ages.clear()
	var roads := {}
	for road: Dictionary in state.roads.values():
		for end: Array in [[road.from, road.to], [road.to, road.from]]:
			roads[end[0]] = roads.get(end[0], []) + [end[1]]
	_find_tracks(roads)
	var changed := {}
	for province: Province in state.provinces.values():
		if not _places.has(province.id):
			continue
		var home := _home_of(province)
		var town := _town_of(province)
		var look := [home, town, province.known_for.has("gold"), _houses(province), _plots(province), roundi(province.land.trees * 20.0), province.harbour, province.granary, province.defences, province.owner != "", province.has_seat, roads.get(province.id, []), _tracks.get(province.id, []), _is_capital(province)]
		if _known.get(province.id) != look:
			_known[province.id] = look
			_place(province, home, town, roads.get(province.id, []), changed)
	for spot: Vector2i in changed:
		_chunks[spot].paths.queue_redraw()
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


func _age_of(province: Province) -> int:
	## 1 to 4: the latest age of which the nation here has learned AGE_FROM techs.
	if province.owner == "":
		return 1
	if not _ages.has(province.owner):
		var known := [0, 0, 0, 0, 0]
		for tech: String in state.countries[province.owner].techs:
			known[int(ResearchMechanic.about(state, tech).age)] += 1
		var age := 1
		for i in range(2, 5):
			if known[i] >= AGE_FROM:
				age = i
		_ages[province.owner] = age
	return _ages[province.owner]


func _town_of(province: Province) -> Dictionary:
	## What sets the look of a town besides its size: the age, its state buildings and factories, how crowded it is and how well people live.
	var public: Array[String] = []
	for kind: String in PUBLIC:
		if state.markets.has(province.id) if kind == "market" else province.trade_works.has(kind):
			public.append(kind)
	var factories := 0
	for trade: Dictionary in province.trades.values():
		if trade.get("method", "") in ["manufactory", "machines"]:
			factories += 1
	var living := LivingScale.average(state, province.pops)
	return {"age": _age_of(province), "public": public, "factories": mini(factories, 3),
		"crowded": snappedf(clampf(inverse_lerp(CROWDED[0], CROWDED[1], province.population()), 0.0, 1.0), 0.125),
		"poor": snappedf(clampf(inverse_lerp(POOR[0], POOR[1], living), 0.0, 1.0), 0.25),
		"fine": snappedf(clampf(inverse_lerp(FINE[0], FINE[1], living), 0.0, 1.0), 0.25)}


func _dwelling(town: Dictionary, place: float, luck: float) -> String:
	## A house of settlers. place: 0 in the middle of town, 1 at its edge. luck: 0 to 1, always the same for one lot.
	var age: int = town.age
	if place < town.crowded:
		if town.poor > luck and age >= 3:
			return "poor3"
		return ["gable", "row2", "row3" if luck < 0.6 else "row2", "blk4" if place < town.crowded * 0.6 else "row3"][age - 1]
	if town.poor > luck:
		return "cot"
	if town.fine > 1.0 - luck:
		return "fine"
	return "house" if age < 3 or luck < 0.6 else "row3"


func _houses(province: Province) -> int:
	return ceili(province.population() / PER_HOUSE)


func _plots(province: Province) -> int:
	if province.population() <= 0.0:
		return 0
	return ceili(province.land.fields * province.land.size * state.land_rules.fields.typical_size / PLOT - 0.3)


func _is_capital(province: Province) -> bool:
	return province.owner != "" and state.countries[province.owner].capital == province.id


# --- Placing ---

func _place(province: Province, home: String, town: Dictionary, roads: Array, changed: Dictionary) -> void:
	for spot: Vector2i in _chunks:
		_chunks[spot].lines.erase(province.id)
		if _chunks[spot].items.erase(province.id):
			changed[spot] = true
	var place: Dictionary = _places[province.id]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(province.id)
	var put := func(name: String, x: float, y: float) -> void: _put(province.id, name, x, y, dice, changed)
	var ways: Array = roads.map(func(to: String) -> PackedVector2Array: return MapView.way(province, state.provinces[to]))

	var middle := Vector2(place.town[0], place.town[1])
	var tracks: Array = []
	for to: String in _tracks.get(province.id, []):
		var line := _track(province.id, to)
		tracks.append(line)
		if province.id < to:
			_add_line(province.id, line, "track", changed)
	var houses := mini(_houses(province), MOST_HOUSES)
	var styles: Array = HOMES.get(home, ["house"])
	var square := false
	if home == "":
		square = houses >= 7
	elif home in TEMPLES and (houses >= 11 or _is_capital(province)) and (province.owner == "" or state.countries[province.owner].style == "native"):
		square = true
	if square:
		put.call("church" if home == "" else "temple", middle.x, middle.y)
	var big: Array[String] = []
	for kind: String in town.public:
		big.append("%s_%d" % [kind, STAGE[town.age]])
	for i in town.factories:
		big.append("factory_%d" % maxi(town.age, 2))
	if province.granary > 0:
		big.append("granary_%d" % province.granary)
	if province.harbour > 0 and home == "":
		big.append("warehouse_%d" % mini(province.harbour, STAGE[town.age] + 1))
	var fronts := _fronts(province, place, houses + big.size() * 3, square, home, ways)
	var used: Array[Vector2] = []   ## The foot of everything that was built.
	for name in big:
		var at := _site_for(name, fronts, place, middle)
		if at != Vector2.INF:
			used.append(at)
			put.call(name, at.x, at.y)
	for i in mini(houses, fronts.size()):
		var luck := float(hash("%s%d" % [province.id, i]) % 1000) / 1000.0
		used.append(fronts[i][0])
		put.call((styles[0] if i % 3 != 2 else styles[-1]) if home != "" else _dwelling(town, float(i) / houses, luck), fronts[i][0].x, fronts[i][0].y)
	if square:
		used.append(middle)
		used.append(middle + Vector2(-1.5, 1.2))   ## No tree stands on the square.
		used.append(middle + Vector2(2.2, 1.2))
	if home == "" and used.size() > 2:
		_lay_streets(province, used, middle, town.age, square, changed)
	if province.harbour > 0 and not place.wharf.is_empty():
		var quay := PackedVector2Array([middle + Vector2(0, 0.6), (middle + Vector2(place.wharf[1], place.wharf[2])) / 2.0 + Vector2(1.5, 0.5), Vector2(place.wharf[1], place.wharf[2])])
		tracks.append(_bend(quay))
		_add_line(province.id, tracks[-1], "track", changed)

	var plots := mini(_plots(province), place.plots.size())
	var crops: Array = ["maize"] if home != "" else ["grain", "stooks", "plough"]
	var special: Array = []
	for thing in province.known_for:
		if (home == "" or thing != "grain") and (thing != "dyes" or province.slots.has("indigo_field")):
			special.append_array(CROPS.get(thing, []))
	var laid: Array[Vector2] = []
	for spot: Array in place.plots:   ## Towns grow over the nearest fields, and the next ones take their place.
		if laid.size() < plots and not used.any(func(at: Vector2) -> bool: return at.y - spot[1] < 2.6 and spot[1] - at.y < 4.8 and absf(at.x - spot[0] - (spot[1] - at.y) * SLANT) < 5.2):
			laid.append(Vector2(spot[0], spot[1]))
	for i in laid.size():
		put.call((special[i / 2 % special.size()] if not special.is_empty() and i % 2 == 0 else crops[dice.randi() % crops.size()]), laid[i].x, laid[i].y)

	for site: Array in place.sites:
		match site[0]:
			"wool":
				for i in 7:
					put.call("sheep", site[1] + dice.randf_range(-5.0, 5.0), site[2] - dice.randf_range(0.0, 4.3))
			"mill":
				if home == "" and plots >= 5:
					_track_out(province.id, middle, Vector2(site[1], site[2]), tracks, changed)
					put.call("mill", site[1], site[2])
			"fort":
				if province.defences > 0 or province.has_seat:
					put.call("fort", site[1], site[2])
			_:
				if houses > 0 and site[0] != "canal":
					_track_out(province.id, middle, Vector2(site[1], site[2]), tracks, changed)
				put.call(WORKS[site[0]], site[1], site[2])
	if province.known_for.has("gold"):   ## It may be found long after the places were worked out.
		var spot: Array = [place.peaks[-1][0], place.peaks[-1][1] + 5.0] if not place.peaks.is_empty() else [place.town[0] + 9.0, place.town[1] - 6.0]
		put.call("silver", spot[0], spot[1])
	for peak: Array in place.peaks:
		put.call("mountain" if peak[2] == 1 else "crag", peak[0], peak[1])

	var wooded: float = province.land.trees * 100.0 * WOODED
	var trees: Array = place.trees
	for i in range(0, trees.size(), 6):
		var tree := Vector2(trees[i], trees[i + 1])
		if (square and trees[i + 5] == SQUARE) or used.any(func(at: Vector2) -> bool: return absf(at.x - tree.x) < 2.7 and tree.y - at.y < 4.4 and at.y - tree.y < 1.8):
			continue
		if laid.any(func(at: Vector2) -> bool: return at.y - tree.y < 5.0 and tree.y - at.y < 1.6 and absf(tree.x - at.x - (at.y - tree.y) * SLANT) < 5.0):
			continue
		var plant := -1
		if trees[i + 2] < wooded:
			plant = trees[i + 3]
		elif int(trees[i + 2]) % 5 == 0:
			plant = trees[i + 4]
		if plant >= 0 and _clear_of(ways, [tree.x, tree.y], 1.6) and _clear_of(tracks, [tree.x, tree.y], 0.9):
			put.call(PLANTS[plant], trees[i], trees[i + 1])
	_place_harbour(province, place, home, town.age, put)


func _is_dry(at: Vector2) -> bool:
	return _dry.get_pixelv(Vector2i(at.clamp(Vector2.ZERO, Vector2(_dry.get_size()) - Vector2.ONE))).r > 0.5


func _fronts(province: Province, place: Dictionary, wanted: int, square: bool, home: String, ways: Array) -> Array:
	## Where houses can stand, nearest to the middle of town first: [foot, row]. Settlers build in rows along streets,
	## clay towns too. Everyone else scatters homes on the lots of places.json, drawn a little closer together.
	var middle := Vector2(place.town[0], place.town[1])
	if home != "" and not HOMES[home].has("adobe"):
		var spots := []
		for lot: Array in place.lots:
			var at := middle.lerp(Vector2(lot[0], lot[1]), 0.8)
			if _is_dry(at) and _clear_of(ways, [at.x, at.y], 1.1):
				spots.append([at, 0])
		return spots
	var found := []
	var reach := 8.0 + sqrt(wanted) * 2.6
	var rows := ceili(reach / 1.5 / ROW)
	var turn := float(province.number % 7) * 0.4   ## No two towns have their streets in quite the same places.
	for row in range(-rows, rows + 1):
		for step in range(-ceili(reach * 2.0 / FRONT), ceili(reach * 2.0 / FRONT) + 1):
			if posmod(step + 2, BLOCK + 1) == 0:
				continue   ## A cross street.
			var up := row * ROW
			var out := Vector2(step * FRONT + turn + up * SLANT, -up)
			if square and out.x > -5.2 and out.x < 5.6 and row in [0, -1]:
				continue   ## The church and the square before it.
			var luck := float(hash("%s,%d,%d" % [province.id, row, step]) % 1000) / 1000.0
			var far := Vector2(out.x, out.y * 1.5).length() + luck * 5.0
			if far > reach + 5.0:
				continue
			found.append([far, middle + out + Vector2(0, _sway(province, middle.x + out.x)), row])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var fronts := []
	for entry: Array in found:
		if fronts.size() >= wanted:
			break
		var at: Vector2 = entry[1]
		if not (_is_dry(at) and _is_dry(at + Vector2(-0.9, 0.7)) and _is_dry(at + Vector2(1.4, 0.7)) and _is_dry(at + Vector2(0.8, -1.2))):
			continue
		if province_at.call(at + Vector2(-1.2, 0.5)) != province.id or province_at.call(at + Vector2(1.6, -0.8)) != province.id or not _clear_of(ways, [at.x + 0.3, at.y - 0.3], 1.35):
			continue
		if place.sites.any(func(site: Array) -> bool: return absf(site[1] - at.x) < 6.0 and absf(site[2] - at.y) < 4.0) or place.peaks.any(func(peak: Array) -> bool: return absf(peak[0] - at.x) < 7.0 and at.y - peak[1] < 1.5 and peak[1] - at.y < 6.0):
			continue
		fronts.append([at, entry[2]])
	return fronts


static func _sway(province: Province, x: float) -> float:
	## Streets are never quite straight.
	return sin(x * 0.21 + province.number) * 0.45


func _site_for(picture: String, fronts: Array, place: Dictionary, middle: Vector2) -> Vector2:
	## Takes the fronts of a large building out of the list: warehouses go by the water, factories and granaries to the edge
	## of town, the rest to the middle. The market of the first age stands on the square.
	if picture == "market_1":
		return middle + Vector2(1.2, 2.9)
	var goal := middle
	if picture.begins_with("warehouse") and not place.wharf.is_empty():
		goal = Vector2(place.wharf[1], place.wharf[2])
	var edge := picture.begins_with("factory") or picture.begins_with("granary")
	var best := Vector2.INF
	var least := INF
	for entry: Array in fronts:
		var at: Vector2 = entry[0]
		var far := at.distance_to(goal) * (-1.0 if edge else 1.0)
		if far < least:
			var beside := 0   ## Free fronts next to it.
			for other: Array in fronts:
				if other[1] == entry[1] and absf(other[0].x - at.x) < FRONT * 1.2:
					beside += 1
			if beside >= 3 or (beside == 2 and fronts.size() < 12):
				least = far
				best = at
	if best == Vector2.INF:
		return best
	for i in range(fronts.size() - 1, -1, -1):
		if absf(fronts[i][0].y - best.y) < ROW * 0.6 and absf(fronts[i][0].x - best.x) < FRONT * 1.6:
			fronts.remove_at(i)
	return best


# --- Streets and tracks, for the eye only ---

func _lay_streets(province: Province, used: Array[Vector2], middle: Vector2, age: int, square: bool, changed: Dictionary) -> void:
	## A street before every row of houses, and cross streets wherever two rows lie side by side.
	var kind := "lane" if age < 3 else "street"
	var ends := {}   ## Row -> [furthest left, furthest right], along the row.
	for at in used:
		var row := roundi((middle.y + _sway(province, at.x) - at.y) / ROW)
		var along := at.x - middle.x - row * ROW * SLANT
		if absf(along) > 40.0 or absf(at.y - middle.y) > 40.0:
			continue
		var end: Array = ends.get(row, [along, along])
		ends[row] = [minf(end[0], along), maxf(end[1], along)]
	var turn := float(province.number % 7) * 0.4
	if square:   ## The open ground before the church, trodden bare and never quite even.
		var green := PackedVector2Array()
		for i in 24:
			var angle := TAU * i / 24.0
			var out := Vector2(signf(cos(angle)) * pow(absf(cos(angle)), 0.55) * 3.4, signf(sin(angle)) * pow(absf(sin(angle)), 0.55) * 1.15)
			green.append(middle + Vector2(0.4 - out.y * SLANT, 1.75 + out.y) + Vector2(out.x + sin(i * 2.3) * 0.18, sin(i * 1.7) * 0.1))
		_add_line(province.id, green, "square", changed)
	for row: int in ends:
		var line := PackedVector2Array()
		var x: float = ends[row][0] - 1.6
		while x <= ends[row][1] + 1.6:
			var at := middle + Vector2(x + row * ROW * SLANT, -row * ROW + 0.55)
			at.y += _sway(province, at.x)
			if _is_dry(at):
				line.append(at)
			else:
				_add_line(province.id, line, kind, changed)
				line = PackedVector2Array()
			x += 1.0
		_add_line(province.id, line, kind, changed)
		if not ends.has(row + 1):
			continue
		for step in range(-20, 21):
			var along := (step * (BLOCK + 1) - 2) * FRONT + turn
			if along > maxf(ends[row][0], ends[row + 1][0]) - 2.4 and along < minf(ends[row][1], ends[row + 1][1]) + 2.4:
				var foot := middle + Vector2(along + row * ROW * SLANT, -row * ROW + 0.55)
				var top := foot + Vector2(ROW * SLANT, -ROW)
				foot.y += _sway(province, foot.x)
				top.y += _sway(province, top.x)
				if _is_dry(foot) and _is_dry(top) and _is_dry((foot + top) / 2.0):
					_add_line(province.id, PackedVector2Array([foot, top]), kind, changed)


func _find_tracks(roads: Dictionary) -> void:
	## Settled neighbours have a track between them, unless a third one lies on the way or the state built a road.
	var settled := {}
	for province: Province in state.provinces.values():
		if province.owner != "" and _places.has(province.id) and province.population() >= 150.0:
			settled[province.id] = roads.get(province.id, [])
	if settled == _settled:
		return
	_settled = settled
	_tracks = {}
	for id: String in settled:
		var here := Vector2(_places[id].town[0], _places[id].town[1])
		for other: String in state.provinces[id].neighbours:
			if other < id or not settled.has(other) or settled[id].has(other):
				continue
			var there := Vector2(_places[other].town[0], _places[other].town[1])
			var far := here.distance_to(there)
			var between := false
			for third: String in state.provinces[id].neighbours:
				if third != other and settled.has(third) and state.provinces[other].neighbours.has(third):
					var spot := Vector2(_places[third].town[0], _places[third].town[1])
					between = between or maxf(spot.distance_to(here), spot.distance_to(there)) < far
			if not between and not _track(id, other).is_empty():
				_tracks[id] = _tracks.get(id, []) + [other]
				_tracks[other] = _tracks.get(other, []) + [id]


func _track(one: String, two: String) -> PackedVector2Array:
	## The same line from both ends. Empty if water lies between them: a stream can be forded, a lake cannot.
	var from := one if one < two else two
	var to := two if one < two else one
	var a := Vector2(_places[from].town[0], _places[from].town[1] + 0.6)
	var b := Vector2(_places[to].town[0], _places[to].town[1] + 0.6)
	var side := 0.13 if hash(from + to) % 2 == 0 else -0.13
	for bow: float in [side, -side, 0.0, side * 2.0, -side * 2.0]:
		var line := _bend(PackedVector2Array([a, (a + b) / 2.0 + (b - a).orthogonal() * bow, b]))
		var wet := 0.0
		for i in line.size() - 1:
			if not _is_dry(line[i]):
				wet += line[i].distance_to(line[i + 1])
		if wet < 4.5:
			return line
	return PackedVector2Array()


static func _bend(ends: PackedVector2Array) -> PackedVector2Array:
	## A winding line from the first point to the third, drawn towards the second.
	var line := PackedVector2Array()
	var count := clampi(roundi(ends[0].distance_to(ends[2]) / 1.5), 6, 60)
	var across := (ends[2] - ends[0]).normalized().orthogonal()
	for i in count + 1:
		var t := float(i) / count
		line.append(ends[0].lerp(ends[1], t).lerp(ends[1].lerp(ends[2], t), t) + across * sin(t * count * 0.55 + ends[0].x) * 0.35 * sin(t * PI))
	return line


func _track_out(province: String, middle: Vector2, to: Vector2, tracks: Array, changed: Dictionary) -> void:
	var line := _bend(PackedVector2Array([middle + Vector2(0, 0.6), (middle + to) / 2.0 + (to - middle).orthogonal() * 0.12, to + Vector2(0, 0.4)]))
	tracks.append(line)
	_add_line(province, line, "track", changed)


func _add_line(province: String, line: PackedVector2Array, kind: String, changed: Dictionary) -> void:
	if line.size() < 2:
		return
	var spot := Vector2i((line[0] / CHUNK).floor())
	if not _chunks.has(spot):
		_add_chunk(spot)
	changed[spot] = true
	_chunks[spot].lines[province] = _chunks[spot].lines.get(province, []) + [[line, kind]]


func _place_harbour(province: Province, place: Dictionary, home: String, age: int, put: Callable) -> void:
	var level := province.harbour
	if level == 0 or place.wharf.is_empty():
		for spot: Array in (place.canoes if province.population() > 0.0 else []):
			put.call("canoe" if home != "" else "boat", spot[0], spot[1])
		return
	var picture: String = place.wharf[0]
	if level == 1 or home != "":
		picture = picture.replace("wharf", "pier")
	put.call(picture, place.wharf[1], place.wharf[2])
	if level >= 3 and home == "":
		put.call("lighthouse", place.wharf[1] + (3.0 if picture.ends_with("west") else -3.0), place.wharf[2] - 2.5)
	for i in mini(level + 1, place.anchors.size()):
		var kind := "boat" if i == level or home != "" else ("moored" if i == 0 and age < 4 else ("ship" if age < 3 or (age == 3 and i % 2 == 1) else "steam_%d" % age))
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
	var size := _size * (1.0 if name in PLANTS or name in FLAT or name in ["mountain", "crag", "sheep"] else float(LARGER.get(name, BUILT)))
	var spot := Vector2i(floori(x / CHUNK), floori(y / CHUNK))
	if not _chunks.has(spot):
		_add_chunk(spot)
	changed[spot] = true
	var items: Dictionary = _chunks[spot].items
	if not items.has(province):
		items[province] = []
	items[province].append([y, picture, Rect2(x - picture[4] * size, y - picture[5] * size, picture[2] * size, picture[3] * size), name in FLAT])


# --- Drawing ---

func _add_chunk(spot: Vector2i) -> void:
	var chunk := {"items": {}, "lines": {}, "paths": Node2D.new(), "under": Node2D.new(), "over": Node2D.new()}
	_chunks[spot] = chunk
	_paths.add_child(chunk.paths)
	(chunk.paths as Node2D).draw.connect(_draw_paths.bind(spot))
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


func _draw_paths(spot: Vector2i) -> void:
	## Kind -> [width, colour, width with its edge, colour of the edge]
	var looks := {"track": [0.5, Color("cdbf95", 0.8), 0.85, Color("5a4a33", 0.28)], "lane": [0.85, Color("d3c193"), 1.15, Color("5a4a33", 0.5)], "street": [0.95, Color("c6bfae"), 1.25, Color("4a443c", 0.6)]}
	var node: Node2D = _chunks[spot].paths
	for edge: bool in [true, false]:
		for list: Array in _chunks[spot].lines.values():
			for entry: Array in list:
				if entry[1] == "square":
					if edge:
						node.draw_polyline(entry[0] + PackedVector2Array([entry[0][0]]), Color("5a4a33", 0.22), 0.3, true)
					else:
						node.draw_colored_polygon(entry[0], Color("cbbf93", 0.85))
				else:
					var look: Array = looks[entry[1]]
					node.draw_polyline(entry[0], look[3] if edge else look[1], look[2] if edge else look[0], true)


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
