class_name ArmyPanel
extends VBoxContainer
## The player's units.

signal order(action: Callable)
signal unit_chosen(unit: int, add: bool)
signal units_chosen(units: Array[int])
signal troops_wanted(type: String)

var state: GameState
var selection: Array[int] = []  ## Set by the main window. Some may be gone since.
var selected: int:              ## The one of them that is described, or 0.
	get:
		for id in selection:
			if state.units.has(id):
				return id
		return 0
var _rally := Style.wrapped("")
var _gather: Button
var _militia: Button
var _militia_month := -1       ## When the men who would come were last counted.
var _militia_men := 0.0
var _new_patterns := CheckButton.new()
var _list := Tree.new()
var _portrait := Style.portrait(Portraits.SIZE)
var _toggle: PortraitToggle
var _count := Style.wrapped("", Style.TEXT)
var _everyone_here: Button
var _merge: Button
var _split: Button
var _details := Style.wrapped("", Style.TEXT)
var _foraging := CheckButton.new()
var _garrison := CheckButton.new()
var _patrol := CheckButton.new()
var _port: Button
var _mothball: Button
var _to_rally: Button
var _disband: Button


func _init() -> void:
	add_child(Style.wrapped("Raise units in the Province tab. Click a unit here or on the map, or drag a box around several with the left mouse button, then right-click a province to send them there. Hold Shift to add to the selection and Alt to select only ships. A unit aboard ship can be turned around the same way. It takes a ship when that is much quicker."))
	add_child(_rally)
	_gather = Style.button("Gather everyone at the rally points", func() -> void:
		order.emit(func() -> String: return Commands.rally_everyone(state, state.player)))
	add_child(_gather)
	add_child(Style.button("Typical troops and their weapons", func() -> void:
		var unit: ArmyUnit = state.units.get(selected)
		troops_wanted.emit("company" if unit == null or ArmyMechanic.kind(state, unit).category != "soldiers" or ArmyMechanic.kind(state, unit).has("society") else unit.type)))
	_militia = Style.button("", func() -> void:
		var out := MilitiaMechanic.is_out(state, state.player)
		order.emit(func() -> String: return Commands.call_militia(state, state.player, not out)))
	add_child(_militia)
	_new_patterns.text = "Give units new weapons as you learn them"
	_new_patterns.focus_mode = Control.FOCUS_NONE
	_new_patterns.toggled.connect(func(on: bool) -> void:
		order.emit(func() -> String: return Commands.set_equipment(state, state.player, EquipmentMechanic.NEW if on else EquipmentMechanic.REPAIRS)))
	add_child(_new_patterns)
	_list.columns = 5
	_list.hide_root = true
	_list.hide_folding = true
	_list.column_titles_visible = true
	_list.custom_minimum_size.y = 300
	_list.focus_mode = Control.FOCUS_NONE
	var titles := ["Unit", "Where", "Men", "Supply", "Doing"]
	for i in titles.size():
		_list.set_column_title(i, titles[i])
		_list.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
	_list.select_mode = Tree.SELECT_ROW
	for column: Array in [[1, 110], [2, 45], [3, 60], [4, 90]]:
		_list.set_column_expand(column[0], false)
		_list.set_column_custom_minimum_width(column[0], column[1])
	# Choosing a unit rebuilds this list, which Godot forbids until it has finished with the click. So it waits.
	_list.item_selected.connect(func() -> void: unit_chosen.emit.call_deferred(_list.get_selected().get_metadata(0), Input.is_key_pressed(KEY_SHIFT)))
	add_child(Style.rule_columns(_list))
	add_child(_count)
	var groups := HBoxContainer.new()
	add_child(groups)
	_everyone_here = Style.button("Select everyone here", func() -> void: units_chosen.emit(_units_beside(state.units[selected])))
	groups.add_child(_everyone_here)
	_merge = Style.button("Merge into a stack", merge)
	_merge.tooltip_text = "Key G. The units are then selected and ordered as one. Units in different places make a stack in each."
	groups.add_child(_merge)
	_split = Style.button("Split the stack", func() -> void:
		var units := chosen_units()
		order.emit(func() -> String: return Commands.split_units(state, state.player, units)))
	groups.add_child(_split)
	var chosen := HBoxContainer.new()
	_portrait.size_flags_vertical = SIZE_SHRINK_BEGIN
	chosen.add_child(_portrait)
	_toggle = PortraitToggle.add_to(_portrait, func() -> void:
		Portraits.swap(state.units[selected].pop)
		refresh())
	_details.size_flags_horizontal = SIZE_EXPAND_FILL
	chosen.add_child(_details)
	add_child(chosen)
	_foraging.text = "Forage: live off the province, at its people's cost"
	_foraging.focus_mode = Control.FOCUS_NONE
	_foraging.toggled.connect(func(on: bool) -> void:
		_order_units(func(unit: int) -> String: return Commands.set_foraging(state, state.player, unit, on)))
	add_child(_foraging)
	_garrison.text = "Man the fort"
	_garrison.focus_mode = Control.FOCUS_NONE
	_garrison.toggled.connect(func(on: bool) -> void:
		_order_units(func(unit: int) -> String: return Commands.set_garrison(state, state.player, unit, on)))
	add_child(_garrison)
	_patrol.text = "Patrol: raise presence, blockade enemies, wear down slowly"
	_patrol.focus_mode = Control.FOCUS_NONE
	_patrol.toggled.connect(func(on: bool) -> void:
		_order_units(func(unit: int) -> String: return Commands.set_patrol(state, state.player, unit, on), true))
	add_child(_patrol)
	_port = Style.button("Go into port", func() -> void:
		_order_units(func(unit: int) -> String: return Commands.go_into_port(state, state.player, unit), true))
	_port.tooltip_text = "Sails to your nearest harbour that can take the ship. In port it cannot be attacked and is repaired, but it gives no presence and does not break a blockade."
	add_child(_port)
	_mothball = Style.button("Mothball", func() -> void:
		var back: bool = state.units[_first_ship()].laid_up
		_order_units(func(unit: int) -> String:
			if state.units[unit].laid_up != back:
				return ""   ## Ships of the other kind keep as they are.
			return Commands.return_to_service(state, state.player, unit) if back else Commands.mothball(state, state.player, unit), true))
	add_child(_mothball)
	_to_rally = Style.button("Send to the nearest rally point", func() -> void:
		_order_units(func(unit: int) -> String: return Commands.rally_unit(state, state.player, unit)))
	add_child(_to_rally)
	_disband = Style.button("Disband and settle here", func() -> void:
		var unit := selected
		order.emit(func() -> String: return Commands.disband_unit(state, state.player, unit)))
	add_child(_disband)


