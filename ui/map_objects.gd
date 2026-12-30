class_name MapObjects
extends Node2D
## The towns, fields, woods, mines, harbours and ships that stand on the map, in map units.
## Where each may stand was worked out beforehand (map/places.json). This only decides which of them are there, from the
## state of each province: houses follow its people, fields its cleared land, trees its woods. It changes nothing in the game.

const DRAWN_AT := 1.0          ## Map units for one unit of the drawings. S divided by K in tools/map/places.py.
const PLOT := 51.0             ## Map area that one drawn plot stands for.
const PER_HOUSE := 220.0       ## People for one house.
const WOODED := 0.85           ## How much of a province is drawn under trees when all of it is wooded.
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
const SMALL := ["house", "gable", "row2", "row3", "blk4", "poor3", "cot", "fine"]   ## Homes. They make way for a road.
const AGE_FROM := 3            ## Techs of an age that a nation knows before its towns look that way.
const MOST_HOUSES := 80        ## In one town. More people live in taller houses.
const HOUSE := 0.62            ## Size of homes next to their drawings, which are as large as trees.
const BUILT := 0.68            ## Size of all other buildings.
const GROWN := 0.78            ## Size of trees next to their drawings: about twice as high as a small house.
const LARGER := {"station_1": 0.74, "station_2": 0.74, "sheep": 0.8, "fort": 0.9, "temple": 0.85, "lighthouse": 0.85, "wharf": 1.0, "wharf_west": 1.0, "pier": 1.0, "pier_west": 1.0, "jetty": 1.0, "jetty_west": 1.0, "ship": 0.85, "moored": 0.85, "steam_3": 0.85, "steam_4": 0.85, "boat": 0.85}
const FRONT := 2.75            ## Width of a house with the gap beside it, in map units. Wide ones hide the side wall of their left neighbour.
const ROW := 3.5               ## From one street of a town to the next.
const SLANT := 1.16            ## How far the cross streets lean to the right for each unit up. All drawings share this.
const BLOCK := 5               ## Houses between two cross streets.
const CROWDED := [2500.0, 14000.0]   ## People at which tall houses begin in the middle of a town, and at which they fill it.
const POOR := [14.0, 4.0]      ## Living standard, 1 to 99, at which the first and the last house of a town is a shack.
const FINE := [18.0, 45.0]     ## The same for fine houses.
const NAME_WIDE := 6.5         ## Half the width of a name at the closest view, in map units.
const SQUARE := 100            ## In places.json a tree gives way to a plot (1 and up), the town square (100) or a house (101 and up).

var state: GameState

var _places: Dictionary
var _pictures: Dictionary      ## Name -> list of [x, y, width, height, foot x, foot y, casts a shadow] in the atlas.
var _bodies: Dictionary        ## Name -> how far it reaches to the left, right, up and down from its foot, in units of the drawings.
var _size: float               ## Map units for one dot of the atlas.
var _objects: Texture2D = load("res://map/objects.png")
var _shadows: Texture2D = load("res://map/shadows.png")
var _ages := {}                ## Country id -> the age its towns look like.
var province_at: Callable      ## Point in map units -> province id. Set by MapView.
var _dry: Image = (load("res://map/dry.png") as Texture2D).get_image()   ## White where neither sea, lake nor stream runs.
var _tracks := {}              ## Province id -> those it has a track to.
var _settled := {}             ## Provinces with people and a state when the tracks were last worked out.
var _busy := {}                ## Vector2i -> true where a road of the province being placed leaves no room for trees and homes.
var _crossed := {}             ## Vector2i -> true where a road runs, streets aside.
var _passed := {}              ## Road -> the provinces between its ends that it touches.
var _all_ways := []            ## Every road and track, as [from, to, level].
var _through := {}             ## What _find_passing last found for them.
var _taken := {}               ## Number of a piece of a way -> true if a road or track in use runs over it.
var _runs := {}                ## Road -> the stretches of it that no better road covers, as [from, to] in map units.
var _shared := {}              ## Province id -> which stretches its own roads draw and which ones its paths can use.
var _known := {}               ## Province id -> what it looked like when its things were last placed.
var _chunks := {}              ## Vector2i -> {items: {province id -> list}, under, over}
var _town_ends := {}           ## Province id -> where its town begins and ends, see town_ends.
var _fields := Node2D.new()    ## Below everything else.
var _edges := Node2D.new()     ## Verges and ink lines of roads.
var _paths := Node2D.new()     ## The surfaces of roads, streets and railways.
var _under := Node2D.new()     ## Shadows, below everything that stands.
var _over := Node2D.new()


func _init() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_paths.texture_repeat = TEXTURE_REPEAT_ENABLED
	var soft := RoadBrush.material()
	_edges.material = soft
	_paths.material = soft
	add_child(_fields)
	add_child(_edges)
	add_child(_paths)
	add_child(_under)
	add_child(_over)
	_places = JSON.parse_string(FileAccess.get_file_as_string("res://map/places.json"))
	var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map/objects.json"))
	_pictures = atlas.pictures
	_bodies = atlas.bodies
	_size = DRAWN_AT / float(atlas.dots)


