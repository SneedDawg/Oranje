class_name BuildDrawer
extends PanelContainer
## Macro-builder drawer anchored on the left side of the map.
## Pick a workshop, mine, area building, fortification, harbour, road, or trade work to colour-code eligible
## provinces directly on the map by suitability, inspect a sorted list of best sites, and click on the map to build.
## Never changes the game state itself: all orders go out through the "order" signal.

signal order(action: Callable)
signal placement_changed(data: Dictionary)
signal place_wanted(province: String)
signal closed

const WIDTH := 348.0
const TOP_SITES := 24
const CATEGORIES := ["Works & Mines", "State & Area", "War & Coast", "Roads & Trade"]

var state: GameState

var _category := "Works & Mines"
var _kind := ""          ## "work", "state_farm", "public", "trade", "road"
var _selected := ""      ## Job id, public work kind, or trade work kind.
var _road_origin := ""   ## Origin province chosen during 2-click road placement.
var _placement := {}     ## Current overlay dictionary sent to MapView.

var _cat_buttons := {}
var _items_box := VBoxContainer.new()
var _summary := Style.wrapped("", Style.QUIET)
var _legend := Style.wrapped("Green: ready · Gold: best site · Amber: building · Slate: built · Right-click or Esc: close.", Style.QUIET)
var _sites_title := Style.heading("Best sites")
var _sites_table := GridContainer.new()
var _sites_scroll := ScrollContainer.new()


func _init() -> void:
	visible = false
	custom_minimum_size.x = WIDTH
	_legend.add_theme_font_size_override("font_size", 13)
	add_theme_stylebox_override("panel", Style.card())
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var top := HBoxContainer.new()
	var title := Style.label("Build on map", Style.TEXT, 20)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(title)
	var shut := Style.small(Style.button("Close", close))
	shut.tooltip_text = "Close build mode (B or Escape)"
	top.add_child(shut)
	root.add_child(top)

	var cats := HBoxContainer.new()
	cats.add_theme_constant_override("separation", 4)
	var group := ButtonGroup.new()
	for cat: String in CATEGORIES:
		var short := cat.split(" ")[0]
		var btn := Style.small(Style.button(short, func() -> void:
			_category = cat
			_selected = ""
			_kind = ""
			_road_origin = ""
			refresh()))
		btn.toggle_mode = true
		btn.button_group = group
		btn.button_pressed = cat == _category
		btn.tooltip_text = cat
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		_cat_buttons[cat] = btn
		cats.add_child(btn)
	root.add_child(cats)

	var items_scroll := ScrollContainer.new()
	items_scroll.custom_minimum_size.y = 175.0
	items_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_items_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_items_box.add_theme_constant_override("separation", 3)
	items_scroll.add_child(_items_box)
	root.add_child(items_scroll)

	root.add_child(_summary)
	root.add_child(_legend)
	root.add_child(_sites_title)

	_sites_table.columns = 4
	_sites_table.size_flags_horizontal = SIZE_EXPAND_FILL
	Style.ledger(_sites_table, false, 6)
	_sites_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_sites_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sites_scroll.add_child(_sites_table)
	root.add_child(_sites_scroll)


func open() -> void:
	visible = true
	_road_origin = ""
	refresh()


func close() -> void:
	if not visible and _placement.is_empty():
		return
	visible = false
	_road_origin = ""
	_placement = {}
	placement_changed.emit({})
	closed.emit()


func refresh() -> void:
	if state == null or not visible:
		return
	var country: Country = state.countries[state.player]
	var items := _items_for(country, _category)
	if _selected == "" or not items.any(func(it: Dictionary) -> bool: return it.id == _selected and it.kind == _kind):
		if not items.is_empty():
			_kind = items[0].kind
			_selected = items[0].id
		else:
			_kind = ""
			_selected = ""
	_rebuild_items(items)
	_rebuild_placement(country)


func handle_map_click(province_id: String, shift: bool) -> void:
	if state == null or not visible or _selected == "":
		return
	if _kind == "road":
		_click_road(province_id)
		return
	_build_at(province_id, shift)


