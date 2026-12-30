class_name TechsWindow
extends MapWindow
## Every tech the player's nation can learn, as a tree with a page for each branch, or as two lists: known, and to research.
## The chosen tech and the queue stand below. A click on a tech further on queues all that comes before it.
## The branches and their rows are in research.json. The columns follow from the age and from what comes before.

signal order(action: Callable)

const WIDE := 1330.0
const TREE_HIGH := 368.0
const NODE_HIGH := 42.0
const NODE_WIDE := 178.0       ## At most.
const GAP := 26.0              ## Between two columns, where the lines run.
const LOW_HIGH := 168.0
const LINK := Color("1f4f86")
const FACES := {"known": "button_known", "queued": "button_on", "open": "tip", "closed": "tip"}

var chosen := ""
var _branch := 0
var _as_lists := false
var _views := {}               ## "Tree" and "Known and to research" -> its button.
var _tabs := HBoxContainer.new()
var _ages := Panel.new()
var _tree := Control.new()
var _lists := HBoxContainer.new()
var _known := Tree.new()
var _ahead := Tree.new()
var _about := VBoxContainer.new()
var _queue := VBoxContainer.new()
var _lines: Array[Dictionary] = []   ## {points, hot}


func _init() -> void:
	super()
	custom_minimum_size.x = WIDE + 68.0
	var top: HBoxContainer = _heading.get_parent()
	var group := ButtonGroup.new()
	for view: String in ["Tree", "Known and to research"]:
		var button := Style.small(Style.button(view, func() -> void:
			_as_lists = _views["Known and to research"].button_pressed
			refresh.call_deferred()))
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		_views[view] = button
		top.add_child(button)
		top.move_child(button, top.get_child_count() - 2)
	_views.Tree.set_pressed_no_signal(true)
	_tabs.add_theme_constant_override("separation", 4)
	body.add_child(_tabs)
	_ages.custom_minimum_size = Vector2(WIDE, 32)
	_ages.add_theme_stylebox_override("panel", SkinBox.make("heading", Vector2(12, 12), Vector2.ZERO))
	body.add_child(_ages)
	_tree.custom_minimum_size = Vector2(WIDE, TREE_HIGH)
	_tree.draw.connect(_draw_lines)
	body.add_child(_tree)
	_lists.custom_minimum_size = Vector2(WIDE, TREE_HIGH + 74.0)
	_lists.add_theme_constant_override("separation", 16)
	for list: Tree in [_known, _ahead]:
		list.columns = 3
		list.column_titles_visible = true
		list.hide_root = true
		list.focus_mode = FOCUS_NONE
		list.select_mode = Tree.SELECT_ROW
		list.size_flags_horizontal = SIZE_EXPAND_FILL
		list.set_column_expand_ratio(0, 3)
		list.set_column_expand_ratio(1, 3)
		list.set_column_expand_ratio(2, 3)
		for column in 3:
			list.set_column_title_alignment(column, HORIZONTAL_ALIGNMENT_LEFT)
			list.set_column_clip_content(column, true)
		list.item_selected.connect(func() -> void:
			chosen = list.get_selected().get_metadata(0)
			_branch = _branch_of(chosen)
			(_ahead if list == _known else _known).deselect_all()
			_show_low.call_deferred())
		_lists.add_child(Style.rule_columns(list))
	body.add_child(_lists)
	body.add_child(HSeparator.new())
	var low := HBoxContainer.new()
	low.custom_minimum_size.y = LOW_HIGH
	low.add_theme_constant_override("separation", 14)
	_about.size_flags_horizontal = SIZE_EXPAND_FILL
	_about.add_theme_constant_override("separation", 4)
	low.add_child(_about)
	low.add_child(VSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 440
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_queue.size_flags_horizontal = SIZE_EXPAND_FILL
	_queue.add_theme_constant_override("separation", 2)
	scroll.add_child(_queue)
	low.add_child(scroll)
	body.add_child(low)


func open(tech := "") -> void:
	## Without a tech it shows what the nation works on now.
	var country := _country()
	if tech != "":
		chosen = tech
	elif chosen == "" or country.techs.has(chosen):
		chosen = ResearchMechanic.next_tech(state, country)
	if chosen == "" or not _is_shown(chosen):
		chosen = _techs_in(0).front()
	_branch = _branch_of(chosen)
	show()
	refresh()


func refresh() -> void:
	if not visible:
		return
	_heading.text = "%s: techs in %d" % [_country().name, state.calendar.year]
	_tabs.visible = not _as_lists
	_ages.visible = not _as_lists
	_tree.visible = not _as_lists
	_lists.visible = _as_lists
	if _as_lists:
		_show_lists()
	else:
		_show_tabs()
		_show_tree()
	_show_low()


func _country() -> Country:
	return state.countries[state.player]


func _choose(tech: String) -> void:
	chosen = tech
	_branch = _branch_of(tech)
	refresh.call_deferred()


# --- Which techs ---

func _is_shown(tech: String) -> bool:
	return not ResearchMechanic.about(state, tech).has("waits_for") and (ResearchMechanic.is_for(state, _country(), tech) or _country().techs.has(tech))


func _rows(branch: int) -> Array:
	## The rows of a branch with something to show.
	return state.research_rules.branches[branch].rows.map(func(row: Array) -> Array: return row.filter(_is_shown)).filter(func(row: Array) -> bool: return not row.is_empty())


func _techs_in(branch: int) -> Array:
	var result := []
	for row: Array in _rows(branch):
		result += row
	return result


func _branch_of(tech: String) -> int:
	for i in state.research_rules.branches.size():
		if state.research_rules.branches[i].rows.any(func(row: Array) -> bool: return tech in row):
			return i
	return 0


func _leads_to(tech: String) -> Array:
	return state.research_rules.techs.keys().filter(func(other: String) -> bool: return _is_shown(other) and tech in ResearchMechanic.about(state, other).get("after", []))


func _standing(tech: String) -> String:
	## A key of FACES.
	if _country().techs.has(tech):
		return "known"
	if _country().queue.has(tech):
		return "queued"
	return "open" if ResearchMechanic.problem(state, _country(), tech) == "" else "closed"


func _status(tech: String) -> String:
	var country := _country()
	if country.techs.has(tech):
		return "Known since %d" % _year_learned(tech)
	var place := country.queue.find(tech)
	if place == 0:
		return "Now, %s" % _time_for(tech)
	if place > 0:
		return "Number %d in the queue" % (place + 1)
	var before: Array = ResearchMechanic.about(state, tech).get("after", []).filter(func(other: String) -> bool: return not country.techs.has(other))
	if not before.is_empty():
		## One from another page has no line, so that it is the one to name.
		var elsewhere := before.filter(func(other: String) -> bool: return _branch_of(other) != _branch_of(tech))
		return "After %s%s" % [ResearchMechanic.about(state, (before if elsewhere.is_empty() else elsewhere)[0]).name, " +%d" % (before.size() - 1) if before.size() > 1 else ""]
	var missing := ResearchMechanic.missing_institutions(state, country, [tech] as Array[String])
	return "Needs %s" % missing[0].to_lower() if not missing.is_empty() else _time_for(tech)


func _year_learned(tech: String) -> int:
	return state.calendar.year - ceili((PoliticsMechanic.months(state) - int(_country().techs[tech]) - state.calendar.month + 1) / 12.0)


func _months_for(tech: String) -> float:
	var points: float = _country().researched.get("points", 0.0)
	return ResearchMechanic.months_left(state, _country(), tech, points) if points > 0.0 else ResearchMechanic.left(state, _country(), tech)


func _time_for(tech: String) -> String:
	var points: float = _country().researched.get("points", 0.0)
	return TechsPage.time(ResearchMechanic.months_left(state, _country(), tech, points)) if points > 0.0 else "no research"


# --- The tree ---

func _show_tabs() -> void:
	Style.clear(_tabs)
	var group := ButtonGroup.new()
	for i in state.research_rules.branches.size():
		var techs := _techs_in(i)
		var button := Style.small(Style.button("%s  %d/%d" % [state.research_rules.branches[i].name, techs.filter(func(tech: String) -> bool: return _country().techs.has(tech)).size(), techs.size()], func() -> void:
			_branch = i
			refresh.call_deferred()))
		button.toggle_mode = true
		button.button_group = group
		button.set_pressed_no_signal(i == _branch)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		_tabs.add_child(button)


func _columns(rows: Array) -> Dictionary:
	## Tech -> its column within its age. A tech stands to the right of what comes before it in the same age.
	var result := {}
	var row_of := {}
	for i in rows.size():
		for tech: String in rows[i]:
			row_of[tech] = i
	var techs: Array = row_of.keys()
	techs.sort_custom(func(a: String, b: String) -> bool: return ResearchMechanic.about(state, a).year < ResearchMechanic.about(state, b).year)
	var taken := {}
	for tech: String in techs:
		_place(tech, row_of, result, taken)
	return result


func _place(tech: String, row_of: Dictionary, result: Dictionary, taken: Dictionary) -> int:
	if result.has(tech):
		return result[tech]
	var age := int(ResearchMechanic.about(state, tech).age)
	var column := 0
	for before: String in ResearchMechanic.about(state, tech).get("after", []):
		if row_of.has(before) and int(ResearchMechanic.about(state, before).age) == age:
			column = maxi(column, _place(before, row_of, result, taken) + 1)
	while taken.has([age, row_of[tech], column]):
		column += 1
	taken[[age, row_of[tech], column]] = true
	result[tech] = column
	return column


func _show_tree() -> void:
	Style.clear(_ages)
	Style.clear(_tree)
	_lines.clear()
	var rows := _rows(_branch)
	var columns := _columns(rows)
	var ages: Array = state.research_rules.ages
	var in_age: Array[int] = []
	in_age.resize(ages.size())
	in_age.fill(1)
	for tech: String in columns:
		var age := int(ResearchMechanic.about(state, tech).age) - 1
		in_age[age] = maxi(in_age[age], columns[tech] + 1)
	var step: float = WIDE / in_age.reduce(func(sum: int, count: int) -> int: return sum + count, 0)
	var wide := minf(step - GAP, NODE_WIDE)
	var high := TREE_HIGH / rows.size()
	var left: Array[float] = []
	var x := 0.0
	for i in ages.size():
		left.append(x)
		var title := Style.label("%s  %d" % [ages[i].name, int(ages[i].from)], Style.LIGHT, 16)
		title.position = Vector2(x + 12, 5)
		title.size.x = step * in_age[i] - 14
		title.clip_text = true
		_ages.add_child(title)
		x += step * in_age[i]
	var boxes := {}   ## Tech -> its place.
	for i in rows.size():
		for tech: String in rows[i]:
			boxes[tech] = Rect2(left[int(ResearchMechanic.about(state, tech).age) - 1] + columns[tech] * step + 8, i * high + (high - NODE_HIGH) / 2.0, wide, NODE_HIGH)
	for i in range(1, ages.size()):
		_lines.append({"points": PackedVector2Array([Vector2(left[i] - 4, 0), Vector2(left[i] - 4, TREE_HIGH)]), "hot": false, "edge": true})
	var way := ResearchMechanic.path(state, _country(), chosen)
	for tech: String in boxes:
		_link(tech, boxes, high, way)
		_tree.add_child(_node(tech, boxes[tech]))
	_lines.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return not a.hot and b.hot)
	_tree.queue_redraw()


