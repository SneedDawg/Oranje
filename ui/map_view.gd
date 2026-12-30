class_name MapView
extends Control
## Draws the map and army units, and reports clicks. Changes nothing in the game itself.
## The picture has three layers: the painted map, names, and units. The painted map is the ground (map.gdshader), the roads
## and everything that stands on the land (MapObjects). The land is drawn with height, tipped towards the viewer, so a place
## appears a little further up than on a flat map: see lifted().

signal province_clicked(province: String)
signal province_right_clicked(province: String)
signal tile_clicked(tile: String)
signal tile_right_clicked(tile: String)
signal battle_clicked(province: String)
signal unit_clicked(unit: int, add: bool)
signal units_boxed(units: Array[int], add: bool)   ## The player drew a box around these. It may be empty.
signal placement_clicked(province: String, shift: bool)
signal placement_cancelled

const MAP_SIZE := Vector2(3000, 2150)   ## Map units. The pictures may be any size of the same shape.
const MODES := {   ## Category -> map mode -> what its colours mean. MapModes shows them.
	"Politics": {
		"Nations": "Who rules each province. Stripes: native states, and land held by an enemy.",
		"Diplomacy": "Ties of the nation chosen on the map. Gold: that nation. Red: war. Blue: alliance. Purple: subject or overlord. Teal: guarantee. Green: other treaties. Orange: truce.",
		"Control": "How firmly the state holds each province. Red: none. Yellow: half. Green: full.",
		"Supply & Defences": "Your army supply lines (green: full, yellow: stretched, red: cut off), active fort zones of control, and fortifications.",
		"Sea presence": "The leading nation in each sea. Stronger colour: more presence.",
	},
	"Land": {
		"Terrain": "The land without colours.",
		"Strategic ground": "Defender combat advantage by terrain (pale: open, olive: woods, brown: hills and mountains) and natural chokepoints.",
		"Regions": "Regions share harvests and dry years.",
		"Areas": "Areas share a granary, schools and a courthouse.",
		"Land worth": "Grey: poor. Cream: fair. Green: good. Gold: rich.",
		"Fields": "Green: uncleared. Pale yellow: cleared for fields. Gold: improved fields.",
		"Water": "Blue: along a river, darker with more water. Green: fields watered by a project. Ochre: dry land that a long canal could reach.",
	},
	"Economy": {
		"Markets": "The area of each market. Paler: poor access.",
		"Food": "Months of food in store. Red: none. Yellow: two. Green: half a year or more.",
		"Available workforce": "Free people who could take up new work: the unemployed, those on odd jobs, and farmers without fields. Darker orange: more people. Zoom in for the number.",
		"Landowners": "Who owns the land, mixed by their shares.",
	},
	"People": {
		"Population": "Darker: more people.",
		"Settlers": "Green: people came for land this year. Beyond the border: the colour of the nation that settlers left.",
		"Culture": "The colours of all peoples living there, mixed by their numbers.",
		"Faith": "The colours of all faiths there, mixed by their numbers.",
	},
	"Society": {
		"Living standard": "Red: destitute. Green: comfortable.",
		"Militancy": "Darker red: angrier people.",
		"Consciousness": "Darker blue: more politically aware people.",
		"Institutions": "How far an institution has spread. Choose it on the Learning tab.",
	},
}
const REGION_COLORS := ["c4766a", "dba94e", "7fa65c", "5f9e97", "7ba0cf", "9a7bb5", "d7a0b4", "8f7a62", "d9d3a0", "5d7a63", "5f6c92"]
const AREA_SHADES := [0.0, 0.3, -0.14, 0.16, -0.26]   ## Lighter or darker than the colour of the region.
const WORTH_COLORS := {"Poor": Color("b4b6b8"), "Fair": Color("e6e2c4"), "Good": Color("9cc47c"), "Rich": Color("f0bb3c")}
const MANY_AVAILABLE := 1000.0   ## Available people that give a province the darkest orange.
const CLOSEST := 8.0
const NAMES_FROM := 2.1      ## Zoom at which province names replace country names.
const LAKE_NAMES_FROM := 44.0  ## Width of a lake on screen from which its name appears.
const KM := 4.6              ## Kilometres in one map unit.
const MARKS_FROM := 1.1      ## Zoom at which seats and other small marks appear.
const SWORDS_SIZE := 13.0        ## Radius of the sign of a battle, on screen.
const SEA_LANE := Color("1f4e79")
const ROADS_FROM := 1.1
const ROADS_DRAWN_FROM := 2.6  ## Closer than this the roads of MapObjects are wide enough to be seen.
const ROAD_WIDTH := 1.6        ## On the screen, further away.
const ROAD_COLOR := Color("ddcfa9")
const MARKED := Color("f2c230")   ## Land the player is choosing.
const HEIGHT_STEPS := 30.0    ## Steps of map/height.png in one map unit.
const INK := Color("26201f")
const PAPER := Color(0.98, 0.97, 0.92, 0.85)

enum { NO_COLOR, NATIVE, SOLID, MEASURE }   ## How the shader paints a province.

var state: GameState
var mode := "Nations"
var institution := "print_culture"   ## The one that the Institutions map shows.
var _available := {}   ## Province id -> people who could take up new work. Only kept for the map of the available workforce.
var _supply_lines := {}   ## Cached player supply lines for Supply & Defences mode and hover tooltip.
var _hostile_zoc := {}    ## Cached enemy fort ZoC for player.
var marked := {}   ## Province id -> true: land the player is choosing. See ClientPanel.
var placement := {}   ## Active building placement overlay from BuildDrawer, or {}.
var selected_province := ""
var selected_tile := ""
var selected_units: Array[int] = []
var box := Rect2()            ## On screen, while the player is dragging it. Units inside will be selected.
var box_ships_only := false

var _zoom := 2.2                      ## Screen pixels for one map unit.
var _middle := MAP_SIZE / 2.0         ## The map point in the middle of the view.
var _pressed_at := Vector2.ZERO
var _dragged := false
var _picture := ColorRect.new()
var _painter := SubViewport.new()     ## Paints the picture only when something changed. It is slow to paint.
var _painted := TextureRect.new()
var _hover := ColorRect.new()         ## Lights up the province under the pointer. Cheap, so it is not part of the painting.
var _hovered := -1
var _hovered_id := ""
var _land := Node2D.new()             ## Roads and objects, in map units, painted together with the ground.
var _roads := Node2D.new()
var _objects := MapObjects.new()
var _names := Control.new()
var _words := Control.new()   ## Only the lettering, which is drawn pixel for pixel to stay crisp.
var _name_steps := {}              ## Province id -> how far its name stands from the middle of the province, on screen.
var _name_list: Array[Array] = []   ## See _list_names.
var _names_spread := 0.0           ## The zoom for which _name_steps was worked out. 0: not yet.
var _written: Array[Array] = []   ## What _words shows: font, start, text, width, size, edge, edge colour, ink.
var _works := MapWorks.new()
var _troops := MapTroops.new()
var _box_edge := Control.new()
var _tooltip := MapTooltip.new()
var _numbers: Image                   ## map/raised.png, which province shows at each spot of the picture.
var _seas: Image                      ## map/seas_fine.png, the same for the sea.
var _tile_by_number := {}
var _sea_colors: Image           ## Two rows for every 256 numbers, as in map.gdshader.
var _sea_texture: ImageTexture
var _by_number := {}                  ## number -> province id
var _region_colors := {}              ## Region id -> colour, for the maps of regions and areas. Neighbours differ.
var _area_colors := {}                ## Area id -> a shade of its region's colour.
var _area_numbers := {}               ## Area id -> number, so that the shader can draw the borders of areas.
var _colors: Image
var _colors_texture: ImageTexture
static var _heights: Image
var _font: Font = preload("res://ui/fonts/ledger_bold.ttf")
var _caps: Font = preload("res://ui/fonts/ledger_bold.ttf")