func _click_road(province_id: String) -> void:
	var cell: Dictionary = _placement.get("states", {}).get(province_id, {})
	if _road_origin != "" and cell.get("status", "") == "link":
		var from_id := _road_origin
		_road_origin = ""
		order.emit(func() -> String:
			return Sounds.play_if_done(Commands.build_road(state, state.player, from_id, province_id), "build_start"))
		return
	if state.provinces[province_id].owner == state.player and state.provinces[province_id].public_work.is_empty():
		if _road_origin == province_id:
			_road_origin = ""
		else:
			_road_origin = province_id
		Sounds.play("click")
		_rebuild_placement(state.countries[state.player])
	else:
		Sounds.play("refused")


func _build_at(province_id: String, shift: bool) -> void:
	var kind := _kind
	var target_id := _selected
	match kind:
		"work":
			var levels := maxi(1, Commands.most_levels(state, state.provinces[province_id], target_id)) if shift else 1
			order.emit(func() -> String:
				return Sounds.play_if_done(Commands.build(state, state.player, province_id, target_id, levels), "build_start"))
		"state_farm":
			var levels := int(StateFarmMechanic.rules(state).most_levels) if shift else 1
			order.emit(func() -> String:
				return Sounds.play_if_done(Commands.build_state_farm(state, state.player, province_id, levels), "build_start"))
		"public":
			match target_id:
				"granary":
					order.emit(func() -> String: return Sounds.play_if_done(Commands.build_granary(state, state.player, province_id), "build_start"))
				"defences":
					order.emit(func() -> String: return Sounds.play_if_done(Commands.build_defences(state, state.player, province_id), "build_start"))
				"harbour":
					order.emit(func() -> String: return Sounds.play_if_done(Commands.build_harbour(state, state.player, province_id), "build_start"))
				"governor":
					order.emit(func() -> String: return Sounds.play_if_done(Commands.found_governor(state, state.player, province_id), "build_start"))
		"trade":
			order.emit(func() -> String:
				return Sounds.play_if_done(Commands.build_trade_work(state, state.player, province_id, target_id), "build_start"))


# --- Building list ---

func _items_for(country: Country, category: String) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	match category:
		"Works & Mines":
			for job: String in state.jobs:
				var entry: Dictionary = state.jobs[job]
				if WorksOwnerMechanic.has_owners(state, job) and not entry.has("needs_way") and WorkMechanic.is_open(state, country, entry):
					items.append({"kind": "work", "id": job, "name": MethodMechanic.building_name(state, job),
						"note": "Makes %s · Shift-click builds max levels" % String(state.goods[entry.makes].name).to_lower()})
			items.append({"kind": "state_farm", "id": StateFarmMechanic.JOB, "name": "State farm",
				"note": "State-run grain farm · Fills the area granary first"})
		"State & Area":
			items.append({"kind": "public", "id": "granary", "name": "State granary", "note": "One per area · Stores grain & extends fort siege food"})
			items.append({"kind": "trade", "id": "school", "name": "School", "note": "One per area · Teaches people to read"})
			items.append({"kind": "trade", "id": "courthouse", "name": "Courthouse", "note": "One per area · Raises state control"})
			items.append({"kind": "trade", "id": "mission", "name": "Mission", "note": "One per area · Spreads state faith"})
			items.append({"kind": "trade", "id": "barracks", "name": "Barracks", "note": "One per area · Faster mustering & more recruits"})
			items.append({"kind": "public", "id": "governor", "name": "Governor's seat", "note": "Projects control across distant lands"})
			items.append({"kind": "trade", "id": "university", "name": "University", "note": "Speeds up research"})
			items.append({"kind": "trade", "id": "hospital", "name": "Hospital", "note": "Reduces outbreak deaths nearby"})
			items.append({"kind": "trade", "id": "town", "name": "Town works", "note": "Cleans foulness & draws newcomers"})
		"War & Coast":
			items.append({"kind": "public", "id": "defences", "name": "Defences & Forts", "note": "Stockade → Blockhouses → Fort (ZoC & supply cutoff)"})
			items.append({"kind": "public", "id": "harbour", "name": "Harbour works", "note": "Wharf → Docks → Naval yard (presence, repairs, carrying)"})
			items.append({"kind": "trade", "id": "quarantine", "name": "Quarantine station", "note": "Stops outbreaks arriving by sea"})
		"Roads & Trade":
			items.append({"kind": "road", "id": "road", "name": "Roads & Railways", "note": "Click a province, then click a highlighted neighbour to build"})
			items.append({"kind": "trade", "id": "hall", "name": "Market hall", "note": "One per area · Merchants carry more"})
			items.append({"kind": "trade", "id": "warehouse", "name": "Warehouse", "note": "At market centers · Larger stock & less spoilage"})
			items.append({"kind": "trade", "id": "post", "name": "Trading post", "note": "Gathers barter from nearby land without a state"})
			items.append({"kind": "trade", "id": "center", "name": "Market center", "note": "Founds a new regional market"})
			items.append({"kind": "trade", "id": "exchange", "name": "Exchange", "note": "National trade advantage at a developed port center"})
	return items


