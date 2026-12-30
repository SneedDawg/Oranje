class_name MapTroops
extends Control
## The little soldiers and ships on the map. Units of one nation that are in the same place and do the same thing are drawn
## as one army, with more men the stronger it is. They walk along the roads and sail around the land from day to day.
## This only shows the units. It changes nothing in the game. The pictures are map/troops.png, made by troops.js.

const REBEL := Color("c8281e")
const MEN_PER_FIGURE := 150.0
const MOST_FIGURES := 12
const FEW_FIGURES := 3         ## At most, when looking from far away.
const FAR := 0.85              ## Zoom below which a fleet is drawn as one ship.
const FRAME := 1.0 / 30.0      ## Seconds between drawings.
const CELL := 10.0             ## Map units for one square of the grid that ships find their way on.
const LEAP := 80.0             ## Map units. Anything that moves further at once is simply put there.
const FIGURE_HEIGHT := 10.0    ## Of one man, in units of the drawings.
const SHIP_PICTURES := {"war_boats": "warboat", "torpedo_boat": "warboat", "ship_of_the_line": "liner", "ironclad": "liner", "steel_battleship": "liner"}   ## Kind of warship -> picture. The rest look like frigates.

var state: GameState
var map: MapView
var running := false           ## Whether days are passing.
var day_part := 0.0            ## How much of the present day has passed, 0 to 1.

var _armies: Array[Dictionary] = []   ## See _make_army.
var _shown := {}               ## Unit id -> {at, facing, step}: where its army was last drawn, in map units.
var _stale := true             ## Whether the units have changed since the armies were made up.
var _clock := 0.0
var _since := 0.0
var _roads := {}               ## "from>to" -> points
var _voyages := {}             ## Unit id -> {key, points}
var _water: AStarGrid2D
var _pictures: Dictionary
var _dots: float
var _sheet: Texture2D = load("res://map/troops.png")
var _lines := Control.new()
var _figures := Control.new()
var _labels := Control.new()
var _preview_target := ""
var _preview_ways := {}        ## "from|entered_from" -> ways_from result, cleared on refresh.


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map/troops.json"))
	_pictures = atlas.pictures
	_dots = atlas.dots
	for layer: Control in [_lines, _figures, _labels]:
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(layer)
	_figures.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var dye := ShaderMaterial.new()
	dye.shader = load("res://ui/troops.gdshader")
	_figures.material = dye
	_lines.draw.connect(_draw_lines)
	_figures.draw.connect(_draw_figures)
	_labels.draw.connect(_draw_labels)


func refresh() -> void:
	## Call when units may have changed.
	_stale = true
	_preview_ways.clear()


func set_preview(target: String) -> void:
	if target == _preview_target:
		return
	_preview_target = target
	if not map.selected_units.is_empty():
		_lines.queue_redraw()
		_labels.queue_redraw()


func preview_info(target: String) -> Dictionary:
	## Preview route, ETA, river crossing, and ZoC block info for the first movable selected land unit.
	if state == null or target == "" or not state.provinces.has(target) or map.selected_units.is_empty():
		return {}
	var lead: ArmyUnit = null
	for id in map.selected_units:
		var u: ArmyUnit = state.units.get(id)
		if u != null and u.country == state.player and not NavyMechanic.is_ship(state, u) and not ArmyMechanic.kind(state, u).get("stays", false) and not u.at_sea and not u.retreating:
			lead = u
			break
	if lead == null or lead.province() == target:
		return {}
	if not MarchingMechanic.may_enter(state, state.player, target):
		return {}
	var from := lead.province()
	var key := from + "|" + lead.entered_from
	if not _preview_ways.has(key):
		_preview_ways[key] = MarchingMechanic.ways_from(state, state.player, from, lead.entered_from)
	var ways: Dictionary = _preview_ways[key]
	var route := MarchingMechanic.route_to(ways, target)
	var zoc := FortMechanic.hostile_zoc(state, state.player)
	if route.is_empty():
		var blocker := ""
		if zoc.has(from):
			blocker = zoc[from][0]
		elif zoc.has(target):
			blocker = zoc[target][0]
		return {"from": from, "route": [], "days": 0, "blocked_by": blocker, "river": "", "landing": false}
	var days := lead.mustering
	var here := from
	var river := ""
	var landing := false
	for i in route.size():
		var step: String = route[i]
		if state.provinces[here].neighbours.has(step):
			days += MarchingMechanic.march_days(state, lead, here, step)
		else:
			days += Seas.boarding_days(state, state.player, step) + MarchingMechanic.days_between(state, here, step, state.player)
			if Seas.is_landing(state, state.player, step):
				landing = true
		if i == route.size() - 1:
			var cross := BattleMechanic.river_crossing(state, here, step)
			if not cross.is_empty():
				river = cross.name
		here = step
	return {"from": from, "route": route, "days": days, "blocked_by": "", "river": river, "landing": landing}