func _link(tech: String, boxes: Dictionary, high: float, way: Array[String]) -> void:
	var here: Rect2 = boxes[tech]
	var befores: Array = ResearchMechanic.about(state, tech).get("after", []).filter(func(before: String) -> bool: return boxes.has(before))
	for before: String in befores:
		var there: Rect2 = boxes[before]
		var from := Vector2(there.end.x, there.get_center().y)
		var to := Vector2(here.position.x, here.get_center().y)
		if befores.size() > 1:
			to.y += -7.0 if before == befores[0] else 7.0
		var turn := to.x - 6.0 - 4.0 * (roundi(there.position.y / high) % 4)
		var points := PackedVector2Array([from])
		## Past a node in the same row the line runs between the rows.
		if boxes.values().any(func(box: Rect2) -> bool: return box.position.y == there.position.y and box.position.x > there.position.x and box.end.x < here.position.x):
			var between := there.end.y + (high - NODE_HIGH) / 2.0
			points.append_array([Vector2(from.x + 6, from.y), Vector2(from.x + 6, between), Vector2(turn, between)])
		else:
			points.append(Vector2(turn, from.y))
		points.append_array([Vector2(turn, to.y), to])
		_lines.append({"points": points, "hot": tech == chosen or before == chosen or (way.has(tech) and way.has(before))})


