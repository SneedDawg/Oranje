class_name MapTooltip
extends PanelContainer
## Floating ledger card that follows the pointer on the map, showing strategic geography,
## active map-mode figures, ongoing works, march preview warnings, and building placement details.
## Changes nothing in the game.

const DELAY := 0.10       ## Seconds before the card appears in ordinary map browsing.
const MAX_WIDTH := 330.0
const OFFSET := Vector2(18.0, 18.0)

var state: GameState
var map: MapView

var _box := VBoxContainer.new()
var _title := Style.label("", Style.TEXT, 17)
var _subtitle := Style.wrapped("", Style.QUIET)
var _geo := Style.wrapped("", Style.TEXT)
var _mode_line := Style.wrapped("", Style.ACCENT)
var _works := Style.wrapped("", Style.QUIET)
var _extra := Style.wrapped("", Style.TEXT)
var _warning := Style.wrapped("", Style.BAD)

var _province := ""
var _tile := ""
var _mouse := Vector2.ZERO
var _wait := 0.0
var _shown := false


func _init() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 20
	add_theme_stylebox_override("panel", SkinBox.make("tip", Vector2(12, 12), Vector2(10, 8)))
	_box.mouse_filter = MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 4)
	_box.custom_minimum_size.x = 220.0
	add_child(_box)
	for label: Label in [_title, _subtitle, _geo, _mode_line, _works, _extra, _warning]:
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.custom_minimum_size.x = MAX_WIDTH
		_box.add_child(label)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func point_at(pos: Vector2, province_id: String, tile_id: String) -> void:
	_mouse = pos
	if province_id == "" and tile_id == "":
		clear()
		return
	var changed := province_id != _province or tile_id != _tile
	_province = province_id
	_tile = tile_id
	if changed:
		_wait = 0.0
		var instant: bool = map != null and (map.is_placing() or not map.selected_units.is_empty())
		if instant:
			_rebuild()
			_shown = true
			visible = true
		else:
			_shown = false
			visible = false
	if visible:
		_reposition()


func refresh() -> void:
	## Rebuilds text in place if the tooltip is currently shown (e.g. after a build click or month tick).
	if state == null or map == null or (_province == "" and _tile == ""):
		clear()
		return
	if _shown:
		_rebuild()
		_reposition()


func clear() -> void:
	_province = ""
	_tile = ""
	_shown = false
	visible = false


func _process(delta: float) -> void:
	if state == null or map == null or (_province == "" and _tile == "") or _shown:
		return
	_wait += delta
	if _wait >= DELAY:
		_rebuild()
		_shown = true
		visible = true
		_reposition()


func _reposition() -> void:
	reset_size()
	var card_size := get_combined_minimum_size()
	var bounds := map.size
	var pos := _mouse + OFFSET
	if pos.x + card_size.x > bounds.x - 8.0:
		pos.x = _mouse.x - card_size.x - 14.0
	if pos.y + card_size.y > bounds.y - 8.0:
		pos.y = _mouse.y - card_size.y - 14.0
	position = Vector2(clampf(pos.x, 8.0, maxf(8.0, bounds.x - card_size.x - 8.0)),
		clampf(pos.y, 8.0, maxf(8.0, bounds.y - card_size.y - 8.0)))


func _set_line(label: Label, text: String, color := Color.TRANSPARENT) -> void:
	label.text = text
	label.visible = text != ""
	if color != Color.TRANSPARENT:
		label.add_theme_color_override("font_color", color)


func _rebuild() -> void:
	if _province != "" and state.provinces.has(_province):
		_show_province(state.provinces[_province])
	elif _tile != "" and state.sea_tiles.has(_tile):
		_show_tile(_tile)
	else:
		clear()


func _show_tile(tile: String) -> void:
	var info: Dictionary = state.sea_tiles[tile]
	_set_line(_title, info.name)
	var leader := SeaPanel.leader(state, tile)
	var mine := PresenceMechanic.of(state, state.player, tile)
	var sub := "Sea tile · Your presence %d%%" % roundi(mine * 100.0)
	if leader != "":
		sub += " · Led by %s (%d%%)" % [state.countries[leader].name, roundi(PresenceMechanic.of(state, leader, tile) * 100.0)]
	_set_line(_subtitle, sub)
	var ships := 0
	var enemy_ships := 0
	for unit: ArmyUnit in state.units.values():
		if unit.tile == tile and NavyMechanic.is_ship(state, unit):
			ships += 1
			if WarMechanic.at_war(state, state.player, unit.country):
				enemy_ships += 1
	var geo := ""
	if ships > 0:
		geo = "%d warship%s at sea here" % [ships, "" if ships == 1 else "s"]
		if enemy_ships > 0:
			geo += " (%d hostile)" % enemy_ships
		geo += "."
	_set_line(_geo, geo)
	_set_line(_mode_line, "")
	_set_line(_works, "")
	_set_line(_extra, "")
	var warn := "Blockaded against your ships." if NavyMechanic.is_blockaded(state, state.player, tile) else ""
	_set_line(_warning, warn, Style.BAD)


