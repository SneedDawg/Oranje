class_name ClaimPanel
extends VBoxContainer
## The part of the Province tab about claims and treaties. Orders go out through the "order" signal.

signal order(action: Callable)

var state: GameState
var province_id := ""

var _rivals := Style.wrapped("", Style.ACCENT)
var _text := Style.wrapped("", Style.TEXT)
var _choices := HBoxContainer.new()
var _terms := OptionButton.new()
var _how := OptionButton.new()
var _forecast := Style.wrapped("", Style.TEXT)
var _buttons := HFlowContainer.new()
var _begin: Button
var _gifts: Button
var _amends: Button
var _abandon: Button
var _break: Button


func _init() -> void:
	add_child(Style.heading("Claims"))
	for picker: OptionButton in [_terms, _how]:
		picker.focus_mode = FOCUS_NONE
		picker.item_selected.connect(func(_index: int) -> void: refresh())
		_choices.add_child(picker)
	for row: Control in [_rivals, _text, _choices, _forecast, _buttons]:
		add_child(row)
	_begin = Style.button("", func() -> void:
		var terms := _chosen(_terms)
		var how := _chosen(_how)
		var place := province_id
		order.emit(func() -> String: return Commands.claim_land(state, state.player, place, terms, how)))
	Style.seal(_begin)
	_gifts = Style.button("", func() -> void:
		order.emit(func() -> String: return Commands.give_gifts(state, state.player)))
	_amends = Style.button("", func() -> void:
		order.emit(func() -> String: return Commands.give_gifts(state, state.player, "amends")))
	_abandon = Style.button("Give up this claim", func() -> void:
		order.emit(func() -> String: return Commands.abandon_claim(state, state.player)))
	_abandon.tooltip_text = "Settlers come home. What was spent is lost."
	_break = Style.button("Break the treaty", func() -> void:
		var place := province_id
		order.emit(func() -> String: return Commands.break_treaty(state, state.player, place)))
	_break.tooltip_text = "Opens all the land to newcomers and ends the tax exemption. The people here will be angry, and stateless peoples nearby will remember."
	for button: Button in [_begin, _gifts, _amends, _abandon, _break]:
		_buttons.add_child(button)


func refresh() -> void:
	if _terms.item_count == 0:
		_fill(_terms, state.claims_rules.terms)
		_fill(_how, state.claims_rules.how)
	var province: Province = state.provinces[province_id]
	var country: Country = state.countries[state.player]
	var claim: Dictionary = state.claims.get(state.player, {})
	var ours: bool = not claim.is_empty() and claim.province == province_id
	var free := province.owner == ""
	visible = free or not province.treaty.is_empty() or not province.lost_land.is_empty()
	if not visible:
		return
	var rivals: Array[String] = []
	for id: String in state.claims:
		if id != state.player and state.claims[id].province == province_id:
			rivals.append("%s is claiming this land, with %s (%d%%)." % [state.countries[id].name, state.claims[id].how, floori(state.claims[id].progress * 100.0)])
	_rivals.text = "\n".join(rivals)
	_rivals.visible = not rivals.is_empty()
	_gifts.visible = ours
	_amends.visible = ours and not province.amends.has(state.player) and ClaimGiftMechanic.resented(state, country, province) > 0.0
	_abandon.visible = ours
	_break.visible = province.owner == state.player and not province.treaty.is_empty()
	_choices.visible = false
	_begin.visible = false
	_forecast.visible = ours
	if not free:
		_text.text = _promises(province)
	elif ours:
		var present := ClaimMechanic.people_present(state, state.player, claim)
		_text.text = "Your claim: %s, with %s. %d%% done. %s of %s %s are here." % [state.claims_rules.terms[claim.terms].name.to_lower(), claim.how,
			floori(claim.progress * 100.0), Style.number(present), Style.number(claim.needed), claim.how]
		if claim.waiting != "":
			_text.text += " " + claim.waiting
		var rules: Dictionary = state.claims_rules.welcome
		var missing := ClaimGiftMechanic.missing(claim)
		if missing > 0.0:
			_text.text += "\nYou still need %s jewelry. Your market has %s, and the state buys what comes in each month at %.1f coins apiece." % [
				Style.number(ceilf(missing)), Style.number(floorf(ClaimGiftMechanic.in_stock(state, country))), ClaimGiftMechanic.price(state, country)]
		_show_gift(_gifts, country, claim, "gift", "Give gifts", "%+d welcome" % rules.gift)
		_show_gift(_amends, country, claim, "amends", "Make amends", "%+d welcome" % roundi(ClaimGiftMechanic.resented(state, country, province) * (1.0 - rules.amends)))
		_amends.tooltip_text = _amends.tooltip_text + ("\n" if _amends.tooltip_text != "" else "") + "Halves the welcome lost because families came without asking or because you broke a treaty near here. It can be done once in each province."
		_show_welcome(country, province, claim.terms, claim.how, claim.gifts)
	else:
		var problem := ClaimMechanic.problem(state, country, province)
		_text.text = problem
		if problem == "":
			_offer(country, province)


