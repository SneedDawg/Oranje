class_name EstatesPanel
extends VBoxContainer
## The six estates of the player's country on one page: a table of all, and below it everything about the chosen one.

signal order(action: Callable)

const COLUMNS: Array[String] = ["Estate", "Power", "Land", "Satisfaction", "Tax", "Privileges"]

var state: GameState
var _chosen := ""         ## The estate whose details are shown.
var _rate := -1.0         ## The tax the player is thinking about, or -1.
var _bar := CultureBar.new()
var _table := GridContainer.new()
var _details := VBoxContainer.new()


func _init() -> void:
	add_child(Style.label("Estates", Style.TEXT, 22))
	add_child(_bar)
	_table.columns = COLUMNS.size()
	Style.ledger(_table)
	add_child(_table)
	add_child(_details)


func refresh() -> void:
	var country: Country = state.countries[state.player]
	Style.clear(_table)
	Style.clear(_details)
	var order_of_power := EstateMechanic.by_power(country)
	if not country.estates.has(_chosen):
		_chosen = order_of_power[0] if not order_of_power.is_empty() else ""
		_rate = -1.0
	for title in COLUMNS:
		_table.add_child(Style.label(title))
	var shares := {}
	var colors := {}
	for id: String in order_of_power:
		var estate: Dictionary = country.estates[id]
		shares[id] = estate.power
		colors[id] = state.estate_rules.estates[id]
		_add_row(country, id, estate)
	shares["state"] = EstateMechanic.state_power(country)
	colors["state"] = {"color": "#%s" % country.color.to_html(false)}
	_table.add_child(_named("The state", country.color))
	_table.add_child(_figure("%d%%" % roundi(shares.state * 100.0), "Grows with control, paid officials, soldiers and state land."))
	_table.add_child(_figure("%d%%" % roundi(country.land_shares.get("state", 0.0) * 100.0), "Its tenants pay rent to the treasury."))
	for i in 3:
		_table.add_child(Style.label(""))
	_bar.show_people(shares, colors)
	_show_rights(country)
	if _chosen != "":
		_show_details(country, country.estates[_chosen])


func _show_rights(country: Country) -> void:
	## Rights that belong to a people and not to an estate.
	if country.charters.is_empty():
		return
	_details.add_child(Style.heading("Charters of peoples"))
	var grid := GridContainer.new()
	grid.columns = 3
	Style.ledger(grid)
	for title: String in ["People", "Area", "Rights and duty"]:
		grid.add_child(Style.label(title))
	for culture: String in country.charters:
		var charter: Dictionary = country.charters[culture]
		grid.add_child(_figure(state.cultures[culture].name, "Since %d." % ((int(charter.since) - 1) / 12)))
		grid.add_child(Style.label(CharterMechanic.area_name(state, charter.province)))
		var held: Array = charter.rights.map(func(right: String) -> String: return state.standing.rights[right].name)
		var words := Style.wrapped("%s. In return: %s." % [". ".join(held), state.standing.duties[charter.duty].name.to_lower() if charter.duty != "" else "nothing"], Style.TEXT)
		grid.add_child(words)
		words.size_flags_horizontal = SIZE_EXPAND_FILL
		words.size_flags_stretch_ratio = 2.0
	_details.add_child(grid)


func _add_row(country: Country, id: String, estate: Dictionary) -> void:
	var name := _title(id)
	var button := Style.small(Style.button(name, func() -> void:
		_chosen = id
		_rate = -1.0
		refresh.call_deferred()))
	button.toggle_mode = true
	button.button_pressed = id == _chosen
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon = _swatch(Color(state.estate_rules.estates[id].color))
	_table.add_child(button)
	_table.add_child(_figure("%d%%" % roundi(estate.power * 100.0), "Share of all power: its people times wealth and awareness, its land, and a fifth more for each privilege."))
	_table.add_child(_figure("%d%%" % roundi(country.land_shares.get(id, 0.0) * 100.0), "Share of what all the land in the country earns. It was used to %d%%." % roundi(country.used_to_owning.get(id, 0.0) * 100.0)))
	var heading := EstateMechanic.heading_for(estate)
	var moving := absf(heading - estate.satisfaction) >= 1.5
	var satisfaction := _figure("%d → %d" % [roundi(estate.satisfaction), roundi(heading)] if moving else str(roundi(estate.satisfaction)), _sum_of(estate))
	satisfaction.add_theme_color_override("font_color", _color_of(estate.satisfaction))
	_table.add_child(satisfaction)
	_table.add_child(_figure("%d%%" % roundi(country.tax_on(id) * 100.0), "Brought in about %s coins a month." % Style.number(estate.taxable * estate.control * country.tax_on(id))))
	var held: Array = estate.privileges.keys().map(func(privilege: String) -> String: return state.estate_rules.estates[id].privileges[privilege].name)
	_table.add_child(Style.label("\n".join(held) if not held.is_empty() else "None"))


