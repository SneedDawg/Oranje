class_name LedgerWindow
extends MapWindow
## The ledger: graphs and figures of the people of a country or a province, from RecordsMechanic.

signal works_opened(province: String, site: String)

const MOST_LINES := 7          ## Peoples with their own colour. The rest are counted together.
const REST := Color("8c8375")
const PROVINCES := "Provinces"
const WORKS := "Works"
const WORKS_ORDERS := ["Most profit first", "Most workers first", "Most open places first", "Highest level first", "By province"]
const SCALES := {"1 year": 12, "5 years": 60, "10 years": 120, "Whole game": 0}   ## Months shown.

## series: what is drawn, in order. all: every series that starts with this, stacked. figure: how numbers are written.
## flow: counted over a month or a year, so that the table adds them up instead of comparing two dates.
const SUBJECTS := {
	"Population": {"series": {"people": ["People", "6d1a3c"]}},
	"Classes": {"all": "class/"},
	"Peoples": {"all": "culture/"},
	"Births and deaths": {"series": {"born": ["Births", "4a7f30"], "died": ["Deaths", "b5402c"]}, "flow": true},
	"Migration": {"series": {"came": ["Came", "2a62a8"], "left": ["Left", "c98a1c"]}, "flow": true},
	"Living standard": {"series": {"living": ["Everyone", "2a1b10"], "expected": ["What everyone expects", "8a7f70"]}, "with": "living/", "figure": "%.2f"},
	"Food": {"series": {"food": ["Food needs met", "4a7f30"]}, "figure": "%"},
	"Workforce": {"series": {"idle/unemployed": ["Unemployed", "b5402c"], "idle/odd_jobs": ["On odd jobs", "c98a1c"], "idle/farmers": ["Farmers without fields", "4a7f30"]}, "stacked": true},
	"Unrest": {"series": {"militancy": ["Militancy", "b5402c"], "consciousness": ["Consciousness", "2a62a8"]}, "figure": "%.1f", "from_zero": true},
	"Soldiers": {"series": {"soldiers": ["Soldiers", "6d1a3c"]}, "from_zero": true},
	"Height": {"series": {"height": ["Height of a grown man, cm", "9a3f86"]}, "figure": "%.1f"},
}

var country := ""              ## Empty for land without a state.
var province := ""             ## Empty for the whole country.
var subject := "Population"
var scale_shown := "5 years"
var as_shares := false
var _countries := OptionButton.new()
var _provinces := OptionButton.new()
var _subjects := HFlowContainer.new()
var _scale_buttons := {}       ## Name in SCALES -> its button.
var _spans := HBoxContainer.new()
var _shares_button: Button
var _chart := RecordChart.new()
var _note := Style.wrapped("")
var _table := GridContainer.new()
var _list := GridContainer.new()   ## Every province of the country side by side.
var _works_choices := HBoxContainer.new()
var _works_kinds := OptionButton.new()    ## Which buildings are listed.
var _works_orders := OptionButton.new()   ## In what order.
var _works := GridContainer.new()  ## Every works of the country, with its owners.
var _lines: Array[Dictionary] = []
var _dates: Array[String] = []
var _moment := -1              ## The date the mouse points at, or -1 for the latest.


