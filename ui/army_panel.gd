class_name ArmyPanel
extends VBoxContainer
## The player's units.

signal order(action: Callable)
signal unit_chosen(unit: int)

var state: GameState
var selected := 0
var move_together := false     ## Whether an order goes to every unit in the same province.
var _rally := Style.wrapped("")
var _gather: Button
var _list := Tree.new()
var _portrait := Style.portrait(Portraits.SIZE)
var _toggle: PortraitToggle
var _details := Style.wrapped("", Style.TEXT)
var _foraging := CheckButton.new()
var _garrison := CheckButton.new()
var _patrol := CheckButton.new()
var _to_rally: Button
var _disband: Button


func _init() -> void:
	add_child(Style.wrapped("Raise units in the Province tab. Choose a unit here or on the map, then right-click a province to send it there. A unit aboard ship can be turned around the same way. It takes a ship when that is much quicker."))
	add_child(_rally)
	_gather = Style.button("Gather everyone at the rally points", func() -> void:
		order.emit(func() -> String: return Commands.rally_everyone(state, state.player)))
	add_child(_gather)
	_list.columns = 5
	_list.hide_root = true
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
	_list.item_selected.connect(func() -> void: unit_chosen.emit.call_deferred(_list.get_selected().get_metadata(0)))
	add_child(Style.rule_columns(_list))
	var together := CheckButton.new()
	together.text = "Move everyone in the same province together"
	together.focus_mode = Control.FOCUS_NONE
	together.toggled.connect(func(on: bool) -> void: move_together = on)
	add_child(together)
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
		_order_units(func(unit: int) -> String: return Commands.set_patrol(state, state.player, unit, on)))
	add_child(_patrol)
	_to_rally = Style.button("Send to the nearest rally point", func() -> void:
		_order_units(func(unit: int) -> String: return Commands.rally_unit(state, state.player, unit)))
	add_child(_to_rally)
	_disband = Style.button("Disband and settle here", func() -> void:
		var unit := selected
		order.emit(func() -> String: return Commands.disband_unit(state, state.player, unit)))
	add_child(_disband)


func chosen_units() -> Array[int]:
	## The selected unit, or everyone with it when units move together.
	var result: Array[int] = []
	var chosen: ArmyUnit = state.units.get(selected)
	if chosen == null:
		return result
	for unit in state.units_of(state.player):
		if unit == chosen or (move_together and unit.province() == chosen.province() and unit.at_sea == chosen.at_sea and unit.tile == chosen.tile and unit.garrison == chosen.garrison):
			result.append(unit.id)
	return result


func _order_units(action: Callable) -> void:
	var units := chosen_units()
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
	_list.set_block_signals(true)
	_list.clear()
	var root := _list.create_item()
	for unit in state.units_of(state.player):
		var item := _list.create_item(root)
		item.set_metadata(0, unit.id)
		item.set_text(0, unit.name)
		item.set_icon(0, Portraits.icon_of_pop(state, unit.pop))
		item.set_text(1, state.sea_tiles[unit.tile].name if unit.tile != "" else "At sea" if unit.at_sea else state.provinces[unit.province()].name)
		item.set_text(2, str(roundi(unit.pop.size)))
		item.set_text(3, "%d%%" % roundi(unit.supply * 100.0))
		item.set_custom_color(3, Style.BAD if unit.supply < 0.8 else Style.TEXT)
		item.set_text(4, _doing(unit))
		if unit.id == selected:
			item.select(0)
	_list.set_block_signals(false)
	var chosen: ArmyUnit = state.units.get(selected)
	for control: Control in [_portrait, _foraging, _to_rally, _disband]:
		control.visible = chosen != null
	_details.text = "No unit chosen." if chosen == null else _describe(chosen)
	_garrison.visible = chosen != null and (chosen.garrison or FortMechanic.problem_with_garrison(state, chosen) == "")
	var ship := chosen != null and NavyMechanic.is_ship(state, chosen)
	_patrol.visible = ship
	if ship:
		_foraging.hide()
		_to_rally.hide()
		_patrol.set_pressed_no_signal(chosen.patrol)
	if chosen != null:
		_portrait.texture = Portraits.of_pop(state, chosen.pop)
		_toggle.woman = "Show a woman of the camp"
		_toggle.shows_woman = Portraits.is_woman(chosen.pop)
		_garrison.set_pressed_no_signal(chosen.garrison)
		_foraging.set_pressed_no_signal(chosen.foraging)
		_to_rally.disabled = points.is_empty() or chosen.at_sea
		_disband.disabled = chosen.at_sea and not ship or state.provinces[chosen.province()].owner != state.player


func _doing(unit: ArmyUnit) -> String:
	if unit.mustering > 0:
		return "Being built" if NavyMechanic.is_ship(state, unit) else "Mustering"
	if unit.retreating:
		return "Retreating"
	if NavyMechanic.is_ship(state, unit):
		return "Sailing" if not unit.voyage.is_empty() else "On patrol" if unit.patrol else "Repairing" if unit.hull < 1.0 else "At rest"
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
		lines.append("Hull %d%%. Home port: %s. Right-click any sea tile to sail there. It is repaired at rest in a tile with your docks." % [roundi(unit.hull * 100.0), state.provinces[unit.province()].name])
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
	if unit.at_sea:
		lines.append("Food aboard for %.1f months." % unit.rations)
	else:
		lines.append("%d%% of its supplies can get here from home." % roundi(unit.line * 100.0))
		lines.append("An army could still forage %s grain here." % Style.number(SupplyMechanic.larder(state, state.provinces[unit.province()])))
	if kind.has("carries"):
		var parts: Array[String] = []
		for good: String in kind.carries:
			parts.append("%s of %s %s" % [Style.number(unit.stores.get(good, 0.0)), Style.number(SupplyMechanic.room_for(state, unit, good)), state.goods[good].name.to_lower()])
		lines.append("Carrying %s." % Chronicle.join_words(parts))
	return "\n".join(lines)