func update() -> void:
	## Places things again in the provinces that have changed enough to look different.
	_ages.clear()
	var roads := {}
	for road: Dictionary in state.roads.values():
		for end: Array in [[road.from, road.to], [road.to, road.from]]:
			roads[end[0]] = roads.get(end[0], []) + [[end[1], int(road.level)]]
	_find_tracks(roads)
	var through := _find_passing()
	var changed := {}
	for province: Province in state.provinces.values():
		if not _places.has(province.id):
			continue
		var home := _home_of(province)
		var town := _town_of(province)
		var look := [home, town, province.known_for.has("gold"), _houses(province), _plots(province), roundi(province.land.trees * 20.0), province.harbour, province.granary, province.defences, province.owner != "", province.has_seat, roads.get(province.id, []), _tracks.get(province.id, []), through.get(province.id, []), _shared.get(province.id, []), _is_capital(province), _wharves_near(province)]
		if _known.get(province.id) != look:
			_known[province.id] = look
			_place(province, home, town, roads.get(province.id, []), through.get(province.id, []), changed)
	for spot: Vector2i in changed:
		_chunks[spot].edges.queue_redraw()
		_chunks[spot].paths.queue_redraw()
		_chunks[spot].fields.queue_redraw()
		_chunks[spot].under.queue_redraw()
		_chunks[spot].over.queue_redraw()


func town_ends(province: String) -> Array:
	## The upper and the lower end of a town in the middle, on the map. Empty where nobody has built anything.
	return _town_ends.get(province, [])


func is_dry(at: Vector2) -> bool:
	return _is_dry(at)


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

func _place(province: Province, home: String, town: Dictionary, roads: Array, passing: Array, changed: Dictionary) -> void:
	for spot: Vector2i in _chunks:
		_chunks[spot].lines.erase(province.id)
		if _chunks[spot].items.erase(province.id):
			changed[spot] = true
	var place: Dictionary = _places[province.id]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(province.id)
	var put := func(name: String, x: float, y: float) -> void: _put(province.id, name, x, y, dice, changed)
	var middle := Vector2(place.town[0], place.town[1])
	_busy.clear()
	_crossed.clear()
	var rails: Array = []
	for road: Array in roads:
		if road[1] >= 4:
			rails.append(_half(MapWays.between(province, state.provinces[road[0]], road[1])))
	var station := Vector2.INF if rails.is_empty() else MapWays.station(province.id)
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
	var in_rows: bool = home == "" or HOMES[home].has("adobe")
	if not in_rows:   ## Scattered homes make room for the ways that lead into the middle.
		for road: Array in roads:
			_keep_free(_half(MapWays.between(province, state.provinces[road[0]], road[1])), 1.0, 1.4)
		for to: String in _tracks.get(province.id, []):
			_keep_free(_half(MapWays.between(province, state.provinces[to])), 0.8, 1.2)
		for to: String in _paths_out(province, place, home, station):
			_keep_free(MapWays.joined(MapWays.numbers_out(province.id, to)), 0.8, 1.2)
	for line: PackedVector2Array in rails:
		_keep_free(line, 1.8, 1.9)
	var others := passing.map(func(road: Array) -> PackedVector2Array: return MapWays.between(state.provinces[road[0]], state.provinces[road[1]], road[2]))
	for road: Array in roads:   ## The other halves of its own roads may still run over its land.
		others.append(_half(MapWays.between(state.provinces[road[0]], province, road[1])))
	for to: String in _tracks.get(province.id, []):
		others.append(_half(MapWays.between(state.provinces[to], province)))
	for line: PackedVector2Array in others:
		_keep_free(line, 1.5, 1.8)
	for wharf: Rect2 in _wharves_near(province):
		for x in range(floori(wharf.position.x), ceili(wharf.end.x)):
			for y in range(floori(wharf.position.y), ceili(wharf.end.y)):
				_busy[Vector2i(x, y)] = true
	for road: Array in passing:
		if road[2] >= 4:
			rails.append(MapWays.between(state.provinces[road[0]], state.provinces[road[1]], road[2]))
	if station != Vector2.INF:
		_keep_free(PackedVector2Array([station + Vector2(-4.5, -1.5), station + Vector2(4.5, -1.5), station + Vector2(4.5, 0), station + Vector2(-4.5, 0)]), 1.8, 1.9)
	var fronts := _fronts(province, place, houses + big.size() * 5, square, home, rails)
	var used: Array[Vector2] = []   ## The foot of everything that was built.
	var built := []
	var filled := []   ## Where large buildings stand.
	for name in big:
		var at := _site_for(name, fronts, place, middle, filled)
		if at != Vector2.INF:
			used.append(at)
			built.append([name, at])
	var large := built.size()
	for i in mini(houses, fronts.size()):
		var luck := float(hash("%s%d" % [province.id, i]) % 1000) / 1000.0
		used.append(fronts[i][0])
		built.append([(styles[0] if i % 3 != 2 else styles[-1]) if home != "" else _dwelling(town, float(i) / houses, luck), fronts[i][0]])
	_busy.clear()
	for line: PackedVector2Array in others:
		_keep_free(line, 1.3, 1.7)
		_mark(line)
	_lay_ways(province, place, home, town, roads, used, large, square and home == "", station, in_rows, changed)
	built.sort_custom(func(a: Array, b: Array) -> bool: return a[1].x < b[1].x)   ## In a row each house hides the side of the one to its left.
	for entry: Array in built:
		var at: Vector2 = entry[1]
		if entry[0] in SMALL and _in_the_way(at):   ## A home moves aside for a road.
			var free := [Vector2(-1.5, -0.6), Vector2(1.5, -0.6), Vector2(-2.4, 0), Vector2(2.4, 0), Vector2(0, -1.8), Vector2(-3.4, -0.8), Vector2(3.4, -0.8)].filter(func(step: Vector2) -> bool: return not _in_the_way(at + step) and _is_dry(at + step) and not used.any(func(other: Vector2) -> bool: return other != at and absf(other.x - at.x - step.x) < 1.9 and absf(other.y - at.y - step.y) < 1.7))
			if free.is_empty() and built.size() > 3:
				continue
			at += free[0] if not free.is_empty() else Vector2.ZERO
			used.append(at)
		var level := at.y
		if in_rows and entry[0] != "market_1":
			level = at.y - _sway(province, at.x)
		_put(province.id, entry[0], at.x, at.y, dice, changed, level)
	var top := middle.y   ## The town as far as its name is wide, so that the name can stand clear of it.
	var foot := middle.y
	for entry: Array in built + ([["church" if home == "" else "temple", middle]] if square else []):
		if absf(entry[1].x - middle.x) < NAME_WIDE:
			var body := _body(entry[0])
			top = minf(top, entry[1].y + body.position.y)
			foot = maxf(foot, entry[1].y + body.end.y)
	_town_ends[province.id] = [Vector2(middle.x, top), Vector2(middle.x, foot)]
	if station != Vector2.INF:
		put.call("station_%d" % (1 if town.age < 4 else 2), station.x, station.y - 1.3)
		used.append(station + Vector2(-2, -1))
		used.append(station + Vector2(2, -1))
	if square:
		used.append(middle)
		used.append(middle + Vector2(-1.5, 2.2))   ## No tree stands on the square.
		used.append(middle + Vector2(2.2, 2.2))

	var plots := mini(_plots(province), place.plots.size())
	var crops: Array = ["maize"] if home != "" else ["grain", "stooks", "plough"]
	var special: Array = []
	for thing in province.known_for:
		if (home == "" or thing != "grain") and (thing != "dyes" or province.slots.has("indigo_field")):
			special.append_array(CROPS.get(thing, []))
	var laid: Array[Vector2] = []
	for spot: Array in place.plots:   ## Towns grow over the nearest fields, and the next ones take their place.
		if laid.size() < plots and not used.any(func(at: Vector2) -> bool: return at.y - spot[1] < 2.6 and spot[1] - at.y < 4.8 and absf(at.x - spot[0] - (spot[1] - at.y) * SLANT) < 5.2):
			if not _road_over(Vector2(spot[0], spot[1])):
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
		if plant >= 0 and not _busy.has(Vector2i(tree.floor())):
			put.call(PLANTS[plant], trees[i], trees[i + 1])
	_place_harbour(province, place, home, town.age, put)