func _init() -> void:
	super()
	custom_minimum_size = Vector2(790, 700)
	_heading.text = "Ledger"
	var places := HBoxContainer.new()
	for list: OptionButton in [_countries, _provinces]:
		list.focus_mode = FOCUS_NONE
		list.size_flags_horizontal = SIZE_EXPAND_FILL
		list.clip_text = true
		Style.small(list)
		places.add_child(list)
	_countries.item_selected.connect(func(index: int) -> void:
		country = _countries.get_item_metadata(index)
		province = "" if country != "" else _without_state()[0].id
		refresh())
	_provinces.item_selected.connect(func(index: int) -> void:
		province = _provinces.get_item_metadata(index)
		refresh())
	body.add_child(places)
	for title: String in SUBJECTS.keys() + [PROVINCES, WORKS]:
		var button := Style.small(Style.button(title, func() -> void:
			subject = title
			refresh()))
		button.toggle_mode = true
		_subjects.add_child(button)
	body.add_child(_subjects)
	for title: String in SCALES:
		_scale_buttons[title] = _choice(title, func() -> void: scale_shown = title)
		_spans.add_child(_scale_buttons[title])
	_shares_button = _choice("As shares", func() -> void: as_shares = not as_shares)
	_spans.add_child(Style.spacer(12))
	_spans.add_child(_shares_button)
	body.add_child(_spans)
	for list: OptionButton in [_works_kinds, _works_orders]:
		list.focus_mode = FOCUS_NONE
		Style.small(list)
		list.item_selected.connect(func(_index: int) -> void: refresh())
		_works_choices.add_child(list)
	for title: String in WORKS_ORDERS:
		_works_orders.add_item(title)
	body.add_child(_works_choices)
	body.add_child(_note)
	_chart.pointed_at.connect(func(moment: int) -> void:
		_moment = moment
		_show_table())
	body.add_child(_chart)
	var page := VBoxContainer.new()
	_table.columns = 5
	Style.ledger(_table)
	_list.columns = 8
	Style.ledger(_list)
	page.add_child(_table)
	page.add_child(_list)
	_works.columns = 6
	Style.ledger(_works, true, 5)
	page.add_child(_works)
	var scroll := Style.scroller(page, "Figures")
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(scroll)


func _choice(text: String, action: Callable) -> Button:
	var button := Style.small(Style.button(text, func() -> void:
		action.call()
		refresh()))
	button.toggle_mode = true
	return button


func open(new_country: String, new_province := "") -> void:
	country = new_country
	province = new_province
	if province != "" and subject in [PROVINCES, WORKS]:
		subject = "Population"
	show()
	refresh()


static func month_names(last: int, count: int) -> Array[String]:
	## Names of the last months written down, oldest first. last counts months since the year 0.
	var names: Array[String] = []
	for i in count:
		var month := last - count + 1 + i
		names.append("%s %d" % [Calendar.MONTH_NAMES[month % 12].left(3), month / 12])
	return names


func refresh() -> void:
	if not visible:
		return
	if province != "":
		country = state.provinces[province].owner   ## It may have changed hands.
	if province != "" and subject in [PROVINCES, WORKS]:
		subject = "Population"
	_show_places()
	for button: Button in _subjects.get_children():
		button.set_pressed_no_signal(button.text == subject)
		button.visible = not button.text in [PROVINCES, WORKS] or province == ""
	_list.visible = subject == PROVINCES
	_works.visible = subject == WORKS
	_works_choices.visible = _works.visible
	_table.visible = not _list.visible and not _works.visible
	_chart.visible = _table.visible
	_spans.visible = _table.visible
	if _list.visible:
		_note.visible = false
		_show_list()
		return
	if _works.visible:
		_show_works()
		return
	_shares_button.visible = SUBJECTS[subject].has("all")
	for title: String in _scale_buttons:
		_scale_buttons[title].set_pressed_no_signal(title == scale_shown)
	_shares_button.set_pressed_no_signal(as_shares)
	_read()
	_note.visible = _dates.size() < 2
	_chart.visible = not _note.visible
	_note.text = "Figures are written down at the end of every month. The graph starts after two months."
	_draw_chart()
	_show_table()


func _show_places() -> void:
	_countries.clear()
	for id: String in state.countries:
		_add_choice(_countries, state.countries[id].name, id, country)
	if not _without_state().is_empty():
		_add_choice(_countries, "Land without a state", "", country)
	_provinces.clear()
	if country != "":
		_add_choice(_provinces, "The whole country", "", province)
	var places := _without_state() if country == "" else state.provinces_of(country).duplicate()
	places.sort_custom(func(a: Province, b: Province) -> bool: return a.name < b.name)
	for place: Province in places:
		_add_choice(_provinces, place.name, place.id, province)


static func _add_choice(list: OptionButton, text: String, id: String, chosen: String) -> void:
	list.add_item(text)
	list.set_item_metadata(list.item_count - 1, id)
	if id == chosen:
		list.select(list.item_count - 1)


func _without_state() -> Array[Province]:
	var places: Array[Province] = []
	for place: Province in state.provinces.values():
		if place.owner == "":
			places.append(place)
	return places


# --- Reading the records ---