func redraw() -> void:
	## Call when the view has moved.
	for layer: Control in [_lines, _figures, _labels]:
		layer.queue_redraw()


func unit_at(point: Vector2, ships_only: bool) -> int:
	## The unit to choose for a click on screen, or 0. Clicking the same army again goes on to its next unit or stack.
	for i in range(_armies.size() - 1, -1, -1):
		var army := _armies[i]
		if army.has("box") and army.box.has_point(point) and (not ships_only or _is_fleet(army)):
			var first := {}   ## Stack, or unit without one -> the unit to choose for it
			var now := -1
			for unit: ArmyUnit in army.units:
				var group := "stack %d" % unit.stack if unit.stack != 0 else str(unit.id)
				if not first.has(group):
					first[group] = unit.id
				if not map.selected_units.is_empty() and unit.id == map.selected_units[0]:
					now = first.keys().find(group)
			return first.values()[(now + 1) % first.size()]
	return 0


func units_in(box: Rect2, ships_only: bool) -> Array[int]:
	## The player's units that touch a box on screen.
	var result: Array[int] = []
	for army in _armies:
		if _is_boxed(army, box, ships_only):
			for unit: ArmyUnit in army.units:
				result.append(unit.id)
	return result


func _is_boxed(army: Dictionary, box: Rect2, ships_only: bool) -> bool:
	return army.country == state.player and army.has("box") and box.intersects(army.box) and (not ships_only or _is_fleet(army))


static func _is_fleet(army: Dictionary) -> bool:
	## Warships. Soldiers aboard troopships are not.
	return army.has("warship")


func _process(delta: float) -> void:
	if state == null or map == null:
		return
	_since += delta
	if _since < FRAME:
		return
	var passed := minf(_since, 0.1)
	_since = 0.0
	var moved := running or _stale   ## New armies can only be clicked once they are drawn.
	if _stale:
		_make_armies()
		_stale = false
	elif _armies.is_empty():
		return
	if running:
		_clock += passed
	for army in _armies:
		moved = _move(army, passed) or moved
	if moved or _lines.get_meta("armies", 0) != _armies.size():
		_lines.set_meta("armies", _armies.size())
		redraw()


# --- Making up armies ---

func _make_armies() -> void:
	var by_key := {}
	for unit: ArmyUnit in state.units.values():
		var key := _key_of(unit)
		if not by_key.has(key):
			by_key[key] = []
		by_key[key].append(unit)
	_armies.clear()
	var here := {}   ## Place -> the armies that stay there
	for key: String in by_key:
		var army := _make_army(by_key[key])
		_armies.append(army)
		if army.doing != "march":
			here[army.place] = here.get(army.place, []) + [army]
	for place: String in here:
		_line_up(place, here[place])
	_armies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.to[0].y < b.to[0].y)
	for id: int in _shown.keys():
		if not state.units.has(id):
			_shown.erase(id)
			_voyages.erase(id)


func _key_of(unit: ArmyUnit) -> String:
	if BattleMechanic.in_battle(state, unit):   ## They fight as one, wherever they were going.
		return "%s|%s|battle" % [unit.country, _place_of(unit)]
	var ship := NavyMechanic.is_ship(state, unit)
	var next := ""
	if ship:
		next = ",".join(unit.voyage)
	elif not unit.route.is_empty():
		next = unit.route[0]
	return "%s|%d|%s|%s|%s|%d|%d|%s|%s|%s" % [unit.country + unit.type if ship and unit.stack == 0 else unit.country, unit.stack, _place_of(unit), next, ship, unit.days_left, unit.voyage_days if unit.at_sea else 0,
		_inside(unit), unit.mustering > 0, str(unit.laid_up, NavyMechanic.in_port(state, unit)) if ship else ""]


func _place_of(unit: ArmyUnit) -> String:
	return unit.tile if unit.tile != "" else unit.province()