func _show_province(province: Province) -> void:
	var owner_text := String(state.countries[province.owner].name) if province.owner != "" else "No state"
	if province.occupier != "":
		owner_text += " (occupied by %s)" % state.countries[province.occupier].name
	_set_line(_title, "%s — %s" % [province.name, owner_text])
	var area_name: String = state.areas[province.area].name
	var pop_text := "%s people" % Style.number(province.population()) if province.population() > 0.0 else "Uninhabited"
	_set_line(_subtitle, "%s · %s · %s land" % [area_name, pop_text, province.worth])

	# Strategic geography line
	var geo_parts: Array[String] = []
	var def_bonus := roundi((float(state.war_rules.land.ground.get(province.ground, 1.0)) - 1.0) * 100.0)
	var ground_slow: float = float(state.public_works.travel.ground.get(province.ground, 1.0))
	var ground_str := province.ground.replace("_", " ").capitalize()
	if def_bonus > 0:
		ground_str += " (+%d%% def" % def_bonus
		if ground_slow > 1.05:
			ground_str += ", %.1f× march" % ground_slow
		ground_str += ")"
	elif ground_slow > 1.05:
		ground_str += " (%.1f× march)" % ground_slow
	if FortMechanic.is_chokepoint(state, province):
		ground_str += " · Chokepoint"
	geo_parts.append(ground_str)

	if state.river_at.has(province.id):
		var r_names: Array[String] = []
		for r: String in state.river_at[province.id]:
			r_names.append(state.rivers[r].name)
		var r_str := "River: %s" % ", ".join(r_names)
		if float(state.water_rules.river_power) > 0.0:
			r_str += " (waterpower +%d%%)" % roundi(float(state.water_rules.river_power) * 100.0)
		geo_parts.append(r_str)

	if Routes.is_coast(state, province.id):
		var h_name: String = Seas.harbour(state, province.id).name
		var h_str := "Coast: %s" % h_name
		var hub := TradeWorksMechanic.hub_carries(state, province)
		if hub > 0.005:
			h_str += " (hub +%d%% carry)" % roundi(hub * 100.0)
		geo_parts.append(h_str)

	if province.defences > 0:
		var def_name: String = FortMechanic.level(state, province).name
		if province.defences >= FortMechanic.fort_level(state):
			var garrison := FortMechanic.garrison_of(state, province)
			if garrison.is_empty():
				geo_parts.append("%s (empty)" % def_name)
			else:
				var guarded := FortMechanic.zoc_of(state, province).size() - 1
				var f_str := "%s (%d garrison, guards %d)" % [def_name, roundi(FortMechanic.men_in(garrison)), guarded]
				if province.siege_by != "":
					f_str += " · Besieged (%d days food)" % FortMechanic.food_days(state, province)
				geo_parts.append(f_str)
		else:
			geo_parts.append("%s (%d days to occupy)" % [def_name, roundi(BattleMechanic.days_to_take(state, province))])
	elif province.siege_by != "" and province.siege > 0.0:
		geo_parts.append("Occupation: %d%% (%s)" % [roundi(province.siege * 100.0), state.countries[province.siege_by].name])

	_set_line(_geo, "\n".join(geo_parts))

	# Active map-mode figure
	_set_line(_mode_line, _mode_text(province))

	# Ongoing construction
	_set_line(_works, _construction_text(province))

	# Contextual footer: Building placement OR army march preview
	var extra_text := ""
	var warn_text := ""
	if map.is_placing():
		var tip := map.placement_tooltip(province.id)
		extra_text = tip.get("info", "")
		warn_text = tip.get("warning", "")
		_set_line(_extra, extra_text, Style.GOOD if tip.get("eligible", false) else Style.TEXT)
		_set_line(_warning, warn_text, Style.BAD)
	else:
		var preview := map.march_preview_info(province.id)
		if not preview.is_empty():
			extra_text = preview.get("info", "")
			warn_text = preview.get("warning", "")
		elif province.owner != "" and province.owner != state.player:
			var zoc := map.hostile_zoc_for(province.id)
			if not zoc.is_empty():
				warn_text = "Guarded by enemy fort of %s." % state.provinces[zoc[0]].name
		_set_line(_extra, extra_text, Style.TEXT)
		_set_line(_warning, warn_text, Style.BAD)