func _is_dry(at: Vector2) -> bool:
	return _dry.get_pixelv(Vector2i(at.clamp(Vector2.ZERO, Vector2(_dry.get_size()) - Vector2.ONE))).r > 0.5


func _fronts(province: Province, place: Dictionary, wanted: int, square: bool, home: String, rails: Array) -> Array:
	## Where houses can stand, nearest to the middle of town first: [foot, row]. Settlers build in rows along streets,
	## clay towns too. Everyone else scatters homes on the lots of places.json, drawn a little closer together.
	var middle := Vector2(place.town[0], place.town[1])
	var heart := middle + Vector2(0.4, 1.4)
	var beyond := func(at: Vector2) -> bool:   ## Nobody builds on the other side of a railway.
		for line: PackedVector2Array in rails:
			for i in line.size() - 1:
				if absf(line[i].x - middle.x) < 40.0 and absf(line[i].y - middle.y) < 30.0 and Geometry2D.segment_intersects_segment(at, heart, line[i], line[i + 1]) != null:
					return true
		return false
	if home != "" and not HOMES[home].has("adobe"):
		var spots := []
		for lot: Array in place.lots:
			var at := middle.lerp(Vector2(lot[0], lot[1]), 0.85)
			if _is_dry(at) and not _busy.has(Vector2i(at.floor())) and not beyond.call(at):
				spots.append([at, 0])
		return spots
	var found := []
	var reach := 8.0 + sqrt(wanted) * 2.9
	var rows := ceili(reach / 1.5 / ROW)
	var turn := _turn(province)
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
		if province_at.call(at + Vector2(-1.2, 0.5)) != province.id or province_at.call(at + Vector2(1.6, -0.8)) != province.id or _busy.has(Vector2i(at.floor())):
			continue
		if place.sites.any(func(site: Array) -> bool: return absf(site[1] - at.x) < 6.0 and absf(site[2] - at.y) < 4.0) or place.peaks.any(func(peak: Array) -> bool: return absf(peak[0] - at.x) < 7.0 and at.y - peak[1] < 1.5 and peak[1] - at.y < 6.0):
			continue
		if beyond.call(at):
			continue
		fronts.append([at, entry[2]])
	return fronts


