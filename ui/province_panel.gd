class_name ProvincePanel
extends VBoxContainer
## Shows the selected province. Orders go out through the "order" signal.

signal order(action: Callable)
signal culture_chosen(culture: String)

var state: GameState
var province_id := ""

var _title := Style.label("", Style.TEXT, 22)
var _summary := Style.wrapped("")
var _rising := VBoxContainer.new()
var _rising_text := Style.wrapped("", Style.BAD)
var _terms: Button
var _realm := VBoxContainer.new()   ## Control, roads and governors. Hidden for land without a state.
var _claim := ClaimPanel.new()
var _control := Style.wrapped("", Style.TEXT)
var _road := Style.wrapped("", Style.TEXT)
var _work := Style.wrapped("", Style.ACCENT)
var _works_buttons := HFlowContainer.new()
var _roads := GridContainer.new()   ## One row for each neighbour a road leads to, or could.
var _harbour := Style.wrapped("", Style.TEXT)
var _improve: Button   ## The next level of harbour works.
var _found: Button
var _stop: Button
var _dismiss: Button
var _bar := CultureBar.new()
var _legend := Style.wrapped("", Style.TEXT)
var _ways := Style.wrapped("", Style.TEXT)
var _classes := GridContainer.new()
var _jobs := GridContainer.new()
var _pops := Tree.new()
var _portrait := Style.portrait(Portraits.SIZE)
var _toggle: PortraitToggle
var _about := Style.wrapped("", Style.TEXT)
var _read_more: Button
var _shown_culture := ""
var _raise := {}      ## Kind of unit -> its button
var _raise_row := HFlowContainer.new()
var _raise_title := Style.heading("Raise the chosen pop as")
var _rally: Button
var _settle: Button
var _land := LandPage.new()
var _pages := {}      ## Name -> the page of this tab.
var _page_buttons := HBoxContainer.new()
var _page := "People"
var _job_rows := {}   ## job id -> {places, pay, build}