func _draw_lines() -> void:
	for line in _lines:
		_tree.draw_polyline(line.points, Style.ACCENT if line.hot else Color(Style.LINE, 0.2 if line.has("edge") else 0.65), 4.0 if line.hot else 2.0)


func _node(tech: String, box: Rect2) -> Button:
	var entry := ResearchMechanic.about(state, tech)
	var standing := _standing(tech)
	var node := Style.button("", _choose.bind(tech))
	node.position = box.position
	node.size = box.size
	for face: String in ["normal", "hover", "pressed", "hover_pressed"]:
		node.add_theme_stylebox_override(face, SkinBox.make(FACES[standing], Vector2(12, 12), Vector2.ZERO))
	if standing == "closed":
		node.self_modulate = Color(0.8, 0.78, 0.76)
	node.tooltip_text = "%s\n%s" % [entry.name, ResearchMechanic.effect_text(state, _country(), tech)]
	var light := standing == "known"
	for text: String in [entry.name, _status(tech)]:
		var is_name: bool = text == entry.name
		var label := Style.label(text, Style.LIGHT if light else Style.TEXT if is_name or standing == "queued" else Style.QUIET, 15 if is_name else 13)
		if is_name:
			label.add_theme_font_override("font", Style.title_font())
		label.position = Vector2(8, 3 if is_name else 20)
		label.size.x = box.size.x - 14
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = MOUSE_FILTER_IGNORE
		node.add_child(label)
	var share: float = _country().research.get(tech, 0.0)
	if share > 0.0 and standing != "known":
		var bar := TechsPage.bar(share)
		bar.custom_minimum_size.y = 4
		bar.position = Vector2(4, box.size.y - 5)
		bar.size = Vector2(box.size.x - 8, 4)
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		node.add_child(bar)
	if tech == chosen:
		var frame := Panel.new()
		var edge := StyleBoxFlat.new()
		edge.draw_center = false
		edge.border_color = Style.ACCENT
		edge.set_border_width_all(3)
		edge.set_expand_margin_all(2)
		frame.add_theme_stylebox_override("panel", edge)
		frame.size = box.size
		frame.mouse_filter = MOUSE_FILTER_IGNORE
		node.add_child(frame)
	return node


