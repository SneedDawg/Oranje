class_name WaterPage
extends VBoxContainer
## The Water page of the Province tab: the rivers here, what uses their water, and the great projects that would still fit.

signal order(action: Callable)

var state: GameState
var province_id := ""
var _chosen := ""        ## The project the player is thinking about: "kind river".
var _payer := "state"
var _ending := ""        ## The project whose end the player has asked for once: "river number".


func refresh() -> void:
	Style.clear(self)
	var province: Province = state.provinces[province_id]
	var country: Country = state.countries[state.player]
	add_child(Style.wrapped(_rain_text(province), Style.TEXT))
	var rivers := WaterMechanic.rivers_near(state, province_id)
	if rivers.is_empty():
		add_child(Style.wrapped("No river runs here, and none is close enough for a long canal." if province.land.rain < state.water_rules.fields.canal_below else "No river runs here."))
		return
	_show_building(country)
	var plans: Array[Dictionary] = []
	for river in rivers:
		_show_river(river, province)
		if province.owner in WaterMechanic.holders(state, country):
			for kind: String in state.water_rules.projects:
				var plan := WaterMechanic.plan(state, country, kind, river, province.area)
				if not plan.is_empty():
					plans.append(plan)
	if province.owner in WaterMechanic.holders(state, country):
		_show_plans(country, plans)


func _rain_text(province: Province) -> String:
	var rain := roundi(province.land.rain * 100.0)
	var text := "Rain: %d%% of what crops need." % mini(rain, 100)
	if rain >= roundi(state.water_rules.fields.dry_below * 100.0):
		text = "Rain is plentiful here, and water works would not raise harvests."
	if province.watered > 0.0:
		text += " Water works reach %d%% of the fields, and crops give %d%% more." % [roundi(province.watered * 100.0), roundi((WaterMechanic.crops(state, province) - 1.0) * 100.0)]
	var lost := WaterMechanic.harvest_lost(state, province)
	if lost > 0.005:
		text += " This is a dry year. The next harvest will be %d%% smaller." % roundi(lost * 100.0)
	return text


func _show_building(country: Country) -> void:
	var work := country.water_work
	if work.is_empty():
		return
	add_child(Style.heading("Being built"))
	var text := "%s. %d%% done. It costs %s coins a month for %d more months." % [WaterMechanic.title(state, work),
		roundi(100.0 * (1.0 - work.months / (state.water_rules.years * 12.0))), Style.number(work.coins), work.months]
	add_child(Style.wrapped(text, Style.ACCENT))
	if work.get("waits", false):
		add_child(Style.wrapped("Work stands still, because the treasury cannot pay for this month.", Style.BAD))
	_button("Stop this work", func() -> String: return Commands.stop_water_work(state, state.player)).tooltip_text = "What was already spent is lost."


func _show_river(river: String, province: Province) -> void:
	var name := WaterMechanic.name_of(state, river)
	add_child(Style.heading(name.left(1).to_upper() + name.substr(1)))
	var full := int(state.rivers[river].capacity)
	var text := "Water used: %d of %d." % [WaterMechanic.used(state, river), full]
	if not state.rivers[river].provinces.has(province.id):
		text += " It does not run through %s, but a long canal could bring its water here" % province.name
		var ours := WaterMechanic.holders(state, state.countries[state.player])
		text += "." if province.neighbours.any(func(id: String) -> bool: return state.rivers[river].provinces.has(id) and state.provinces[id].owner in ours) else " if you held a province on it next door."
	add_child(Style.wrapped(text, Style.TEXT))
	if state.low_rivers.has(river):
		add_child(Style.wrapped("The river runs low this year. Water for projects: %d → %d." % [full, WaterMechanic.capacity(state, river)], Style.BAD))
	var projects: Array = state.water.get(river, [])
	if projects.is_empty():
		return
	var grid := _table(["Project", "Built by", "Water", ""])
	for i in projects.size():
		var project: Dictionary = projects[i]
		var title := Style.label("%s%s" % [WaterMechanic.title(state, project).replace(" on " + name, "").replace(" from " + name, ""), "" if project.works else " (no water)"], Style.TEXT if project.works else Style.BAD)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.custom_minimum_size.x = 230
		grid.add_child(title)
		grid.add_child(Style.label(state.countries[project.by].map_name if state.countries.has(project.by) else ""))
		grid.add_child(Style.label(str(int(project.water))))
		if project.by == state.player:
			var which := "%s %d" % [river, i]
			var sure := _ending == which
			var end := Style.small(Style.button("Yes, end it" if sure else "Give up", func() -> void:
				_ending = "" if sure else which
				if sure:
					order.emit.call_deferred(func() -> String: return Commands.close_water_work(state, state.player, river, i))
				else:
					refresh.call_deferred()))
			end.tooltip_text = "It falls apart, and its water is free for something else. What it cost is lost."
			grid.add_child(end)
		else:
			grid.add_child(Style.label(""))