func _init() -> void:
	add_child(_title)
	add_child(_summary)
	_rising.add_child(Style.heading("Rising"))
	_rising.add_child(_rising_text)
	_terms = Style.button("", func() -> void:
		order.emit(func() -> String: return Commands.offer_terms(state, state.player, province_id)))
	_terms.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_rising.add_child(_terms)
	add_child(_rising)
	add_child(_claim)
	_claim.order.connect(func(action: Callable) -> void: order.emit(action))
	add_child(_page_buttons)
	var group := ButtonGroup.new()
	for title: String in ["People", "Land", "Roads", "Buildings"]:
		var page := VBoxContainer.new()
		_pages[title] = page
		var choice := Style.small(Style.button(title, func() -> void:
			_page = title
			_show_page()))
		choice.toggle_mode = true
		choice.button_group = group
		choice.button_pressed = title == _page
		choice.size_flags_horizontal = SIZE_EXPAND_FILL
		_page_buttons.add_child(choice)
		add_child(page)
	_land.order.connect(func(action: Callable) -> void: order.emit(action))
	_pages.Land.add_child(_land)
	_pages.Roads.add_child(_realm)
	_realm.add_child(Style.heading("Control, roads and harbour"))
	for row: Control in [_control, _road, _roads, _harbour, _work, _works_buttons]:
		_realm.add_child(row)
	_roads.columns = 3
	Style.ledger(_roads, false, 9)
	_found = Style.button("", func() -> void:
		order.emit(func() -> String: return Commands.found_governor(state, state.player, province_id)))
	_improve = Style.button("", func() -> void:
		order.emit(func() -> String: return Commands.build_harbour(state, state.player, province_id)))
	_stop = Style.button("Stop this work", func() -> void:
		order.emit(func() -> String: return Commands.stop_public_work(state, state.player, province_id)))
	_stop.tooltip_text = "What was already spent is lost."
	_dismiss = Style.button("Dismiss the governor", func() -> void:
		order.emit(func() -> String: return Commands.close_governor(state, state.player, province_id)))
	_dismiss.tooltip_text = "The household goes back to ordinary life. The building is lost."
	Style.seal(_found)
	for button: Button in [_improve, _found, _stop, _dismiss]:
		_works_buttons.add_child(button)
	_pages.People.add_child(Style.heading("Cultures"))
	_pages.People.add_child(_bar)
	_pages.People.add_child(_legend)
	_pages.People.add_child(_ways)
	_pages.People.add_child(Style.heading("Classes"))
	_classes.columns = 4
	Style.ledger(_classes)
	_pages.People.add_child(_classes)
	_pages.Buildings.add_child(Style.heading("Work and buildings"))
	_jobs.columns = 4
	Style.ledger(_jobs)
	_pages.Buildings.add_child(_jobs)
	_pages.People.add_child(Style.heading("Pops"))
	_pops.columns = 7
	_pops.select_mode = Tree.SELECT_ROW
	_pops.hide_root = true
	_pops.column_titles_visible = true
	_pops.custom_minimum_size.y = 260
	_pops.focus_mode = Control.FOCUS_NONE
	var titles := ["Culture", "Class", "Job", "People", "Living", "Mil.", "Con."]
	for i in titles.size():
		_pops.set_column_title(i, titles[i])
		_pops.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
	_pops.set_column_title_tooltip_text(5, "Militancy, 0 to 10: how angry they are")
	_pops.set_column_title_tooltip_text(6, "Consciousness, 0 to 10: how clearly they see a cause and a remedy")
	_pops.set_column_expand_ratio(0, 3)
	_pops.set_column_expand_ratio(1, 2)
	_pops.set_column_expand_ratio(2, 2)
	for i in [3, 4, 5, 6]:
		_pops.set_column_expand(i, false)
		_pops.set_column_custom_minimum_width(i, 50 if i != 3 else 58)
	_pops.item_selected.connect(_show_chosen)
	_pages.People.add_child(Style.rule_columns(_pops))
	var chosen := HBoxContainer.new()
	chosen.add_child(_portrait)
	_toggle = PortraitToggle.add_to(_portrait, _swap_portrait)
	_about.size_flags_horizontal = SIZE_EXPAND_FILL
	chosen.add_child(_about)
	_read_more = Style.button("About this people", func() -> void: culture_chosen.emit(_shown_culture))
	_read_more.size_flags_vertical = SIZE_SHRINK_CENTER
	chosen.add_child(_read_more)
	_pages.People.add_child(chosen)
	_pages.People.add_child(_raise_title)
	_pages.People.add_child(_raise_row)
	_rally = Style.button("", _toggle_rally_point)
	_pages.People.add_child(_rally)
	_settle = Style.button("", _toggle_settlement)
	_pages.People.add_child(_settle)


func _show_page() -> void:
	for title: String in _pages:
		_pages[title].visible = title == _page
	if _page == "Land":
		_land.state = state
		_land.province_id = province_id
		_land.refresh()


func show_province(id: String) -> void:
	province_id = id
	_build_job_rows()
	refresh()