func _record(span: String) -> Dictionary:
	if state.records.is_empty():
		return {}
	var book: Dictionary = state.records.provinces if province != "" else state.records.countries
	return book.get(province if province != "" else country, {}).get(span, {})


func _by_year() -> bool:
	## The whole game is shown by month until its first months are no longer kept, and by year from then on.
	var records := state.records
	return SCALES[scale_shown] == 0 and not records.is_empty() and records.years >= 2 \
		and (records.recent >= RecordsMechanic.MONTHS_KEPT or records.years * 12 > records.recent + 1)


func _read() -> void:
	## Fills _lines and _dates for the subject and place on show.
	_lines.clear()
	_dates.clear()
	var yearly := _by_year()
	var record := _record("yearly" if yearly else "recent")
	if record.is_empty():
		return
	var flow: bool = SUBJECTS[subject].has("flow")
	if SCALES[scale_shown] > 0:   ## Changes are measured from the month before. Births and moves are counted month by month.
		record = _latest(record, SCALES[scale_shown] + (0 if flow else 1))
	var count: int = record.people.size()
	var back := 1 if flow else 0   ## Births counted on 1 January 1651 are those of 1650.
	if yearly:
		for i in count:
			_dates.append(str(state.records.last / 12 - back - count + 1 + i))
	else:
		_dates = month_names(state.records.last - back, count)
	var about: Dictionary = SUBJECTS[subject]
	for id: String in about.get("series", {}):
		_lines.append({"name": about.series[id][0], "color": Color(about.series[id][1]), "values": _values(record, id, count)})
	var many: String = about.get("all", about.get("with", ""))
	if many == "class/" or many == "living/":
		for pop_class: String in state.classes:
			if record.has(many + pop_class):
				_lines.append({"name": state.classes[pop_class].name, "color": Color(state.classes[pop_class].color), "values": record[many + pop_class]})
	elif many == "culture/":
		_read_peoples(record, count)


static func _latest(record: Dictionary, months: int) -> Dictionary:
	var result := {}
	for id: String in record:
		result[id] = record[id].slice(maxi(0, record[id].size() - months))
	return result


static func _values(record: Dictionary, id: String, count: int) -> PackedFloat32Array:
	if record.has(id):
		return record[id]
	var nothing := PackedFloat32Array()
	nothing.resize(count)
	return nothing


func _read_peoples(record: Dictionary, count: int) -> void:
	## The largest over the whole time have their own band. The rest share one.
	var size := {}
	for id: String in record:
		if id.begins_with("culture/"):
			var sum := 0.0
			for value in record[id]:
				sum += value
			if sum > 0.0:
				size[id] = sum
	var order := size.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return size[a] > size[b])
	var rest := PackedFloat32Array()
	rest.resize(count)
	for i in order.size():
		var values: PackedFloat32Array = record[order[i]]
		if i < MOST_LINES:
			var culture: Dictionary = state.cultures[order[i].trim_prefix("culture/")]
			_lines.append({"name": culture.name, "color": Color(culture.color), "values": values})
		else:
			for j in count:
				rest[j] += values[j]
	if order.size() > MOST_LINES:
		_lines.append({"name": "%d other peoples" % (order.size() - MOST_LINES), "color": REST, "values": rest})


# --- Display ---

func _figure(value: float) -> String:
	match SUBJECTS[subject].get("figure", ""):
		"":
			return Style.number(value)
		"%":
			return "%d%%" % roundi(value * 100.0)
	return SUBJECTS[subject].figure % value


func _draw_chart() -> void:
	var about: Dictionary = SUBJECTS[subject]
	var shares: bool = as_shares and about.has("all")
	_chart.stacked = about.has("all") or about.get("stacked", false)
	_chart.from_zero = about.has("flow") or about.get("from_zero", false)
	_chart.whole = 1.0 if shares else 0.0
	_chart.write = (func(value: float) -> String: return "%d%%" % roundi(value * 100.0)) if shares else _axis_figure
	var drawn: Array[Dictionary] = _lines.duplicate()
	if shares:
		var totals := PackedFloat32Array()
		totals.resize(_dates.size())
		for line in _lines:
			for i in _dates.size():
				totals[i] += line.values[i]
		for k in drawn.size():
			var part: PackedFloat32Array = drawn[k].values.duplicate()
			for i in part.size():
				part[i] /= maxf(totals[i], 1.0)
			drawn[k] = {"name": drawn[k].name, "color": drawn[k].color, "values": part}
	_chart.show_series(drawn, _dates)