func _show_plans(country: Country, plans: Array[Dictionary]) -> void:
	add_child(Style.heading("Great projects"))
	if plans.is_empty():
		add_child(Style.wrapped("There is nothing more to build on the water here."))
		return
	var picked := {}
	for plan in plans:
		if _key(plan) == _chosen:
			picked = plan
	if picked.is_empty():
		picked = plans[0]
		_chosen = _key(picked)
	var row := HFlowContainer.new()
	add_child(row)
	var group := ButtonGroup.new()
	var one_river := plans.all(func(other: Dictionary) -> bool: return other.river == plans[0].river)
	for plan in plans:
		var name := WaterMechanic.name_of(state, plan.river)
		var title := WaterMechanic.title(state, plan)
		if one_river:   ## The heading above already names it.
			title = title.replace(" on " + name, "").replace(" from " + name, "")
		_choice(row, group, title + (" (more)" if plan.water == 0 else ""), plan == picked, func() -> void: _chosen = _key(plan))
	_show_effects(picked)
	add_child(Style.label("Who pays", Style.ACCENT))
	if WaterMechanic.payer_problem(state, country, picked.kind, _payer) != "":
		_payer = "state"
	var payers := HFlowContainer.new()
	add_child(payers)
	var pay_group := ButtonGroup.new()
	for payer: String in state.water_rules.payers:
		var why := WaterMechanic.payer_problem(state, country, picked.kind, payer)
		var node := _choice(payers, pay_group, state.water_rules.payers[payer].name, payer == _payer, func() -> void: _payer = payer)
		node.disabled = why != ""
		node.tooltip_text = why
	var each := WaterMechanic.monthly(state, picked, _payer)
	add_child(Style.wrapped("%s It costs you %s coins, paid as %s a month for %d years, and then %s a month in upkeep." % [_terms(picked), Style.number(picked.price * state.water_rules.payers[_payer].share),
		Style.number(each), int(state.water_rules.years), Style.number(maxf(1.0, picked.price * state.water_rules.upkeep_yearly / 12.0))], Style.TEXT))
	var problem := WaterMechanic.problem(state, country, picked, _payer)
	if problem != "":
		add_child(Style.wrapped(problem, Style.BAD))
	var begin := Style.seal(_button("Begin this work", func() -> String: return Sounds.play_if_done(Commands.start_water_work(state, state.player, picked.kind, picked.river, picked.area, _payer), "build_start")))
	begin.disabled = problem != ""


func _show_effects(plan: Dictionary) -> void:
	var grid := _table(["Effect", "Change", "Now", "After"])
	match plan.kind:
		"banks", "canal":
			for id: String in plan.provinces:
				var province: Province = state.provinces[id]
				var now := WaterMechanic.crops(state, province) * 100.0
				var share := maxf(province.watered, WaterMechanic.reached(state, province, plan.kind))
				var after := 100.0 + share * WaterMechanic.gain_in(state, province) * 100.0
				if after - now >= 0.5:
					LandPage._compare(grid, "Crops in %s" % province.name, now, after, 1, "%s%%")
				var dry := WaterMechanic.drained(state, province, WaterMechanic.bank(state, id)) if plan.kind == "banks" else 0.0
				if dry >= 0.005:
					LandPage._compare(grid, "Marsh in %s" % province.name, province.land.wet * 100.0, (province.land.wet - dry) * 100.0, 0, "%s%%")
		"mills":
			for id: String in plan.provinces:
				LandPage._compare(grid, "Works in %s" % state.provinces[id].name, 100.0, 100.0 + state.water_rules.mills_add * 100.0, 1, "%s%%")
		"boats":
			for link: Array in state.rivers[plan.river].links:
				if link[0] in plan.provinces and link[1] in plan.provinces:
					var now := Travel.step_days(state, link[0], link[1])
					var after := minf(now, Travel.days_without_road(state, link[0], link[1]) / state.water_rules.boats_speed)
					grid.add_child(Style.label("%s to %s" % [state.provinces[link[0]].name, state.provinces[link[1]].name]))
					grid.add_child(Style.label("%.1f days" % (after - now), Style.GOOD if after < now else Style.TEXT))
					grid.add_child(Style.label("%.1f" % now))
					grid.add_child(Style.label("%.1f" % after))
	var used := WaterMechanic.used(state, plan.river)
	LandPage._compare(grid, "Water used, of %d" % int(state.rivers[plan.river].capacity), used, used + plan.water, 0, "%s")


func _terms(plan: Dictionary) -> String:
	var terms: Dictionary = state.water_rules.payers[_payer]
	match _payer:
		"gentry":
			return "The gentry pay the other half and take %d%% of the watered land." % roundi(terms.land * 100.0)
		"company":
			var toll := "%d%% of what its mills pay goes" % roundi(terms.toll * 100.0) if plan.kind == "mills" else "%s coins a month in tolls go" % Style.number(plan.price / 1000.0 * terms.boat_toll)
			return "A company pays the rest. For %d years, %s to your merchants." % [int(terms.toll_years), toll]
		"forced":
			return "Farmers along the river must give %d%% of their time while it lasts, and their militancy rises by %.1f." % [roundi(terms.hands * 100.0), terms.militancy]
	return "The state pays for everything."


static func _key(plan: Dictionary) -> String:
	return "%s %s" % [plan.kind, plan.river]


func _choice(row: Control, group: ButtonGroup, text: String, on: bool, action: Callable) -> Button:
	var node := Style.small(Style.button(text, func() -> void:
		action.call()
		refresh.call_deferred()))
	node.toggle_mode = true
	node.button_group = group
	node.button_pressed = on
	row.add_child(node)
	return node


func _button(text: String, action: Callable) -> Button:
	## Deferred, because the order rebuilds this page.
	var node := Style.button(text, func() -> void: order.emit.call_deferred(action))
	node.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(node)
	return node


func _table(titles: Array[String]) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = titles.size()
	Style.ledger(grid)
	for title in titles:
		grid.add_child(Style.label(title))
	add_child(grid)
	return grid