func _show_details(country: Country, estate: Dictionary) -> void:
	var entry: Dictionary = state.estate_rules.estates[_chosen]
	_details.add_child(Style.heading(_title(_chosen)))
	_details.add_child(_leader_row(country, estate, entry))
	_show_acts(estate, entry)
	if _chosen == ClerisyMechanic.CLASS:
		var page := ClerisyPage.new()
		page.order.connect(func(action: Callable) -> void: order.emit(action))
		_details.add_child(page)
		page.show_country(state, country)
	_details.add_child(Style.heading("Tax on %s" % entry.name))
	_show_tax(country, estate, entry)
	_details.add_child(Style.heading("Why they feel this way"))
	_show_causes(estate)
	_details.add_child(Style.heading("Privileges"))
	_show_privileges(estate, entry)
	_details.add_child(Style.heading("Bargains"))
	_show_bargains(country, estate, entry)


func _leader_row(country: Country, estate: Dictionary, entry: Dictionary) -> Control:
	var leader: Dictionary = estate.leader
	var temperament: Dictionary = state.estate_rules.temperaments[leader.temperament]
	var row := HBoxContainer.new()
	var face := Style.portrait(72)
	face.texture = Portraits.texture(leader.genes, leader["class"], leader.woman, Portraits.USUAL, Portraits.STUDIO, Portraits.wardrobes_of(state, leader.culture))
	face.tooltip_text = "%s, %d years old, %s" % [leader.name, state.calendar.year - int(leader.born), state.cultures[leader.culture].name]
	face.mouse_filter = MOUSE_FILTER_STOP
	row.add_child(face)
	var text := "%s %s people. %s leads the %s. %s: %s" % [entry.about, Style.number(estate.people), leader.name,
		EstateMechanic.body_of(state, country, _chosen), temperament.name, temperament.description]
	var reason := HouseholdMechanic.reason_text(state, leader)
	if reason != "":
		text += " " + reason
	text += "\nCommon purse: %s coins, about %s more each month." % [Style.number(estate.purse), Style.number(estate.dues)]
	if not estate.project.is_empty():
		text += " They are saving for %s, which costs %s." % [EstateProjects.title(state, estate.project), Style.number(estate.project.cost)]
	var words := Style.wrapped(text, Style.TEXT)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(words)
	return row


func _show_acts(estate: Dictionary, entry: Dictionary) -> void:
	## What their satisfaction does to the country today.
	var rules: Dictionary = state.estate_rules.rules
	var pull := EstateDeals.leverage(state, estate)
	if absf(pull) < 0.05:
		_details.add_child(Style.wrapped("They neither help nor harm you. Above %d satisfaction: %s Below %d: %s" % [int(rules.helps_above), entry.gifts.text, int(rules.harms_below), entry.threats.text]))
		return
	var acts := EstateDeals.acts_of(state, _chosen, estate)
	_details.add_child(Style.wrapped("%s %s" % [(entry.gifts if pull > 0.0 else entry.threats).text, _effects(acts)], Style.GOOD if pull > 0.0 else Style.BAD))


func _effects(acts: Dictionary) -> String:
	## Such as "Control everywhere +5%."
	var lines: Array[String] = []
	for effect: String in acts:
		lines.append("%s %+d%%." % [state.estate_rules.effect_words[effect], roundi(acts[effect] * 100.0)])
	return " ".join(lines)


# --- Tax ---