static func _turn(province: Province) -> float:
	## No two towns have their streets in quite the same places.
	return float(province.number % 7) * 0.4


static func _sway(province: Province, x: float) -> float:
	## Streets are never quite straight.
	return sin(x * 0.21 + province.number) * 0.45


func _site_for(picture: String, fronts: Array, place: Dictionary, middle: Vector2, filled: Array) -> Vector2:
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
	var narrow := Vector2.INF
	var next := INF
	var body := _body(picture)
	for entry: Array in fronts:
		var at: Vector2 = entry[0]
		if filled.any(func(other: Rect2) -> bool: return other.intersects(Rect2(at + body.position, body.size))):
			continue
		var far := at.distance_to(goal) * (-1.0 if edge else 1.0)
		if far < least:
			var beside := 0   ## Free fronts next to it.
			for other: Array in fronts:
				if other[1] == entry[1] and absf(other[0].x - at.x) < FRONT * 1.2:
					beside += 1
			if beside >= 3 or (beside == 2 and fronts.size() < 12):
				least = far
				best = at
			elif far < next:
				next = far
				narrow = at
	if best == Vector2.INF:   ## No building of the state goes missing for want of a wide lot.
		best = narrow
	if best == Vector2.INF:
		return best
	body.position += best
	filled.append(body)
	var home := _body("house")
	for i in range(fronts.size() - 1, -1, -1):   ## No house stands in it, or for the most part behind it.
		var beside := Rect2(fronts[i][0] + home.position, home.size)
		if absf(fronts[i][0].y - best.y) < ROW * 0.6 and beside.end.x > body.position.x + 0.3 and beside.position.x < body.end.x - 0.3:
			fronts.remove_at(i)
		elif fronts[i][0].y < best.y and body.intersection(beside).get_area() > beside.get_area() * 0.4:
			fronts.remove_at(i)
	return best


func _size_of(name: String) -> float:
	## Map units for one unit of the drawing.
	if name in PLANTS:
		return GROWN
	if name in FLAT or name in ["mountain", "crag"]:
		return 1.0
	return LARGER.get(name, HOUSE if name in SMALL or name in ["longhouse", "wigwam", "hut", "adobe"] else BUILT)


func _body(name: String) -> Rect2:
	## The room that a picture takes on the map, seen from its foot.
	var body: Array = _bodies[name]
	var size := _size_of(name)
	return Rect2(-body[0] * size, -body[2] * size, (body[0] + body[1]) * size, (body[2] + body[3]) * size)


# --- Roads, streets and tracks ---