func _init() -> void:
	clip_contents = true
	texture_filter = TEXTURE_FILTER_LINEAR
	_painter.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_painter.disable_3d = true
	_painter.transparent_bg = true
	_painter.add_child(_picture)
	_painter.add_child(_land)
	_land.add_child(_roads)
	_land.add_child(_objects)
	add_child(_painter)
	_painted.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_painted.texture = _painter.get_texture()
	for layer: Control in [_painted, _hover, _works, _names, _words, _troops, _box_edge, _tooltip]:
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(layer)
	_roads.draw.connect(_draw_roads)
	_names.draw.connect(_draw_names)
	_words.draw.connect(_draw_words)
	_words.texture_filter = TEXTURE_FILTER_NEAREST
	_works.map = self
	_troops.map = self
	_tooltip.map = self
	_box_edge.draw.connect(_draw_box)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("9cbed4"))   ## Open sea beyond the edge of the map.


func setup() -> void:
	## Call once, after setting the state.
	var provinces: Texture2D = load("res://map/raised.png")
	_numbers = provinces.get_image()
	var seas: Texture2D = load("res://map/seas_fine.png")
	_seas = seas.get_image()
	for tile: String in state.sea_tiles:
		_tile_by_number[int(state.sea_tiles[tile].number)] = tile
	for province: Province in state.provinces.values():
		_by_number[province.number] = province.id
	for area: String in state.areas:
		_area_numbers[area] = _area_numbers.size()
	_sea_colors = _color_list(_tile_by_number)
	_sea_texture = ImageTexture.create_from_image(_sea_colors)
	_colors = _color_list(_by_number)
	_colors_texture = ImageTexture.create_from_image(_colors)
	_objects.state = state
	_objects.province_at = province_at
	_works.state = state
	_troops.state = state
	_tooltip.state = state
	var paint := ShaderMaterial.new()
	paint.shader = load("res://ui/map.gdshader")
	paint.set_shader_parameter("terrain", load("res://map/ground.jpg"))
	paint.set_shader_parameter("provinces", provinces)
	paint.set_shader_parameter("seas", seas)
	paint.set_shader_parameter("sea_colors", _sea_texture)
	paint.set_shader_parameter("colors", _colors_texture)
	_picture.material = paint
	var glow := ShaderMaterial.new()
	glow.shader = load("res://ui/map_hover.gdshader")
	glow.set_shader_parameter("provinces", provinces)
	_hover.material = glow
	_hover.visible = false
	mouse_exited.connect(func() -> void:
		_hover_over(-1, "")
		_tooltip.clear()
		_troops.set_preview(""))
	resized.connect(_place)


func refresh() -> void:
	## Call when the world or the map mode has changed.
	if state != null and state.countries.has(state.player):
		_supply_lines = SeaLaneMechanic.with_sea(state, state.countries[state.player], SupplyMechanic.supply_lines(state, state.player))
		_hostile_zoc = FortMechanic.hostile_zoc(state, state.player)
	else:
		_supply_lines = {}
		_hostile_zoc = {}
	_paint_provinces()
	_paint_seas()
	_objects.update()
	_names_spread = 0.0
	_works.refresh()
	if is_inside_tree():
		_place()
	_painter.render_target_update_mode = SubViewport.UPDATE_ONCE
	_roads.queue_redraw()
	_names.queue_redraw()
	_works.queue_redraw()
	_troops.refresh()
	_troops.redraw()
	_tooltip.refresh()


func set_placement(data: Dictionary) -> void:
	placement = data
	_paint_provinces()
	_painter.render_target_update_mode = SubViewport.UPDATE_ONCE
	_names.queue_redraw()
	_troops.redraw()
	_tooltip.refresh()


func is_placing() -> bool:
	return not placement.is_empty()


func placement_tooltip(province_id: String) -> Dictionary:
	return placement.get("states", {}).get(province_id, {})


func supply_line_at(province_id: String) -> float:
	return float(_supply_lines.get(province_id, -1.0))


func hostile_zoc_for(province_id: String) -> Array:
	return _hostile_zoc.get(province_id, [])


func march_preview_info(province_id: String) -> Dictionary:
	if selected_units.is_empty():
		return {}
	var info := _troops.preview_info(province_id)
	if info.is_empty():
		return {}
	if info.blocked_by != "":
		return {"info": "", "warning": "Blocked by enemy fort of %s. Take the fort or fall back first." % state.provinces[info.blocked_by].name}
	var line := supply_line_at(province_id)
	var txt := "March: %d days" % int(info.days)
	if line >= 0.0:
		txt += " · Supply there: %d%%" % roundi(line * 100.0)
	var warn_parts: Array[String] = []
	if info.river != "":
		var lost := roundi((1.0 - float(state.war_rules.land.river_crossing)) * 100.0)
		warn_parts.append("Crosses %s river (-%d%% combat strength)." % [info.river, lost])
	if info.landing:
		warn_parts.append("Contested sea landing (reduced landing morale).")
	return {"info": txt, "warning": " ".join(warn_parts)}


func refresh_units() -> void:
	_troops.refresh()
	_troops.redraw()


func show_time(running: bool, day_part: float) -> void:
	## Call every frame, so that troops and workmen move with the days.
	_works.running = running
	_troops.running = running
	_troops.day_part = day_part


func look_at_province(id: String) -> void:
	_middle = lifted(state.provinces[id].center)
	_place()


func look_at_tile(tile: String) -> void:
	_middle = tile_middle(tile)
	_place()


func shift(by: float) -> void:
	## The middle of the view is about to move this far to the right on the screen. The land stays where the player sees it.
	_middle.x += by / _zoom
	_place.call_deferred()


func keep_view(other: MapView) -> void:
	## Looks at the same place as another map. Call before setup.
	mode = other.mode
	selected_province = other.selected_province
	_zoom = other._zoom
	_middle = other._middle


# --- Moving around ---

func _place() -> void:
	## Keeps the map inside the view and puts every layer in its place.
	var furthest := minf(size.x / MAP_SIZE.x, size.y / MAP_SIZE.y)
	_zoom = clampf(_zoom, furthest, CLOSEST)
	var half := size / _zoom / 2.0
	_middle = _middle.clamp(half.min(MAP_SIZE / 2.0), (MAP_SIZE - half).max(MAP_SIZE / 2.0))
	# The window may be stretched to fit the screen. Painting at the screen's own size keeps the map sharp.
	var sharpness := get_screen_transform().get_scale().x
	_painter.size = Vector2i((size * sharpness).ceil())
	_painted.size = size
	_picture.size = MAP_SIZE * _zoom * sharpness
	_picture.position = to_screen(Vector2.ZERO) * sharpness
	_land.position = _picture.position
	_land.scale = Vector2.ONE * _zoom * sharpness
	## Far out the colours of the nations matter most, so the woods and hills step back. So they do where colours measure something.
	_objects.modulate.a = lerpf(0.35, 1.0 if mode in ["Nations", "Terrain"] else 0.6, smoothstep(0.55, 1.3, _zoom))
	_hover.size = MAP_SIZE * _zoom
	_hover.position = to_screen(Vector2.ZERO)
	(_hover.material as ShaderMaterial).set_shader_parameter("pixel", _numbers.get_width() / _picture.size.x)
	_names.size = size
	_works.size = size
	_troops.size = size
	_box_edge.size = size
	var paint: ShaderMaterial = _picture.material
	paint.set_shader_parameter("pixel", _numbers.get_width() / _picture.size.x)
	paint.set_shader_parameter("plain", 1.0 - smoothstep(0.6, 1.5, _zoom))
	paint.set_shader_parameter("close", smoothstep(1.2, 3.5, _zoom))
	_painter.render_target_update_mode = SubViewport.UPDATE_ONCE
	_roads.queue_redraw()
	_names.queue_redraw()
	_works.queue_redraw()
	_troops.refresh()
	_troops.redraw()


