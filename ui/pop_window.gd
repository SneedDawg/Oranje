class_name PopWindow
extends MapWindow
## Everything about one pop: its portrait, how it lives, how it has grown and how it should grow.

signal culture_chosen(culture: String)

const FACE := 240

var pop_id := 0
var _portrait := Style.portrait(FACE)
var _toggle: PortraitToggle
var _who := Style.wrapped("", Style.TEXT)
var _life := GridContainer.new()
var _growth := GridContainer.new()
var _chart := RecordChart.new()
var _chart_note := Style.wrapped("")
var _about := VBoxContainer.new()
var _shown := ""              ## The people of the pop on show.


func _init() -> void:
	super()
	custom_minimum_size = Vector2(790, 700)
	var page := VBoxContainer.new()
	var scroll := Style.scroller(page, "Pop")
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(scroll)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	page.add_child(top)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = FACE
	top.add_child(left)
	_portrait.texture_filter = TEXTURE_FILTER_LINEAR
	left.add_child(_portrait)
	_toggle = PortraitToggle.add_to(_portrait, func() -> void:
		Portraits.swap(_find())
		refresh())
	left.add_child(_who)
	var people := Style.small(Style.button("About this people", func() -> void: culture_chosen.emit(_shown)))
	people.size_flags_horizontal = SIZE_SHRINK_BEGIN
	left.add_child(people)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(right)
	right.add_child(Style.heading("How they live"))
	_life.columns = 4
	Style.ledger(_life, false)
	right.add_child(_life)
	right.add_child(Style.heading("Growth"))
	_growth.columns = 2
	Style.ledger(_growth, false)
	right.add_child(_growth)
	page.add_child(Style.heading("People over the last two years"))
	_chart.custom_minimum_size.y = 150
	page.add_child(_chart)
	page.add_child(_chart_note)
	page.add_child(_about)


func open(id: int) -> void:
	pop_id = id
	if _find() != null:
		show()
		refresh()


func refresh() -> void:
	if not visible:
		return
	var pop := _find()
	if pop == null:
		hide()   ## It joined another pop, or nobody of it is left.
		return
	var place: Province = state.provinces[pop.province]
	_shown = pop.culture
	_heading.text = PopText.title(state, pop)
	_portrait.texture = Portraits.large_of_pop(state, pop, FACE)
	_toggle.shows_woman = Portraits.is_woman(pop)
	var job := "Soldiers" if pop.unit != 0 else PopText.job(state, pop)
	_who.text = place.name + (", " + state.countries[place.owner].name if place.owner != "" else "") + ("\n" + job if job != "" else "")
	_show_life(pop, place)
	_show_growth(pop)
	_show_past(pop)
	_show_about(pop)


func _find() -> Pop:
	for province: Province in state.provinces.values():
		for pop in province.pops:
			if pop.id == pop_id:
				return pop
	for unit: ArmyUnit in state.units.values():
		if unit.pop.id == pop_id:
			return unit.pop
	return null


func _about_living() -> String:
	var scale: Dictionary = state.rules.living_scale
	var levels: Array[String] = []
	for level: String in scale.levels:
		levels.append("%d %s" % [scale.levels[level], level.to_lower()])
	return "From %d to %d, on one scale for every class. %d is a life that just covers the basic goods of a farmer. Twice as much income adds %d.\nLevels: %s." % [
		scale.least, scale.most, scale.farmers_list, scale.doubling, ", ".join(levels)]