func _axis_figure(value: float) -> String:
	## The scale may need finer steps than the table.
	var text := _figure(value)
	if SUBJECTS[subject].has("figure"):
		return text
	return Style.number(value) if absf(value - roundf(value)) < 0.01 else "%.1f" % value


func _show_table() -> void:
	Style.clear(_table)
	if _dates.is_empty() or _lines.is_empty():
		return
	var now := _moment if _moment >= 0 and _moment < _dates.size() else _dates.size() - 1
	var flow: bool = SUBJECTS[subject].has("flow")
	for title: String in ["", "In " + _dates[now], "Total since " + _dates[0], "Average", "Highest"] if flow else ["", _dates[0], _dates[now], "Change", "Change in %"]:
		_table.add_child(Style.label(title))
	var sums := PackedFloat32Array()
	sums.resize(_dates.size())
	for line in _lines:
		_row(line.name, line.color, line.values, now, flow)
		for i in sums.size():
			sums[i] += line.values[i]
	if _chart.stacked and _lines.size() > 1:
		_row("Total", Color.TRANSPARENT, sums, now, flow)


func _row(title: String, color: Color, values: PackedFloat32Array, now: int, flow: bool) -> void:
	_table.add_child(Style.swatch(color, title) if color.a > 0.0 else Style.label(title, Style.QUIET))
	if flow:
		var sum := 0.0
		var most := 0.0
		for i in now + 1:
			sum += values[i]
			most = maxf(most, values[i])
		for value: float in [values[now], sum, sum / (now + 1), most]:
			_table.add_child(Style.label(_figure(value)))
		return
	var change := values[now] - values[0]
	_table.add_child(Style.label(_figure(values[0])))
	_table.add_child(Style.label(_figure(values[now])))
	_table.add_child(Style.label(_change(change)))
	_table.add_child(Style.label("" if values[0] <= 0.0 else Style.signed(100.0 * change / values[0], 1) + "%"))


func _change(value: float) -> String:
	match SUBJECTS[subject].get("figure", ""):
		"":
			return Style.signed(value)
		"%":
			return Style.signed(value * 100.0) + "%"
		"%.2f":
			return Style.signed(value, 2)
	return Style.signed(value, 1)


func _show_list() -> void:
	## Each province with its latest figures. The changes cover the last 12 months, or as long as there are records.
	Style.clear(_list)
	for title: String in ["Province", "People", "Born", "Died", "Came", "Left", "Living", "Mil."]:
		var heading := Style.label(title)
		if title in ["Born", "Died", "Came", "Left"]:
			heading.tooltip_text = "Over the last 12 months"
			heading.mouse_filter = MOUSE_FILTER_PASS
		_list.add_child(heading)
	var places := state.provinces_of(country).duplicate()
	places.sort_custom(func(a: Province, b: Province) -> bool: return a.population() > b.population())
	for place: Province in places:
		var name := Style.small(Style.button(place.name, func() -> void: open(country, place.id)))
		name.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list.add_child(name)
		_list.add_child(Style.label(Style.number(place.population())))
		var record: Dictionary = {} if state.records.is_empty() else state.records.provinces.get(place.id, {}).get("recent", {})
		for flow: String in RecordsMechanic.FLOWS:
			var sum := 0.0
			for value in record.get(flow, PackedFloat32Array()).slice(-12):
				sum += value
			_list.add_child(Style.label(Style.number(sum)))
		var living: float = record.living[-1] if not record.is_empty() else 0.0
		_list.add_child(Style.label("%.2f" % living if not record.is_empty() else "", Style.living_color(living)))
		var anger: float = record.militancy[-1] if not record.is_empty() else 0.0
		_list.add_child(Style.label("%.1f" % anger if not record.is_empty() else "", Style.anger_color(anger)))