func _inside(unit: ArmyUnit) -> bool:
	return FortMechanic.in_fort(state, unit)


func _make_army(units: Array) -> Dictionary:
	## to: the way it is on, in map units, as one or more points. from_part and a_day: how far along it is at the start of
	## the day, and how much further it gets in a day.
	var first: ArmyUnit = units[0]
	var ship := NavyMechanic.is_ship(state, first)
	var rising := RevoltMechanic.is_rising(first.country)
	var army := {"units": units, "id": first.id, "country": first.country, "place": _place_of(first), "doing": "stand",
		"color": REBEL if rising else state.countries[first.country].color, "rising": rising,
		"men": 0.0, "porters": 0.0, "to": PackedVector2Array(), "from_part": 0.0, "a_day": 0.0, "aside": 0.0, "faces": 0,
		"pale": first.mustering > 0 and not first.laid_up, "at": Vector2.ZERO}
	for unit: ArmyUnit in units:
		army.men += unit.pop.size
		if ArmyMechanic.kind(state, unit).category == "supply":
			army.porters += unit.pop.size
	var look := "rebel" if rising else "warrior" if state.countries[first.country].style == "native" else "soldier"
	if ship:
		_put_warship(army, first)
	elif first.at_sea and first.tile != "" and not first.route.is_empty():
		army.doing = "march"
		army.picture = "troopship"
		army.to = _voyage(first, first.voyage, _anchor(first.province()), _anchor(first.route[0]))
		_pace(army, first.days_left, maxi(first.voyage_days, 1))
	else:
		army.look = look
		var place: Province = state.provinces[first.province()]
		army.to = PackedVector2Array([MapView.lifted(place.center)])
		if BattleMechanic.in_battle(state, first):
			army.doing = "fight"
		elif _inside(first):
			army.doing = "garrison"
		elif not first.route.is_empty() and first.mustering <= 0 and not first.by_sea_next(state) and (first.days_left > 0 or first.waiting == ""):
			army.doing = "march"
			army.to = _road(first.province(), first.route[0])
			_pace(army, first.days_left, MarchingMechanic.days_between(state, first.province(), first.route[0], first.country))
	return army


func _pace(army: Dictionary, days_left: int, whole: int) -> void:
	army.from_part = clampf(1.0 - days_left / float(whole), 0.0, 1.0) if days_left > 0 else 0.0
	army.a_day = 1.0 / whole


func _put_warship(army: Dictionary, unit: ArmyUnit) -> void:
	army.warship = unit.type
	army.picture = SHIP_PICTURES.get(unit.type, "frigate")
	if unit.voyage.is_empty():
		var port := unit.province() if unit.tile == "" or unit.laid_up else NavyMechanic.haven(state, unit) if NavyMechanic.in_port(state, unit) else ""
		army.to = PackedVector2Array([_anchor(port) if port != "" else map.tile_middle(unit.tile)])
		return
	army.doing = "march"
	var next: String = unit.voyage[0]
	army.to = _voyage(unit, [unit.tile, next], map.tile_middle(unit.tile), map.tile_middle(next))
	_pace(army, unit.days_left, maxi(1, Seas.days(state, Seas.far(state, unit.tile, next), unit.country)))


func _line_up(place: String, armies: Array) -> void:
	## Puts armies in the same place beside each other. In a battle the two sides face each other.
	var sides := {-1: [], 1: []}
	var fighting := armies.filter(func(army: Dictionary) -> bool: return army.doing == "fight")
	for army: Dictionary in fighting:
		var right: bool = army != fighting[0] and WarMechanic.at_war(state, fighting[0].country, army.country)
		sides[1 if right else -1].append(army)
	for side: int in sides:
		var edge := 1.0   ## In heights of a man, like aside. Room between the sides for their weapons.
		for army: Dictionary in sides[side]:
			army.aside = side * (edge + _width(army) / 2.0)
			army.faces = -side
			edge += _width(army) + 0.3
	var others := armies.filter(func(army: Dictionary) -> bool: return army.doing != "fight")
	var whole := -0.3
	for army: Dictionary in others:
		whole += _width(army) + 0.3
	var left := -whole / 2.0
	if not fighting.is_empty():   ## Those who do not fight stand behind.
		left = -1.3 - whole
		for army: Dictionary in sides[-1]:
			left -= _width(army) + 0.3
	for army: Dictionary in others:
		army.aside = left + _width(army) / 2.0
		left += _width(army) + 0.3