func to_screen(point: Vector2) -> Vector2:
	return (point - _middle) * _zoom + size / 2.0


func to_map(point: Vector2) -> Vector2:
	return (point - size / 2.0) / _zoom + _middle


static func lifted(point: Vector2) -> Vector2:
	## Where a place on the flat map appears on the picture, because of the height of its ground.
	if _heights == null:
		_heights = (load("res://map/height.png") as Texture2D).get_image()
	var spot := Vector2i((point / MAP_SIZE * Vector2(_heights.get_size())).clamp(Vector2.ZERO, Vector2(_heights.get_size()) - Vector2.ONE))
	return point - Vector2(0, _heights.get_pixelv(spot).r8 / HEIGHT_STEPS)


func middle_of(province: Province) -> Vector2:
	## The middle of a province, on screen.
	return to_screen(lifted(province.center))


func name_spot(province: Province) -> Vector2:
	## Where its name goes, on screen. See _spread_names.
	return to_screen(lifted(province.center)) + (_name_steps.get(province.id, Vector2.ZERO) if _zoom >= NAMES_FROM else Vector2.ZERO)


func _list_names() -> void:
	## What _spread_names needs to know of every province, the largest first: number of people, id, middle, the places to try,
	## all on the map, and the width of its name on screen, far out and close up.
	_name_list.clear()
	for province: Province in state.provinces.values():
		var middle := lifted(province.center)
		var tries := [[middle, 0.0]]
		var ends := _objects.town_ends(province.id)
		if not ends.is_empty():
			var under: Vector2 = ends[1] + Vector2(0, 2.4)
			tries = [[ends[1], 20.0], [ends[0], -19.0], [middle, 0.0]]
			if not _objects.is_dry(under) or province_at(under) != province.id:
				tries = [tries[1], tries[0], tries[2]]
		var widths := [14, 17].map(func(high: int) -> float: return _font.get_string_size(province.name, HORIZONTAL_ALIGNMENT_LEFT, -1, high).x + (44.0 if _has_seat(province) else 6.0))
		_name_list.append([province.population(), province.id, middle, tries, widths])
	_name_list.sort_custom(func(one: Array, two: Array) -> bool: return one[0] > two[0])


func _spread_names() -> void:
	## Finds a place for every name: below its town, or above it where the land or the province ends there or another name is
	## in the way. The larger towns choose first. The whole map is worked out at once, so that no name jumps when the map moves.
	if _names_spread == 0.0:
		_list_names()
	_names_spread = _zoom
	_name_steps.clear()
	var taken := {}   ## Squares of the screen -> the names in them.
	for entry: Array in _name_list:
		var box := Rect2(0, 0, entry[4][0 if _zoom < 3.2 else 1], 36.0)
		var best := box
		var least := INF
		for spot: Array in entry[3]:
			var place: Vector2 = spot[0] * _zoom + Vector2(0, spot[1])
			box.position = place - Vector2(box.size.x / 2.0, 20.0)
			var covered := 0.0
			for x in range(int(box.position.x / 200.0), int(box.end.x / 200.0) + 1):
				for y in range(int(box.position.y / 200.0), int(box.end.y / 200.0) + 1):
					for other: Rect2 in taken.get(x * 1000 + y, []):
						covered += box.intersection(other).get_area()
			if covered < least:
				least = covered
				best = box
				_name_steps[entry[1]] = place - entry[2] * _zoom
			if covered == 0.0:
				break
		for x in range(int(best.position.x / 200.0), int(best.end.x / 200.0) + 1):
			for y in range(int(best.position.y / 200.0), int(best.end.y / 200.0) + 1):
				if not taken.has(x * 1000 + y):
					taken[x * 1000 + y] = []
				taken[x * 1000 + y].append(best)


func _zoom_by(factor: float, around: Vector2) -> void:
	var before := to_map(around)
	_zoom *= factor
	_place()
	_middle += before - to_map(around)
	_place()


func _process(delta: float) -> void:
	var way := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	if way != Vector2.ZERO and state != null and get_viewport().gui_get_focus_owner() == null:
		_middle += way * delta * 900.0 / _zoom
		_place()


func _gui_input(event: InputEvent) -> void:
	if state == null:
		return
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT):
		_dragged = _dragged or event.position.distance_to(_pressed_at) > 6.0
		if _dragged and event.button_mask & MOUSE_BUTTON_MASK_LEFT and not is_placing():
			_tooltip.clear()
			_set_box(Rect2(_pressed_at, event.position - _pressed_at).abs(), event.alt_pressed)
		elif _dragged:
			_tooltip.clear()
			_middle -= event.relative / _zoom
			_place()
	elif event is InputEventMouseMotion:
		var map_pos := to_map(event.position)
		var province := province_at(map_pos)
		var tile := tile_at(map_pos) if province == "" else ""
		_hover_over(state.provinces[province].number if province != "" else -1, province)
		_tooltip.point_at(event.position, province, tile)
		_troops.set_preview(province)
	elif event is InputEventMagnifyGesture:
		_zoom_by(event.factor, event.position)
	elif event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.15, event.position)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1.0 / 1.15, event.position)
		elif event.pressed:
			_pressed_at = event.position
			_dragged = false
			_set_box(Rect2(), false)
		elif not _dragged:
			_click(event.position, event.button_index, event.shift_pressed, event.alt_pressed)
		elif event.button_index == MOUSE_BUTTON_LEFT and box.has_area():
			var units := _troops.units_in(box, event.alt_pressed)
			_set_box(Rect2(), false)
			units_boxed.emit(units, event.shift_pressed)


func _set_box(area: Rect2, ships_only: bool) -> void:
	if area == box and ships_only == box_ships_only:
		return
	box = area
	box_ships_only = ships_only
	_box_edge.queue_redraw()
	_troops.redraw()


func _draw_box() -> void:
	## Gold for everyone, blue for ships only.
	if box.has_area():
		var color := SEA_LANE if box_ships_only else Color("f0bb3c")
		_box_edge.draw_rect(box, Color(color, 0.15))
		_box_edge.draw_rect(box, INK, false, 4.0)
		_box_edge.draw_rect(box, color, false, 2.0)


func _hover_over(number: int, id := "") -> void:
	if number == _hovered and id == _hovered_id:
		return
	var redraw_zoc: bool = (_hovered_id != "" and state.provinces.has(_hovered_id) and state.provinces[_hovered_id].defences >= FortMechanic.fort_level(state)) \
		or (id != "" and state.provinces.has(id) and state.provinces[id].defences >= FortMechanic.fort_level(state))
	_hovered = number
	_hovered_id = id
	_hover.visible = number >= 0
	(_hover.material as ShaderMaterial).set_shader_parameter("hovered", number)
	if redraw_zoc:
		_names.queue_redraw()