# --- The lists ---

func _show_lists() -> void:
	var country := _country()
	var known := []
	var ahead := []
	for i in state.research_rules.branches.size():
		for tech: String in _techs_in(i):
			(known if country.techs.has(tech) else ahead).append(tech)
	known.sort_custom(func(a: String, b: String) -> bool: return country.techs[a] > country.techs[b])
	var rank := {}   ## The queue first, then what is open, the quickest on top, and then the rest by date.
	for tech: String in ahead:
		var place := country.queue.find(tech)
		rank[tech] = float(place) if place >= 0 else 100.0 + _months_for(tech) if _standing(tech) == "open" else 1.0e7 + ResearchMechanic.about(state, tech).year
	ahead.sort_custom(func(a: String, b: String) -> bool: return rank[a] < rank[b])
	_fill(_known, ["Known, %d" % known.size(), "Branch", "Since"], known)
	_fill(_ahead, ["To research, %d" % ahead.size(), "Branch", "Time"], ahead)


func _fill(list: Tree, titles: Array, techs: Array) -> void:
	list.clear()
	for column in 3:
		list.set_column_title(column, titles[column])
	var root := list.create_item()
	for tech: String in techs:
		var row := list.create_item(root)
		row.set_text(0, ResearchMechanic.about(state, tech).name)
		row.set_text(1, state.research_rules.branches[_branch_of(tech)].name)
		row.set_text(2, _status(tech).trim_prefix("Known since "))
		row.set_metadata(0, tech)
		row.set_tooltip_text(0, ResearchMechanic.effect_text(state, _country(), tech))
		if list == _ahead and _standing(tech) == "closed":
			for column in 3:
				row.set_custom_color(column, Style.QUIET)