func _rebuild_items(items: Array[Dictionary]) -> void:
	Style.clear(_items_box)
	for item in items:
		var chosen: bool = item.kind == _kind and item.id == _selected
		var btn := Style.small(Style.button(item.name, func() -> void:
			_kind = item.kind
			_selected = item.id
			_road_origin = ""
			refresh()))
		btn.toggle_mode = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.set_pressed_no_signal(chosen)
		btn.tooltip_text = item.note
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		_items_box.add_child(btn)
		if chosen:
			_summary.text = item.note


# --- Evaluating provinces for map overlay & best sites ---

func _rebuild_placement(country: Country) -> void:
	if _selected == "":
		_placement = {}
		Style.clear(_sites_table)
		placement_changed.emit({})
		return
	var states := {}
	var links := {}
	var ranked: Array[Dictionary] = []

	if _kind == "road":
		_evaluate_roads(country, states, links, ranked)
	else:
		var best_sites := {}
		if _selected in ["granary", "school", "courthouse", "mission", "barracks"]:
			var seen_areas := {}
			for p in country.provinces:
				if not seen_areas.has(p.area):
					seen_areas[p.area] = true
					var b := StateWorksMechanic.best_site(state, country, p.area)
					if b != null:
						best_sites[b.id] = true
		for province in country.provinces:
			var cell := _evaluate_province(country, province, best_sites.has(province.id))
			states[province.id] = cell
			if cell.get("eligible", false):
				ranked.append({"province": province, "score": cell.score, "metric": cell.metric, "cost": cell.cost})

	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	_rebuild_sites_table(ranked)
	_placement = {"kind": _kind, "id": _selected, "states": states, "origin": _road_origin, "links": links}
	placement_changed.emit(_placement)