func _show_life(pop: Pop, place: Province) -> void:
	Style.clear(_life)
	var ruled := place.owner != ""
	_pair("Faith", FaithMechanic.name_of(state, pop.faith), state.faith_rules.faiths[pop.faith].about if pop.faith != "" else "")
	var living := LivingScale.of_pop(state, pop)
	_pair("Living standard", "%.1f, %s" % [living, LivingScale.name_of(state, living).to_lower()], _about_living(), Style.living_color(living))
	_pair("Expected living", "%.1f" % LivingScale.expected_by(state, pop), "The living standard they have come to expect. A better life raises it within a few years. A worse one lowers it over about ten years.\nLife below it raises militancy, and makes them likelier to leave or change class. Life above it lowers militancy.")
	_pair("Food", "%d%%" % roundi(pop.food * 100.0), "Share of the food they need that they had last month.", Style.BAD if pop.food < 0.9 else Style.TEXT)
	_pair("Fuel", "%d%%" % roundi(pop.warmth * 100.0), "Share of the fuel they need at home that they had last month.", Style.BAD if pop.warmth < 0.9 else Style.TEXT)
	_pair("Income", "%.2f" % pop.income if ruled else "None", "Coins for each person last month, after tax.")
	var comforts := MarketMechanic.comforts_of(state, place, pop) if state.provinces.get(pop.province) == place and place.pops.has(pop) else {"goods": {}, "coins": 0.0}
	var bought := "Coins each person spends in a month on goods beyond the basic list."
	for good: String in comforts.goods:
		if comforts.coins > 0.0:
			bought += "\n%s: %.3f a month" % [state.goods[good].name, comforts.goods[good]]
	var favourite := MarketMechanic.favourite_of(state, pop.culture)
	if favourite != "":
		bought += "\nFavourite of their people: %s." % state.goods[favourite].name.to_lower()
	_pair("Comforts", "%.2f" % comforts.coins if comforts.coins > 0.0 else "None", bought)
	if not SlaveryMechanic.is_owned(state, pop):
		var habits := IntoxicantMechanic.habits(state, pop.culture, pop.pop_class)
		var kinds := habits.keys()
		kinds.sort_custom(func(a: String, b: String) -> bool: return habits[a] > habits[b])
		var words := "What they are used to spending on beer, wine, spirits and tobacco. When one of them is cheap, they buy more of it."
		for good: String in kinds:
			if habits[good] > 0.0:
				words += "\n%s: %d%%" % [state.goods[good].name, roundi(habits[good] * 100.0)]
				if IntoxicantMechanic.name_for(state, pop.culture, good) != state.goods[good].name.to_lower():
					words += ", which they know as %s" % IntoxicantMechanic.name_for(state, pop.culture, good)
		var first := IntoxicantMechanic.name_for(state, pop.culture, kinds[0])
		_pair("Intoxicants", first.left(1).to_upper() + first.substr(1), words)
	if pop.from_animals > 0.005:
		_pair("Farm animals", "%.2f" % pop.from_animals, "What meat, milk and eggs from their own animals are worth to each person in a month. They are fed with grain that nobody needs.")
	_pair("Savings", "%.2f" % pop.savings if ruled else "None", "Coins kept by each person.")
	_pair("Militancy", "%.1f" % pop.militancy if ruled else "None", "0 to 10: how angry they are.", Style.anger_color(pop.militancy) if ruled else Style.TEXT)
	_pair("Consciousness", "%.1f" % pop.consciousness if ruled else "None", "0 to 10: how clearly they see a cause and a remedy.")
	_pair("Can read", "%d%%" % roundi(pop.literacy * 100.0) if ruled else "None", "Share of them who can read. Readers raise research and gain consciousness sooner.")
	_pair("Women's paid work", "%+.1f points" % (pop.paid_work * 100.0) if ruled else "None", "Above that of a traditional household. It adds labour in workshops and shops, and lowers births.")
	_pair("Height", "%d cm" % roundi(BodyMechanic.height(state, pop)), "A grown man.")
	_pair("Years here", str(pop.months_here / 12), "Years since they came to this province.")


func _pair(name: String, value: String, help: String, color := Style.TEXT) -> void:
	for text: String in [name, value]:
		var cell := Style.label(text, Style.QUIET if text == name else color)
		cell.tooltip_text = help
		cell.mouse_filter = MOUSE_FILTER_PASS
		_life.add_child(cell)
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if text == name else HORIZONTAL_ALIGNMENT_RIGHT


func _show_growth(pop: Pop) -> void:
	Style.clear(_growth)
	for span: Array in [[1, "Change last month"], [12, "Change in the last 12 months"]]:
		var before := pop.size_before(span[0])
		_growth.add_child(Style.label(span[1]))
		_growth.add_child(Style.label("Not known yet", Style.QUIET) if before < 0.0 else _change(pop.size - before, 1))
	if pop.unit != 0:
		return
	var next := PopulationMechanic.outlook(state, pop)
	var total: float = next.born
	_growth.add_child(Style.label("Expected in the next 12 months: births"))
	_growth.add_child(_change(next.born, 1))
	if next.born > 0.0:
		var causes := PopulationMechanic.birth_causes(state, pop)
		for cause: String in causes:
			if absf(causes[cause] * pop.size) >= 0.05:
				_growth.add_child(Style.label("    " + cause, Style.QUIET))
				_growth.add_child(Style.label(Style.signed(causes[cause] * pop.size, 1), Style.QUIET))
	for cause: String in next.died:
		if next.died[cause] >= 0.05:
			total -= next.died[cause]
			_growth.add_child(Style.label("    Deaths: " + cause.to_lower()))
			_growth.add_child(_change(-next.died[cause], 1))
	var sum := Style.label("Expected change")
	sum.add_theme_font_override("font", Style.title_font())
	_growth.add_child(sum)
	var result := _change(total, 1)
	result.text += "  (%s%%)" % Style.signed(100.0 * total / maxf(pop.size, 1.0), 1)
	result.add_theme_font_override("font", Style.title_font())
	_growth.add_child(result)


static func _change(value: float, decimals: int) -> Label:
	var text := Style.signed(value, decimals)
	return Style.label(text, Style.TEXT if text == "0" else (Style.GOOD if value > 0.0 else Style.BAD))


func _show_past(pop: Pop) -> void:
	_chart.visible = pop.past.size() > 1
	_chart_note.visible = not _chart.visible
	_chart_note.text = "The graph starts after two months."
	if not _chart.visible:
		return
	var line: Array[Dictionary] = [{"name": "People", "color": Style.ACCENT, "values": pop.past}]
	_chart.show_series(line, LedgerWindow.month_names(state.records.last, pop.past.size()))


func _show_about(pop: Pop) -> void:
	Style.clear(_about)
	for part: Array in [
			["What moves them", PopText.mood(state, pop)],
			["Property and debt", PopText.ownership(state, pop)],
			["Ancestry and looks", "Ancestry: " + Ancestry.words(state, pop.ancestry) + "\nGenes: " + PopText.look(state, pop) + "\n" + BodyMechanic.describe(state, pop)],
			["How their looks differ", Looks.describe(state, pop)],
			["Way of life", PopText.way(state, pop)]]:
		if part[1] != "":
			_about.add_child(Style.heading(part[0]))
			_about.add_child(Style.wrapped(part[1], Style.TEXT))