# --- The chosen tech and the queue ---

func _show_low() -> void:
	Style.clear(_about)
	Style.clear(_queue)
	_show_chosen()
	_show_queue()


func _show_chosen() -> void:
	var country := _country()
	var entry := ResearchMechanic.about(state, chosen)
	var is_known := country.techs.has(chosen)
	var title := HBoxContainer.new()
	title.add_child(Style.label(entry.name, Style.ACCENT, 20))
	title.add_child(Style.label("%d. %s" % [int(entry.year), _status(chosen) if is_known else "%s points" % Style.number(ceilf(ResearchMechanic.cost(state, country, chosen)))], Style.QUIET))
	title.add_child(Style.label(entry.about, Style.QUIET))
	_about.add_child(title)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	columns.add_child(_text(ResearchMechanic.effect_text(state, country, chosen)))
	columns.add_child(_text(_ties(country, entry, is_known)))
	_about.add_child(columns)
	if not is_known:
		_about.add_child(_actions(country))


func _ties(country: Country, entry: Dictionary, is_known: bool) -> String:
	## What it comes after, what it leads to and what changes its cost.
	var before := PackedStringArray(entry.get("after", []).map(_as_link))
	if entry.has("institution"):
		before.append("%s (%s)" % [state.institution_rules.institutions[entry.institution].name, "embraced" if country.embraced.has(entry.institution) else "not embraced yet"])
	var lines := PackedStringArray()
	if not before.is_empty():
		lines.append("Comes after: %s." % ", ".join(before))
	var next := _leads_to(chosen)
	if not next.is_empty():
		lines.append("Leads to: %s." % ", ".join(PackedStringArray(next.map(_as_link))))
	if is_known:
		return "\n".join(lines)
	var parts := ResearchMechanic.cost_parts(state, country, chosen)
	for part: String in parts:
		lines.append("%s: cost %+d%%." % [part, roundi((parts[part] - 1.0) * 100.0)])
	if entry.has("need") and not parts.has(entry.need.text):
		lines.append("Cost %+d%% if: %s." % [-roundi(state.research_rules.costs.need * 100.0), String(entry.need.text).left(1).to_lower() + String(entry.need.text).substr(1)])
	var lesson := ResearchMechanic.yearly_lesson(state, country, chosen)
	if lesson > 0.0 and ResearchMechanic.problem(state, country, chosen) == "":
		lines.append("You pick up %d%% of it a year from %s." % [roundi(lesson * 100.0), ", ".join(ResearchMechanic.teachers(state, country, chosen))])
	return "\n".join(lines)


func _as_link(tech: String) -> String:
	return "[url=%s]%s[/url]" % [tech, ResearchMechanic.about(state, tech).name] if _is_shown(tech) else ResearchMechanic.about(state, tech).name


func _text(text: String) -> RichTextLabel:
	var node := RichTextLabel.new()
	node.bbcode_enabled = true
	node.text = text.replace("[url", "[color=#%s][url" % LINK.to_html(false)).replace("[/url]", "[/url][/color]")
	node.size_flags_horizontal = SIZE_EXPAND_FILL
	node.size_flags_vertical = SIZE_EXPAND_FILL
	node.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	node.add_theme_font_size_override("normal_font_size", 16)
	node.meta_clicked.connect(func(tech: Variant) -> void: _choose(str(tech)))
	return node