func _evaluate_roads(country: Country, states: Dictionary, links: Dictionary, ranked: Array[Dictionary]) -> void:
	if _road_origin != "" and (not state.provinces.has(_road_origin) or state.provinces[_road_origin].owner != country.id or not state.provinces[_road_origin].public_work.is_empty()):
		_road_origin = ""
	if _road_origin != "":
		var origin: Province = state.provinces[_road_origin]
		states[_road_origin] = {"status": "origin", "eligible": false, "label": "Origin",
			"info": "Road origin: click any green neighbour to build a road from %s." % origin.name, "warning": ""}
		for nb_id in origin.neighbours:
			var problem := PublicWorksMechanic.problem_with_road(state, origin, nb_id)
			if problem != "":
				continue
			var plan := PublicWorksMechanic.plan(state, origin, "road", nb_id)
			if plan.is_empty():
				continue
			var rules := PublicWorksMechanic.rules_of(state, plan)
			var price := PublicWorksMechanic.price(state, origin, plan)
			var before := Travel.step_days(state, origin.id, nb_id)
			var after := Travel.days_without_road(state, origin.id, nb_id) / float(rules.speed)
			var saved := maxf(0.0, before - after)
			var tag := "%dd→%dd" % [roundi(before), roundi(after)]
			links[nb_id] = {"label": tag, "cost": price, "saved": saved}
			states[nb_id] = {"status": "link", "eligible": true, "score": clampf(saved / 12.0, 0.1, 1.0),
				"label": tag, "metric": "-%dd" % roundi(saved), "cost": price,
				"info": "Build %s from %s to %s (%s coins, %d → %d days)." % [rules.name.to_lower(), origin.name, state.provinces[nb_id].name, Style.number(price), roundi(before), roundi(after)],
				"warning": ""}
			ranked.append({"province": state.provinces[nb_id], "score": saved, "metric": tag, "cost": price, "road_to": nb_id})
		return

	for province in country.provinces:
		if not province.public_work.is_empty():
			var building_road: bool = province.public_work.get("kind", "") == "road"
			states[province.id] = {"status": "building" if building_road else "ineligible", "eligible": false,
				"label": "Road" if building_road else "Busy",
				"info": "Already building a road here." if building_road else "",
				"warning": "" if building_road else "%s is busy with another public work." % province.name}
			continue
		var best_saved := 0.0
		var best_price := 0.0
		var open_links := 0
		for nb_id in province.neighbours:
			if PublicWorksMechanic.problem_with_road(state, province, nb_id) == "":
				var plan := PublicWorksMechanic.plan(state, province, "road", nb_id)
				if not plan.is_empty():
					open_links += 1
					var rules := PublicWorksMechanic.rules_of(state, plan)
					var saved := maxf(0.0, Travel.step_days(state, province.id, nb_id) - Travel.days_without_road(state, province.id, nb_id) / float(rules.speed))
					if saved > best_saved:
						best_saved = saved
						best_price = PublicWorksMechanic.price(state, province, plan)
		if open_links > 0:
			states[province.id] = {"status": "eligible", "eligible": true, "score": clampf(best_saved / 12.0, 0.1, 1.0),
				"label": "-%dd" % roundi(best_saved), "metric": "-%dd max" % roundi(best_saved), "cost": best_price,
				"info": "Click to choose %s as road origin (%d upgradeable link%s, up to %d days saved)." % [province.name, open_links, "" if open_links == 1 else "s", roundi(best_saved)],
				"warning": ""}
			ranked.append({"province": province, "score": best_saved, "metric": "-%dd" % roundi(best_saved), "cost": best_price})
		else:
			states[province.id] = {"status": "built", "eligible": false, "label": "", "info": "All roads from %s are maxed." % province.name, "warning": ""}


func _evaluate_province(country: Country, province: Province, is_best_area_site: bool) -> Dictionary:
	match _kind:
		"work":
			return _eval_work(country, province, _selected)
		"state_farm":
			return _eval_state_farm(country, province)
		"public":
			return _eval_public(country, province, _selected, is_best_area_site)
		"trade":
			return _eval_trade(country, province, _selected, is_best_area_site)
	return {"status": "ineligible", "eligible": false, "label": "", "info": "", "warning": ""}