func _click(point: Vector2, button: MouseButton, add: bool, ships_only: bool) -> void:
	if is_placing():
		if button == MOUSE_BUTTON_RIGHT:
			placement_cancelled.emit()
			return
		if button == MOUSE_BUTTON_LEFT:
			var target := province_at(to_map(point))
			if target != "":
				placement_clicked.emit(target, add)
			return
	if button == MOUSE_BUTTON_LEFT:
		var battle := _battle_at(point)
		if battle != "" and not ships_only:
			battle_clicked.emit(battle)
			return
		var unit := _troops.unit_at(point, ships_only)
		if unit != 0:
			unit_clicked.emit(unit, add)
		if unit != 0 or ships_only:
			return
	var province := province_at(to_map(point))
	if province == "":
		var tile := tile_at(to_map(point))
		if tile != "" and button == MOUSE_BUTTON_LEFT:
			tile_clicked.emit(tile)
		elif tile != "" and button == MOUSE_BUTTON_RIGHT:
			tile_right_clicked.emit(tile)
		return
	if button == MOUSE_BUTTON_LEFT:
		province_clicked.emit(province)
	elif button == MOUSE_BUTTON_RIGHT:
		province_right_clicked.emit(province)


func _battle_at(point: Vector2) -> String:
	## The battle whose crossed swords are at a point on screen, or "".
	for id: String in state.battles:
		if point.distance_to(_swords_of(id)) <= SWORDS_SIZE + 3.0:
			return id
	return ""


func _swords_of(province: String) -> Vector2:
	return middle_of(state.provinces[province]) + Vector2(0, -66)


func province_at(point: Vector2) -> String:
	## The province at a point in map units, or "" at sea.
	var spot := Vector2i(point / MAP_SIZE * Vector2(_numbers.get_size()))
	if spot.x < 0 or spot.y < 0 or spot.x >= _numbers.get_width() or spot.y >= _numbers.get_height():
		return ""
	return _by_number.get(_number_at(_numbers, spot), "")


func tile_at(point: Vector2) -> String:
	## The sea tile at a point in map units. "" for lakes and beyond the edge.
	var spot := Vector2i(point / MAP_SIZE * Vector2(_seas.get_size()))
	if spot.x < 0 or spot.y < 0 or spot.x >= _seas.get_width() or spot.y >= _seas.get_height():
		return ""
	return _tile_by_number.get(_number_at(_seas, spot), "")


static func _number_at(picture: Image, spot: Vector2i) -> int:
	## The grey holds the low part of the number, the alpha the high part. Below 128, alpha also marks water.
	var dot := picture.get_pixelv(spot)
	return dot.r8 + 256 * (127 - dot.a8 % 128)


static func _color_list(by_number: Dictionary) -> Image:
	var highest: int = by_number.keys().max() if not by_number.is_empty() else 0
	return Image.create_empty(256, (highest / 256 + 1) * 2, false, Image.FORMAT_RGBA8)


static func _place_in_list(number: int, row: int) -> Vector2i:
	return Vector2i(number % 256, number / 256 * 2 + row)


func tile_middle(tile: String) -> Vector2:
	return Vector2(state.sea_tiles[tile].center[0], state.sea_tiles[tile].center[1])


func anchor_of(province: String) -> Vector2:
	## Where ships lie off a coast, or Vector2.INF.
	return _objects.anchor_of(province)


# --- Colours ---

func _paint_seas() -> void:
	for tile: String in state.sea_tiles:
		var color := Color(0, 0, 0, 0)
		if mode == "Sea presence":
			## The leading nation's colour, stronger the more presence it has.
			var leader := SeaPanel.leader(state, tile)
			if leader != "":
				color = state.countries[leader].color
				color.a = clampf(PresenceMechanic.of(state, leader, tile) * 1.1 + 0.05, 0.0, 0.85)
		_sea_colors.set_pixelv(_place_in_list(int(state.sea_tiles[tile].number), 0), color)
		_sea_colors.set_pixelv(_place_in_list(int(state.sea_tiles[tile].number), 1), Color.WHITE if tile == selected_tile else Color.BLACK)
	_sea_texture.update(_sea_colors)



func _paint_provinces() -> void:
	var owners := state.countries.keys()
	var by_region := mode in ["Regions", "Areas"]   ## The thick borders then run between regions, not between nations.
	var regions := state.regions.keys()
	if by_region and _region_colors.is_empty():
		_choose_region_colors()
	for province: Province in state.provinces.values():
		var style := MEASURE
		var color := Color.WHITE
		if is_placing():
			var cell: Dictionary = placement.get("states", {}).get(province.id, {})
			match cell.get("status", ""):
				"origin":
					color = MARKED
					style = SOLID
				"link":
					color = Color("3a944a")
					style = SOLID
				"eligible":
					var score: float = clampf(float(cell.get("score", 0.5)), 0.0, 1.0)
					color = Color("93be76").lerp(Color("276b33"), score)
					if cell.get("best", false):
						color = color.lerp(Color("e8b93a"), 0.42)
				"building":
					color = Color("d99838")
				"built", "served":
					color = Color("7691a6")
				"ineligible":
					color = Color("b2aca0")
				_:
					style = NO_COLOR
		else:
			match mode:
				"Nations", "Sea presence":
					style = NO_COLOR
					if province.owner != "":
						color = state.countries[province.owner].color
						style = NATIVE if state.countries[province.owner].style == "native" else SOLID
					if province.occupier != "":   ## Stripes in the colour of the enemy that holds it.
						color = state.countries[province.occupier].color
						style = NATIVE
				"Diplomacy":
					style = NO_COLOR
					if province.owner != "":
						color = _tie_color(province.owner)
						style = SOLID
				"Terrain":
					style = NO_COLOR
				"Strategic ground":
					var bonus: float = float(state.war_rules.land.ground.get(province.ground, 1.0)) - 1.0
					color = Color("e8e2cd").lerp(Color("8a9e5b"), clampf(bonus / 0.25, 0.0, 1.0)).lerp(Color("6d472b"), clampf((bonus - 0.25) / 0.35, 0.0, 1.0))
					if state.river_at.has(province.id):
						color = color.lerp(Color("4c84a8"), 0.22)
				"Supply & Defences":
					if _supply_lines.has(province.id):
						var line: float = float(_supply_lines[province.id])
						color = Color("b8452f").lerp(Color("e8cf6a"), clampf(line * 2.0, 0.0, 1.0)) if line < 0.5 \
							else Color("e8cf6a").lerp(Color("3f7f5a"), line * 2.0 - 1.0)
					elif province.owner != "" and WarMechanic.at_war(state, state.player, province.owner):
						color = Color("8f2016")
					else:
						style = NO_COLOR
				"Regions":
					color = _region_colors[state.areas[province.area].region]
				"Areas":
					color = _area_colors[province.area]
				"Land worth":
					color = WORTH_COLORS.get(province.worth, Color.WHITE)
				"Markets":   ## The colour of the nation that holds the center, paler where access is poor.
					if province.owner == "" and state.markets.has(province.barter.get("center", "")):   ## Land that only barters is paler still.
						color = Color("efe9d6").lerp(_market_color(province.barter.center), 0.18)
					elif not state.markets.has(province.market):
						style = NO_COLOR
					else:
						color = Color("efe9d6").lerp(_market_color(province.market), 0.15 + 0.85 * MarketAreaMechanic.access(state, province))
						if province.market == province.id:
							color = color.darkened(0.25)
				"Food":   ## Months in barns, towns and the granary of the area: red when empty, yellow at two, green from half a year.
					if province.owner == "":
						style = NO_COLOR
					else:
						var months := FoodMechanic.months_stored(state, province) + FoodMechanic.months_in_granary(state, province)
						color = Color("b8452f").lerp(Color("e8cf6a"), clampf(months / 2.0, 0.0, 1.0)).lerp(Color("4d7a3a"), clampf((months - 2.0) / 5.0, 0.0, 1.0))
				"Fields":   ## Woods to pale fields to gold where they are improved.
					color = Color("5d7a55").lerp(Color("eadfa6"), clampf(province.land.fields * 1.3, 0.0, 1.0)).lerp(Color("cf9a1f"), clampf(province.land.improved * 1.5, 0.0, 1.0))
				"Water":   ## Blue along rivers, green where a project waters the fields, ochre for dry land that a long canal could reach.
					var near := WaterMechanic.rivers_near(state, province.id)
					if province.watered > 0.0:
						color = Color("4d8a4a")
					elif near.is_empty():
						color = Color("e9e3cf")
					elif not state.river_at.has(province.id):
						color = Color("dba544")
					else:
						var most := 0
						for river in near:
							most = maxi(most, int(state.rivers[river].capacity))
						color = Color("c4d9e2").lerp(Color("2f6690"), clampf(most / 13.0, 0.0, 1.0))
				"Settlers":   ## At home, green where people came for land this year. Beyond the border, the colour of the nation they left.
					color = Color("e9e3cf")
					if province.owner != "":
						color = color.lerp(Color("4d7a3a"), clampf(province.newcomers / 400.0, 0.0, 1.0))
					else:
						var from := SettlingMechanic.leading_settlers(province)
						if from != "":
							color = color.lerp(state.countries[from].color, clampf(0.25 + SettlingMechanic.settlers_from(province, from) / province.population(), 0.0, 1.0))
				"Landowners":
					if province.owners.is_empty():
						style = NO_COLOR
					else:
						color = Color.BLACK
						for owner: String in province.owners:
							color += Color(state.land_rules.colors[owner]) * province.owners[owner]
						color.a = 1.0
				"Culture":
					color = _culture_color(province)
				"Faith":
					color = _faith_color(province)
				"Living standard":
					color = _living_color(province)
				"Militancy":
					color = Color("e9e3cf").lerp(Color("a3241d"), clampf(_average(province, "militancy") / 8.0, 0.0, 1.0))
				"Consciousness":
					color = Color("e9e3cf").lerp(Color("2b5c8a"), clampf(_average(province, "consciousness") / 8.0, 0.0, 1.0))
				"Institutions":
					if province.pops.is_empty():
						style = NO_COLOR
					else:
						color = Color("e9e3cf").lerp(Color("5b3f86"), state.held.get(province.area, {}).get(institution, 0.0))
				"Control":
					if province.owner == "":
						style = NO_COLOR
					else:
						color = Color("a8433a").lerp(Color("e6d9a0"), clampf(province.control * 2.0, 0.0, 1.0)) if province.control < 0.5 \
							else Color("e6d9a0").lerp(Color("3f7f5a"), province.control * 2.0 - 1.0)
				"Available workforce":
					if province.owner == "":
						style = NO_COLOR
					else:
						_available[province.id] = WorkMechanic.available(state, province)
						color = Color("efe9d6").lerp(Color("b5500f"), clampf(sqrt(_available[province.id] / MANY_AVAILABLE), 0.0, 1.0))
				"Population":
					## Each step doubles the people, so thinly settled land still shows differences.
					color = Color("e9e3cf").lerp(Color("8c2f1f"), clampf(log(maxf(province.population(), 50.0) / 50.0) / log(200.0), 0.0, 1.0))
		if marked.has(province.id):
			color = MARKED
			style = SOLID
		_colors.set_pixelv(_place_in_list(province.number, 0), color)
		var area: int = _area_numbers[province.area]
		var side := regions.find(state.areas[province.area].region) if by_region else owners.find(province.owner)
		_colors.set_pixelv(_place_in_list(province.number, 1), Color8(side + 1,
			style + 8 * int(province.sick_months > 0) + 16 * int(province.id == selected_province), area % 256, area / 256))
	_colors_texture.update(_colors)


