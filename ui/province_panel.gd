class_name ProvincePanel
extends VBoxContainer
## Shows the selected province. Orders go out through the "order" signal.

signal order(action: Callable)
signal culture_chosen(culture: String)
signal pop_opened(id: int)          ## The player wants the details of a pop.
signal ledger_opened(province: String)
signal market_opened(center: String)

var state: GameState
var province_id := ""

var _title := Style.label("", Style.TEXT, 22)
var _summary := Style.wrapped("")
var _market := Style.wrapped("", Style.TEXT)
var _to_market: Button
var _rising := VBoxContainer.new()
var _rising_text := Style.wrapped("", Style.BAD)
var _terms: Button
var _free := VBoxContainer.new()   ## Local liberties, if rebels won them here.
var _free_text := Style.wrapped("")
var _end_free: Button
var _realm := VBoxContainer.new()   ## Control, roads and governors. Hidden for land without a state.
var _claim := ClaimPanel.new()
var _control := Style.wrapped("", Style.TEXT)
var _road := Style.wrapped("", Style.TEXT)
var _work := Style.wrapped("", Style.ACCENT)
var _works_buttons := HFlowContainer.new()
var _holding := GridContainer.new()   ## The ways to hold land across the sea, side by side.
var _roads := GridContainer.new()   ## One row for each neighbour a road leads to, or could.
var _harbour := Style.wrapped("", Style.TEXT)
var _improve: Button   ## The next level of harbour works.
var _defences := Style.wrapped("", Style.TEXT)
var _defend: Button    ## The next step of the defences.
var _storm: Button     ## Shown while your army surrounds the fort.
var _found: Button
var _stop: Button
var _dismiss: Button
var _bar := CultureBar.new()
var _legend := Style.wrapped("", Style.TEXT)
var _mixing := Style.wrapped("", Style.QUIET)   ## Mixed families that may become a people.
var _faiths := Style.wrapped("")
var _anger := Style.wrapped("")   ## What the people here are angry about.
var _ways := Style.wrapped("", Style.TEXT)
var _classes := GridContainer.new()
var _jobs := GridContainer.new()
var _arable := Style.wrapped("")
var _hands := WorkforceBox.new()
var _pops := Tree.new()
var _portrait := Style.portrait(Portraits.SIZE)
var _toggle: PortraitToggle
var _about := Style.wrapped("", Style.TEXT)
var _read_more: Button
var _details: Button
var _shown_culture := ""
var _raise := {}      ## Kind of unit -> its button
var _raise_row := HFlowContainer.new()
var _raise_title := Style.heading("Raise the chosen pop as")
var _rally: Button
var _settle: Button
var _ban: Button   ## Forbids slavery in this province.
var _land := LandPage.new()
var _water := WaterPage.new()
var _trade := TradePage.new()
var _health := HealthPage.new()
var _state_works := StateWorksPage.new()
var _pages := {}      ## Name -> the page of this tab.
var _page_buttons := HBoxContainer.new()
var _page := "People"
var _works := WorksBox.new()
var _estate_buildings := EstateBuildingsBox.new()
var _job_rows := {}   ## job id -> {places, pay, build}. Works are in _works.