func _lay_ways(province: Province, place: Dictionary, home: String, town: Dictionary, roads: Array, used: Array[Vector2], large: int, square: bool, station: Vector2, in_rows: bool, changed: Dictionary) -> void:
	## Everything one can walk on in a province: the state's roads and railways up to half way to the next town, streets, and
	## tracks to neighbours, the harbour, mills and mines, which are only for the eye.
	var middle := Vector2(place.town[0], place.town[1])
	var paved: bool = town.age >= 3
	var streets: TownStreets = null
	if in_rows and used.size() > 2:
		streets = TownStreets.new()
		streets.middle = middle
		streets.turn = _turn(province)
		streets.sway = func(x: float) -> float: return _sway(province, x)
		streets.is_dry = _is_dry
		streets.square = square
		streets.lay(used, large)
	var add := func(line: PackedVector2Array, kind: String, fade := [0.0, 0.0]) -> void: _add_line(province.id, line, kind, fade, changed)
	var drawn := []   ## The ways that were led into town.
	var lead := func(line: PackedVector2Array, runs: Array, kind: String, to_hub: bool, ends: float, half: float) -> void:
		## Draws what this province has to draw of a way: up to half of it, and only where no other covers it. The one that
		## starts in town follows the streets there, and those that branch off join it.
		var first := true
		for run: Array in runs:
			var from: float = run[0]
			var to := minf(run[1], half)
			var fade := [0.0, ends if run == runs[-1] else 0.0]
			if streets == null:
				if from < half:
					add.call(MapWays.part(line, from, to), kind, [1.0 if from < 0.1 else 0.0, fade[1]])
			elif first and from < 0.1:
				var way := streets.until_met(streets.bring_in(MapWays.part(line, 0.0, to), to_hub), drawn)
				drawn.append(way)
				add.call(way, kind, [fade[1], 0.0])
			elif first and run[2] and MapWays.length(line) - from > 1.0 and MapWays.part(line, from, from + 0.5)[0].distance_to(middle) < 30.0:
				var rest := MapWays.part(line, from, maxf(to, minf(from + 8.0, run[1])))
				if from >= half and drawn.any(func(other: PackedVector2Array) -> bool: return MapWays.distance(other, rest[0]) < 0.4):
					break
				var way := streets.branch(rest, drawn)
				if way.is_empty():
					way = streets.bring_in(MapWays.part(line, 0.0, maxf(to, from + 0.2)), to_hub)
				else:
					way.reverse()
				way = streets.until_met(way, drawn)
				drawn.append(way)
				add.call(way, kind, [fade[1], 0.0])
			elif from < half:
				add.call(MapWays.part(line, from, to), kind, fade)
			first = false
	var sides := {}
	roads = roads.duplicate()
	roads.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] if a[1] != b[1] else _key(province.id, a[0], 1) < _key(province.id, b[0], 1))   ## As in _share_out.
	for road: Array in roads:
		if road[1] >= 4:
			for run: Array in _own_runs(province.id, road[0], road[1]):
				if run[0] == 0.0:
					sides[signf(MapWays.part(MapWays.between(province, state.provinces[road[0]], road[1]), 0.0, 3.0)[-1].x - station.x)] = true
	for road: Array in roads:
		var line := MapWays.between(province, state.provinces[road[0]], road[1])
		var runs := _own_runs(province.id, road[0], road[1])
		if road[1] < 4 or station == Vector2.INF:
			lead.call(line, runs, "road%d" % road[1], true, 0.0, MapWays.length(line) / 2.0 + 0.15)
			continue
		for run: Array in runs:
			if run[0] > MapWays.length(line) / 2.0:
				continue
			var rail := MapWays.part(line, run[0], minf(run[1], MapWays.length(line) / 2.0 + 0.15))
			if run[0] == 0.0 and sides.size() == 1:   ## Railways that end here end behind the platform.
				rail.insert(0, station - Vector2(sides.keys()[0] * 3.6, 0))
			add.call(rail, "road%d" % road[1])
	for to: String in _tracks.get(province.id, []):
		var line := MapWays.between(province, state.provinces[to])
		lead.call(line, _own_runs(province.id, to, 1), "path", false, 0.0, MapWays.length(line) / 2.0 + 0.15)
	if used.is_empty():
		return
	if streets != null:   ## Roads between other towns may branch off where a road of this one was led another way.
		for road: Array in _through.get(province.id, []):
			var line := PackedVector2Array()
			for run: Array in _runs.get(_key(road[0], road[1], road[2]), [0, []])[1]:
				for at: float in [run[0], run[1]]:
					if road[2] >= 4 or at < 0.1:
						continue
					if line.is_empty():
						line = MapWays.between(state.provinces[minstr(road[0], road[1])], state.provinces[maxstr(road[0], road[1])], road[2])
					var end := MapWays.part(line, at - 0.1, at + 0.1)
					if end.is_empty() or end[0].distance_to(middle) > 25.0:
						continue
					var next := Vector2.INF
					for way: PackedVector2Array in drawn:
						for i in way.size() - 1:
							var spot := Geometry2D.get_closest_point_to_segment(end[0], way[i], way[i + 1])
							if spot.distance_to(end[0]) < minf(7.0, next.distance_to(end[0])):
								next = spot
					if next != Vector2.INF and next.distance_to(end[0]) > 0.4:
						var back := MapWays.part(line, at, at + 1.5) if at == run[0] else MapWays.part(line, at - 1.5, at)
						if at == run[0]:
							back.reverse()
						back.append(next)
						add.call(MapWays.smooth(back, 3), "road%d" % road[2] if road[2] > 1 or state.roads.has("%s+%s" % [road[0], road[1]]) or state.roads.has("%s+%s" % [road[1], road[0]]) else "path")
	var taken := {}
	for to: String in _paths_out(province, place, home, station):
		var numbers := MapWays.numbers_out(province.id, to)
		var kind := "path" if home != "" or not to in ["station", "wharf"] else "street" if paved else "lane"
		lead.call(MapWays.joined(numbers), _free_runs(numbers, taken, province.id, province.id, _taken), kind, to in ["station", "wharf"], 0.0 if to in ["station", "wharf"] else 1.0, INF)
	if streets != null:
		for street: Array in streets.streets():
			add.call(street[0], "street" if paved and home == "" else "lane", [street[1], street[2]])
		if square:   ## The open ground before the church.
			var green := PackedVector2Array()
			for i in 13:
				green.append(middle + Vector2(-2.6 + i * 0.47, 2.5 + _sway(province, middle.x)))
			if Array(green).all(func(at: Vector2) -> bool: return _is_dry(at) and _is_dry(at + Vector2(0.9, -1.0)) and _is_dry(at + Vector2(-0.9, 1.0))):
				add.call(green, "plaza" if paved else "green", [0.0, 0.0] if paved else [0.7, 0.7])


static func _half(line: PackedVector2Array) -> PackedVector2Array:
	## Each province draws a road up to the middle between two towns, with a little to spare.
	return MapWays.part(line, 0.0, MapWays.length(line) / 2.0 + 0.15)


func _paths_out(province: Province, place: Dictionary, home: String, station: Vector2) -> Array[String]:
	## What a town has a path to besides its neighbours, by the names of MapWays.numbers_out.
	var found: Array[String] = []
	if station != Vector2.INF:
		found.append("station")
	if province.harbour > 0 and not place.wharf.is_empty():
		found.append("wharf")
	for i in place.sites.size():
		var kind: String = place.sites[i][0]
		if kind in ["wool", "canal"] or (kind == "mill" and (home != "" or mini(_plots(province), place.plots.size()) < 5)) or (kind == "fort" and province.defences == 0 and not province.has_seat):
			continue
		found.append(str(i))
	return found.filter(func(to: String) -> bool: return not MapWays.numbers_out(province.id, to).is_empty())