func chosen_units() -> Array[int]:
	## The player's own units in the selection.
	return selection.filter(func(id: int) -> bool: return state.units.has(id) and state.units[id].country == state.player)


func merge() -> void:
	var units := chosen_units()
	if units.size() > 1:
		order.emit(func() -> String: return Commands.merge_units(state, state.player, units))


func _units_beside(chosen: ArmyUnit) -> Array[int]:
	## Everyone of its kind in the same place, itself first.
	var result: Array[int] = [chosen.id]
	var ship := NavyMechanic.is_ship(state, chosen)
	for unit in state.units_of(chosen.country):
		if unit != chosen and unit.tile == chosen.tile and NavyMechanic.is_ship(state, unit) == ship and (ship and unit.tile != "" or unit.province() == chosen.province()):
			result.append(unit.id)
	return result


func _order_units(action: Callable, ships := false) -> void:
	## Orders for soldiers pass over the ships in the selection, and the other way round.
	var units := chosen_units().filter(func(id: int) -> bool: return NavyMechanic.is_ship(state, state.units[id]) == ships)
	order.emit(func() -> String:
		var problem := ""
		for unit in units:
			var answer: String = action.call(unit)
			if answer != "":
				problem = answer
		return problem)


func refresh() -> void:
	var points: Array = state.countries[state.player].rally_points.map(func(id: String) -> String: return state.provinces[id].name)
	_rally.text = "New units take %d days to muster. " % state.rules.armies.muster_days + ("Then they gather in %s." % Chronicle.join_words(points) if not points.is_empty()
		else "Set a rally point in the Province tab and they will gather there.")
	_gather.disabled = points.is_empty() or state.units_of(state.player).is_empty()
	_show_orders()
	_list.set_block_signals(true)
	_list.clear()
	var root := _list.create_item()
	var stacks := {}   ## Stack -> its row, with its units below it.
	var militia := MilitiaMechanic.units(state, state.player)
	for unit in state.units_of(state.player):
		if unit.type == MilitiaMechanic.TYPE:
			if unit == militia[0]:
				_add_militia(root, militia)
			continue
		if unit.stack != 0 and not stacks.has(unit.stack):
			stacks[unit.stack] = _add_stack(root, unit)
		var item := _list.create_item(stacks.get(unit.stack, root))
		item.set_metadata(0, unit.id)
		item.set_text(0, unit.name)
		item.set_icon(0, Portraits.icon_of_pop(state, unit.pop))
		item.set_text(1, _where(unit))
		item.set_text(2, str(roundi(unit.pop.size)))
		item.set_text(3, "%d%%" % roundi(unit.supply * 100.0))
		item.set_custom_color(3, Style.BAD if unit.supply < 0.8 else Style.TEXT)
		item.set_text(4, _doing(unit))
		_mark(item, unit.id)
	_list.set_block_signals(false)
	var chosen: ArmyUnit = state.units.get(selected)
	var units := chosen_units()
	var ships := units.filter(func(id: int) -> bool: return NavyMechanic.is_ship(state, state.units[id]))
	var soldiers := units.filter(func(id: int) -> bool: return not id in ships)
	for control: Control in [_portrait, _everyone_here]:
		control.visible = chosen != null
	_disband.visible = not units.is_empty()
	_merge.visible = units.size() > 1
	_split.visible = units.any(func(id: int) -> bool: return state.units[id].stack != 0)
	_count.visible = units.size() > 1
	_count.text = "%d units selected, %s men. Orders go to all of them." % [units.size(), Style.number(units.reduce(func(men: float, id: int) -> float: return men + state.units[id].pop.size, 0.0))]
	_foraging.visible = not soldiers.is_empty()
	_to_rally.visible = not soldiers.is_empty()
	_patrol.visible = ships.any(func(id: int) -> bool: return not state.units[id].laid_up)
	_port.visible = ships.any(func(id: int) -> bool: return state.units[id].mustering == 0 and not state.units[id].laid_up and not NavyMechanic.in_port(state, state.units[id]))
	_mothball.visible = not ships.is_empty()
	_details.text = "No unit chosen." if chosen == null else _describe(chosen)
	_garrison.visible = chosen != null and (chosen.garrison or FortMechanic.problem_with_garrison(state, chosen) == "")
	var ship := chosen != null and NavyMechanic.is_ship(state, chosen)
	if not ships.is_empty():
		_patrol.set_pressed_no_signal(state.units[ships[0]].patrol)
		_show_mothball(ships)
	if not soldiers.is_empty():
		_foraging.set_pressed_no_signal(state.units[soldiers[0]].foraging)
		_to_rally.disabled = points.is_empty() or soldiers.all(func(id: int) -> bool: return state.units[id].at_sea)
	if chosen != null:
		_portrait.texture = Portraits.of_pop(state, chosen.pop)
		_toggle.woman = "Show a woman of the camp"
		_toggle.shows_woman = Portraits.is_woman(chosen.pop)
		_garrison.set_pressed_no_signal(chosen.garrison)
		_disband.text = "Disband %s and settle here" % chosen.name   ## Only this one, also when more are chosen.
		_disband.disabled = chosen.at_sea and not ship or state.provinces[chosen.province()].owner != state.player


