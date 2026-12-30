class_name PopulationChange
extends Label
## How many people the player's nation gained or lost last month, in small figures beside its population.
## Pointing anywhere at the population shows the causes. The figures come from RecordsMechanic.

const GAIN := Color("a9c98f")   ## Green and red that can be read on dark wood.
const LOSS := Color("e39a87")

var _change := {}


func _init() -> void:
	add_theme_font_size_override("font_size", 14)
	size_flags_vertical = SIZE_SHRINK_CENTER


func answer_for(plaque: Control) -> void:
	## Covers the whole box, so that the icon and the population show the causes too.
	for part: Control in plaque.find_children("*", "Control", true, false):
		part.mouse_filter = MOUSE_FILTER_IGNORE
	var cover := Cover.new()
	cover.figure = self
	cover.tooltip_text = "Causes"   ## Only makes Godot ask for the tooltip.
	plaque.add_child(cover)


func show_change(country: Country) -> void:
	_change = country.last_change
	visible = not _change.is_empty()
	if visible:
		var people := roundi(_change.people)
		text = _signed(people)
		add_theme_color_override("font_color", Style.LIGHT_QUIET if people == 0 else (GAIN if people > 0 else LOSS))


func causes() -> Control:
	var box := VBoxContainer.new()
	box.add_child(Style.label("Population change last month", Style.TEXT, 17))
	if _change.is_empty():
		box.add_child(Style.label("The first count comes at the end of the month.", Style.QUIET))
		return box
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	box.add_child(grid)
	var people := _whole(_change.causes, roundi(_change.people))
	var names: Array = people.keys().filter(func(cause: String) -> bool: return people[cause] != 0)
	names.sort_custom(func(a: String, b: String) -> bool: return people[a] > people[b])   ## Gains first, the worst loss last.
	for cause: String in names:
		_add_row(grid, cause, people[cause])
	box.add_child(HSeparator.new())
	var total := GridContainer.new()
	total.columns = 2
	box.add_child(total)
	_add_row(total, "Total", roundi(_change.people))
	return box


static func _whole(parts: Dictionary, total: int) -> Dictionary:
	## The parts in whole people, rounded so that they add up to the total.
	var result := {}
	var left := total
	for part: String in parts:
		result[part] = floori(parts[part])
		left -= result[part]
	var order := parts.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return parts[a] - result[a] > parts[b] - result[b])
	for i in mini(left, order.size()):
		result[order[i]] += 1
	return result


static func _add_row(grid: GridContainer, cause: String, people: int) -> void:
	var name_label := Style.label(cause, Style.TEXT)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_child(name_label)
	var figure := Style.label(_signed(people), Style.TEXT if people == 0 else (Style.GOOD if people > 0 else Style.BAD))
	figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(figure)


static func _signed(people: int) -> String:
	return ("+" if people > 0 else "") + Style.number(people)


class Cover extends Control:
	var figure: PopulationChange

	func _make_custom_tooltip(_text: String) -> Object:
		return figure.causes()