func refresh() -> void:
	var province: Province = state.provinces[province_id]
	var mine := province.owner == state.player
	_title.text = province.name
	_summary.text = "%s. %s land" % [province.description, province.worth]
	if not province.known_for.is_empty():
		_summary.text += ", known for %s" % Chronicle.join_words(province.known_for.map(func(thing: String) -> String: return thing.replace("_", " ")))
	if province.owner == "":
		_summary.text += ".\nNo state rules here. Its %s people live off the land, which could feed about %s." % [
			Style.number(province.population()), Style.number(SubsistenceMechanic.feeds(state, province))]
	else:
		_summary.text += ".\nPart of %s. %s people. Last harvest: %s." % [state.countries[province.owner].name,
			Style.number(province.population()), province.last_harvest]
	if province.occupier != "":
		_summary.text += "\nOccupied by %s. It pays no tax and raises no soldiers." % state.countries[province.occupier].name
	if province.siege_by != "":
		_summary.text += "\n%s is taking it: %d%% done." % [state.countries[province.siege_by].name, roundi(province.siege * 100.0)]
	if province.plundered > 0.05:
		_summary.text += "\nArmies have stripped %d%% of its food stores." % roundi(province.plundered * 100.0)
	for project in province.construction:
		if project.job == "clearing":
			_summary.text += "\nThe %s are clearing land for %d farmers, %d days left." % [EstateMechanic.name_of(state, project.estate), roundi(project.places), project.days_left]
			continue
		_summary.text += "\nBuilding: %s, %d days left." % [state.jobs[project.job].name, project.days_left]

	_rising.visible = state.revolts.has(province_id)
	if _rising.visible:
		_rising_text.text = LawsPanel.rising_text(state, province)
		var cost := RevoltMechanic.terms_cost(state, province)
		_terms.text = "Give them what they want" + (" (%s coins)" % Style.number(cost) if cost > 0.0 else "")
		_terms.visible = mine

	var people := province.people_by("culture")
	_bar.show_people(people, state.cultures)
	var parts: Array[String] = []
	for culture: String in state.cultures:
		if people.has(culture):
			parts.append("%s %d%%" % [state.cultures[culture].name, roundi(100.0 * people[culture] / province.population())])
	_legend.text = "   ".join(parts)
	_ways.text = _ways_text(province)
	_ways.visible = _ways.text != ""

	_claim.state = state
	_claim.province_id = province_id
	_claim.refresh()
	_show_page()
	_show_realm(province, mine)
	_show_classes(province)
	_show_jobs(province, mine)
	_show_pops(province)
	for type: String in state.unit_types:
		if not _raise.has(type):
			_raise[type] = Style.button("", func() -> void: _raise_selected(type))
			_raise[type].tooltip_text = "%s %s coins a month for each man." % [state.unit_types[type].description, state.unit_types[type].pay_per_man]
			for good: String in state.unit_types[type].get("goods", {}):
				_raise[type].tooltip_text += "\nTakes %d %s." % [state.unit_types[type].goods[good], state.goods[good].name.to_lower()]
			_raise_row.add_child(_raise[type])
		var cost: float = state.rules.armies.men * state.unit_types[type].weapons_per_man * state.countries[state.player].market.prices.weapons
		cost += state.countries[state.player].market.cost_of(state.unit_types[type].get("goods", {}))
		_raise[type].visible = province.harbour >= state.unit_types[type].get("harbour", 0)
		_raise[type].text = "%s (%s)" % [state.unit_types[type].name, Style.number(cost) + " coins" if cost > 0.0 else "free"]
	_raise_title.visible = mine
	_raise_row.visible = mine
	_rally.text = "Remove the rally point here" if state.countries[state.player].rally_points.has(province_id) else "Make this a rally point for new units"
	_rally.visible = mine
	_settle.text = "Stop settling this province" if state.countries[state.player].settlement_province == province_id \
		else "Attract settlers here (%s coins a month)" % Style.number(state.rules.government.settlement_monthly_cost)
	_settle.visible = mine