func _eval_work(country: Country, province: Province, site: String) -> Dictionary:
	var building_here := province.construction.any(func(p: Dictionary) -> bool: return p.job == site and not p.has("method") and not p.has("shafts"))
	var level := int(province.slots.get(site, 0))
	if not Commands.can_build(state, province, site):
		var why := Commands.problem_with_site(state, country, province, site)
		if why == "":
			why = MethodMechanic.problem_with_start(state, country, province, site)
		if why == "":
			why = "Cannot be built in %s." % province.name
		return {"status": "building" if building_here else ("built" if level > 0 else "ineligible"), "eligible": false,
			"label": "Building" if building_here else ("Lv %d" % level if level > 0 else ""),
			"info": "Under construction here." if building_here else "", "warning": "" if building_here else why}
	var price := BuildingMechanic.total(state, site, country, province, 1)
	var avail := WorkMechanic.available(state, province)
	var access := MarketAreaMechanic.access(state, province)
	var rpower := WaterMechanic.river_power_bonus(state, province, site)
	var local := NearbyMechanic.local_bonus(state, province, state.jobs[site].uses) - 1.0
	var area_share := NearbyMechanic.share_of(province, state.jobs[site].uses)
	var score := clampf(minf(avail / 400.0, 1.0) * 0.45 + access * 0.25 + area_share * 0.15 + (1.0 if rpower > 0.0 else 0.0) * 0.1 + (1.0 if local > 0.01 else 0.0) * 0.1, 0.05, 1.0)
	var bonuses: Array[String] = []
	if rpower > 0.01:
		bonuses.append("river +%d%%" % roundi(rpower * 100.0))
	if local > 0.01:
		bonuses.append("on-site inputs +%d%%" % roundi(local * 100.0))
	elif area_share > 0.1:
		bonuses.append("area inputs %d%%" % roundi(area_share * 100.0))
	var info := "Build +1 level (%s coins, %d days). %s free workers · %d%% market access." % [Style.number(price), BuildingMechanic.days(state, site), Style.number(avail), roundi(access * 100.0)]
	if not bonuses.is_empty():
		info += " Bonuses: %s." % ", ".join(bonuses)
	var warn := "Treasury has %s of %s coins." % [Style.number(country.treasury), Style.number(price)] if country.treasury < price else ""
	var label := "%s free" % Style.number(avail) + (" · R" if rpower > 0.01 else "")
	return {"status": "building" if building_here else "eligible", "eligible": true, "score": score, "label": label,
		"metric": "%s free" % Style.number(avail), "cost": price, "info": info, "warning": warn}


func _eval_state_farm(country: Country, province: Province) -> Dictionary:
	var problem := StateFarmMechanic.problem(state, country, province, 1)
	var building_here := province.construction.any(func(p: Dictionary) -> bool: return p.job == StateFarmMechanic.JOB)
	if problem != "":
		return {"status": "building" if building_here else "ineligible", "eligible": false, "label": "Building" if building_here else "", "info": "", "warning": problem}
	var price := BuildingMechanic.cost(state, StateFarmMechanic.JOB, country)
	var open := StateFarmMechanic.open_land(state, province)
	var jobless := WorkMechanic.jobless(state, province, "labourers")
	var score := clampf(province.fertility * 0.4 + minf(jobless / 200.0, 1.0) * 0.4 + minf(open / 500.0, 1.0) * 0.2, 0.05, 1.0)
	var info := "Build +100 state farm places (%s coins). Fertility %.2f · %d jobless labourers." % [Style.number(price), province.fertility, roundi(jobless)]
	var warn := "Treasury has %s of %s coins." % [Style.number(country.treasury), Style.number(price)] if country.treasury < price else ""
	return {"status": "building" if building_here else "eligible", "eligible": true, "score": score,
		"label": "%d idle" % roundi(jobless), "metric": "Fert %.1f" % province.fertility, "cost": price, "info": info, "warning": warn}