func _mode_text(province: Province) -> String:
	match map.mode:
		"Control":
			if province.owner == "":
				return ""
			return "Control: %d%% (heading for %d%%)" % [roundi(province.control * 100.0), roundi(province.control_target * 100.0)]
		"Supply & Defences":
			var line := map.supply_line_at(province.id)
			if line >= 0.0:
				return "Your army supply line here: %d%%" % roundi(line * 100.0)
			if province.owner != "" and WarMechanic.at_war(state, state.player, province.owner):
				return "Supply line: 0%% (cut off or out of reach)"
			return ""
		"Strategic ground":
			var score := FortMechanic.chokepoint_score(state, province)
			var harsh: float = float(state.war_rules.land.harsh_ground_supply.get(province.ground, 0.0))
			var txt := "Chokepoint value: %.2f" % score
			if harsh > 0.0:
				txt += " · Harsh ground supply drain -%d%%" % roundi(harsh * 100.0)
			return txt
		"Markets":
			if state.markets.has(province.market):
				var market := state.market_at(province)
				return "Market: %s · Access %d%% (%d days)" % [state.provinces[market.center].name, roundi(MarketAreaMechanic.access(state, province) * 100.0), roundi(MarketAreaMechanic.days_to(market, province))]
		"Food":
			if province.owner != "":
				var months := FoodMechanic.months_stored(state, province) + FoodMechanic.months_in_granary(state, province)
				return "Food stored: %.1f months (barns & area granary)" % months
		"Available workforce":
			if province.owner != "":
				return "Available workforce: %s" % Style.number(WorkMechanic.available(state, province))
		"Water":
			var near := WaterMechanic.rivers_near(state, province.id)
			if not near.is_empty():
				var r := near[0]
				return "River %s: %d of %d water used" % [state.rivers[r].name, WaterMechanic.used(state, r), int(state.rivers[r].capacity)]
		"Living standard":
			if not province.pops.is_empty():
				var avg := LivingScale.average(state, province.pops)
				return "Living standard: %s (%.1f)" % [LivingScale.text(state, avg), avg]
		"Militancy":
			if not province.pops.is_empty():
				return "Average militancy: %.1f" % _avg(province, "militancy")
		"Consciousness":
			if not province.pops.is_empty():
				return "Average consciousness: %.1f" % _avg(province, "consciousness")
		"Institutions":
			return "%s: %d%%" % [state.institution_rules.institutions[map.institution].name, roundi(state.held.get(province.area, {}).get(map.institution, 0.0) * 100.0)]
		"Fields":
			return "Fields cleared: %d%% · Improved: %d%%" % [roundi(province.land.fields * 100.0), roundi(province.land.improved * 100.0)]
	return ""


func _avg(province: Province, prop: String) -> float:
	var total := 0.0
	for pop in province.pops:
		total += float(pop.get(prop)) * pop.size
	return total / maxf(province.population(), 1.0)


func _construction_text(province: Province) -> String:
	var lines: Array[String] = []
	if not province.public_work.is_empty():
		var pw := province.public_work
		var name: String = PublicWorksMechanic.rules_of(state, pw).name
		if pw.kind == "road":
			name += " to %s" % state.provinces[pw.to].name
		var pct := roundi(100.0 * (1.0 - pw.labour / maxf(pw.labour_total, 1.0)))
		var stalled: bool = pw.months > 0 and pw.get("crew", 0.0) <= 0.0
		lines.append("Building: %s (%d%%%s)" % [name, pct, ", stalled" if stalled else ""])
	for project in province.construction:
		if project.job == "clearing":
			lines.append("Clearing land (%d days left)" % int(project.days_left))
		elif project.job in EstateBuildingMechanic.KINDS:
			lines.append("Estate building (%d days left)" % int(project.days_left))
		else:
			var bname := MethodMechanic.building_name(state, project.job, province)
			lines.append("Building: %s (%d days left)" % [bname, int(project.days_left)])
	return "\n".join(lines)