func _width(army: Dictionary) -> float:
	## In heights of a man.
	if army.has("picture"):
		return 2.0 * mini(army.units.size(), 3)
	return 2.0 if army.doing == "garrison" else _files(_figures_in(army)) * 0.6 + 0.4


func _figures_in(army: Dictionary) -> int:
	return clampi(1 + floori(army.men / MEN_PER_FIGURE), 1, MOST_FIGURES if map._zoom >= MapView.NAMES_FROM else FEW_FIGURES)


static func _ranks(count: int) -> int:
	return 1 if count <= 3 else 2 if count <= 6 else 3


static func _files(count: int) -> int:
	return ceili(count / float(_ranks(count)))


# --- Ways ---

func _road(from: String, to: String) -> PackedVector2Array:
	var key := from + ">" + to
	if not _roads.has(key):
		var a: Province = state.provinces[from]
		var b: Province = state.provinces[to]
		var points := PackedVector2Array([MapView.lifted(a.center)])   ## Out of the camp, along the road, and into the next one.
		points.append_array(MapView.way(a, b))
		points.append(MapView.lifted(b.center))
		_roads[key] = points
	return _roads[key]


func _anchor(province: String) -> Vector2:
	## Where ships lie off a coast.
	var spot := map.anchor_of(province)
	return spot if spot != Vector2.INF else map.tile_middle(Seas.port(state, province))


func _voyage(unit: ArmyUnit, tiles: Array, start: Vector2, end: Vector2) -> PackedVector2Array:
	## A way over water through the middles of the tiles. It is kept until the ship gets a new course.
	var key := ",".join(tiles) + str(end) + str(unit.voyage_days)
	if _voyages.has(unit.id) and _voyages[unit.id].key == key:
		return _voyages[unit.id].points
	if _shown.has(unit.id) and _shown[unit.id].afloat:   ## It turns around where it is.
		start = _shown[unit.id].at
	if _water == null:
		_chart()
	var stops := PackedVector2Array([start])
	for i in range(1, tiles.size() - 1):
		stops.append(map.tile_middle(tiles[i]))
	stops.append(end)
	var points := PackedVector2Array([start])
	for i in stops.size() - 1:
		for cell in _water.get_id_path(_wet_cell(stops[i]), _wet_cell(stops[i + 1])).slice(1, -1):
			points.append((Vector2(cell) + Vector2(0.5, 0.5)) * CELL)
	points.append(end)
	for again in 2:   ## Takes the corners off the squares.
		var smooth := points.duplicate()
		for i in range(1, points.size() - 1):
			smooth[i] = (points[i - 1] + points[i] * 2.0 + points[i + 1]) / 4.0
		points = smooth
	_voyages[unit.id] = {"key": key, "points": points}
	return points