func _eval_public(country: Country, province: Province, kind: String, is_best: bool) -> Dictionary:
	var busy := not province.public_work.is_empty()
	if busy and province.public_work.get("kind", "") == kind:
		var pct := roundi(100.0 * (1.0 - province.public_work.labour / maxf(province.public_work.labour_total, 1.0)))
		return {"status": "building", "eligible": false, "label": "%d%%" % pct, "info": "Already building here (%d%% done)." % pct, "warning": ""}
	var problem := ""
	var already := false
	match kind:
		"granary":
			var existing := StateWorksMechanic.in_area(state, country, province.area, "granary")
			if existing != null and existing != province:
				return {"status": "served", "eligible": false, "label": "", "info": "Area served by granary in %s." % existing.name, "warning": ""}
			if province.granary + 1 >= state.public_works.granaries.size():
				already = true
			else:
				problem = FoodMechanic.problem_with_granary(state, country, province)
		"defences":
			if province.defences >= FortMechanic.fort_level(state):
				already = true
			else:
				problem = FortMechanic.problem_with_defences(state, province)
		"harbour":
			if not Routes.is_coast(state, province.id):
				return {"status": "ineligible", "eligible": false, "label": "", "info": "", "warning": "Inland province (no coast)."}
			if province.harbour + 1 >= state.public_works.harbours.size():
				already = true
			else:
				problem = PublicWorksMechanic.problem_with_harbour(state, province)
		"governor":
			if province.has_seat or province.id == country.capital:
				already = true
			else:
				problem = GovernorMechanic.problem_with_seat(state, country, province)
	if already:
		return {"status": "built", "eligible": false, "label": "Max", "info": "Already at highest level in %s." % province.name, "warning": ""}
	if busy:
		return {"status": "ineligible", "eligible": false, "label": "Busy", "info": "", "warning": "%s is already working on another public work." % province.name}
	if problem != "":
		return {"status": "ineligible", "eligible": false, "label": "", "info": "", "warning": problem}
	var plan := PublicWorksMechanic.plan(state, province, kind)
	var rules := PublicWorksMechanic.rules_of(state, plan)
	var price := PublicWorksMechanic.price(state, province, plan)
	var score := 0.5
	var label := "%sc" % Style.number(price)
	var metric := "%sc" % Style.number(price)
	var info := "Build %s (about %s coins, upkeep %d/mo)." % [String(rules.name).to_lower(), Style.number(price), int(rules.get("upkeep", 0))]
	match kind:
		"defences":
			var choke := FortMechanic.chokepoint_score(state, province)
			var frontier := province.neighbours.any(func(id: String) -> bool: return state.provinces[id].owner != "" and state.provinces[id].owner != country.id)
			score = clampf(choke * 0.55 + (0.35 if frontier else 0.0) + (0.15 if province.id == country.capital else 0.0), 0.1, 1.0)
			var def_pct := roundi((float(state.war_rules.land.ground.get(province.ground, 1.0)) - 1.0) * 100.0)
			label = ("+%d%%" % def_pct) + (" ★" if frontier and choke >= 0.55 else "")
			metric = "+%d%% def" % def_pct + (" · Border" if frontier else "")
			info += " Terrain +%d%% def%s." % [def_pct, " · Natural chokepoint" if choke >= 0.55 else ""]
		"harbour":
			var hub := TradeWorksMechanic.is_river_mouth(state, province)
			score = clampf((0.45 if hub else 0.2) + float(province.harbour) * 0.15 + minf(province.population() / 4000.0, 0.3), 0.1, 1.0)
			label = "Lv %d→%d" % [province.harbour, province.harbour + 1]
			metric = "River hub" if hub else "Lv %d→%d" % [province.harbour, province.harbour + 1]
			if hub:
				info += " River-mouth port (+%d%% carrying)." % roundi(float(state.market_rules.hub.river_mouth_carries) * 100.0)
		"granary":
			var area_pop := StateWorksMechanic.people_in(state, country, province.area)
			score = clampf(area_pop / 12000.0 + (0.25 if is_best else 0.0), 0.1, 1.0)
			label = "Best" if is_best else "%s pop" % Style.number(area_pop)
			metric = "%s area" % Style.number(area_pop)
		"governor":
			score = clampf((1.0 - province.control_target) * 0.7 + minf(province.population() / 6000.0, 0.3), 0.1, 1.0)
			label = "%d%% ctrl" % roundi(province.control_target * 100.0)
			metric = "%d%% ctrl" % roundi(province.control_target * 100.0)
	return {"status": "eligible", "eligible": true, "best": is_best, "score": score, "label": label, "metric": metric, "cost": price, "info": info, "warning": ""}