func _first_ship() -> int:
	for id in chosen_units():
		if NavyMechanic.is_ship(state, state.units[id]):
			return id
	return 0


func _show_mothball(ships: Array) -> void:
	## One button for all chosen ships. It does what fits the first of them.
	var unit: ArmyUnit = state.units[ships[0]]
	var kind := ArmyMechanic.kind(state, unit)
	var rules: Dictionary = state.war_rules.mothball
	var pay: float = kind.pay_per_man * state.countries[state.player].effect("soldier_pay") * state.countries[state.player].spends.soldiers
	if unit.laid_up:
		_mothball.text = "Return to service"
		_mothball.disabled = unit.mustering > 0
		var men := ArmyMechanic.men_in(state, unit.type)
		var parts: Array[String] = []
		var goods := NavyMechanic.refit_goods(state, unit)
		for good: String in goods:
			parts.append("%d %s" % [roundi(goods[good]), state.goods[good].name.to_lower()])
		_mothball.tooltip_text = "Each ship takes %d days and a crew of %d from its port. Materials: %s.\nPay: %d → %d coins a month." % [
			NavyMechanic.refit_days(state, unit), men, Chronicle.join_words(parts), roundi(unit.pop.size * pay), roundi(men * pay)]
		return
	var problem := NavyMechanic.problem_with_mothballing(state, unit)
	_mothball.text = "Mothball"
	_mothball.disabled = problem != ""
	_mothball.tooltip_text = "Pay, food and gunpowder %+d%%. Pay: %d → %d coins a month.\n%d of the crew of %d go back to work in the port. An enemy who occupies the port burns the ship." % [
		roundi((rules.watch - 1.0) * 100.0), roundi(unit.pop.size * pay), roundi(unit.pop.size * pay * rules.watch), roundi(unit.pop.size * (1.0 - rules.watch)), roundi(unit.pop.size)]
	if problem != "":
		_mothball.tooltip_text = problem + "\n" + _mothball.tooltip_text