func _init() -> void:
	add_child(_title)
	add_child(_summary)
	add_child(_market)
	_to_market = Style.small(Style.button("", func() -> void: market_opened.emit(state.provinces[province_id].market)))
	_to_market.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(_to_market)
	_rising.add_child(Style.heading("Revolt"))
	_rising.add_child(_rising_text)
	_terms = Style.button("", func() -> void:
		order.emit(func() -> String: return Commands.offer_terms(state, state.player, province_id)))
	_terms.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_rising.add_child(_terms)
	add_child(_rising)
	_free.add_child(Style.heading("Local liberties"))
	_free.add_child(_free_text)
	_end_free = Style.button("End the liberties", func() -> void:
		order.emit(func() -> String: return Commands.end_liberties(state, state.player, province_id)))
	_end_free.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_free.add_child(_end_free)
	add_child(_free)
	add_child(_claim)
	_claim.order.connect(func(action: Callable) -> void: order.emit(action))
	add_child(_page_buttons)
	var group := ButtonGroup.new()
	for title: String in ["People", "Land", "Water", "Roads", "Trade", "Health", "Buildings"]:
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
	_water.order.connect(func(action: Callable) -> void: order.emit(action))
	_pages.Water.add_child(_water)
	_trade.order.connect(func(action: Callable) -> void: order.emit(action))
	_pages.Trade.add_child(_trade)
	_health.order.connect(func(action: Callable) -> void: order.emit(action))
	_pages.Health.add_child(_health)
	_pages.Roads.add_child(_realm)
	_realm.add_child(Style.heading("Control, roads and defences"))
	_holding.columns = 4
	Style.ledger(_holding)
	for row: Control in [_control, _holding, _road, _roads, _harbour, _defences, _work, _works_buttons]:
		_realm.add_child(row)
	_roads.columns = 3
	Style.ledger(_roads, false, 9)
	_found = Style.button("", func() -> void:
		order.emit(func() -> String: return Sounds.play_if_done(Commands.found_governor(state, state.player, province_id), "build_start")))
	_improve = Style.button("", func() -> void:
		order.emit(func() -> String: return Sounds.play_if_done(Commands.build_harbour(state, state.player, province_id), "build_start")))
	_defend = Style.button("", func() -> void:
		order.emit(func() -> String: return Sounds.play_if_done(Commands.build_defences(state, state.player, province_id), "build_start")))
	_storm = Style.button("", func() -> void:
		order.emit(func() -> String: return Commands.storm_fort(state, state.player, province_id)))
	_storm.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(_storm)
	move_child(_storm, _rising.get_index())
	_stop = Style.button("Stop this work", func() -> void:
		order.emit(func() -> String: return Commands.stop_public_work(state, state.player, province_id)))
	_stop.tooltip_text = "What was already spent is lost."
	_dismiss = Style.button("Dismiss the governor", func() -> void:
		order.emit(func() -> String: return Commands.close_governor(state, state.player, province_id)))
	_dismiss.tooltip_text = "The household goes back to ordinary life. The building is lost."
	Style.seal(_found)
	for button: Button in [_improve, _defend, _found, _stop, _dismiss]:
		_works_buttons.add_child(button)
	_pages.People.add_child(Style.heading("Cultures"))
	_pages.People.add_child(_bar)
	_pages.People.add_child(_legend)
	_pages.People.add_child(_mixing)
	_pages.People.add_child(_faiths)
	_pages.People.add_child(_anger)
	_pages.People.add_child(_ways)
	_pages.People.add_child(Style.heading("Classes"))
	_classes.columns = 4
	Style.ledger(_classes)
	_pages.People.add_child(_classes)
	var ledger := Style.small(Style.button("Graphs of this province", func() -> void: ledger_opened.emit(province_id)))
	ledger.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_pages.People.add_child(ledger)
	_state_works.order.connect(func(action: Callable) -> void: order.emit(action))
	_pages.Buildings.add_child(_state_works)
	_pages.Buildings.add_child(_hands)
	_works.order.connect(func(action: Callable) -> void: order.emit(action))
	_pages.Buildings.add_child(_works)
	_pages.Buildings.add_child(_estate_buildings)
	_pages.Buildings.add_child(Style.heading("Land and other work"))
	_pages.Buildings.add_child(_arable)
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
	_pops.item_activated.connect(func() -> void: pop_opened.emit.call_deferred(_selected_pop()))   ## A double click.
	_pops.tooltip_text = "Double-click a pop for its details."
	_pages.People.add_child(Style.rule_columns(_pops))
	var chosen := HBoxContainer.new()
	chosen.add_child(_portrait)
	_toggle = PortraitToggle.add_to(_portrait, _swap_portrait)
	_about.size_flags_horizontal = SIZE_EXPAND_FILL
	chosen.add_child(_about)
	_read_more = Style.button("About this people", func() -> void: culture_chosen.emit(_shown_culture))
	_details = Style.button("Details", func() -> void: pop_opened.emit(_selected_pop()))
	var about_it := VBoxContainer.new()
	about_it.size_flags_vertical = SIZE_SHRINK_CENTER
	about_it.add_child(_details)
	about_it.add_child(_read_more)
	chosen.add_child(about_it)
	_pages.People.add_child(chosen)
	_pages.People.add_child(_raise_title)
	_pages.People.add_child(_raise_row)
	_rally = Style.button("", _toggle_rally_point)
	_pages.People.add_child(_rally)
	_settle = Style.button("", _toggle_settlement)
	_pages.People.add_child(_settle)
	_ban = Style.button("", func() -> void:
		var forbid: bool = not state.provinces[province_id].no_slavery
		order.emit(func() -> String: return Commands.forbid_slavery_in(state, state.player, province_id, forbid)))
	_pages.People.add_child(_ban)


func show_works(site: String) -> void:
	## Opens the buildings with the details of one of the works.
	_works.chosen = site
	_works.refresh()
	show_page("Buildings")


func show_page(title: String) -> void:
	_page = title
	_page_buttons.get_child(_pages.keys().find(title)).button_pressed = true
	_show_page()


func _show_page() -> void:
	for title: String in _pages:
		_pages[title].visible = title == _page
	if _page == "Land":
		_land.state = state
		_land.province_id = province_id
		_land.refresh()
	elif _page == "Water":
		_water.state = state
		_water.province_id = province_id
		_water.refresh()
	elif _page == "Trade":
		_trade.state = state
		_trade.province_id = province_id
		_trade.refresh()
	elif _page == "Health":
		_health.state = state
		_health.province_id = province_id
		_health.refresh()
	elif _page == "Buildings":
		_state_works.state = state
		_state_works.province_id = province_id
		_state_works.refresh()
		_estate_buildings.state = state
		_estate_buildings.province_id = province_id
		_estate_buildings.refresh()