static func _free_runs(numbers: Array, taken: Dictionary, one: String, two: String, before_it := {}) -> Array:
	## The stretches of a way whose pieces are not in taken or before_it yet, as [from, to, whether what covers the way before it leads to
	## the first town, the same for what comes after it and the second town], from and to in map units. Takes them.
	var runs := []
	var done := 0.0
	var before := []
	for number: int in numbers:
		var next := done + MapWays.length(MapWays.piece(number))
		var by: Array = taken.get(absi(number), before_it.get(absi(number), []))
		if by.is_empty():
			by = [one, two]
			taken[absi(number)] = by
			if not runs.is_empty() and runs[-1][1] == done:
				runs[-1][1] = next
			else:
				runs.append([done, next, one in before, false])
		elif not runs.is_empty() and runs[-1][1] == done:
			runs[-1][3] = two in by
		before = by
		done = next
	return runs.filter(func(run: Array) -> bool: return run[1] - run[0] > 0.5)


static func _key(from: String, to: String, level: int) -> String:
	return "%s>%s%s" % [minstr(from, to), maxstr(from, to), "~" if level >= 4 else ""]


func _own_runs(from: String, to: String, level: int) -> Array:
	## _free_runs of the road from one province to another, as _share_out found them.
	var key := _key(from, to, level)
	if not _runs.has(key):
		return [[0.0, INF, false, false]]
	if from < to:
		return _runs[key][1]
	var whole: float = _runs[key][0]
	var found: Array = _runs[key][1].map(func(run: Array) -> Array: return [whole - run[1] if whole - run[1] > 0.1 else 0.0, whole - run[0], run[3], run[2]])
	found.reverse()
	return found


func _share_out() -> void:
	## Roads that share a stretch of land are drawn there once, as the best of them.
	var order := _all_ways.duplicate()
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2] if a[2] != b[2] else _key(a[0], a[1], 1) < _key(b[0], b[1], 1))
	_taken = {}
	_runs = {}
	_shared = {}
	for road: Array in order:
		var from := minstr(road[0], road[1])
		var to := maxstr(road[0], road[1])
		var numbers := MapWays.numbers(from, to, road[2])
		if numbers.is_empty():
			continue
		var whole := 0.0
		for number: int in numbers:
			whole += MapWays.length(MapWays.piece(number))
		var runs := _free_runs(numbers, _taken, from, to)
		_runs[_key(from, to, road[2])] = [whole, runs]
		for end: String in [from, to]:
			_shared[end] = _shared.get(end, []) + [runs]
	for id: String in _places:
		var free := []
		for to: String in ["station", "wharf"] + range(_places[id].sites.size()).map(func(i: int) -> String: return str(i)):
			for number: int in MapWays.numbers_out(id, to):
				free.append(_taken.get(absi(number)))
		_shared[id] = _shared.get(id, []) + [free]


static func minstr(one: String, two: String) -> String:
	return one if one < two else two


static func maxstr(one: String, two: String) -> String:
	return two if one < two else one


func _find_tracks(roads: Dictionary) -> void:
	## Settled neighbours have a track between them, unless a third one lies on the way or the state built a road.
	var settled := {}
	for province: Province in state.provinces.values():
		if province.owner != "" and _places.has(province.id) and province.population() >= 150.0:
			settled[province.id] = roads.get(province.id, []).map(func(road: Array) -> String: return road[0])
	if settled == _settled:
		return
	_settled = settled
	_tracks = {}
	for id: String in settled:
		var here := Vector2(_places[id].town[0], _places[id].town[1])
		for other: String in state.provinces[id].neighbours:
			if other < id or not settled.has(other) or settled[id].has(other) or not MapWays.known(id, other):
				continue
			var there := Vector2(_places[other].town[0], _places[other].town[1])
			var far := here.distance_to(there)
			var between := false
			for third: String in state.provinces[id].neighbours:
				if third != other and settled.has(third) and state.provinces[other].neighbours.has(third):
					var spot := Vector2(_places[third].town[0], _places[third].town[1])
					between = between or maxf(spot.distance_to(here), spot.distance_to(there)) < far
			if not between:
				_tracks[id] = _tracks.get(id, []) + [other]
				_tracks[other] = _tracks.get(other, []) + [id]