func _show_works() -> void:
	## Every works of the kind and in the order the player chose.
	Style.clear(_works)
	if _works_kinds.item_count == 0:
		_add_choice(_works_kinds, "All works", "", "")
		for site: String in state.jobs:
			if WorksOwnerMechanic.has_owners(state, site):
				_add_choice(_works_kinds, MethodMechanic.building_name(state, site), site, "")
		_add_choice(_works_kinds, "Manors", EstateBuildingMechanic.MANOR, "")
		_add_choice(_works_kinds, "Grain mills", EstateBuildingMechanic.MILL, "")
	var kind: String = _works_kinds.get_selected_metadata()
	var nation: Country = state.countries[country]
	var sums := WorksOwnerMechanic.summary(state, nation)
	var parts: Array[String] = []
	for payer: String in sums.profit:
		parts.append("%s %s" % [WorksOwnerMechanic.name_of(state, payer), Style.number(sums.profit[payer])])
	_note.visible = true
	_note.text = "Profit of owners last month, in coins: %s.\nLeft for other nations: %s. Came from works in other nations: %s." % [", ".join(parts) if not parts.is_empty() else "none",
		Style.number(sums.abroad), Style.number(sums.from_abroad)]
	var titles := {"Works": "", "Level": "Each level has places for %d workers" % int(state.rules.pops.normal_size), "Method": "", "Owners": "",
		"Workers": "People at work, and places for them", "Profit": "Coins the owners received last month"}
	for title: String in titles:
		var heading := _figure_cell(title) if title in ["Level", "Workers"] else Style.label(title)
		heading.tooltip_text = titles[title]
		heading.mouse_filter = MOUSE_FILTER_PASS
		_works.add_child(heading)
	var rows: Array[Dictionary] = []
	for place in nation.provinces:
		for site: String in place.trades:
			if place.slots.get(site, 0) == 0 or kind not in ["", site]:
				continue
			var people := 0.0
			for job in MethodMechanic.jobs_of(state, site):
				people += place.workers_in(job)
			var places := WorkMechanic.places(state, place, site)
			rows.append({"place": place, "site": site, "profit": place.trades[site].received, "people": people, "places": places,
				"open": places - people, "level": place.slots[site]})
		if place.manor > 0 and kind in ["", EstateBuildingMechanic.MANOR]:
			rows.append({"place": place, "site": EstateBuildingMechanic.MANOR, "owner": "gentry", "profit": 0.0, "people": 0.0, "places": 0.0, "open": 0.0, "level": place.manor})
		if place.mill != "" and kind in ["", EstateBuildingMechanic.MILL]:
			rows.append({"place": place, "site": EstateBuildingMechanic.MILL, "owner": place.mill, "profit": place.mill_toll, "people": 0.0, "places": 0.0, "open": 0.0, "level": 1})
	var by: String = ["profit", "people", "open", "level", ""][maxi(0, _works_orders.selected)]
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if by != "" and a[by] != b[by]:
			return a[by] > b[by]
		return a.place.name < b.place.name if a.place != b.place else a.site < b.site)
	for row in rows:
		var place: Province = row.place
		var site: String = row.site
		var built := row.has("owner")   ## By an estate for itself: a manor or a grain mill, where nobody is hired.
		var title := EstateBuildingMechanic.name_of(state, nation, site) if built else MethodMechanic.building_name(state, site, place)
		var name := Style.small(Style.button("%s, %s" % [title, place.name], func() -> void: works_opened.emit(place.id, site)))
		name.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var shares: Dictionary = {row.owner: 1.0} if built else WorksOwnerMechanic.stakes(place, site)
		var owners: Array[String] = []
		for payer: String in shares:
			var called := WorksOwnerMechanic.name_of(state, payer)
			owners.append("%s%s %d%%" % [called.left(1).to_upper(), called.substr(1), roundi(shares[payer] * 100.0)])
		_works.add_child(name)
		_works.add_child(_figure_cell(str(row.level)))
		_works.add_child(Style.label("" if built or MineMechanic.is_mine(state, site) else MethodMechanic.name_of(state, MethodMechanic.method_of(state, place, site), site)))
		_works.add_child(Style.label("\n".join(owners)))
		_works.add_child(_figure_cell("" if built else "%s / %s" % [Style.number(row.people), Style.number(row.places)]))
		_works.add_child(Style.label(Style.number(row.profit)))


static func _figure_cell(text: String) -> Label:
	var cell := Style.label(text)
	cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return cell