func show_province(id: String) -> void:
	province_id = id
	_build_job_rows()
	_works.begin(state, id)
	refresh()


func refresh() -> void:
	var province: Province = state.provinces[province_id]
	var mine := province.owner == state.player
	_title.text = province.name
	_summary.text = "%s. %s land" % [province.description, province.worth]
	if not province.known_for.is_empty():
		_summary.text += ", known for %s" % Chronicle.join_words(province.known_for.map(func(thing: String) -> String: return thing.replace("_", " ")))
	if province.population() <= 0.0 and province.owner == "":
		_summary.text += ".\nNobody lives here. The land could feed about %s people." % Style.number(SubsistenceMechanic.feeds(state, province))
	elif province.owner == "":
		_summary.text += ".\nNo state rules here. Its %s people live off the land. Its fields could feed about %s." % [
			Style.number(province.population()), Style.number(SubsistenceMechanic.feeds(state, province))]
		_summary.text += _settlers_text(province)
	else:
		_summary.text += ".\nPart of %s. %s people. Last harvest: %s." % [state.countries[province.owner].name,
			Style.number(province.population()), province.last_harvest]
	var hunting := TribeMechanic.text(state, province)
	if hunting != "":
		_summary.text += "\n" + hunting
	if province.owner != "":
		_summary.text += "\n" + FoodMechanic.text(state, province)
		_summary.text += "\n" + HeatingMechanic.text(state, province)
	_summary.text += MineMechanic.text(state, province)
	_summary.text += "\nSize: %s km²" % Style.number(province.km2)
	if province.population() > 0.0:
		_summary.text += ", %.1f people per 100 km²" % (province.population() / province.km2 * 100.0)
	_summary.text += "."
	_summary.text += "\nArea: %s. Region: %s." % [state.areas[province.area].name, state.regions[state.areas[province.area].region].name]
	if province.occupier != "":
		_summary.text += "\nOccupied by %s. It pays no tax and raises no soldiers." % state.countries[province.occupier].name
	var manned := FortMechanic.garrison_of(state, province)
	if province.siege_by != "" and not manned.is_empty():
		_summary.text += "\n%s surrounds the fort. Its food lasts %d more days." % [state.countries[province.siege_by].name, FortMechanic.food_days(state, province)]
	elif province.siege_by != "":
		_summary.text += "\n%s is taking it: %d%% done." % [state.countries[province.siege_by].name, roundi(province.siege * 100.0)]
	_show_storm(province, manned)
	if province.plundered > 0.05:
		_summary.text += "\nArmies have taken %d%% of the food they can find here." % roundi(province.plundered * 100.0)
	for project in province.construction:
		if project.job == "clearing":
			_summary.text += "\nThe %s are clearing land for %d farmers, %d days left." % [EstateMechanic.name_of(state, project.estate), roundi(project.places), project.days_left]
			continue
		if project.job in EstateBuildingMechanic.KINDS:
			_summary.text += "\nBuilding: %s, %d days left. The %s pay for it." % [EstateBuildingMechanic.title_of(state, state.countries[province.owner], project.job, province.manor + 1), project.days_left, EstateMechanic.name_of(state, project.estate)]
			continue
		var what: String = MethodMechanic.building_name(state, project.job, province)
		if project.has("shafts"):
			what += ", deep shafts"
		elif project.has("method"):
			what += ", %s" % MethodMechanic.name_of(state, project.method, project.job).to_lower()
		elif project.get("levels", 1) > 1:
			what += ", %d levels" % project.levels
		_summary.text += "\nBuilding: %s, %d days left." % [what, project.days_left]
		if not project.get("goods", {}).is_empty():
			_summary.text += " Still to be delivered: %s." % _goods_text(project.goods)

	_show_market(province)
	var threat := RebelMarchMechanic.threat_to(state, province_id)
	_rising.visible = state.revolts.has(province_id) or threat != null
	if threat != null and not state.revolts.has(province_id):
		_rising_text.text = "Rebels from %s are marching on %s.\n%s%s" % [state.provinces[threat.province].name, province.name, RebelMarchMechanic.text(state, threat),
			"\nYou can make terms with them in %s." % state.provinces[threat.province].name if mine else ""]
		_terms.visible = false
	elif _rising.visible:
		_rising_text.text = LawsPanel.rising_text(state, province)
		var cost := RevoltMechanic.terms_cost(state, province)
		var slaves: bool = state.revolts[province_id].demand.asks == "freedom"
		if mine and not slaves:
			var party := RebellionMechanic.party_of(state, province)
			_rising_text.text += "\nTerms now: %s." % RebellionMechanic.prize_text(state, state.countries[province.owner], party, party.scale, false)
		_terms.text = ("Give them what they want" if slaves else "Make terms") + (" (%s coins)" % Style.number(cost) if cost > 0.0 else "")
		_terms.visible = mine

	_free.visible = not province.liberties.is_empty()
	if _free.visible:
		var scale: Dictionary = state.revolt_rules.scale
		var causes: Array = province.liberties.kinds.map(func(kind: String) -> String: return String(state.revolt_rules.kinds[kind].cause).to_lower())
		_free_text.text = "Won by rebels. The province pays %d%% of its taxes. Control cannot rise above %d%%. No militancy here from: %s." % [
			roundi(scale.liberties_tax * 100.0), roundi(scale.liberties_control * 100.0), ", ".join(causes)]
		_end_free.visible = mine
		_end_free.tooltip_text = "Taxes from %s: %d%% → 100%%. The same kinds of revolt become much likelier in the whole nation for %d months." % [province.name,
			roundi(scale.liberties_tax * 100.0), int(state.revolt_rules.rules.spark_months)]

	var people := province.people_by("culture")
	_bar.show_people(people, state.cultures)
	var parts: Array[String] = []
	for culture: String in state.cultures:
		if people.has(culture):
			parts.append("%s %d%%" % [state.cultures[culture].name, roundi(100.0 * people[culture] / province.population())])
	_legend.text = "   ".join(parts)
	_mixing.text = OriginMechanic.progress(state, province)
	_mixing.visible = _mixing.text != ""
	_faiths.text = "Faiths: " + _shares_text(province.people_by("faith"), func(faith: String) -> String: return FaithMechanic.name_of(state, faith), 1.0 / maxf(province.population(), 1.0))
	_faiths.visible = not province.pops.is_empty()
	_anger.visible = province.owner != "" and not province.pops.is_empty()
	if _anger.visible:
		var angry := UnrestMechanic.parts_of(state, province)
		var words: Array[String] = []
		for kind: String in angry:
			if angry[kind] >= 0.05:
				words.append("%s %+.1f" % [String(state.revolt_rules.kinds[kind].cause).to_lower(), angry[kind]])
		_anger.text = "Militancy here comes from: " + ", ".join(words)
		_anger.visible = not words.is_empty()
	_ways.text = _ways_text(province)
	_ways.visible = _ways.text != ""

	_claim.state = state
	_claim.province_id = province_id
	_claim.refresh()
	_show_page()
	_show_realm(province, mine)
	_show_classes(province)
	_hands.visible = province.owner != ""
	_hands.show_province(state, province)
	_works.visible = province.owner != ""
	_works.refresh()
	_show_jobs(province, mine)
	_show_pops(province)
	for type: String in state.unit_types:
		if not ArmyMechanic.can_have(state, state.player, type):
			if _raise.has(type):
				_raise[type].visible = false
			continue
		var goods := ArmyMechanic.goods_to_raise(state, type, state.countries[state.player])
		if not _raise.has(type):
			_raise[type] = Style.button("", func() -> void: _raise_selected(type))
			_raise[type].tooltip_text = "%s %s coins a month for each man." % [state.unit_types[type].description, state.unit_types[type].pay_per_man]
			if state.unit_types[type].has("men"):
				_raise[type].tooltip_text += "\nTakes %d men." % ArmyMechanic.men_in(state, type)
			for good: String in goods:
				_raise[type].tooltip_text += "\nTakes %d %s." % [goods[good], state.goods[good].name.to_lower()]
			_raise_row.add_child(_raise[type])
			_raise[type].set_meta("about", _raise[type].tooltip_text)
		var cost: float = state.market_at(province).cost_of(goods)
		_raise[type].visible = province.harbour >= state.unit_types[type].get("harbour", 0) and (not state.unit_types[type].has("tech") or state.countries[state.player].techs.has(state.unit_types[type].tech))
		if mine and state.unit_types[type].category == "ships" and _raise[type].visible:
			_raise[type].tooltip_text = "%s\nBuilt in %d days here." % [_raise[type].get_meta("about"), NavyMechanic.build_days(state, type, province)]
		_raise[type].text = "%s (%s)" % [state.unit_types[type].name, Style.number(cost) + " coins" if cost > 0.0 else "free"]
	_raise_title.visible = mine
	_raise_row.visible = mine
	_rally.text = "Remove the rally point here" if state.countries[state.player].rally_points.has(province_id) else "Make this a rally point for new units"
	_rally.visible = mine
	_settle.text = "Stop settling this province" if state.countries[state.player].settlement_province == province_id \
		else "Attract settlers here (%s coins a month)" % Style.number(state.rules.government.settlement_monthly_cost)
	_settle.visible = mine
	_ban.visible = mine and SlaveryMechanic.is_allowed(state, state.player)
	if _ban.visible:
		_ban.text = "Allow slavery here again" if province.no_slavery else "Forbid slavery here"
		_ban.tooltip_text = _ban_text(province)
	if province.no_slavery:
		_summary.text += "\nSlavery is forbidden here."