func _find_passing() -> Dictionary:
	## Province id -> [from, to, level] of the roads and tracks that run through it, or close by, on the way between two others.
	var all := []
	for road: Dictionary in state.roads.values():
		all.append([road.from, road.to, int(road.level)])
	for id: String in _tracks:
		for to: String in _tracks[id]:
			if id < to:
				all.append([id, to, 1])
	if all == _all_ways:
		return _through
	_all_ways = all
	_share_out()
	var through := {}
	for road: Array in all:
		var key := "%s>%s%s" % [road[0], road[1], "~" if road[2] >= 4 else ""]
		if not _passed.has(key):
			var met := {}
			var line := MapWays.between(state.provinces[road[0]], state.provinces[road[1]], road[2])
			for i in range(0, line.size(), 4):
				for step: Vector2 in [Vector2.ZERO, Vector2(-5, 2), Vector2(4, 2), Vector2(0, 5)]:
					met[province_at.call(line[i] + step)] = true
			met.erase(road[0])
			met.erase(road[1])
			met.erase("")
			_passed[key] = met.keys()
		for id: String in _passed[key]:
			through[id] = through.get(id, []) + [road]
	_through = through
	return through


func _add_line(province: String, line: PackedVector2Array, kind: String, fade: Array, changed: Dictionary) -> void:
	if line.size() < 2:
		return
	var entry := {"points": line, "kind": kind, "fade": fade, "bridges": _bridges(line)}
	var spot := Vector2i((line[0] / CHUNK).floor())
	if not _chunks.has(spot):
		_add_chunk(spot)
	changed[spot] = true
	_chunks[spot].lines[province] = _chunks[spot].lines.get(province, []) + [entry]
	var half: float = RoadBrush.half(kind)
	_keep_free(line, half + 0.5, 1.1 + half * 0.6)
	if not kind in ["lane", "street", "green", "plaza"]:
		_mark(line)


func _mark(line: PackedVector2Array) -> void:
	for i in line.size() - 1:
		var steps := maxi(1, ceili(line[i].distance_to(line[i + 1]) / 0.8))
		for k in steps:
			var at := line[i].lerp(line[i + 1], float(k) / steps)
			for step: Vector2 in [Vector2(-0.6, -0.3), Vector2(0.6, -0.3), Vector2(-0.6, 0.3), Vector2(0.6, 0.3)]:
				_crossed[Vector2i((at + step).floor())] = true


func _road_over(plot: Vector2) -> bool:
	## Whether a road runs through the middle of the field that lies here. One may cross its corners.
	for back: float in [0.3, 0.7]:
		for i in 5:
			if _crossed.has(Vector2i((plot + Vector2(-2.8 + i * 1.4 + 5.0 * back, -4.3 * back)).floor())):
				return true
	return false


func _bridges(line: PackedVector2Array) -> Array:
	## The stretches of a line that lie over water, with a little of both banks.
	var found := []
	var whole := MapWays.length(line)
	var from := -1.0
	var last := -1.0
	var done := 0.0
	for i in line.size() - 1:
		var step := line[i].distance_to(line[i + 1])
		var steps := maxi(1, ceili(step / 0.5))
		for k in steps:
			var here := done + step * k / steps
			if _is_dry(line[i].lerp(line[i + 1], float(k) / steps)):
				continue
			if from >= 0.0 and here - last > 1.5:
				found.append(MapWays.part(line, maxf(0.0, from - 0.8), minf(whole, last + 1.3)))
				from = -1.0
			if from < 0.0:
				from = here
			last = here
		done += step
	if from >= 0.0:
		found.append(MapWays.part(line, maxf(0.0, from - 0.8), minf(whole, last + 1.3)))
	return found


func _keep_free(line: PackedVector2Array, aside: float, below: float) -> void:
	## No tree and no house has its foot on a road, or so close below one that it would hide it.
	for i in line.size() - 1:
		var steps := maxi(1, ceili(line[i].distance_to(line[i + 1])))
		for k in steps:
			var at := line[i].lerp(line[i + 1], float(k) / steps)
			for x in range(floori(at.x - aside), floori(at.x + aside) + 1):
				for y in range(floori(at.y - 0.7), floori(at.y + below) + 1):
					_busy[Vector2i(x, y)] = true


func _in_the_way(at: Vector2) -> bool:
	## Whether a road runs through a house that stands here.
	for step: Vector2 in [Vector2(-0.6, -0.4), Vector2(0.7, -0.4), Vector2(1.0, -1.2)]:
		if _crossed.has(Vector2i((at + step).floor())):
			return true
	return false


func _wharves_near(province: Province) -> Array[Rect2]:
	## The room that the wharves here and in the neighbouring provinces take.
	var found: Array[Rect2] = []
	for id: String in [province.id] + province.neighbours:
		var picture := _wharf_of(state.provinces[id])
		if picture != "":
			var body := _body(picture)
			body.position += Vector2(_places[id].wharf[1], _places[id].wharf[2])
			found.append(body.grow(0.8))
	return found


func _wharf_of(province: Province) -> String:
	if province.harbour == 0 or not _places.has(province.id) or _places[province.id].wharf.is_empty():
		return ""
	var picture: String = _places[province.id].wharf[0]
	return picture.replace("wharf", "pier") if province.harbour == 1 or _home_of(province) != "" else picture