func _add_stack(root: TreeItem, first: ArmyUnit) -> TreeItem:
	var units := ArmyMechanic.stack_of(state, first)
	var men := 0.0
	var supply := 1.0
	var together := true
	for id in units:
		var unit: ArmyUnit = state.units[id]
		men += unit.pop.size
		supply = minf(supply, unit.supply)
		together = together and _where(unit) == _where(first)
	var row := _list.create_item(root)
	row.set_metadata(0, first.id)
	row.set_text(0, "Stack of %d" % units.size())
	row.set_text(1, _where(first) if together else "Several places")
	row.set_text(2, str(roundi(men)))
	row.set_text(3, "%d%%" % roundi(supply * 100.0))
	row.set_custom_color(3, Style.BAD if supply < 0.8 else Style.TEXT)
	_mark(row, first.id)
	return row


func _add_militia(root: TreeItem, militia: Array[ArmyUnit]) -> void:
	## All of them in one row, because they are called out and sent home together.
	var row := _list.create_item(root)
	row.set_metadata(0, militia[0].id)
	row.set_text(0, "Militia")
	row.set_icon(0, Portraits.icon_of_pop(state, militia[0].pop))
	row.set_text(1, "1 province" if militia.size() == 1 else "%d provinces" % militia.size())
	row.set_text(2, str(roundi(FortMechanic.men_in(militia))))
	row.set_text(4, "Mustering" if militia[0].mustering > 0 else "On guard")
	_mark(row, militia[0].id)


func _show_orders() -> void:
	var nation: Country = state.countries[state.player]
	var month := PoliticsMechanic.months(state)
	var out := MilitiaMechanic.is_out(state, state.player)
	if not out and month != _militia_month:
		_militia_month = month
		_militia_men = MilitiaMechanic.men_who_would_come(state, nation)
	_militia.text = "Send the militia home" if out else "Call out the militia (about %s men)" % Style.number(_militia_men)
	_militia.disabled = not out and _militia_men <= 0.0
	_militia.tooltip_text = "They go back to their work." if out else "%d%% of the free farmers and artisans of every province take up arms for no pay. They stay in their province and do no other work until you send them home. Strength %s for each man at home." % [
		roundi(state.pattern_rules.militia.share * 100.0), state.unit_types.militia.fights_at_home]
	_new_patterns.set_pressed_no_signal(nation.equipment == EquipmentMechanic.NEW)
	var foot: float = state.unit_types.company.weapons_per_man * state.rules.armies.men
	_new_patterns.tooltip_text = "On: each unit swaps its weapons over %d months, nearest the capital first. For a unit of Foot this takes %d small arms, about %s coins. Off: only worn weapons are replaced." % [
		int(EquipmentMechanic.rules(state).swap_months), int(foot), Style.number(foot * state.home_market(nation).prices.weapons)]


func _mark(item: TreeItem, unit: int) -> void:
	## The list can only select one row itself, so chosen rows are coloured by hand.
	if unit in selection:
		for column in _list.columns:
			item.set_custom_bg_color(column, Color("f0bb3c", 0.45))


func _where(unit: ArmyUnit) -> String:
	return state.sea_tiles[unit.tile].name if unit.tile != "" else "At sea" if unit.at_sea else state.provinces[unit.province()].name


func _doing(unit: ArmyUnit) -> String:
	if unit.mustering > 0:
		return "Fitting out" if unit.laid_up else "Being built" if NavyMechanic.is_ship(state, unit) else "Mustering"
	if unit.retreating:
		return "Retreating"
	if NavyMechanic.is_ship(state, unit):
		if unit.laid_up:
			return "Mothballed"
		if not unit.voyage.is_empty():
			return "Sailing"
		if unit.patrol:
			return "On patrol"
		return "At rest" if not NavyMechanic.in_port(state, unit) else "Repairing" if unit.hull < 1.0 else "In port"
	if BattleMechanic.in_battle(state, unit):
		return "Fighting"
	if unit.garrison:
		return "Surrounded" if FortMechanic.is_surrounded(state, unit) else "In the fort"
	if unit.at_sea:
		return "Sailing"
	if unit.boarding > 0:
		return "Boarding"
	if unit.waiting != "":
		return "Waiting"
	if not unit.route.is_empty():
		return "Marching"
	return "Foraging" if unit.foraging else "Resting"