func _show_market(province: Province) -> void:
	## Where its goods go, and what the way there costs.
	_market.visible = state.markets.has(province.market)
	_to_market.visible = _market.visible
	if not _market.visible:
		return
	var market := state.market_at(province)
	var center: Province = state.provinces[market.center]
	_to_market.text = "Open the market of %s" % center.name
	if center == province:
		_market.text = "A market center stands here. It serves %d provinces." % market.provinces.size()
		return
	_market.text = "Market: %s, %d days away" % [center.name, roundi(MarketAreaMechanic.days_to(market, province))]
	var landed := market.landed[province.number]
	if landed != "":
		_market.text += " by sea from %s to %s" % [state.provinces[landed].name, state.provinces[market.boarded[province.number]].name]
	else:
		_market.text += " overland"
	_market.text += ".\nMarket access %d%%. Carrying grain there costs %d%% of its usual price." % [
		roundi(MarketAreaMechanic.access(state, province) * 100.0), roundi((1.0 - MarketAreaMechanic.access(state, province)) * 100.0)]


func _ban_text(province: Province) -> String:
	## What the button does to the gentry, and to the people held here.
	var change := SlaveryMechanic.ban_anger(state, province) * (-1.0 if province.no_slavery else 1.0)
	var text := "Owners may bring enslaved people here again." if province.no_slavery else "Nobody can bring or buy enslaved people here."
	var now := 0.0
	var then := 0.0
	var gentry := 0.0
	var held := 0.0
	var held_by_state := 0.0
	var context := PoliticsMechanic.context(state, province.owner)
	for pop in province.pops:
		if pop.pop_class == "gentry":
			gentry += pop.size
			var causes := UnrestMechanic.causes(state, context, pop)
			now += UnrestMechanic.total(causes) * pop.size
			causes["The order"] = change
			then += UnrestMechanic.total(causes) * pop.size
		elif pop.owner == SlaveryMechanic.STATE:
			held_by_state += pop.size
		elif pop.owner != 0:
			held += pop.size
	if held_by_state > 0.0:
		text += "\nThe state moves the %s people it holds here to your other provinces." % Style.number(held_by_state)
	if held > 0.0:
		text += "\nOwners must sell the %s people they hold here to your other provinces. The gentry lose satisfaction." % Style.number(held)
	var estate: Dictionary = state.countries[province.owner].estates.gentry
	var cost := SlaveryMechanic.ban_cost(state, province) * signf(change)
	var heading := EstateMechanic.heading_for(estate)
	text += "\n%s the satisfaction of your gentry by %.1f. %.1f → %.1f." % ["Raises" if cost < 0.0 else "Lowers", absf(cost), heading, clampf(heading - cost, 0.0, 100.0)]
	if gentry > 0.0 and absf(then - now) / gentry >= 0.05:
		text += "\n%s the militancy of the gentry here by %.1f. %.1f → %.1f." % ["Lowers" if change < 0.0 else "Raises", absf(then - now) / gentry, now / gentry, then / gentry]
	return text


