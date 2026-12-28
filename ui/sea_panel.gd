class_name SeaPanel
extends VBoxContainer
## The selected sea tile: which nations have presence there, its coasts and the ships in it.

signal tile_chosen(tile: String)
signal unit_chosen(unit: int)

var state: GameState
var tile := ""
var _title := Style.label("", Style.TEXT, 22)
var _about := Style.wrapped("", Style.TEXT)
var _presence := GridContainer.new()
var _coasts := Style.wrapped("", Style.TEXT)
var _ships := VBoxContainer.new()
var _yours := GridContainer.new()

const COLUMNS := 3        ## Nations side by side in the lists.
const SMALL := 14


func _init() -> void:
	add_child(_title)
	add_child(_about)
	add_child(Style.heading("Presence"))
	for grid: GridContainer in [_presence, _yours]:
		grid.columns = COLUMNS if grid == _presence else 2
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 0)
	add_child(_presence)
	add_child(Style.heading("Coasts"))
	add_child(_coasts)
	add_child(Style.heading("Ships here"))
	add_child(_ships)
	add_child(Style.heading("Where you have presence"))
	add_child(_yours)


static func leader(world: GameState, sea: String) -> String:
	## The nation with the most presence in a tile, or "" where nobody has any to speak of.
	var best := ""
	var most := 0.02
	for country: String in world.countries:
		var share := PresenceMechanic.of(world, country, sea)
		if share > most:
			most = share
			best = country
	return best


func refresh() -> void:
	if tile == "":
		tile = Seas.port(state, state.countries[state.player].capital)
		if tile == "":
			tile = state.sea_tiles.keys()[0]
	_title.text = state.sea_tiles[tile].name
	var mine := PresenceMechanic.of(state, state.player, tile)
	_about.text = "Your officials cross this water at %d%% of an ordinary ship's speed." % roundi(100.0 / PresenceMechanic.slowness(state, state.player, tile))
	_about.tooltip_text = "Each nation has its own presence, from 0 to 100%. It comes from harbour works on nearby coasts, their people and merchants, and ships on patrol. Only nations at war cut each other's presence.\nWithout presence officials travel at 33% of an ordinary ship's speed, and with full presence at 125%."
	_about.mouse_filter = Control.MOUSE_FILTER_PASS

	Style.clear(_presence)
	var least: float = state.rules.seas.listed_from
	var nations := state.countries.keys().filter(func(id: String) -> bool: return PresenceMechanic.of(state, id, tile) >= (0.005 if id == state.player else least))
	nations.sort_custom(func(a: String, b: String) -> bool: return PresenceMechanic.of(state, a, tile) > PresenceMechanic.of(state, b, tile))
	for id: String in nations:
		_presence.add_child(_entry(state.countries[id], PresenceMechanic.of(state, id, tile)))
	if nations.is_empty():
		_presence.add_child(Style.label("No nation has %d%% presence here." % roundi(least * 100.0), Style.QUIET))

	var coasts: Array[String] = []
	for id: String in state.sea_tiles[tile].coasts:
		var owner: String = state.provinces[id].owner
		coasts.append("%s (%s%s)" % [state.provinces[id].name, state.countries[owner].map_name if owner != "" else "no state",
			", " + Seas.harbour(state, id).name if state.provinces[id].harbour > 0 else ""])
	_coasts.text = ", ".join(coasts) + "." if not coasts.is_empty() else "Open sea."

	Style.clear(_ships)
	for unit: ArmyUnit in state.units.values():
		if unit.tile != tile:
			continue
		if unit.country == state.player:
			var id := unit.id
			_ships.add_child(Style.button(unit.name, func() -> void: unit_chosen.emit(id)))
		else:
			_ships.add_child(Style.label("%s, of %s" % [unit.name, state.countries[unit.country].name]))
	if _ships.get_child_count() == 0:
		_ships.add_child(Style.label("None.", Style.QUIET))

	Style.clear(_yours)
	var held := state.sea_tiles.keys().filter(func(id: String) -> bool: return PresenceMechanic.of(state, state.player, id) >= 0.05)
	held.sort_custom(func(a: String, b: String) -> bool: return PresenceMechanic.of(state, state.player, a) > PresenceMechanic.of(state, state.player, b))
	for id: String in held:
		var button := Style.small(Style.button("%s  %d%%" % [state.sea_tiles[id].name, roundi(PresenceMechanic.of(state, state.player, id) * 100.0)], func() -> void: tile_chosen.emit.call_deferred(id)))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.clip_text = true
		button.tooltip_text = button.text
		button.custom_minimum_size.x = 230
		_yours.add_child(button)


func _entry(country: Country, share: float) -> Control:
	## One nation in the list: its colour, its name and its presence. The player's stands on a dark band.
	var ours := country.id == state.player
	var box := StyleBoxFlat.new()
	box.bg_color = Style.ACCENT if ours else Color.TRANSPARENT
	box.set_content_margin_all(1)
	box.content_margin_right = 5
	var band := PanelContainer.new()
	band.add_theme_stylebox_override("panel", box)
	band.size_flags_horizontal = SIZE_EXPAND_FILL
	band.custom_minimum_size.x = 150
	band.tooltip_text = "%s: %d%%" % [country.name, roundi(share * 100.0)]
	var row := Style.swatch(country.color, country.map_name)
	var name_label: Label = row.get_child(row.get_child_count() - 1)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	var figure := Style.label("%d%%" % roundi(share * 100.0))
	row.add_child(figure)
	for text: Label in [name_label, figure]:
		text.add_theme_font_size_override("font_size", SMALL)
		text.add_theme_color_override("font_color", Style.LIGHT if ours else Style.TEXT)
	band.add_child(row)
	return band