func _eval_trade(country: Country, province: Province, kind: String, is_best: bool) -> Dictionary:
	var busy := not province.public_work.is_empty()
	if busy and province.public_work.get("kind", "") == kind:
		var pct := roundi(100.0 * (1.0 - province.public_work.labour / maxf(province.public_work.labour_total, 1.0)))
		return {"status": "building", "eligible": false, "label": "%d%%" % pct, "info": "Already building here (%d%% done)." % pct, "warning": ""}
	if kind in StateWorksMechanic.KINDS:
		var existing := StateWorksMechanic.in_area(state, country, province.area, kind)
		if existing != null:
			return {"status": "built" if existing == province else "served", "eligible": false, "label": "Built" if existing == province else "",
				"info": "Area served by %s in %s." % [kind, existing.name], "warning": ""}
	elif kind == "hall":
		for id: String in state.area_provinces.get(province.area, []):
			var other: Province = state.provinces[id]
			if other != province and other.owner == country.id and TradeWorksMechanic.level(other, "hall") > 0:
				return {"status": "served", "eligible": false, "label": "", "info": "Area served by market hall in %s." % other.name, "warning": ""}
	var next := TradeWorksMechanic.next(state, province, kind)
	if next.is_empty() and kind != "center":
		return {"status": "built", "eligible": false, "label": "Max", "info": "Already at highest level here.", "warning": ""}
	var problem := TradeWorksMechanic.problem(state, country, province, kind)
	if busy:
		return {"status": "ineligible", "eligible": false, "label": "Busy", "info": "", "warning": "%s is busy with another public work." % province.name}
	if problem != "":
		return {"status": "ineligible", "eligible": false, "label": "", "info": "", "warning": problem}
	var plan := PublicWorksMechanic.plan(state, province, kind)
	var rules := PublicWorksMechanic.rules_of(state, plan)
	var price := PublicWorksMechanic.price(state, province, plan)
	var area_pop := StateWorksMechanic.people_in(state, country, province.area)
	var score := clampf(province.population() / 8000.0 + (0.25 if is_best else 0.0), 0.1, 1.0)
	var metric := "%s pop" % Style.number(province.population())
	var label := "Best" if is_best else "%sc" % Style.number(price)
	if kind in StateWorksMechanic.KINDS:
		score = clampf(area_pop / 12000.0 + (0.25 if is_best else 0.0), 0.1, 1.0)
		metric = "%s area" % Style.number(area_pop)
	elif kind == "courthouse":
		score = clampf((1.0 - province.control_target) * 0.7 + (0.25 if is_best else 0.0), 0.1, 1.0)
		metric = "%d%% ctrl" % roundi(province.control_target * 100.0)
	var info := "Build %s (about %s coins, upkeep %d/mo)." % [String(rules.name).to_lower(), Style.number(price), int(rules.get("upkeep", 0))]
	return {"status": "eligible", "eligible": true, "best": is_best, "score": score, "label": label, "metric": metric, "cost": price, "info": info, "warning": ""}


func _rebuild_sites_table(ranked: Array[Dictionary]) -> void:
	Style.clear(_sites_table)
	_sites_title.text = "Road links from %s" % state.provinces[_road_origin].name if _kind == "road" and _road_origin != "" else "Best sites (%d)" % ranked.size()
	if ranked.is_empty():
		_sites_table.add_child(Style.label("None ready", Style.QUIET))
		for _i in 3:
			_sites_table.add_child(Control.new())
		return
	for h: String in ["Province", "Fit", "Cost", ""]:
		_sites_table.add_child(Style.label(h, Style.QUIET, 13))
	for i in mini(ranked.size(), TOP_SITES):
		var row := ranked[i]
		var prov: Province = row.province
		var go := Style.small(Style.button(prov.name, func() -> void: place_wanted.emit(prov.id)))
		go.alignment = HORIZONTAL_ALIGNMENT_LEFT
		go.size_flags_horizontal = SIZE_EXPAND_FILL
		go.tooltip_text = "Pan map to %s" % prov.name
		_sites_table.add_child(go)
		_sites_table.add_child(Style.label(String(row.metric), Style.TEXT, 13))
		_sites_table.add_child(Style.label(Style.number(float(row.cost)), Style.QUIET, 13))
		var act_label := "Pick" if _kind == "road" and _road_origin == "" else "Build"
		var act := Style.small(Style.button(act_label, func() -> void: handle_map_click(prov.id, false)))
		_sites_table.add_child(act)