func _settlers_text(province: Province) -> String:
	## Who has settled on land without a state, and how they get on with the peoples there.
	var settlers := SettlingMechanic.settlers_in(province)
	if settlers.is_empty():
		return ""
	var parts: Array = settlers.keys().map(func(id: String) -> String: return "%s from %s" % [Style.number(settlers[id]), state.countries[id].name])
	return "\nSettlers: %s. Quarrel with the native peoples: %d of %d. At %d they fight." % [Chronicle.join_words(parts), roundi(province.quarrel),
		int(state.settling_rules.quarrel.fight_at), int(state.settling_rules.quarrel.fight_at)]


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
	if province.factor != "":
		_control.text += " A factor in %s holds this area." % state.provinces[province.factor].name
	_show_holding(province, mine)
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
	_show_defences(province)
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


func _show_holding(province: Province, mine: bool) -> void:
	## Direct rule, a factor or a client, for the player's land across the sea.
	var country: Country = state.countries[province.owner]
	_holding.visible = mine and FactorMechanic.is_distant(state, country, province)
	if not _holding.visible:
		return
	Style.clear(_holding)
	for title: String in ["Ways to hold %s" % state.areas[province.area].name, "Control", "Coins a month", ""]:
		_holding.add_child(Style.label(title))
	var ways := FactorMechanic.compare(state, country, province)
	var rules: Dictionary = state.public_works.factor
	var factored := province.factor != ""
	_holding_row("Direct rule", ways.direct, not factored, "End the post", func() -> String: return Commands.close_factor(state, state.player, province_id), "",
		"You pay the officials and keep all the tax. You can raise soldiers. Control follows your presence at sea.")
	_holding_row("Factor's post", ways.factor, factored, "Open (%d coins)" % int(rules.fee), func() -> String: return Commands.open_factor(state, state.player, province_id),
		"" if factored else FactorMechanic.problem(state, country, province),
		"Control is %d%%, whatever the distance. The factor pays his own officials and keeps %d%% of the tax. No soldiers can be raised there. Militancy of farmers, labourers and artisans +%s. After %d years they want to govern themselves." % [roundi(rules.control * 100.0),
			roundi(rules.keeps * 100.0), String.num(rules.militancy), roundi(state.nation_rules.breakaway.neglect_years / rules.neglect)])
	if not ways.client.is_empty():
		_holding_row("Client: %s" % String(state.client_rules.types[ways.client.type].name).to_lower(), ways.client, false, "", Callable(), "",
			"%s\nMake one under Client states in the Nations tab." % state.client_rules.types[ways.client.type].effect)