func _place_harbour(province: Province, place: Dictionary, home: String, age: int, put: Callable) -> void:
	var level := province.harbour
	var picture := _wharf_of(province)
	var full := _wharves_near(province)   ## No vessel lies across a wharf or another vessel.
	var moor := func(kind: String, spot: Array) -> void:
		var at := _berth(kind, Vector2(spot[0], spot[1]), full)
		if at != Vector2.INF:
			full.append(_hull(kind, at))
			put.call(kind, at.x, at.y)
	if picture == "":
		for spot: Array in (place.canoes if province.population() > 0.0 else []):
			moor.call("canoe" if home != "" else "boat", spot)
		return
	put.call(picture, place.wharf[1], place.wharf[2])
	if level >= 3 and home == "":
		put.call("lighthouse", place.wharf[1] + (3.0 if picture.ends_with("west") else -3.0), place.wharf[2] - 2.5)
	for i in mini(level + 1, place.anchors.size()):
		moor.call("boat" if i == level or home != "" else ("moored" if i == 0 and age < 4 else ("ship" if age < 3 or (age == 3 and i % 2 == 1) else "steam_%d" % age)), place.anchors[i])


func _hull(kind: String, at: Vector2) -> Rect2:
	## What a vessel covers, its masts aside.
	var body := _body(kind)
	var high := minf(-body.position.y, 3.0)
	return Rect2(at.x + body.position.x, at.y - high, body.size.x, high + body.end.y)


func _berth(kind: String, wish: Vector2, full: Array[Rect2]) -> Vector2:
	## The nearest open water to where a vessel should lie, or Vector2.INF.
	for ring in 8:
		for i in (1 if ring == 0 else 12):
			var at := wish + Vector2.from_angle(TAU * i / 12.0) * Vector2(2.2, 1.6) * ring
			var hull := _hull(kind, at)
			if full.any(func(other: Rect2) -> bool: return other.intersects(hull)):
				continue
			var dry := false
			if ring > 0:   ## The first place was checked when it was worked out.
				for x in range(floori(hull.position.x), ceili(hull.end.x) + 1):
					dry = dry or _is_dry(Vector2(x, at.y - 0.8)) or _is_dry(Vector2(x, hull.end.y + 0.5))
			if not dry:
				return at
	return Vector2.INF


func _put(province: String, name: String, x: float, y: float, dice: RandomNumberGenerator, changed: Dictionary, level := INF) -> void:
	## level: what counts instead of y for what stands before or behind it.
	var choices: Array = _pictures[name]
	var picture: Array = choices[dice.randi() % choices.size()]
	var size := _size * _size_of(name)
	var spot := Vector2i(floori(x / CHUNK), floori(y / CHUNK))
	if not _chunks.has(spot):
		_add_chunk(spot)
	changed[spot] = true
	var items: Dictionary = _chunks[spot].items
	if not items.has(province):
		items[province] = []
	items[province].append([y if level == INF else level, picture, Rect2(x - picture[4] * size, y - picture[5] * size, picture[2] * size, picture[3] * size), name in FLAT])


# --- Drawing ---

func _add_chunk(spot: Vector2i) -> void:
	var chunk := {"items": {}, "lines": {}, "fields": Node2D.new(), "edges": Node2D.new(), "paths": Node2D.new(), "under": Node2D.new(), "over": Node2D.new()}
	_chunks[spot] = chunk
	_edges.add_child(chunk.edges)
	_paths.add_child(chunk.paths)
	chunk.edges.use_parent_material = true
	chunk.paths.use_parent_material = true
	(chunk.edges as Node2D).draw.connect(_draw_paths.bind(spot, false))
	(chunk.paths as Node2D).draw.connect(_draw_paths.bind(spot, true))
	for layer: String in ["fields", "under", "over"]:
		var node: Node2D = chunk[layer]
		var parent: Node2D = {"fields": _fields, "under": _under, "over": _over}[layer]
		parent.add_child(node)
		node.set_meta("row", spot.y)
		node.draw.connect(_draw_chunk.bind(spot, layer))
		# Nearer rows are drawn later, over the ones behind them.
		var nodes := parent.get_children()
		nodes.sort_custom(func(a: Node, b: Node) -> bool: return a.get_meta("row") < b.get_meta("row"))
		for i in nodes.size():
			parent.move_child(nodes[i], i)


func _draw_paths(spot: Vector2i, surfaces: bool) -> void:
	var all := []
	for list: Array in _chunks[spot].lines.values():
		all.append_array(list)
	if surfaces:
		RoadBrush.draw_surfaces(_chunks[spot].paths, all)
	else:
		RoadBrush.draw_edges(_chunks[spot].edges, all)


func _draw_chunk(spot: Vector2i, layer: String) -> void:
	var chunk: Dictionary = _chunks[spot]
	var all := []
	for list: Array in chunk.items.values():
		for item: Array in list:
			if item[3] if layer == "fields" else not item[3] and (layer == "over" or item[1][6] == 1):
				all.append(item)
	var order := PackedInt64Array()   ## From far to near. Whole numbers sort much faster than lists.
	for i in all.size():
		order.append(int((all[i][0] + 100.0) * 16.0) << 24 | i)
	order.sort()
	var node: Node2D = chunk[layer]
	var sheet := _shadows if layer == "under" else _objects
	for key in order:
		var item: Array = all[key & 0xFFFFFF]
		node.draw_texture_rect_region(sheet, item[2], Rect2(item[1][0], item[1][1], item[1][2], item[1][3]))