func _describe(unit: ArmyUnit) -> String:
	var kind := ArmyMechanic.kind(state, unit)
	var lines: Array[String] = ["%s: %d %s, once %s." % [unit.name, roundi(unit.pop.size),
		state.cultures[unit.pop.culture].name, state.classes[unit.pop.pop_class].name.to_lower()], kind.description]
	if unit.mustering > 0:
		lines.append("Ready to move in %d days." % unit.mustering)
	if NavyMechanic.is_ship(state, unit):
		lines.append("Hull %d%%. Home port: %s." % [roundi(unit.hull * 100.0), state.provinces[unit.province()].name])
		if unit.laid_up:
			lines.append("Mothballed, with %d men aboard to keep it. It cannot be attacked at sea, but an enemy who occupies %s burns it." % [roundi(unit.pop.size), state.provinces[unit.province()].name])
		elif NavyMechanic.in_port(state, unit):
			var port := NavyMechanic.haven(state, unit)
			lines.append("In port in %s. It cannot be attacked there, and regains %s%% of its hull a day." % [state.provinces[port].name, String.num(NavyMechanic.repairs_daily(state, port) * 100.0, 1)])
		else:
			lines.append("Right-click the sea to patrol there, or one of your harbours to go into port.")
			if NavyMechanic.fuel_needed(state, unit) > 0.0:
				lines.append("Its engines burn %d fuel a month at sea. Last month it got %d%% of that." % [roundi(NavyMechanic.fuel_needed(state, unit)), roundi(unit.fires * 100.0)])
	else:
		lines.append("Morale %d%%." % roundi(unit.morale * 100.0))
	if unit.garrison:
		lines.append("Inside the fort of %s, which has food for %d days if it is surrounded." % [state.provinces[unit.province()].name, FortMechanic.food_days(state, state.provinces[unit.province()])])
	if unit.waiting != "":
		lines.append(unit.waiting)
	if not unit.route.is_empty():
		lines.append("On the way to %s. It arrives in about %d days." % [state.provinces[unit.route.back()].name, MarchingMechanic.days_to_go(state, unit)])
	lines.append("Last month: food %d%%, gunpowder %d%%, weapons %d%%, pay %d%%." % [roundi(unit.pop.food * 100.0), roundi(unit.gunpowder * 100.0), roundi(unit.weapons * 100.0), roundi(unit.paid * 100.0)])
	if NavyMechanic.is_ship(state, unit):
		return "\n".join(lines)
	if kind.has("arms"):
		var weapon := "Weapon: %s." % EquipmentMechanic.name_of(state, EquipmentMechanic.pattern_of(state, unit))
		if unit.next_pattern != "":
			weapon += " %d%% of the men already have the next one: %s." % [roundi(unit.swapped * 100.0), EquipmentMechanic.name_of(state, unit.next_pattern)]
		lines.append(weapon)
	var kept: Array[String] = []
	for good: String in kind.get("keeps", {}):
		kept.append("%s %d%%" % [state.goods[good].name.to_lower(), roundi(EquipmentMechanic.share_of(unit, good) * 100.0)])
	if EquipmentMechanic.gets_uniforms(state, state.countries[unit.country], unit):
		kept.append("uniforms %d%%" % roundi(unit.uniforms * 100.0))
	if not kept.is_empty():
		lines.append("Of what it needs it has: %s." % ", ".join(kept))
	if unit.at_sea:
		lines.append("Food aboard for %.1f months." % unit.rations)
	else:
		lines.append("%d%% of its supplies can get here from home." % roundi(unit.line * 100.0))
		var link := SeaLaneMechanic.weakest_link(state, unit)
		if link != "":
			lines.append(link)
		var lane: Dictionary = state.sea_lanes.get(unit.country, {}).get(unit.coast, {})
		if not lane.is_empty():
			lines.append("They sail from %s to %s in %d days. Freight for all your men there: %d coins a month." % [state.provinces[lane.from].name, state.provinces[unit.coast].name, ceili(lane.days), roundi(lane.freight)])
		lines.append("An army could still forage %s grain here." % Style.number(SupplyMechanic.larder(state, state.provinces[unit.province()])))
	if kind.has("carries"):
		var parts: Array[String] = []
		for good: String in kind.carries:
			parts.append("%s of %s %s" % [Style.number(unit.stores.get(good, 0.0)), Style.number(SupplyMechanic.room_for(state, unit, good)), state.goods[good].name.to_lower()])
		lines.append("Carrying %s." % Chronicle.join_words(parts))
	return "\n".join(lines)