func _show_tax(country: Country, estate: Dictionary, entry: Dictionary) -> void:
	var rules: Dictionary = state.estate_rules.rules
	var now := country.tax_on(_chosen)
	var rate := _rate if _rate >= 0.0 else now
	if OwnersMechanic.has(state, country, _chosen, "no_tax"):
		_details.add_child(Style.wrapped("They hold a privilege: they pay no tax.", Style.TEXT))
		return
	var row := HBoxContainer.new()
	for step: int in [-5, -1, 0, 1, 5]:
		if step == 0:
			var shown := Style.label("%d%%" % roundi(rate * 100.0), Style.TEXT, 22)
			shown.custom_minimum_size.x = 70
			shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(shown)
			continue
		var next := snappedf(clampf(rate + step * 0.01, rules.tax_least, rules.tax_most), 0.01)
		var button := Style.button("%+d%%" % step, func() -> void:
			_rate = next
			refresh.call_deferred())
		button.disabled = is_equal_approx(next, rate)
		row.add_child(button)
	_details.add_child(row)
	if is_equal_approx(rate, now):
		_details.add_child(Style.wrapped("Choose another rate to see what it would do. %d%% neither pleases nor angers them." % roundi(rules.tax_neutral * 100.0)))
		return
	var effects := EstateMechanic.if_taxed(state, country, _chosen, rate)
	var grid := GridContainer.new()
	grid.columns = 4
	Style.ledger(grid)
	for title: String in ["Effect", "Change", "Now", "After"]:
		grid.add_child(Style.label(title))
	_compare(grid, "%s tax" % _title(_chosen), now * 100.0, rate * 100.0, "%d%%", 0)
	_compare(grid, "%s satisfaction" % _title(_chosen), effects.satisfaction[_chosen][0], effects.satisfaction[_chosen][1], "%d", 1)
	for other: String in effects.satisfaction:
		if other != _chosen and roundi(effects.satisfaction[other][0]) != roundi(effects.satisfaction[other][1]):
			_compare(grid, "%s satisfaction" % _title(other), effects.satisfaction[other][0], effects.satisfaction[other][1], "%d", 1)
	_compare(grid, "Living standard of %s" % entry.name, effects.living[0] * 100.0, effects.living[1] * 100.0, "%d%%", 1)
	if _chosen == "farmers":
		_compare(grid, "Families who cannot keep up their land", LandMechanic.cannot_keep_up(state, country, now) * 100.0, LandMechanic.cannot_keep_up(state, country, rate) * 100.0, "%d%%", -1)
	_compare(grid, "Coins a month from this tax", effects.tax[0], effects.tax[1], "%d", 1)
	_details.add_child(grid)
	_details.add_child(Style.wrapped("Satisfaction is %d today. It moves most of the way to these figures within two years." % roundi(estate.satisfaction)))
	var estate_id := _chosen
	var barred := AssemblyMechanic.problem_with_rise(state, country) if rate > now else ""
	var text := "Set the tax on %s to %d%%" % [entry.name, roundi(rate * 100.0)]
	var action := func() -> String: return Commands.set_tax(state, state.player, estate_id, rate)
	if barred != "":
		text = "Bring to the %s: tax on %s %d%%" % [country.assembly_name, entry.name, roundi(rate * 100.0)]
		action = func() -> String: return Commands.bring_issue(state, state.player, {"asks": "rise", "rates": {estate_id: rate}})
		_details.add_child(Style.wrapped(_expected_vote(country, estate_id, rate)))
	elif rate > now and AssemblyMechanic.exists(country):
		_details.add_child(Style.wrapped("You are at war, so you can raise it at once. It falls back to %d%% at peace." % roundi(country.assembly.get("war_taxes", {}).get(estate_id, now) * 100.0)))
	var enact := Style.button(text, func() -> void:
		_rate = -1.0
		order.emit.call_deferred(action))
	enact.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_details.add_child(Style.seal(enact))


