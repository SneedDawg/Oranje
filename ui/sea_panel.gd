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


func _init() -> void:
	add_child(_title)
	add_child(_about)
	add_child(Style.heading("Presence"))
	_presence.columns = 2
	Style.ledger(_presence, false)
	add_child(_presence)
	add_child(Style.heading("Coasts"))
	add_child(_coasts)
	add_child(Style.heading("Ships here"))
	add_child(_ships)
	add_child(Style.heading("Where you have presence"))
	_yours.columns = 2
	Style.ledger(_yours, false)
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
	_about.text = "You have %d%% presence here. Your control crosses this water at %d%% of an ordinary ship's speed. Presence comes from harbour works on nearby coasts, and from their people and merchants. Rivals in the same water cut it." % [
		roundi(mine * 100.0), roundi(100.0 / PresenceMechanic.slowness(state, state.player, tile))]

	Style.clear(_presence)
	var nations := state.countries.keys().filter(func(id: String) -> bool: return PresenceMechanic.of(state, id, tile) >= 0.01)
	nations.sort_custom(func(a: String, b: String) -> bool: return PresenceMechanic.of(state, a, tile) > PresenceMechanic.of(state, b, tile))
	for id: String in nations:
		_presence.add_child(Style.label(state.countries[id].name, Style.ACCENT if id == state.player else Style.TEXT))
		_presence.add_child(Style.label("%d%%" % roundi(PresenceMechanic.of(state, id, tile) * 100.0)))
	if nations.is_empty():
		_presence.add_child(Style.label("Nobody rules these waters.", Style.QUIET))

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
		var button := Style.button(state.sea_tiles[id].name, func() -> void: tile_chosen.emit.call_deferred(id))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		_yours.add_child(button)
		_yours.add_child(Style.label("%d%%" % roundi(PresenceMechanic.of(state, state.player, id) * 100.0)))