func _choose_region_colors() -> void:
	var regions := {}   ## Id -> its provinces.
	var areas := {}
	for province: Province in state.provinces.values():
		regions.get_or_add(state.areas[province.area].region, []).append(province)
		areas.get_or_add(province.area, []).append(province)
	var picked := _keep_apart(regions, REGION_COLORS.size())
	for region: String in picked:
		_region_colors[region] = Color(REGION_COLORS[picked[region]])
	var shades := _keep_apart(areas, AREA_SHADES.size())
	for area: String in shades:
		var shade: float = AREA_SHADES[shades[area]]
		var color: Color = _region_colors[state.areas[area].region]
		_area_colors[area] = color.lightened(shade) if shade > 0.0 else color.darkened(-shade)


func _keep_apart(groups: Dictionary, choices: int) -> Dictionary:
	## Gives each group of provinces a number below choices. Groups that touch get different ones where possible, and groups
	## with the same number lie far from each other.
	var group_of := {}
	var middles := {}
	for group: String in groups:
		middles[group] = _middle_of_all(groups[group])
		for province: Province in groups[group]:
			group_of[province.id] = group
	var result := {}
	for group: String in groups:
		var cost: Array[float] = []
		cost.resize(choices)
		cost.fill(0.0)
		for other: String in result:
			cost[result[other]] += 1.0 / maxf(middles[group].distance_squared_to(middles[other]), 1.0)
		for province: Province in groups[group]:
			for neighbour in province.neighbours:
				if result.has(group_of[neighbour]) and group_of[neighbour] != group:
					cost[result[group_of[neighbour]]] += 1.0
		result[group] = cost.find(cost.min())
	return result


static func _middle_of_all(provinces: Array) -> Vector2:
	var middle := Vector2.ZERO
	for province: Province in provinces:
		middle += province.center / provinces.size()
	return middle


func _market_color(center: String) -> Color:
	## Other centers of the same nation get other shades.
	var color: Color = state.countries[state.provinces[center].owner].color if state.provinces[center].owner != "" else Color.GRAY
	var shade := 0
	for id: String in state.markets:
		if id == center:
			break
		if state.provinces[id].owner == state.provinces[center].owner:
			shade += 1
	color.h = fposmod(color.h + 0.09 * shade, 1.0)
	return color


func _tie_color(country: String) -> Color:
	## How a nation stands to the one chosen on the map, or to the player.
	var chosen: String = state.provinces[selected_province].owner if state.provinces.has(selected_province) else ""
	if chosen == "":
		chosen = state.player
	if country == chosen:
		return Color("d8b24a")
	if WarMechanic.at_war(state, chosen, country):
		return Color("a3241d")
	if DiplomacyMechanic.has_pact(state, chosen, country, "alliance") or WarMechanic.together(state, chosen, country):
		return Color("2f5f8f")
	if SubjectMechanic.bond(state, country).get("a", "") == chosen or SubjectMechanic.bond(state, chosen).get("a", "") == country:
		return Color("7a5a94")
	if DiplomacyMechanic.has_pact(state, chosen, country, "guarantee"):
		return Color("5d9aa8")
	if not DiplomacyMechanic.pacts_between(state, chosen, country).is_empty():
		return Color("6f9a5a")
	if WarMechanic.truce_months(state, chosen, country) > 0:
		return Color("c58a4a")
	return Color("b9b09a")


func _faith_color(province: Province) -> Color:
	## The faiths there, mixed by how many follow each.
	var people := province.people_by("faith")
	if people.is_empty():
		return Color("d9d4c5")
	var color := Color.BLACK
	for faith: String in people:
		color += Color(state.faith_rules.faiths[faith].color) * (people[faith] / province.population()) if faith != "" else Color.BLACK
	color.a = 1.0
	return color


func _living_color(province: Province) -> Color:
	return Color("a8433a").lerp(Color("5f9c58"), clampf((LivingScale.average(state, province.pops) - 3.0) / 17.0, 0.0, 1.0))