func _holding_row(title: String, way: Dictionary, current: bool, action: String, what: Callable, problem: String, about: String) -> void:
	for text: String in [title, "%d%%" % roundi(way.control * 100.0), Style.signed(way.coins)]:
		var cell := Style.label(text, Style.ACCENT if current else Style.TEXT)
		cell.tooltip_text = about
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		_holding.add_child(cell)
	if current or action == "":
		_holding.add_child(Style.label("Now" if current else "See Nations", Style.ACCENT if current else Style.QUIET))
		return
	var button := Style.small(Style.button(action, func() -> void: order.emit(what)))
	button.disabled = problem != ""
	button.tooltip_text = problem if problem != "" else about
	_holding.add_child(button)


func _show_harbour(province: Province) -> void:
	_harbour.visible = Routes.is_coast(state, province.id)
	_improve.visible = _harbour.visible and province.public_work.is_empty() and PublicWorksMechanic.problem_with_harbour(state, province) == ""
	if not _harbour.visible:
		return
	var now := Seas.harbour(state, province.id)
	var tile := Seas.port(state, province.id)
	_harbour.text = "Harbour: %s, on %s, where %s %d%% presence." % [now.name, state.sea_tiles[tile].name,
		"you have" if province.owner == state.player else "they have", roundi(PresenceMechanic.of(state, province.owner, tile) * 100.0)]
	if province.harbour > 0:
		_harbour.text += " Ships in port regain %s%% of their hull a day." % String.num(NavyMechanic.repairs_daily(state, province.id) * 100.0, 1)
	var hub_bonus := TradeWorksMechanic.hub_carries(state, province)
	if hub_bonus > 0.005:
		var why := "River-mouth port" if TradeWorksMechanic.is_river_mouth(state, province) else "Developed harbour"
		_harbour.text += " %s: merchants carry +%d%%." % [why, roundi(hub_bonus * 100.0)]
	if not _improve.visible:
		return
	var plan := PublicWorksMechanic.plan(state, province, "harbour")
	var next: Dictionary = state.public_works.harbours[province.harbour + 1]
	_improve.text = "Build %s (about %s coins)" % [next.name, Style.number(PublicWorksMechanic.price(state, province, plan))]
	_improve.tooltip_text = "%s, and %s months of labour. Upkeep %d coins a month.\nIt adds up to %d%% presence in the seas nearby, so your control crosses them faster. %d units can sail each month, after %d days of loading." % [
		_goods_text(plan.goods).capitalize(), Style.number(plan.labour), next.upkeep, roundi((next.presence - now.presence) * 100.0), next.loads, next.loading_days]
	if next.repairs != now.repairs:
		var daily: float = state.war_rules.sea.repairs_daily * 100.0
		_improve.tooltip_text += "\nShip repairs %+d%%. %s%% → %s%% of the hull a day." % [roundi((next.repairs / now.repairs - 1.0) * 100.0), String.num(now.repairs * daily, 1), String.num(next.repairs * daily, 1)]
	if next.shipbuilding != now.shipbuilding:
		var days: float = state.unit_types.frigate.muster_days * state.countries[province.owner].effect("muster")
		_improve.tooltip_text += "\nShipbuilding speed %+d%%. A frigate takes %d → %d days." % [roundi((next.shipbuilding / now.shipbuilding - 1.0) * 100.0), roundi(days / now.shipbuilding), roundi(days / next.shipbuilding)]


func _show_defences(province: Province) -> void:
	var now := FortMechanic.level(state, province)
	_defences.text = "Defences: %s. An enemy with enough men needs %d days to occupy this province." % [String(now.name).to_lower(), roundi(BattleMechanic.days_to_take(state, province))]
	if FortMechanic.is_chokepoint(state, province):
		_defences.text += " Natural chokepoint."
	if now.has("garrison"):
		var manned := FortMechanic.garrison_of(state, province)
		if manned.is_empty():
			_defences.text += " The fort is empty. Send soldiers in from the Armies tab."
		else:
			var guarded := FortMechanic.zoc_of(state, province).size() - 1
			_defences.text = "Defences: fort, with %d men inside. Guards %d neighbour%s against enemy passage and supply lines. Food for %d days." % [
				roundi(FortMechanic.men_in(manned)), guarded, "" if guarded == 1 else "s", FortMechanic.food_days(state, province)]
	_defend.visible = province.public_work.is_empty() and FortMechanic.problem_with_defences(state, province) == ""
	if not _defend.visible:
		return
	var plan := PublicWorksMechanic.plan(state, province, "defences")
	var next: Dictionary = state.public_works.defences[province.defences + 1]
	_defend.text = "Build %s (about %s coins)" % [String(next.name).to_lower(), Style.number(PublicWorksMechanic.price(state, province, plan))]
	var goods := _goods_text(plan.goods)
	_defend.tooltip_text = "%s, and %s months of labour. Upkeep %d coins a month." % [goods.left(1).to_upper() + goods.substr(1), Style.number(plan.labour), next.upkeep]
	if next.days > now.days:
		var time := CharterMechanic.siege_time(state, province)
		var days := BattleMechanic.days_to_take(state, province)
		var after: float = days + (next.days - now.days) * time
		_defend.tooltip_text += "\nTime an enemy needs to occupy this province +%d%%. %d → %d days." % [roundi((after / days - 1.0) * 100.0), roundi(days), roundi(after)]
	if next.has("garrison"):
		_defend.tooltip_text += "\nWith soldiers inside, the fort guards this province and its neighbours (blocking enemy bypass and overland supply). Holds up to %d companies and food for %d months. Garrison fights at %d times its strength when stormed." % [next.garrison, int(FortMechanic.food_months(state, province)), next.storm]


