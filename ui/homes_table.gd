class_name HomesTable
extends VBoxContainer
## Lists where a group of pops lives, largest first. The + beside a place shows who they are there.

const SHOWN := 25   ## Places listed before the player asks for all of them.

var _open := {}     ## Place -> true. "" stands for the whole list.


func show_homes(state: GameState, pops: Array[Pop], whom: String, by := "") -> void:
	## whom is the title of the last column, the share of this whole group. by is what a place is divided into: "pop_class", "culture" or nothing.
	Style.clear(self)
	var homes := {}   ## Place -> its pops of this group.
	for pop in pops:
		homes.get_or_add(pop.province, []).append(pop)
	var people := {}
	var total := 0.0
	for home: String in homes:
		people[home] = _count(homes[home])
		total += people[home]
	var order := homes.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return people[a] > people[b])
	if order.is_empty():
		add_child(Style.wrapped("Nobody."))
		return
	var grid := GridContainer.new()
	grid.columns = 4
	Style.ledger(grid)
	for title: String in ["Place", "People", "Of the place", whom]:
		grid.add_child(Style.label(title))
	for home: String in order if _open.has("") else order.slice(0, SHOWN):
		var everyone := _count(state.everyone_in(state.provinces[home]))
		grid.add_child(_place(state, pops, whom, by, home))
		_figures(grid, people[home], everyone, total, Style.TEXT)
		if by != "" and _open.has(home):
			_show_parts(grid, state, homes[home], by, everyone, total)
	add_child(grid)
	if order.size() > SHOWN:
		var more := Style.small(Style.button("Show the largest %d" % SHOWN if _open.has("") else "Show all %d places" % order.size(), func() -> void:
			_turn("")
			show_homes(state, pops, whom, by)))
		more.size_flags_horizontal = SIZE_SHRINK_BEGIN
		add_child(more)


func _place(state: GameState, pops: Array[Pop], whom: String, by: String, home: String) -> Control:
	var place: Province = state.provinces[home]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	if by != "":
		var toggle := Style.small(Style.button("–" if _open.has(home) else "+", func() -> void:
			_turn(home)
			show_homes(state, pops, whom, by)))
		toggle.custom_minimum_size.x = 30
		row.add_child(toggle)
	var name := Style.label(place.name)
	name.tooltip_text = "Part of %s" % state.countries[place.owner].name if place.owner != "" else "Land without a state"
	name.mouse_filter = MOUSE_FILTER_PASS
	row.add_child(name)
	return row


func _show_parts(grid: GridContainer, state: GameState, here: Array, by: String, everyone: float, total: float) -> void:
	var parts := {}
	for pop: Pop in here:
		parts[pop.get(by)] = parts.get(pop.get(by), 0.0) + pop.size
	var order := parts.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return parts[a] > parts[b])
	var entries: Dictionary = state.classes if by == "pop_class" else state.cultures
	for part: String in order:
		var row := HBoxContainer.new()
		row.add_child(Style.spacer(34))
		row.add_child(Style.swatch(Color(entries[part].color), entries[part].name))
		grid.add_child(row)
		_figures(grid, parts[part], everyone, total, Style.QUIET)


func _figures(grid: GridContainer, people: float, everyone: float, total: float, color: Color) -> void:
	grid.add_child(Style.label(Style.number(people), color))
	grid.add_child(Style.label(Style.share(people, everyone), color))
	grid.add_child(Style.label(Style.share(people, total), color))


func _turn(place: String) -> void:
	if not _open.erase(place):
		_open[place] = true


static func _count(pops: Array) -> float:
	var people := 0.0
	for pop: Pop in pops:
		people += pop.size
	return people