func _average(province: Province, property: String) -> float:
	var total := 0.0
	for pop in province.pops:
		total += pop.get(property) * pop.size
	return total / maxf(province.population(), 1.0)


func _culture_color(province: Province) -> Color:
	## The colours of everyone living here, mixed by their numbers.
	var mixed := Color.BLACK
	var groups := province.people_by("culture")
	for culture: String in groups:
		mixed += Color(state.cultures[culture].color) * (groups[culture] / max(province.population(), 1.0))
	mixed.a = 1.0
	return mixed


# --- Roads ---

func _draw_roads() -> void:
	## From close by, roads are drawn with the towns (MapObjects). Here they get a plain line below that, so that they can still
	## be seen from far away, and dashes where one is being built.
	if state == null or _zoom < ROADS_FROM:
		return
	var width := ROAD_WIDTH / _zoom   ## Never too thin to see.
	if _zoom < ROADS_DRAWN_FROM:
		for edge: bool in [true, false]:
			for road: Dictionary in state.roads.values():
				var line := way(state.provinces[road.from], state.provinces[road.to], road.level)
				_roads.draw_polyline(line, INK if edge else ROAD_COLOR, width * 1.9 if edge else width, true)
	for country: Country in state.countries.values():
		for province in country.provinces:
			if province.public_work.get("kind", "") == "road":
				var line := way(province, state.provinces[province.public_work.to], province.public_work.get("level", 1))
				for i in range(0, line.size() - 1, 2):
					_roads.draw_line(line[i], line[i + 1], INK, maxf(0.7, width), true)


static func way(from: Province, to: Province, level := 1) -> PackedVector2Array:
	## The road or railway between two neighbours, in map units.
	return MapWays.between(from, to, level)


func _draw_seat(spot: Vector2, capital: bool) -> void:
	## A star for a capital and a square for a governor.
	var points := PackedVector2Array()
	if capital:
		for i in 10:
			points.append(spot + Vector2.UP.rotated(TAU * i / 10.0) * (9.0 if i % 2 == 0 else 4.0))
	else:
		points = PackedVector2Array([spot + Vector2(-6, -6), spot + Vector2(6, -6), spot + Vector2(6, 6), spot + Vector2(-6, 6)])
	_names.draw_colored_polygon(points, Color("f0bb3c"))
	points.append(points[0])
	_names.draw_polyline(points, INK, 1.5, true)


# --- Names ---

func _draw_names() -> void:
	_written.clear()
	_words.queue_redraw()
	if state == null:
		return
	var view := Rect2(Vector2.ZERO, size).grow(80.0)
	if _zoom >= NAMES_FROM and _names_spread != _zoom:
		_spread_names()
	_draw_zoc(view)
	if is_placing() and placement.get("origin", "") != "":
		_draw_road_preview()
	if _zoom >= MARKS_FROM or is_placing() or mode == "Supply & Defences":
		for province: Province in state.provinces.values():
			var spot := middle_of(province)
			if view.has_point(spot):
				_draw_province(province, spot)
	if _zoom >= NAMES_FROM or mode == "Sea presence":
		for tile: String in state.sea_tiles:
			var spot := to_screen(tile_middle(tile))
			if view.has_point(spot):
				_draw_tile(tile, spot)
	_draw_lakes(view)
	if mode == "Water":
		_draw_rivers(view)
	for id: String in state.claims:
		_draw_claim(middle_of(state.provinces[state.claims[id].province]), state.countries[id].color, state.claims[id].progress)
	for id: String in state.battles:
		_draw_swords(_swords_of(id))
	for id: String in state.revolts:
		_draw_rising(middle_of(state.provinces[id]) + Vector2(0, -12), state.revolts[id].gathering > 0, state.revolts[id].held)
		if state.revolts[id].target != "":
			_draw_march(middle_of(state.provinces[id]), middle_of(state.provinces[state.revolts[id].target]), state.revolts[id].leaving > 0)
	if mode == "Markets" and not is_placing():
		for id: String in state.markets:
			var spot := middle_of(state.provinces[id])
			if view.has_point(spot):
				_names.draw_circle(spot, 7.0, PAPER)
				_names.draw_arc(spot, 7.0, 0.0, TAU, 32, INK, 2.0, true)
				_names.draw_circle(spot, 3.0, INK)
				if _zoom < NAMES_FROM:
					_write(_caps, spot + Vector2(0, -20), state.provinces[id].name, 18)
	elif mode in ["Regions", "Areas"] and not is_placing():
		if _zoom < NAMES_FROM:
			_draw_groups(view)
	elif _zoom < NAMES_FROM and not is_placing():
		for country: Country in state.countries.values():
			if not country.provinces.is_empty():
				_draw_country(country)
		_draw_regions()


func _draw_zoc(view: Rect2) -> void:
	## Shows active manned fort zones of control in Supply & Defences mode, during war with units selected, or when hovering a fort.
	var show_all := mode == "Supply & Defences" or (not selected_units.is_empty() and not state.wars.is_empty())
	var hovered_fort := _hovered_id != "" and state.provinces.has(_hovered_id) and FortMechanic.is_active_fort(state, state.provinces[_hovered_id])
	if not show_all and not hovered_fort:
		return
	var forts: Array[Province] = []
	if show_all:
		var top := FortMechanic.fort_level(state)
		for province: Province in state.provinces.values():
			if province.owner != "" and province.defences >= top and FortMechanic.is_active_fort(state, province):
				var holder := WarMechanic.holder(province)
				if holder == state.player or WarMechanic.at_war(state, state.player, holder) or WarMechanic.together(state, state.player, holder):
					forts.append(province)
	elif hovered_fort:
		forts.append(state.provinces[_hovered_id])
	for fort in forts:
		var from := middle_of(fort)
		var holder := WarMechanic.holder(fort)
		var hostile := WarMechanic.at_war(state, state.player, holder)
		var tint := Color("c8281e", 0.55) if hostile else Color("d9ab4a", 0.6)
		for covered_id in FortMechanic.zoc_of(state, fort):
			if covered_id == fort.id:
				continue
			var to := middle_of(state.provinces[covered_id])
			if not view.has_point(from) and not view.has_point(to):
				continue
			_names.draw_dashed_line(from, to, tint, 2.2, 6.0)
			_names.draw_arc(to, 7.0, 0.0, TAU, 20, tint, 2.0, true)


func _draw_road_preview() -> void:
	## Draws upgradeable road links and days-saved pills from the selected road origin province.
	var origin_id: String = placement.get("origin", "")
	if not state.provinces.has(origin_id):
		return
	var origin: Province = state.provinces[origin_id]
	var links: Dictionary = placement.get("links", {})
	for target_id: String in links:
		var other: Province = state.provinces[target_id]
		var pts := way(origin, other)
		var screen_pts := PackedVector2Array()
		for p in pts:
			screen_pts.append(to_screen(p))
		_names.draw_polyline(screen_pts, INK, 5.0, true)
		_names.draw_polyline(screen_pts, Color("56c76b"), 3.0, true)
		var mid := screen_pts[screen_pts.size() / 2]
		var label: String = links[target_id].get("label", "")
		if label != "":
			_write(get_theme_default_font(), mid + Vector2(0, -10), label, 12)