func _show_storm(province: Province, manned: Array[ArmyUnit]) -> void:
	_storm.visible = not manned.is_empty() and WarMechanic.at_war(state, state.player, WarMechanic.holder(province)) \
		and state.units_in(province.id).any(func(unit: ArmyUnit) -> bool: return unit.country == state.player and not unit.at_sea)
	if not _storm.visible:
		return
	var problem := FortMechanic.problem_with_storm(state, state.player, province)
	var odds := FortMechanic.storm_odds(state, state.player, province, manned)
	_storm.text = "Storming the fort" if province.storm_by == state.player else "Storm the fort"
	_storm.disabled = problem != ""
	_storm.tooltip_text = problem if problem != "" else "Your strength %d, theirs %d behind the walls. If your morale breaks, your men return to their camp." % [roundi(odds.ours), roundi(odds.theirs)]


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
			order.emit(func() -> String: return Sounds.play_if_done(Commands.build_road(state, state.player, province_id, id), "build_start")))
		build.disabled = not province.public_work.is_empty()
		build.tooltip_text = "Build a %s to %s for about %s coins: %s, and %s months of labour from the labourers and farmers of %s.\nThe way will take %d days. Upkeep %d coins a month." % [
			rules.name.to_lower(), other.name, Style.number(PublicWorksMechanic.price(state, province, plan)), _goods_text(plan.goods), Style.number(plan.labour), province.name,
			roundi(Travel.days_without_road(state, province.id, id) / rules.speed), rules.upkeep]
		if build.disabled:
			build.tooltip_text = "%s can only work on one building, road, clearing or governor's seat at a time." % province.name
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
				living += LivingScale.of_pop(state, pop) * pop.size
				food += pop.food * pop.size
		if people <= 0.0:
			continue
		_classes.add_child(Style.label(state.classes[pop_class].name))
		_classes.add_child(Style.label(Style.number(people)))
		_classes.add_child(Style.label(LivingScale.text(state, living / people), Style.living_color(living / people)))
		_classes.add_child(Style.label("%d%%" % roundi(100.0 * food / people), Style.BAD if food / people < 0.9 else Style.TEXT))


func _build_job_rows() -> void:
	## Rows are kept between refreshes so that buttons never vanish under the mouse.
	Style.clear(_jobs)
	_job_rows.clear()
	var titles := {"Job": "", "Workers": "People at work, and places for them if there is a limit", "Pay": "Coins each worker earns a month", "": ""}
	for title: String in titles:
		var heading := Style.label(title)
		heading.tooltip_text = titles[title]
		heading.mouse_filter = Control.MOUSE_FILTER_PASS
		_jobs.add_child(heading)
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		if entry.building == "works" or entry.building == "mine" and not entry.has("needs_way"):   ## In WorksBox.
			continue
		var name_label := Style.label(entry.name)
		name_label.tooltip_text = _recipe(entry)
		name_label.mouse_filter = Control.MOUSE_FILTER_STOP
		var row := {"name": name_label, "places": Style.label(""), "pay": Style.label(""),
			"build": Style.small(Style.button("", func() -> void:
				order.emit(func() -> String: return Sounds.play_if_done(Commands.build_farm(state, state.player, province_id, job) if state.land_rules.farms.crops.has(job) else Commands.build(state, state.player, province_id, job), "build_start"))))}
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
	if entry.has("grounds"):
		text += " Only on %s." % " and ".join(entry.grounds)
	if entry.has("eats"):
		text += " Each keeps up to %s for the table. Farmers take it up when it pays better than their land, when the fields are full or the harvest fails." % entry.eats
	return text