func _expected_vote(country: Country, id: String, rate: float) -> String:
	## A rise is one issue with any other rises the player already brings.
	var brought: Dictionary = country.assembly.yours
	var rates := {id: rate}
	var text := ""
	if brought.get("asks", "") == "rise":
		rates.merge(brought.rates)
	elif not brought.is_empty():
		text = " You already bring: %s. This would replace it." % AssemblyMechanic.title(state, brought)
	var issue := AssemblyMechanic.with_votes({"asks": "rise", "rates": rates}, 1)
	return "In the %s: %d%% for \"%s\", if it voted today.%s" % [country.assembly_name, roundi(AssemblyMechanic.tally(state, country, issue).yes * 100.0), AssemblyMechanic.title(state, issue), text]


func _compare(grid: GridContainer, title: String, now: float, after: float, form: String, good_sign: int) -> void:
	## One row. good_sign: 1 when more is good for the player, 0 when it is neither.
	var change := roundi(after) - roundi(now)
	grid.add_child(Style.label(title))
	var color := Style.TEXT if good_sign == 0 or change == 0 else (Style.GOOD if change * good_sign > 0 else Style.BAD)
	grid.add_child(Style.label(("+" if change > 0 else "") + form % change, color))
	grid.add_child(Style.label(form % roundi(now)))
	grid.add_child(Style.label(form % roundi(after)))


# --- Causes, privileges and bargains ---

func _show_causes(estate: Dictionary) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	Style.ledger(grid, false)
	grid.add_child(Style.label("Everyone starts at"))
	grid.add_child(Style.label("50"))
	var shown: Array = estate.causes.keys().filter(func(cause: String) -> bool: return absf(estate.causes[cause]) >= 0.5)
	shown.sort_custom(func(a: String, b: String) -> bool: return absf(estate.causes[a]) > absf(estate.causes[b]))
	for cause: String in shown:
		grid.add_child(Style.label(cause))
		grid.add_child(Style.label("%+d" % roundi(estate.causes[cause]), Style.GOOD if estate.causes[cause] > 0.0 else Style.BAD))
	grid.add_child(Style.label("Moving to", Style.QUIET))
	grid.add_child(Style.label(str(roundi(EstateMechanic.heading_for(estate)))))
	_details.add_child(grid)


func _show_privileges(estate: Dictionary, entry: Dictionary) -> void:
	var rules: Dictionary = state.estate_rules.rules
	var id := _chosen
	for privilege: String in entry.privileges:
		var about: Dictionary = entry.privileges[privilege]
		var held: bool = estate.privileges.has(privilege)
		if about.has("law") and not held:
			continue   ## It comes with a land law, in the Laws tab.
		var text := "%s. %s %s" % [about.name, about.description, _effects(about.effects)]
		if about.get("leaning", 0.0) != 0.0:
			text += " Moves the clerisy %d points towards the %s." % [absi(int(about.leaning)), "church" if about.leaning < 0.0 else "secular side"]
		if about.get("land_pull", 1.0) > 1.0:
			text += " Pull on land for sale +%d%%." % roundi((about.land_pull - 1.0) * 100.0)
		if held:
			text += " Held for %d years." % ((PoliticsMechanic.months(state) - estate.privileges[privilege]) / 12)
		else:
			text += " Their satisfaction rises by up to %d, fading over %d years. Their weight rises by %d%% for as long as they hold it." % [
				int(rules.privilege_first), int(rules.privilege_years), roundi((rules.privilege_weight - 1.0) * 100.0)]
			var rivals: Array = about.get("rivals", []).filter(func(rival: String) -> bool: return state.countries[state.player].estates.has(rival)).map(func(rival: String) -> String: return EstateMechanic.name_of(state, rival))
			if not rivals.is_empty():
				text += " Resented by the %s: %d satisfaction, fading over %d years." % [Chronicle.join_words(rivals), -roundi(rules.privilege_first * rules.rival_loses), int(rules.memory_years)]
		if about.has("law"):
			text += " It comes with the land law, which is changed in the Laws tab."
		_details.add_child(Style.wrapped(text, Style.TEXT))
		if about.has("law"):
			continue
		_add_order(("Take back: %s" if held else "Give: %s") % about.name, func() -> String:
			return Commands.take_privilege(state, state.player, id, privilege) if held else Commands.give_privilege(state, state.player, id, privilege))
		if held:
			_details.add_child(Style.wrapped("Taking it back costs %d satisfaction at once." % absi(int(rules.revoked))))