func _draw_lakes(view: Rect2) -> void:
	## The name of each lake, once the lake is wide enough on the screen to carry it.
	for lake: Dictionary in state.lakes.values():
		if sqrt(lake.km2) / KM * _zoom < LAKE_NAMES_FROM:
			continue
		var spot := to_screen(Vector2(lake.center[0], lake.center[1]))
		if not view.has_point(spot):
			continue
		if _zoom >= NAMES_FROM:   ## It moves aside for the names of provinces, or is left out.
			var names: Array = lake.provinces.map(func(id: String) -> Vector2: return middle_of(state.provinces[id]))
			var shifts := [0.0, -14.0, 14.0, -26.0, 26.0].filter(func(shift: float) -> bool: return not names.any(func(name: Vector2) -> bool:
				return absf(name.x - spot.x) < 72.0 and absf(name.y - spot.y - shift) < 19.0))
			if shifts.is_empty():
				continue
			spot.y += shifts[0]
		_written.append([_font, spot + Vector2(-150, 5), lake.name, 300, 14, 4, Color(0.86, 0.94, 0.98, 0.6), SEA_LANE])


func _draw_rivers(view: Rect2) -> void:
	## How much of each river's water is used, over the middle of its course.
	for river: String in state.rivers:
		var on: Array = state.rivers[river].provinces.keys()
		var spot := middle_of(state.provinces[on[on.size() / 2]]) + Vector2(0, -30 if _zoom >= NAMES_FROM else 0)
		if not view.has_point(spot):
			continue
		var used := WaterMechanic.used(state, river)
		var words := "%d of %d" % [used, int(state.rivers[river].capacity)] if used > 0 or _zoom >= MARKS_FROM else str(int(state.rivers[river].capacity))
		if _zoom < MARKS_FROM and int(state.rivers[river].capacity) < 2 and used == 0:
			continue
		var wide := 13.0 + 3.2 * words.length()
		_names.draw_style_box(_river_box(state.low_rivers.has(river)), Rect2(spot - Vector2(wide, 10), Vector2(wide * 2.0, 20)))
		_written.append([_font, spot + Vector2(-60, 5), words, 120, 14, 0, Color.TRANSPARENT, Color.WHITE])


func _river_box(low: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("a3541d") if low else Color("23557d")
	box.set_corner_radius_all(9)
	box.border_color = PAPER
	box.set_border_width_all(1)
	return box


func _draw_fort(spot: Vector2, level: int, surrounded: bool, manned: bool, food_ratio := 1.0, days_left := 0) -> void:
	## Tiered defences: diamond (stockade), square redoubt (blockhouses), 8-point star (fort).
	## Besieged forts show a circular food-remaining arc.
	var points := PackedVector2Array()
	if level >= FortMechanic.fort_level(state):
		for i in 8:
			points.append(spot + Vector2.UP.rotated(TAU * i / 8.0) * (9.0 if i % 2 == 0 else 5.0))
		_names.draw_colored_polygon(points, Color("8a5a3c") if manned else PAPER)
	elif level == 2:
		points = PackedVector2Array([spot + Vector2(-5.5, -5.5), spot + Vector2(5.5, -5.5), spot + Vector2(5.5, 5.5), spot + Vector2(-5.5, 5.5)])
		_names.draw_colored_polygon(points, Color("a9855a"))
	else:
		points = PackedVector2Array([spot + Vector2(0, -5.5), spot + Vector2(5.5, 0), spot + Vector2(0, 5.5), spot + Vector2(-5.5, 0)])
		_names.draw_colored_polygon(points, Color("c4a87e"))
	points.append(points[0])
	_names.draw_polyline(points, INK, 1.5, true)
	if surrounded:
		_names.draw_arc(spot, 12.5, 0.0, TAU, 28, Color(INK, 0.45), 3.0, true)
		var ring_col := Color("c8281e") if food_ratio < 0.35 else Color("f0bb3c")
		_names.draw_arc(spot, 12.5, -TAU / 4.0, -TAU / 4.0 + TAU * clampf(food_ratio, 0.03, 1.0), 28, ring_col, 2.5, true)
		if _zoom >= NAMES_FROM and days_left > 0:
			_write(get_theme_default_font(), spot + Vector2(22, 0), "%dd" % days_left, 11)


func _draw_occupation_ring(spot: Vector2, progress: float, color: Color) -> void:
	## Circular progress ring while an enemy occupies an unfortified province.
	var center := spot + Vector2(32, -8)
	_names.draw_circle(center, 9.0, PAPER)
	_names.draw_arc(center, 8.0, 0.0, TAU, 24, Color(INK, 0.35), 3.0, true)
	_names.draw_arc(center, 8.0, -TAU / 4.0, -TAU / 4.0 + TAU * clampf(progress, 0.04, 1.0), 24, color, 3.0, true)
	if _zoom >= NAMES_FROM:
		_write(get_theme_default_font(), center + Vector2(0, 14), "%d%%" % roundi(progress * 100.0), 10)


func _draw_province(province: Province, spot: Vector2) -> void:
	var named := _zoom >= NAMES_FROM
	var top_fort := FortMechanic.fort_level(state)
	var plate := name_spot(province) if named else spot
	if province.owner != "" and province.defences > 0:
		var show_lower: bool = named or mode == "Supply & Defences" or (is_placing() and placement.get("id", "") == "defences")
		if province.defences >= top_fort or show_lower:
			var manned := province.defences >= top_fort and not FortMechanic.garrison_of(state, province).is_empty()
			var y_off := 36.0 if named else 0.0
			_draw_fort(plate + Vector2(0, y_off), province.defences, manned and province.siege_by != "", manned, province.fort_food, FortMechanic.food_days(state, province) if manned else 0)
	if province.siege_by != "" and province.siege > 0.01 and (province.defences < top_fort or FortMechanic.garrison_of(state, province).is_empty()):
		var col: Color = state.countries[province.siege_by].color if state.countries.has(province.siege_by) else Color("c8281e")
		_draw_occupation_ring(spot, province.siege, col)
	if _zoom >= MARKS_FROM and _has_seat(province):
		var beside := _font.get_string_size(province.name, HORIZONTAL_ALIGNMENT_LEFT, -1, _name_size(province)).x / 2.0 + 13.0
		_draw_seat(plate + (Vector2(-beside, -8) if named else Vector2(0, -16)), not province.has_seat)
	if is_placing():
		var cell: Dictionary = placement.get("states", {}).get(province.id, {})
		var label: String = cell.get("label", "")
		if named:
			_write(_font, plate + Vector2(0, -7), province.name, _name_size(province) - 1)
		if label != "" and (named or cell.get("status", "") in ["eligible", "link", "origin"] and _zoom >= MARKS_FROM):
			_write(get_theme_default_font(), plate + Vector2(0, 10 if named else 0), label, 12)
		return
	if named:
		_write(_font, plate + Vector2(0, -7), province.name, _name_size(province))
		if mode == "Available workforce":
			if province.owner != "":
				_write(get_theme_default_font(), plate + Vector2(0, 10), "%s available" % Style.number(_available.get(province.id, 0.0)), 12)
		elif mode == "Supply & Defences":
			var line := supply_line_at(province.id)
			if line >= 0.0:
				_write(get_theme_default_font(), plate + Vector2(0, 10), "%d%% supply" % roundi(line * 100.0), 12)
		elif mode == "Strategic ground":
			var def_pct := roundi((float(state.war_rules.land.ground.get(province.ground, 1.0)) - 1.0) * 100.0)
			var tag := ("+%d%% def" % def_pct if def_pct > 0 else "Open") + (" · Choke" if FortMechanic.is_chokepoint(state, province) else "")
			_write(get_theme_default_font(), plate + Vector2(0, 10), tag, 12)
		elif province.population() > 0.0:
			_write(get_theme_default_font(), plate + Vector2(0, 10), Style.number(province.population()), 12)


func _has_seat(province: Province) -> bool:
	## Of a nation or a governor. A star or a square stands beside its name.
	return province.has_seat or (province.owner != "" and state.countries[province.owner].capital == province.id)


func _name_size(province: Province) -> int:
	return (17 if province.owner != "" else 14) - (3 if _zoom < 3.2 else 0)


func _draw_tile(tile: String, spot: Vector2) -> void:
	var start := spot + Vector2(-150, 5)
	_written.append([_font, start, state.sea_tiles[tile].name, 300, 15, 4, Color(0.86, 0.94, 0.98, 0.6), SEA_LANE])


func _draw_swords(middle: Vector2) -> void:
	## A battle.
	_names.draw_circle(middle, SWORDS_SIZE, PAPER)
	_names.draw_arc(middle, SWORDS_SIZE, 0.0, TAU, 32, Color("c8281e"), 2.0, true)
	for side: float in [-1.0, 1.0]:
		_names.draw_line(middle + Vector2(7 * side, -7), middle + Vector2(-7 * side, 7), INK, 2.5, true)
		_names.draw_line(middle + Vector2(-6 * side, 1), middle + Vector2(-1 * side, 6), INK, 2.0, true)


func _draw_rising(foot: Vector2, gathering: bool, held: bool) -> void:
	## A red flag over a province in revolt. It is still plain while the rising is being prepared, and stands on a red disc once they hold it.
	if held:
		_names.draw_circle(foot, 9.0, INK)
		_names.draw_circle(foot, 7.0, Color("c8281e"))
	_names.draw_line(foot, foot + Vector2(0, -30), INK, 3.0)
	_names.draw_colored_polygon(PackedVector2Array([foot + Vector2(1, -30), foot + Vector2(27, -23), foot + Vector2(1, -14)]), PAPER if gathering else Color("c8281e"))
	_names.draw_polyline(PackedVector2Array([foot + Vector2(1, -30), foot + Vector2(27, -23), foot + Vector2(1, -14)]), Color("c8281e") if gathering else INK, 2.5 if gathering else 1.5)


func _draw_march(from: Vector2, to: Vector2, preparing: bool) -> void:
	## A red arrow to the province rebels march on. It is broken while they prepare.
	var along := (to - from).normalized()
	var start := from + along * 24.0
	var tip := to - along * 16.0
	var neck := tip - along * 16.0
	for wide: float in [8.0, 5.0]:
		var color := INK if wide > 6.0 else Color("c8281e")
		if preparing:
			_names.draw_dashed_line(start, neck, color, wide, 14.0)
		else:
			_names.draw_line(start, neck, color, wide)
	var side := along.orthogonal() * 11.0
	var head := PackedVector2Array([tip, neck + side, neck - side])
	_names.draw_colored_polygon(head, Color("c8281e"))
	head.append(tip)
	_names.draw_polyline(head, INK, 1.5)


func _draw_claim(spot: Vector2, color: Color, progress: float) -> void:
	## A ring in the colours of the nation that claims this land. It closes as the claim nears its end.
	var middle := spot + Vector2(-34, -10)
	_names.draw_circle(middle, 10.0, PAPER)
	_names.draw_arc(middle, 9.0, 0.0, TAU, 32, INK, 6.0, true)
	_names.draw_arc(middle, 9.0, -TAU / 4.0, -TAU / 4.0 + TAU * clampf(progress, 0.03, 1.0), 32, color, 4.0, true)


func _draw_country(country: Country) -> void:
	## Written across the largest connected part of the country.
	var land := _largest_part(country)
	var middle := Vector2.ZERO
	var box := Rect2(land[0].center, Vector2.ZERO)
	for province in land:
		middle += province.center / land.size()
		box = box.expand(province.center)
	var words := country.map_name
	var font_size := clampi(int((box.size.x + 90.0) * _zoom / words.length() * 1.9), 15, 34)
	var shift := -12.0 if _zoom >= MARKS_FROM else 0.0
	if land.size() == 1:
		shift = 18.0 + 8.0 * _zoom   ## Too small to write on, so the name goes underneath.
	_write(_caps, to_screen(lifted(middle)) + Vector2(0, shift), words, font_size)


func _draw_groups(view: Rect2) -> void:
	## The name of every region or area, the largest first. A name with another in its way is left out until the player looks closer.
	var groups := {}
	for province: Province in state.provinces.values():
		groups.get_or_add(state.areas[province.area].region if mode == "Regions" else province.area, []).append(province)
	var order := groups.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return groups[a].size() > groups[b].size())
	var font_size := clampi(int(22.0 * _zoom), 13, 26) if mode == "Regions" else clampi(int(13.0 * _zoom), 12, 19)
	var taken: Array[Rect2] = []
	for id: String in order:
		var spot := to_screen(lifted(_middle_of_all(groups[id])))
		if not view.has_point(spot):
			continue
		var words: String = state.regions[id].name if mode == "Regions" else state.areas[id].name
		var start := spot + Vector2(-200, font_size * 0.33)
		var box := _box_of(_font, start, words, 400, font_size)
		if taken.any(func(other: Rect2) -> bool: return box.intersects(other)):
			continue
		taken.append(box)
		_written.append([_font, start, words, 400, font_size, 4, Color(PAPER, 0.7), INK])