func _show_realm(province: Province, mine: bool) -> void:
	_realm.visible = province.owner != ""
	if province.owner == "":
		return
	var country: Country = state.countries[province.owner]
	_control.text = "Control %d%%" % roundi(province.control * 100.0)
	if absf(province.control_target - province.control) >= 0.005:
		_control.text += ", heading for %d%%" % roundi(province.control_target * 100.0)
	if province.id == country.capital:
		_control.text += ". The capital of %s." % country.name
	else:
		var nearest := ControlMechanic.nearest_seat(state, province)
		if nearest.seat == province.id:
			_control.text += ". A governor sits here."
		elif nearest.seat != "":
			_control.text += ". %d days from %s." % [roundi(nearest.days), state.provinces[nearest.seat].name]
		else:
			_control.text += ". No way there from the capital through your own land or by sea."
	if province.has_seat and GovernorMechanic.household(province) == null:
		_control.text += " The governor's seat stands empty until gentry can be spared."
	_road.text = "Ground: %s." % province.ground.replace("_", " ")
	_show_roads(province, mine)

	var project := province.public_work
	_work.visible = not project.is_empty()
	if not project.is_empty():
		var goal: String = PublicWorksMechanic.rules_of(state, project).name
		if project.kind == "road":
			goal += " to " + state.provinces[project.to].name
		_work.text = "Building: %s, %d%% done with %d people at work." % [goal, roundi(100.0 * (1.0 - project.labour / project.labour_total)), roundi(project.get("crew", 0.0))]
		var short := _goods_text(project.goods)
		if short != "":
			_work.text += " Still needs %s." % short
	_works_buttons.visible = mine
	_show_harbour(province)
	_stop.visible = not project.is_empty()
	_dismiss.visible = province.has_seat
	_found.visible = project.is_empty() and not province.has_seat and province.id != country.capital
	if _found.visible:
		var seat := PublicWorksMechanic.plan(state, province, "governor")
		var governor: Dictionary = state.public_works.governor
		var problem := GovernorMechanic.problem_with_seat(state, country, province)
		_found.text = "Seat a governor (about %s coins)" % Style.number(PublicWorksMechanic.price(state, province, seat))
		_found.disabled = problem != ""
		_found.tooltip_text = problem if problem != "" else "%s coins now, %s, and %s months of labour.\nOne gentry pop leaves its estates to govern, for %d coins a month. Control here becomes %d%% and spreads from here." % [
			Style.number(governor.fee), _goods_text(seat.goods), Style.number(seat.labour), governor.salary, roundi(governor.control * 100.0)]


func _show_harbour(province: Province) -> void:
	_harbour.visible = Routes.is_coast(state, province.id)
	_improve.visible = _harbour.visible and province.public_work.is_empty() and PublicWorksMechanic.problem_with_harbour(state, province) == ""
	if not _harbour.visible:
		return
	var now := Seas.harbour(state, province.id)
	var tile := Seas.port(state, province.id)
	_harbour.text = "Harbour: %s, on %s, where %s %d%% presence." % [now.name, state.sea_tiles[tile].name,
		"you have" if province.owner == state.player else "they have", roundi(PresenceMechanic.of(state, province.owner, tile) * 100.0)]
	if not _improve.visible:
		return
	var plan := PublicWorksMechanic.plan(state, province, "harbour")
	var next: Dictionary = state.public_works.harbours[province.harbour + 1]
	_improve.text = "Build %s (about %s coins)" % [next.name, Style.number(PublicWorksMechanic.price(state, province, plan))]
	_improve.tooltip_text = "%s, and %s months of labour. Upkeep %d coins a month.\nIt adds up to %d%% presence in the seas nearby, so your control crosses them faster. %d units can sail each month, after %d days of loading." % [
		_goods_text(plan.goods).capitalize(), Style.number(plan.labour), next.upkeep, roundi((next.presence - now.presence) * 100.0), next.loads, next.loading_days]