func _show_jobs(province: Province, mine: bool) -> void:
	_arable.visible = province.owner != ""
	if _arable.visible:
		_arable.text = "Arable land in use: %d%%. Room for %s more farmers on the rest." % [
			roundi(FarmMechanic.in_use(state, province) * 100.0), Style.number(FarmMechanic.unused(state, province))]
	for job: String in _job_rows:
		var row: Dictionary = _job_rows[job]
		var workers := province.workers_in(job)
		var limited: bool = state.jobs[job].building != "none"
		var visible_row: bool = workers > 0.0 or (limited and (province.slots.has(WorkMechanic.site(state, job)) or (mine and state.jobs[job].has("needs_way") and Routes.is_coast(state, province.id))))
		var crop: bool = state.land_rules.farms.crops.has(job)
		if state.jobs[job].get("field", false):
			var here := FarmMechanic.grows(province, WorkMechanic.site(state, job))
			visible_row = workers > 0.0 or (here and WorkMechanic.suits(state.jobs[job], province)) or (mine and crop and FarmMechanic.suits(state, province, job))
		if state.jobs[job].has("opened_by"):
			visible_row = workers > 0.0 or (province.owner != "" and WorkMechanic.places(state, province, job) > 0.0 and WorkMechanic.is_open(state, state.countries[province.owner], state.jobs[job]))
		for cell: Control in row.values():
			cell.visible = visible_row
		if not visible_row:
			continue
		row.places.text = Style.number(workers)
		if limited:
			row.places.text += " / " + Style.number(WorkMechanic.places(state, province, job))
		row.pay.text = "" if province.owner == "" else "%.2f" % WorkMechanic.pay_for(state, province, job)
		if mine and crop:
			_show_farm(province, job, row.build)
		elif mine and state.jobs[job].has("needs_way") and WaysMechanic.problem(state, province, job) != "":   ## Says what is missing.
			row.build.text = "+%d" % int(state.rules.pops.normal_size)
			row.build.disabled = true
			row.build.flat = false
			row.build.tooltip_text = WaysMechanic.problem(state, province, job)
		elif limited and mine and not state.jobs[job].get("field", false) and not state.jobs[job].has("shares") and Commands.can_build(state, province, job):
			row.build.text = "+100 (%s)" % Style.number(BuildingMechanic.cost(state, job, state.countries[state.player], province))
			row.build.disabled = state.countries[state.player].treasury < BuildingMechanic.cost(state, job, state.countries[state.player], province)
			row.build.flat = false
			var places := roundi(WorkMechanic.places(state, province, job))
			var more := int(state.rules.pops.normal_size)
			row.build.tooltip_text = "Places %s → %s. Ready in %d months." % [Style.number(places), Style.number(places + more), roundi(BuildingMechanic.days(state, job) / 30.4)]
		else:
			row.build.text = ""
			row.build.tooltip_text = ""
			row.build.flat = true
			row.build.disabled = true


func _show_farm(province: Province, job: String, button: Button) -> void:
	## Pays for more fields of a crop, or brings the crop here.
	var country: Country = state.countries[state.player]
	var problem := FarmMechanic.problem(state, country, province, job)
	var cost := FarmMechanic.price(state, province, job)
	var new := not FarmMechanic.grows(province, job)
	var more := int(FarmMechanic.hundred(state))
	button.text = ("Introduce (%s)" if new else "+%d (%%s)" % more) % Style.number(cost)
	button.flat = false
	button.disabled = problem != "" or country.treasury < cost
	if problem != "":
		button.tooltip_text = problem
		return
	var unused := FarmMechanic.unused(state, province)
	button.tooltip_text = "Room for farmers %s → %s. Unused arable land %s → %s places. Ready in %d months.\nOther crops keep their fields. %s" % [
		Style.number(LandMechanic.room(state, province)), Style.number(LandMechanic.room(state, province) + more),
		Style.number(unused), Style.number(unused - more), roundi(FarmMechanic.days(state, province, job) / 30.4), OwnersMechanic.who_gets(state, country, province)]
	if new:
		button.tooltip_text += "\nBringing a new crop here costs %s of this price." % Style.number(state.land_rules.farms.introduce)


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
		item.set_text(2, PopText.job(state, pop))
		item.set_text(3, str(roundi(pop.size)))
		item.set_text(4, "%d" % roundi(LivingScale.of_pop(state, pop)))
		item.set_custom_color(4, Style.living_color(LivingScale.of_pop(state, pop)))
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
	_details.visible = pop != null
	if pop == null:
		_about.text = "Choose a pop from the list to see it here. Double-click it for its details."
		return
	var lines: Array[String] = [PopText.title(state, pop), "Ancestry: " + Ancestry.words(state, pop.ancestry)]
	for line: String in [PopText.ownership(state, pop), PopText.mood(state, pop)]:
		if line != "":
			lines.append(line)
	_about.text = "\n".join(lines)


static func _shares_text(people: Dictionary, name_of: Callable, scale: float) -> String:
	## Largest first. Groups under 1% are left out.
	var order := people.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return people[a] > people[b])
	var parts: Array[String] = []
	for key: String in order:
		if people[key] * scale >= 0.01:
			parts.append("%s %d%%" % [name_of.call(key), roundi(people[key] * scale * 100.0)])
	return ", ".join(parts)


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