func _draw_regions() -> void:
	## Wild regions are named in the middle of their land without a state, unless most of the region is settled
	## or another name is in the way.
	var spots := {}
	var settled := {}
	for province: Province in state.provinces.values():
		var region: String = state.areas[province.area].region
		if province.owner == "":
			spots.get_or_add(region, []).append(province.center)
		else:
			settled[region] = settled.get(region, 0) + 1
	for region: String in spots:
		if settled.get(region, 0) * 2 > spots[region].size():
			continue
		var middle := Vector2.ZERO
		for spot: Vector2 in spots[region]:
			middle += spot / spots[region].size()
		var font_size := clampi(int(17.0 * _zoom), 11, 20)
		var start := to_screen(lifted(middle)) + Vector2(-200, font_size * 0.33)
		var box := _box_of(_font, start, state.regions[region].name, 400, font_size)
		if not _written.any(func(line: Array) -> bool: return box.intersects(_box_of(line[0], line[1], line[2], line[3], line[4]))):
			_written.append([_font, start, state.regions[region].name, 400, font_size, 4, Color(PAPER, 0.6), Color(INK, 0.72)])


static func _box_of(font: Font, start: Vector2, text: String, width: float, font_size: int) -> Rect2:
	## The room that a line of centred lettering takes on screen.
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return Rect2(start + Vector2((width - wide) / 2.0, -font_size), Vector2(wide, font_size * 1.3))


func _largest_part(country: Country) -> Array[Province]:
	var seen := {}
	var best: Array[Province] = []
	for start in country.provinces:
		if seen.has(start):
			continue
		var part: Array[Province] = [start]
		seen[start] = true
		var next := 0
		while next < part.size():
			for neighbour in part[next].neighbours:
				var place: Province = state.provinces[neighbour]
				if place.owner == country.id and not seen.has(place):
					seen[place] = true
					part.append(place)
			next += 1
		if part.size() > best.size():
			best = part
	return best


func _write(font: Font, middle: Vector2, text: String, font_size: int) -> void:
	var start := middle + Vector2(-200, font_size * 0.33)
	_written.append([font, start, text, 400, font_size, 5, PAPER, INK])


func _draw_words() -> void:
	for line in _written:
		_words.draw_string_outline(line[0], line[1], line[2], HORIZONTAL_ALIGNMENT_CENTER, line[3], line[4], line[5], line[6])
		_words.draw_string(line[0], line[1], line[2], HORIZONTAL_ALIGNMENT_CENTER, line[3], line[4], line[7])