func _show_roads(province: Province, mine: bool) -> void:
	Style.clear(_roads)
	for id in province.neighbours:
		var level := Travel.road_level(state, province.id, id)
		var other: Province = state.provinces[id]
		var problem := PublicWorksMechanic.problem_with_road(state, province, id)
		if level == 0 and (not mine or problem != ""):
			continue
		_roads.add_child(Style.label("To " + other.name, Style.TEXT))
		_roads.add_child(Style.label("%s, %d days" % [state.public_works.roads[level - 1].name if level > 0 else "No road",
			roundi(Travel.step_days(state, province.id, id))], Style.QUIET))
		if not mine or problem != "":
			_roads.add_child(Control.new())
			continue
		var plan := PublicWorksMechanic.plan(state, province, "road", id)
		var rules := PublicWorksMechanic.rules_of(state, plan)
		var build := Style.button("%s (%s)" % [rules.name, Style.number(PublicWorksMechanic.price(state, province, plan))], func() -> void:
			order.emit(func() -> String: return Commands.build_road(state, state.player, province_id, id)))
		build.disabled = not province.public_work.is_empty()
		build.tooltip_text = "Build a %s to %s for about %s coins: %s, and %s months of labour from the labourers and farmers of %s.\nThe way will take %d days. Upkeep %d coins a month." % [
			rules.name.to_lower(), other.name, Style.number(PublicWorksMechanic.price(state, province, plan)), _goods_text(plan.goods), Style.number(plan.labour), province.name,
			roundi(Travel.days_without_road(state, province.id, id) / rules.speed), rules.upkeep]
		if build.disabled:
			build.tooltip_text = "%s can only work on one road, harbour, clearing or governor's seat at a time." % province.name
		_roads.add_child(build)
	_roads.visible = _roads.get_child_count() > 0


func _goods_text(goods: Dictionary) -> String:
	var parts: Array[String] = []
	for good: String in goods:
		if goods[good] >= 0.5:
			parts.append("%s %s" % [Style.number(goods[good]), state.goods[good].name.to_lower()])
	return Chronicle.join_words(parts) if not parts.is_empty() else ""


func _show_classes(province: Province) -> void:
	Style.clear(_classes)
	for title: String in ["Class", "People", "Living standard", "Food"]:
		_classes.add_child(Style.label(title, Style.QUIET))
	for pop_class: String in state.classes:
		var people := 0.0
		var living := 0.0
		var food := 0.0
		for pop in province.pops:
			if pop.pop_class == pop_class:
				people += pop.size
				living += pop.living_standard * pop.size
				food += pop.food * pop.size
		if people <= 0.0:
			continue
		_classes.add_child(Style.label(state.classes[pop_class].name))
		_classes.add_child(Style.label(Style.number(people)))
		_classes.add_child(Style.label("%.2f" % (living / people), Style.living_color(living / people)))
		_classes.add_child(Style.label("%d%%" % roundi(100.0 * food / people), Style.BAD if food / people < 0.9 else Style.TEXT))


func _build_job_rows() -> void:
	## Rows are kept between refreshes so that buttons never vanish under the mouse.
	Style.clear(_jobs)
	_job_rows.clear()
	for title: String in ["Job", "Workers", "Pay", ""]:
		_jobs.add_child(Style.label(title, Style.QUIET))
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		var name_label := Style.label(entry.name)
		name_label.tooltip_text = _recipe(entry)
		name_label.mouse_filter = Control.MOUSE_FILTER_STOP
		var row := {"name": name_label, "places": Style.label(""), "pay": Style.label(""),
			"build": Style.button("", func() -> void:
				order.emit(func() -> String: return Commands.build(state, state.player, province_id, job)))}
		for cell: Control in row.values():
			_jobs.add_child(cell)
		_job_rows[job] = row


func _recipe(entry: Dictionary) -> String:
	var text := "Each worker makes %s %s a month" % [entry.amount, state.goods[entry.makes].name.to_lower()]
	var inputs: Array[String] = []
	for good: String in entry.uses:
		inputs.append("%s %s" % [entry.uses[good], state.goods[good].name.to_lower()])
	text += (" from " + " and ".join(inputs) if not inputs.is_empty() else "") + "."
	if entry.has("needs_way"):
		text += " Only a coast where people live by %s can have one, and they can lead only so many others." % state.ways.ways[entry.needs_way].name.to_lower()
	if entry.has("shares"):
		text += " Shares its places with %s. Build that to make room." % state.jobs[entry.shares].name
	return text