func _offer(country: Country, province: Province) -> void:
	var terms := _chosen(_terms)
	var how := _chosen(_how)
	var rules: Dictionary = state.claims_rules.how[how]
	var needed := ClaimMechanic.people_needed(state, province, how)
	_choices.visible = true
	_begin.visible = true
	_forecast.visible = true
	_text.text = "%s %s\nYou would come to control about %d%% of it." % [state.claims_rules.terms[terms].description, rules.description,
		roundi(ClaimMechanic.expected_control(state, province, ClaimMechanic.seats_of(state, country)) * 100.0)]
	var problem := ""
	if how == "settlers":
		problem = ClaimMechanic.settlers_problem(state, country, province)
		_begin.text = "Send %s settlers (%s coins)" % [Style.number(needed), Style.number(rules.outfit)]
		_text.text += " It takes about %d years and %d coins a month." % [roundi(rules.months / 12.0), rules.monthly_cost]
	else:
		_begin.text = "Claim it with soldiers"
		_text.text += " It takes about %d months with %s soldiers here." % [rules.months, Style.number(needed)]
	if terms == "purchase":
		var size := ClaimGiftMechanic.size_of(state, province, "land")
		_text.text += "\nThe price is %s jewelry%s, about %s coins. Your market has %s. The state buys it while the claim runs, and it is lost if they refuse." % [Style.number(size),
			" because they know of the gold" if MintMechanic.knows_gold(province) else "", Style.number(ClaimGiftMechanic.price_of(state, country, province, "land")), Style.number(floorf(ClaimGiftMechanic.in_stock(state, country)))]
	_begin.disabled = problem != ""
	if problem != "":
		_text.text += "\n" + problem
	_show_welcome(country, province, terms, how, 0)


func _show_gift(button: Button, country: Country, claim: Dictionary, kind: String, label: String, does: String) -> void:
	var place: Province = state.provinces[claim.province]
	var problem := ClaimGiftMechanic.problem(state, country, claim, kind)
	button.text = "%s (%s jewelry, about %s coins, %s)" % [label, Style.number(ClaimGiftMechanic.size_of(state, place, kind)), Style.number(ClaimGiftMechanic.price_of(state, country, place, kind)), does]
	button.disabled = problem != ""
	button.tooltip_text = problem


func _show_welcome(country: Country, province: Province, terms: String, how: String, gifts: int) -> void:
	var reasons := ClaimMechanic.welcome_reasons(state, country, province, terms, how, gifts)
	var points := ClaimMechanic.welcome(reasons)
	var said := ClaimMechanic.answer(state, points)
	var parts: Array[String] = []
	for reason: String in reasons:
		parts.append("%s %+d" % [reason, roundi(reasons[reason])])
	var outcome := "They would join willingly."
	if said == "protest":
		outcome = "They would join under protest."
	elif said == "refuse":
		outcome = "They would refuse. Your soldiers could take it by force." if how == "soldiers" else "They would refuse and drive your settlers out."
	_forecast.text = "Welcome %d of 100. %s\n%s" % [roundi(points), outcome, ", ".join(parts)]
	_forecast.add_theme_color_override("font_color", {"willing": Style.TEXT, "protest": Style.ACCENT, "refuse": Style.BAD}[said])


func _promises(province: Province) -> String:
	var parts: Array[String] = []
	if not province.treaty.is_empty():
		var kept: Array[String] = []
		for job: String in province.treaty.land:
			if province.treaty.land[job] > 0.0:
				kept.append("%s %s" % [Style.number(province.treaty.land[job]), state.jobs[job].name.to_lower()])
		parts.append("Treaty with the %s. Places kept for them: %s." % [_peoples(province.treaty.people), Chronicle.join_words(kept) if not kept.is_empty() else "none"])
		var months := TreatyMechanic.tax_free_months(state, province)
		if months > 0:
			parts.append("They pay no tax for another %d months." % months)
	if not province.lost_land.is_empty():
		parts.append("The %s have not forgotten the land they lost." % _peoples(province.lost_land.people))
	return " ".join(parts)


func _peoples(people: Dictionary) -> String:
	return Chronicle.join_words(people.keys().map(func(culture: String) -> String: return state.cultures[culture].name))


func _fill(picker: OptionButton, options: Dictionary) -> void:
	for id: String in options:
		picker.add_item(options[id].name)
		picker.set_item_metadata(picker.item_count - 1, id)


func _chosen(picker: OptionButton) -> String:
	return picker.get_item_metadata(picker.selected)
