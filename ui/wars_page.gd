class_name WarsPage
extends VBoxContainer
## The encyclopedia's list of wars since the start of the game, newest first.

signal war_chosen(id: int)

var state: GameState
var only_mine := false
var _filter := HBoxContainer.new()
var _list := VBoxContainer.new()


func _init() -> void:
	add_child(_filter)
	add_child(_list)


func refresh() -> void:
	Style.clear(_filter)
	for mine: bool in [false, true]:
		var button := Style.small(Style.button("Wars of %s" % state.countries[state.player].map_name if mine else "All wars", func() -> void:
			only_mine = mine
			refresh.call_deferred()))
		button.toggle_mode = true
		button.button_pressed = mine == only_mine
		_filter.add_child(button)
	Style.clear(_list)
	var shown := WarRecordMechanic.all(state).filter(func(record: Dictionary) -> bool: return not only_mine or record.losses.has(state.player))
	if shown.is_empty():
		_list.add_child(Style.wrapped("No wars yet. Each war is recorded here from the day it begins."))
	for record: Dictionary in shown:
		_list.add_child(Style.heading(record.name))
		_list.add_child(Style.wrapped(WarWindow.summary(state, record), Style.TEXT))
		_list.add_child(Style.wrapped(cost_text(record), Style.TEXT))
		_list.add_child(open_button("Open the full record", record.id, war_chosen))


static func cost_text(record: Dictionary) -> String:
	var fights: int = record.fights.size() + record.smaller.get("fights", 0)
	return "%s. %s soldiers lost and %s civilians killed." % ["No battles" if fights == 0 else "1 battle or siege" if fights == 1 else "%d battles and sieges" % fights,
		Style.number(WarRecordMechanic.soldiers_lost(record)), Style.number(WarRecordMechanic.civilians_lost(record))]


static func open_button(text: String, id: int, chosen: Signal) -> Button:
	var button := Style.small(Style.button(text, func() -> void: chosen.emit(id)))
	button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	return button