func _show_jobs(province: Province, mine: bool) -> void:
	for job: String in _job_rows:
		var row: Dictionary = _job_rows[job]
		var workers := province.workers_in(job)
		var limited: bool = state.jobs[job].building != "none"
		var visible_row: bool = workers > 0.0 or (limited and (province.slots.has(WorkMechanic.site(state, job)) or (state.jobs[job].building == "works" and province.owner != "") or (mine and state.jobs[job].has("needs_way") and Commands.can_build(state, province, job))))
		for cell: Control in row.values():
			cell.visible = visible_row
		if not visible_row:
			continue
		row.places.text = Style.number(workers)
		if limited:
			row.places.text += " / " + Style.number(WorkMechanic.places(state, province, job))
		row.pay.text = "" if province.owner == "" else "%.2f" % WorkMechanic.pay_for(state, province, job)
		if limited and mine and not state.jobs[job].get("field", false) and not state.jobs[job].has("shares") and (not state.jobs[job].has("needs_way") or Commands.can_build(state, province, job)):
			row.build.text = "+100 (%s)" % Style.number(BuildingMechanic.cost(state, job, state.countries[state.player]))
			row.build.disabled = state.countries[state.player].treasury < BuildingMechanic.cost(state, job, state.countries[state.player])
			row.build.flat = false
		else:
			row.build.text = ""
			row.build.flat = true
			row.build.disabled = true


func _show_pops(province: Province) -> void:
	var chosen := _selected_pop()
	var scroll := _pops.get_scroll()
	_pops.clear()
	var root := _pops.create_item()
	var sorted := province.pops.duplicate()
	sorted.sort_custom(func(a: Pop, b: Pop) -> bool:
		if a.culture != b.culture:
			return a.culture < b.culture
		if a.pop_class != b.pop_class:
			return a.pop_class < b.pop_class
		return a.id < b.id)
	for pop: Pop in sorted:
		var item := _pops.create_item(root)
		item.set_metadata(0, pop.id)
		item.set_text(0, state.cultures[pop.culture].name)
		item.set_icon(0, Portraits.icon_of_pop(state, pop))
		item.set_custom_color(0, Style.on_paper(Color(state.cultures[pop.culture].color)))
		item.set_text(1, state.classes[pop.pop_class].name)
		item.set_text(2, _job_name(pop))
		item.set_text(3, str(roundi(pop.size)))
		item.set_text(4, "%.2f" % pop.living_standard)
		item.set_custom_color(4, Style.living_color(pop.living_standard))
		if province.owner != "":
			item.set_text(5, "%.1f" % pop.militancy)
			item.set_custom_color(5, Style.anger_color(pop.militancy))
			item.set_text(6, "%.1f" % pop.consciousness)
		if pop.id == chosen:
			item.select(0)
	_pops.set_deferred("scroll_vertical", scroll.y)
	_show_chosen()


func _swap_portrait() -> void:
	for pop: Pop in state.provinces[province_id].pops:
		if pop.id == _selected_pop():
			Portraits.swap(pop)
			_pops.get_selected().set_icon(0, Portraits.icon_of_pop(state, pop))
	_show_chosen()


func _show_chosen() -> void:
	var pop: Pop = null
	for other: Pop in state.provinces[province_id].pops:
		if other.id == _selected_pop():
			pop = other
	_portrait.texture = Portraits.of_pop(state, pop) if pop != null else null
	_portrait.visible = pop != null
	if pop != null:
		_toggle.shows_woman = Portraits.is_woman(pop)
	_read_more.visible = pop != null and not AssimilationMechanic.is_mixed(state, pop.culture)
	_shown_culture = pop.culture if pop != null else ""
	_about.text = "Choose a pop from the list to see it here." if pop == null else "%d %s %s\nAncestry: %s\nGenes: %s" % [
		roundi(pop.size), state.cultures[pop.culture].name, state.classes[pop.pop_class].name.to_lower(), Ancestry.words(state, pop.ancestry), Genes.drawn(state.gene_slots, pop.genes) + " · " + Genes.described(state.gene_slots, pop.genes)]
	if pop != null:
		if WaysMechanic.lives_by_it(state, pop):
			_about.text += "\nWay: %s. %s" % [state.ways.ways[pop.way].name, state.ways.ways[pop.way].description]
		_about.text += "\n" + BodyMechanic.describe(state, pop)
		_about.text += _ownership(pop) + _mood(pop)