func _show_bargains(country: Country, estate: Dictionary, entry: Dictionary) -> void:
	var rules: Dictionary = state.estate_rules.rules
	var id := _chosen
	var now := PoliticsMechanic.months(state)
	var wanted := EstateDeals.demands(state, country, id)
	if wanted.is_empty():
		_details.add_child(Style.wrapped("The %s want nothing new." % entry.name, Style.TEXT))
	else:
		var grid := GridContainer.new()
		grid.columns = 2
		Style.ledger(grid)
		grid.add_child(Style.label("What they want"))
		grid.add_child(Style.label("Satisfaction"))
		for demand in wanted.slice(0, 3):
			grid.add_child(Style.label(_sentence(EstateDeals.demand_text(state, demand))))
			grid.add_child(Style.label("%+d" % roundi(demand.points), Style.GOOD))
		_details.add_child(grid)
	if not estate.promise.is_empty():
		var promised := EstateDeals.demand_text(state, estate.promise)
		var left: int = estate.promise.since + int(rules.promise_holds_months) - now if estate.promise.has("since") else estate.promise.until - now
		_details.add_child(Style.wrapped(("You promised them %s. Keep it so for %d more months." if estate.promise.has("since") else "You promised them %s, within %d months.") % [promised, maxi(0, left)], Style.ACCENT))
	elif estate.furious_until > now:
		_details.add_child(Style.wrapped("They will not bargain for %d more months." % (estate.furious_until - now), Style.BAD))
	elif not wanted.is_empty():
		_add_order("Take %s coins and promise the first" % Style.number(EstateDeals.bargain_worth(state, estate)), func() -> String: return Commands.strike_bargain(state, state.player, id))
		_details.add_child(Style.wrapped("You have %d years to do it, and it must then last %d months. If you break your word, they take the coins back, lose %d satisfaction and harm you for %d months." % [
			int(rules.promise_years), int(rules.promise_holds_months), absi(int(rules.promise_broken)), int(rules.furious_months)]))
	if estate.loan > 0.0:
		_details.add_child(Style.wrapped("You owe them %s coins, %s a month." % [Style.number(estate.loan), Style.number(estate.loan_payment)], Style.ACCENT))
	var offer := EstateDeals.loan_offer(state, id, estate)
	if offer >= 1.0:
		_add_order("Borrow %s coins" % Style.number(offer), func() -> String: return Commands.borrow(state, state.player, id))
		_details.add_child(Style.wrapped("Repaid over %d months, with %d%% on top." % [int(rules.loan_months), roundi(EstateDeals.loan_interest(state, state.countries[state.player]) * 100.0)]))


func _add_order(text: String, action: Callable) -> void:
	## Deferred, because the order rebuilds the list that holds the button.
	var button := Style.button(text, func() -> void: order.emit.call_deferred(action))
	button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_details.add_child(button)


# --- Small helpers ---

func _title(id: String) -> String:
	return _sentence(EstateMechanic.name_of(state, id))


static func _sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


func _sum_of(estate: Dictionary) -> String:
	var lines: Array[String] = ["Everyone starts at 50"]
	for cause: String in estate.causes:
		if absf(estate.causes[cause]) >= 0.5:
			lines.append("%s %+d" % [cause, roundi(estate.causes[cause])])
	lines.append("Moving to %d" % roundi(EstateMechanic.heading_for(estate)))
	return "\n".join(lines)


static func _figure(text: String, hint: String) -> Label:
	var node := Style.label(text)
	node.tooltip_text = hint
	node.mouse_filter = MOUSE_FILTER_STOP
	return node


static func _named(text: String, color: Color) -> Control:
	var row := HBoxContainer.new()
	var room := Control.new()
	room.custom_minimum_size.x = 6
	row.add_child(room)
	var square := TextureRect.new()
	square.texture = _swatch(color)
	square.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(square)
	row.add_child(Style.label(text))
	return row


static func _swatch(color: Color) -> ImageTexture:
	var picture := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	picture.fill(color)
	return ImageTexture.create_from_image(picture)


static func _color_of(satisfaction: float) -> Color:
	return Style.BAD if satisfaction < 40.0 else (Style.GOOD if satisfaction >= 55.0 else Style.TEXT)