func _chart() -> void:
	## Finds where there is water. Ships would rather keep away from the shore.
	_water = AStarGrid2D.new()
	_water.region = Rect2i(Vector2i.ZERO, Vector2i(MapView.MAP_SIZE / CELL))
	_water.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_water.update()
	for y in _water.region.size.y:
		for x in _water.region.size.x:
			var spot := (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL
			_water.set_point_solid(Vector2i(x, y), map.tile_at(spot) == "" or map.province_at(spot) != "")
	for y in _water.region.size.y:
		for x in _water.region.size.x:
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var beside := Vector2i(x, y) + side
				if _water.region.has_point(beside) and _water.is_point_solid(beside):
					_water.set_point_weight_scale(Vector2i(x, y), 4.0)


func _wet_cell(point: Vector2) -> Vector2i:
	## The nearest square of water.
	var middle := Vector2i(point / CELL).clamp(Vector2i.ZERO, _water.region.size - Vector2i.ONE)
	for reach in 8:
		for y in range(-reach, reach + 1):
			for x in range(-reach, reach + 1):
				var cell := middle + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == reach and _water.region.has_point(cell) and not _water.is_point_solid(cell):
					return cell
	return middle


# --- Moving ---

func _move(army: Dictionary, passed: float) -> bool:
	## Brings an army closer to where it is now. Says whether it moved.
	var target := _point_on(army.to, army.from_part + army.a_day * day_part)
	var known: Dictionary = _shown.get(army.id, {})
	var afloat: bool = army.has("picture")
	if known.is_empty() or known.afloat != afloat or known.at.distance_to(target) > LEAP:
		known = {"at": target, "facing": 1 if army.id % 2 == 0 else -1, "step": 0.0, "afloat": afloat}
	var before: Vector2 = known.at
	known.at = before.lerp(target, 1.0 - exp(-10.0 * passed))
	var way: Vector2 = known.at - before
	if absf(way.x) > 0.02:
		known.facing = 1 if way.x > 0.0 else -1
	if army.faces != 0:
		known.facing = army.faces
	var moves: bool = way.length() > 0.004
	if moves:   ## They step faster when they cover more ground, within reason.
		known.step += passed * clampf(way.length() / passed * map._zoom / (_height() * 0.16), 5.0, 11.0)
	army.at = known.at
	army.facing = known.facing
	army.step = known.step
	army.moves = moves
	for unit: ArmyUnit in army.units:
		_shown[unit.id] = known.duplicate()
	return moves


static func _point_on(points: PackedVector2Array, part: float) -> Vector2:
	if points.size() == 1:
		return points[0]
	var spot := clampf(part, 0.0, 1.0) * (points.size() - 1)
	var i := mini(floori(spot), points.size() - 2)
	return points[i].lerp(points[i + 1], spot - i)


# --- Drawing ---

func _height() -> float:
	## Of a man, in screen pixels.
	return 19.0 + 6.5 * map._zoom


func _foot_of(army: Dictionary) -> Vector2:
	## Where it stands on screen. Off the road it moves up, to keep the name of the province free.
	var high := _height()
	var foot := map.to_screen(army.at) + Vector2(army.aside * high, 0.0)
	if army.has("picture"):
		return foot
	var up := 46.0 if map._zoom >= MapView.NAMES_FROM else 24.0
	if army.doing == "march":
		var part: float = army.from_part + army.a_day * day_part
		up *= 1.0 - smoothstep(0.0, 0.15, part) + smoothstep(0.85, 1.0, part)
	return foot - Vector2(0.0, up)


func _draw_lines() -> void:
	if state == null:
		return
	for id in state.countries[state.player].rally_points:
		_draw_flag(map.middle_of(state.provinces[id]))
	var view := Rect2(Vector2.ZERO, size).grow(150.0)
	for army in _armies:
		if not army.has("facing"):
			continue
		var chosen: bool = army.units.any(func(unit: ArmyUnit) -> bool: return unit.id in map.selected_units) \
			or map.box.has_area() and _is_boxed(army, map.box, map.box_ships_only)
		var foot := _foot_of(army)
		if view.has_point(foot) or chosen:
			_draw_way(army, chosen)
		if chosen:
			var wide := _height() * (1.4 if army.has("picture") else 1.1)
			var ring := PackedVector2Array()
			for i in 41:
				ring.append(foot + Vector2(cos(TAU * i / 40.0) * wide, sin(TAU * i / 40.0) * wide * 0.42))
			_lines.draw_colored_polygon(ring.slice(0, 40), Color(1, 1, 1, 0.3))
			_lines.draw_polyline(ring, MapView.INK, 4.0, true)
			_lines.draw_polyline(ring, Color("f0bb3c"), 2.0, true)
	_draw_preview()


func _draw_preview() -> void:
	if _preview_target == "" or map.is_placing() or map.selected_units.is_empty():
		return
	var info := preview_info(_preview_target)
	if info.is_empty():
		return
	if info.blocked_by != "":
		var a := map.middle_of(state.provinces[info.from])
		var b := map.middle_of(state.provinces[info.blocked_by])
		_lines.draw_dashed_line(a, b, Color("c8281e"), 2.5, 8.0)
		_lines.draw_arc(b, 15.0, 0.0, TAU, 28, Color("c8281e"), 2.5, true)
		return
	var route: Array = info.route
	var here: String = info.from
	for i in route.size():
		var next: String = route[i]
		var is_last := i == route.size() - 1
		var color := MapView.SEA_LANE if is_last and info.river != "" else Color("f0bb3c")
		if state.provinces[here].neighbours.has(next):
			var pts := _road(here, next)
			_dash(pts, 0.0, MapView.INK)
			_dash(pts, 0.0, color)
		else:
			_dash(PackedVector2Array([_anchor(here), _anchor(next)]), 0.0, MapView.SEA_LANE)
		here = next


func _draw_way(army: Dictionary, chosen: bool) -> void:
	## The rest of the step it is on, and for the chosen army all the steps after it.
	var unit: ArmyUnit = army.units[0]
	var ink := Color(MapView.SEA_LANE if army.has("picture") else MapView.INK, 1.0 if chosen else 0.45)
	if army.doing == "march":
		_dash(army.to, army.from_part + army.a_day * day_part, ink)
	elif not unit.route.is_empty() and unit.by_sea_next(state):   ## Waiting for its ships.
		_lines.draw_dashed_line(_foot_of(army), map.to_screen(_anchor(unit.route[0])), Color(MapView.SEA_LANE, ink.a), 2.0, 8.0)
	if not chosen:
		return
	if army.has("warship"):
		for i in unit.voyage.size() - 1:
			_dash(PackedVector2Array([map.tile_middle(unit.voyage[i]), map.tile_middle(unit.voyage[i + 1])]), 0.0, ink)
		return
	for i in range(0 if army.doing != "march" else 1, unit.route.size()):
		var from: String = unit.province() if i == 0 else unit.route[i - 1]
		if state.provinces[from].neighbours.has(unit.route[i]):
			_dash(_road(from, unit.route[i]), 0.0, MapView.INK)
		elif i > 0:
			_dash(PackedVector2Array([_anchor(from), _anchor(unit.route[i])]), 0.0, MapView.SEA_LANE)


func _dash(points: PackedVector2Array, part: float, ink: Color) -> void:
	## A dashed line along a way, from some part of it to the end. The dashes stay in place while the army moves.
	var length := 0.0
	for i in points.size() - 1:
		length += points[i].distance_to(points[i + 1])
	var dashes := maxi(2, roundi(length * map._zoom / 14.0))
	for i in range(floori(part * dashes) + 1, dashes):
		_lines.draw_line(map.to_screen(_point_on(points, i / float(dashes))), map.to_screen(_point_on(points, (i + 0.55) / dashes)), ink, 2.0, true)


func _draw_figures() -> void:
	if state == null:
		return
	var view := Rect2(Vector2.ZERO, size).grow(120.0)
	for army in _armies:
		army.erase("box")
		if not army.has("facing"):
			continue
		var foot := _foot_of(army)
		if not view.has_point(foot):
			continue
		var color: Color = army.color
		if army.pale:
			color.a = 0.5
		var high := _height()
		if army.has("picture"):
			_draw_ships(army, foot, high, color)
		elif army.doing == "garrison":
			_draw_picture("garrison", foot, high * 0.95, color)
			army.box = Rect2(foot + Vector2(-1.0, -1.7) * high, Vector2(2.0, 2.1) * high)
		else:
			_draw_men(army, foot, high, color)


func _draw_men(army: Dictionary, foot: Vector2, high: float, color: Color) -> void:
	## Ranks of men, the far ones first. The flag goes in front, in the middle.
	var count := _figures_in(army)
	var ranks := _ranks(count)
	var files := _files(count)
	var porters := roundi(count * army.porters / maxf(army.men, 1.0))
	if army.porters > 0.0:
		porters = maxi(porters, 1)
	var bearer := files * (ranks / 2) + files - 1 if count >= 3 else -1
	var side: int = army.facing
	var letter := "_r" if side > 0 else "_l"
	for rank in ranks:
		for file in files:
			var i := rank * files + file
			if i >= count:
				break
			var back := (ranks - 1) / 2.0 - rank   ## Slanted like everything else on the map.
			var spot := foot + Vector2((file - (files - 1) / 2.0) * 0.6 * side + back * 0.2, -back * 0.34) * high
			var look: String = army.look
			var carries := file < porters / float(ranks) and i != bearer   ## The stores go at the back of the column.
			if carries:
				look = "porter"
			elif i == bearer:
				look += "_flag"
			elif look == "rebel" and (i + army.id) % 2 == 1:
				look = "rebel2"
			_draw_picture(look + "_" + _pose(army, i, carries or i == bearer) + letter, spot, high, color)
	army.box = Rect2(foot - Vector2(files * 0.3 + 0.35, 1.5) * high, Vector2(files * 0.6 + 0.7, 2.0) * high)


func _pose(army: Dictionary, i: int, unarmed: bool) -> String:
	if army.moves:
		return "walk" + str((floori(army.step) + i % 2) % 4)
	if army.doing == "fight" and not unarmed:   ## Each man fires in his own time.
		return "fight1" if fposmod(_clock * 0.9 + i * 0.37 + army.id * 0.21, 1.0) < 0.28 else "fight0"
	return "stand"


func _draw_ships(army: Dictionary, foot: Vector2, high: float, color: Color) -> void:
	var units: int = army.units.size()
	var count := mini(units, 3) if army.has("warship") else mini(1 + floori(army.men / 600.0), 3)
	if map._zoom < FAR:
		count = 1
	var wide := high * (2.3 if army.picture == "liner" else 1.7)
	## A fleet follows its first ship along the same way, so that it keeps to the water.
	var length := 0.0
	for i in army.to.size() - 1:
		length += army.to[i].distance_to(army.to[i + 1])
	var part: float = army.from_part + army.a_day * day_part
	var gap := 1.05 * wide / maxf(length * map._zoom, 1.0)
	for i in count:
		var spot := foot
		if army.doing == "march":
			spot += (_point_on(army.to, part - i * gap) - _point_on(army.to, part)) * map._zoom
		else:
			spot += Vector2((i - (count - 1) / 2.0) * 1.05, (i % 2) * 0.35) * wide
		spot.y += sin(_clock * 2.2 + i * 1.9 + army.id) * 0.03 * high
		_draw_picture(army.picture + ("_r" if army.facing > 0 else "_l"), spot, high * 1.15, color)
	var across := 1.1 if army.doing == "march" else 1.1 * count
	army.box = Rect2(foot - Vector2(across / 2.0, 0.95) * wide, Vector2(across, 1.2) * wide)


func _draw_picture(name: String, foot: Vector2, high: float, color: Color) -> void:
	var picture: Array = _pictures[name]
	var scale_to := high / (FIGURE_HEIGHT * _dots)
	_figures.draw_texture_rect_region(_sheet, Rect2(foot - Vector2(picture[4], picture[5]) * scale_to, Vector2(picture[2], picture[3]) * scale_to),
		Rect2(picture[0], picture[1], picture[2], picture[3]), color)


func _draw_labels() -> void:
	## How strong each army is. Red for enemies.
	if state == null:
		return
	var font := get_theme_default_font()
	for army in _armies:
		if not army.has("box") or not army.has("facing"):
			continue
		var words := Style.number(army.men)
		if army.has("warship"):
			words = "%d ship%s" % [army.units.size(), "" if army.units.size() == 1 else "s"]
		var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
		var plate := Rect2((_foot_of(army) + Vector2(-wide / 2.0, _height() * (0.42 if army.has("picture") or army.doing == "garrison" else 0.3))).round(), Vector2(wide, 15.0))
		var enemy: bool = army.country != state.player and WarMechanic.at_war(state, army.country, state.player)
		_labels.draw_rect(plate, Color(MapView.PAPER, 0.92))
		_labels.draw_rect(plate, Color("c8281e") if enemy else MapView.INK, false, 2.0 if enemy else 1.0)
		_labels.draw_string(font, plate.position + Vector2(0.0, 12.0), words, HORIZONTAL_ALIGNMENT_CENTER, wide, 12, MapView.INK)
	if _preview_target != "" and not map.is_placing() and not map.selected_units.is_empty():
		var info := preview_info(_preview_target)
		if not info.is_empty():
			var tag := "Blocked by fort" if info.blocked_by != "" else ("%dd" % int(info.days) + (" · River -20%" if info.river != "" else " · Landing" if info.landing else ""))
			var spot := map.middle_of(state.provinces[_preview_target]) + Vector2(0.0, -34.0)
			var w := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12.0
			var box := Rect2((spot - Vector2(w / 2.0, 8.0)).round(), Vector2(w, 17.0))
			var border := Color("c8281e") if info.blocked_by != "" else (MapView.SEA_LANE if info.river != "" or info.landing else Color("d9ab4a"))
			_labels.draw_rect(box, Color(MapView.PAPER, 0.95))
			_labels.draw_rect(box, border, false, 2.0)
			_labels.draw_string(font, box.position + Vector2(0.0, 13.0), tag, HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color("8f2016") if info.blocked_by != "" else MapView.INK)


func _draw_flag(spot: Vector2) -> void:
	## A rally point.
	var foot := spot + Vector2(26, 2)
	_lines.draw_line(foot, foot + Vector2(0, -26), MapView.INK, 2.5)
	_lines.draw_colored_polygon(PackedVector2Array([foot + Vector2(0, -26), foot + Vector2(18, -20), foot + Vector2(0, -13)]), Color("c03a2b"))