func _ways_text(province: Province) -> String:
	var parts: Array[String] = []
	var shares := WaysMechanic.shares_in(state, province)
	for way: String in shares:
		parts.append("%s %d%%" % [state.ways.ways[way].name, maxi(1, roundi(shares[way] * 100.0))])
	var lines: Array[String] = []
	if not parts.is_empty():
		lines.append("Ways: " + "   ".join(parts))
	if not province.burns.is_empty():
		lines.append("Burned woods: %d. The soil gives %d%% of its normal grain." % [province.burns.size(), roundi(WaysMechanic.soil(state, province) * 100.0)])
	return "\n".join(lines)


func _ownership(pop: Pop) -> String:
	for other: Pop in state.provinces[province_id].pops:
		if other.id == pop.owner:
			return "\nOwned by the %s gentry here" % state.cultures[other.culture].name
	var people := 0.0
	for other in SlaveryMechanic.people_of(state, pop):
		people += other.size
	var text := "\nOwns %s enslaved people" % Style.number(people) if people > 0.0 else ""
	if pop.debt > 0.0:
		text += "\nOwes %s coins for people it bought" % Style.number(pop.debt * pop.size)
	if pop.months_behind > 0:
		text += ", and is %d months behind" % pop.months_behind
	return text


func _mood(pop: Pop) -> String:
	## Why the pop is as angry as it is, the strongest cause first.
	var owner: String = state.provinces[province_id].owner
	if owner == "":
		return ""
	var causes := UnrestMechanic.causes(state, PoliticsMechanic.context(state, owner), pop)
	var names := causes.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return absf(causes[a]) > absf(causes[b]))
	var parts: Array[String] = []
	for cause: String in names:
		if absf(causes[cause]) >= 0.05:
			parts.append("%s %+.1f" % [cause, causes[cause]])
	var text := "\nMilitancy %.1f, heading for %.1f: %s" % [pop.militancy, UnrestMechanic.total(causes), ", ".join(parts)]
	if pop.revolt != 0:
		return text + "\nIn revolt"
	var effort := UnrestMechanic.effort(state, pop)
	if effort < 0.995:
		text += "\nThey hold back %d%% of their %s" % [roundi((1.0 - effort) * 100.0), "work" if state.class_works(pop.pop_class) or SlaveryMechanic.is_owned(state, pop) else "taxes"]
	if pop.freedom_fund > 0.0:
		text += "\nSaved %d of the %d coins it costs to free one person" % [roundi(pop.freedom_fund * pop.size), roundi(state.rules.slavery.price_of_freedom)]
	return text


func _job_name(pop: Pop) -> String:
	if pop.governs:
		return "Governor's household"
	if pop.job != "":
		return state.jobs[pop.job].name + (" (%d%% on roads)" % roundi(pop.crew_share * 100.0) if pop.crew_share >= 0.005 else "")
	if pop.crew_share >= 0.005:
		return "Public works"
	if state.provinces[pop.province].owner == "":
		return "Settling" if pop.settles != "" else "Lives off the land"
	return "Odd jobs" if PopulationMechanic.is_jobless(state, pop) else ""


func _selected_pop() -> int:
	var item := _pops.get_selected()
	return item.get_metadata(0) if item != null else 0


func _toggle_rally_point() -> void:
	var place := province_id
	var on: bool = not state.countries[state.player].rally_points.has(place)
	order.emit(func() -> String: return Commands.set_rally_point(state, state.player, place, on))


func _raise_selected(type: String) -> void:
	var pop := _selected_pop()
	order.emit(func() -> String:
		return "Choose a pop from the list first." if pop == 0 else Commands.raise_unit(state, state.player, pop, type))


func _toggle_settlement() -> void:
	var target := "" if state.countries[state.player].settlement_province == province_id else province_id
	order.emit(func() -> String: return Commands.set_settlement(state, state.player, target))