func _actions(country: Country) -> Control:
	var row := HBoxContainer.new()
	var way := ResearchMechanic.path(state, country, chosen)
	var now := ResearchMechanic.reachable(state, country, way)
	var missing := ResearchMechanic.missing_institutions(state, country, way)
	if country.queue.has(chosen):
		row.add_child(_order("Take out of the queue", func() -> String: return Commands.unqueue_tech(state, state.player, chosen)))
	elif not now.is_empty():
		var text := "Research"
		if now.size() < way.size():
			text = "Research %d of the %d techs on the way" % [now.size(), way.size()]
		elif way.size() > 1:
			text = "Research all %d techs on the way" % way.size()
		var button := _order(text, func() -> String: return Commands.queue_path(state, state.player, chosen))
		button.tooltip_text = "In this order: %s." % ", ".join(PackedStringArray(now.map(func(tech: String) -> String: return ResearchMechanic.about(state, tech).name)))
		if now.all(func(tech: String) -> bool: return country.queue.has(tech)):
			button.disabled = true
			button.text = "%d of the %d techs on the way are in the queue" % [now.size(), way.size()]
		row.add_child(button)
	if not missing.is_empty():
		row.add_child(Style.label("Embrace first: %s." % ", ".join(missing), Style.BAD))
	_add_masters(row, country)
	return row


func _add_masters(row: HBoxContainer, country: Country) -> void:
	var refused := ResearchMechanic.problem_with_masters(state, country, chosen)
	var foreign := ResearchMechanic.is_foreign_to(state, country, chosen)
	var entry := ResearchMechanic.about(state, chosen)
	if ResearchMechanic.problem_with_masters(state, country, chosen, false) != "":
		if foreign:
			var note := Style.wrapped("%s: %s" % [TechsPage.sentence(ResearchMechanic.masters_name(state, chosen)), refused])
			note.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(note)
		return
	var hire := _order("Hire %s for %s coins" % [ResearchMechanic.masters_name(state, chosen), Style.number(ResearchMechanic.masters_price(state, chosen))], func() -> String: return Commands.hire_masters(state, state.player, chosen))
	hire.disabled = refused != ""
	hire.tooltip_text = refused if refused != "" else "They teach you %d%% of it over %d years." % [roundi(state.research_rules.masters.share * 100.0), int(state.research_rules.masters.years)]
	if refused == "" and foreign and entry.masters.has("institution_yearly"):
		hire.tooltip_text += "\n%s grows by %d points a year in your largest coastal area." % [InstitutionMechanic.about(state, entry.institution).name, roundi(entry.masters.institution_yearly * 100.0)]
	row.add_child(hire)


func _show_queue() -> void:
	var country := _country()
	var title := HBoxContainer.new()
	title.add_child(Style.label("Queue", Style.ACCENT, 20))
	title.add_child(Style.label("%.1f points a month" % country.researched.get("points", 0.0), Style.QUIET))
	_queue.add_child(title)
	if country.queue.is_empty():
		var tech := ResearchMechanic.next_tech(state, country)
		_queue.add_child(Style.wrapped("Empty, so the Clergy choose. They work on %s now." % ResearchMechanic.about(state, tech).name if tech != "" else "Empty. New techs open as you embrace institutions."))
	for i in country.queue.size():
		var tech := country.queue[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var name := _text("%d. %s, %s" % [i + 1, _as_link(tech), _time_for(tech)])
		name.scroll_active = false
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		name.custom_minimum_size.y = 22
		name.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(name)
		if i > 0:
			row.add_child(_order("Put first", func() -> String: return Commands.queue_path(state, state.player, tech, true)))
		row.add_child(_order("Take out", func() -> String: return Commands.unqueue_tech(state, state.player, tech)))
		_queue.add_child(row)


func _order(text: String, command: Callable) -> Button:
	return Style.small(Style.button(text, func() -> void: order.emit.call_deferred(command)))
