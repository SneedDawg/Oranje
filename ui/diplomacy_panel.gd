class_name DiplomacyPanel
extends VBoxContainer
## Standing, trust and agreements, inside the Nations tab. For your own nation it lists offers, calls to war and
## how everyone stands with you. For another nation it lists what you can agree with it, and whether it would.

signal order(action: Callable)
signal country_chosen(country: String)

const GROUPS := {"safety": "Alliances and safety", "subjects": "Protection and tribute", "trade": "Trade", "money": "Money"}

var state: GameState
var country := ""
var _good := ""      ## Chosen for a sole buyer deal.
var _target := ""    ## Chosen for a joint embargo.
var _land := ""      ## Chosen for a purchase or a threat.
var _raided := ""    ## Chosen for a raid.


static func reasons_text(parts: Dictionary) -> String:
	## "Trade +12. Standing +8."
	var words: Array[String] = []
	for part: String in parts:
		if absf(parts[part]) >= 0.5:
			words.append("%s %+d." % [part, roundi(parts[part])])
	return " ".join(words)


func refresh() -> void:
	Style.clear(self)
	add_child(Style.heading("Diplomacy"))
	if country == state.player:
		_show_own()
	elif not state.countries[country].provinces.is_empty():
		_show_other()


func _text(text: String, color := Style.TEXT) -> void:
	add_child(Style.wrapped(text, color))


func _action(text: String, problem: String, action: Callable, tip := "") -> Button:
	var button := Style.button(text, func() -> void: order.emit(action))
	button.disabled = problem != ""
	button.tooltip_text = problem if problem != "" else tip
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return button


# --- Your own nation ---

func _show_own() -> void:
	_text("Trust in your word: %d of 100." % roundi(state.trust[state.player]))
	for call: Dictionary in state.calls:
		var war: Dictionary = state.wars.get(call.war, {})
		if war.is_empty():
			continue
		var left: int = maxi(0, int(state.diplomacy_rules.calls.months) - (PoliticsMechanic.months(state) - int(call.month)))
		_text("%s calls you to war against %s. Months left to answer: %d." % [state.countries[call.from].name, state.countries[WarMechanic.foe(war, call.from)].name, left], Style.ACCENT)
		var cost: String = "Trust -%d" % state.diplomacy_rules.trust.ignored_call if call.side == "defenders" else "Standing -%d" % state.diplomacy_rules.standing.refused_help
		_pair("Join the war", "Stay out. %s" % cost, Commands.answer_call.bind(state, state.player, call.war, true), Commands.answer_call.bind(state, state.player, call.war, false))
	for offer: Dictionary in state.offers:
		var kind: Dictionary = state.diplomacy_rules.pacts[offer.kind]
		_text(("%s asks you to become %s. %s" if kind.get("subject", false) else "%s offers you %s. %s") % [state.countries[offer.from].name, kind.words, kind.effect], Style.ACCENT)
		_pair("Sign", "Refuse", Commands.answer_offer.bind(state, state.player, offer.id, true), Commands.answer_offer.bind(state, state.player, offer.id, false))
	for pact in SubjectMechanic.subjects(state, state.player):
		_show_subject(pact)
	var bond := SubjectMechanic.bond(state, state.player)
	if not bond.is_empty():
		_show_subject(bond)
	var grid := GridContainer.new()
	grid.columns = 5
	Style.ledger(grid)
	for title: String in ["Nation", "Standing", "Trust", "Strength", "Agreements"]:
		grid.add_child(Style.label(title, Style.QUIET))
	for id: String in state.countries:
		if id == state.player or state.countries[id].provinces.is_empty():
			continue
		var name_button := Style.small(Style.button(state.countries[id].map_name, func() -> void: country_chosen.emit(id)))
		name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		grid.add_child(name_button)
		var parts := DiplomacyMechanic.standing_parts(state, id, state.player)
		var points := clampf(DiplomacyMechanic.total(parts), -100.0, 100.0)
		var standing := Style.label(Style.signed(points), Style.GOOD if points > 10.0 else Style.BAD if points < -10.0 else Style.TEXT)
		standing.tooltip_text = reasons_text(parts)
		standing.mouse_filter = MOUSE_FILTER_STOP
		grid.add_child(standing)
		grid.add_child(Style.label(str(roundi(state.trust[id]))))
		grid.add_child(Style.label(Style.number(WarRulerMechanic.power(state, id))))
		grid.add_child(Style.label(str(DiplomacyMechanic.pacts_between(state, id, state.player).size())))
	add_child(grid)
	_text("Strength is the number of men a nation could soon have under arms.", Style.QUIET)


func _show_subject(pact: Dictionary) -> void:
	## A bond between the player and an overlord or a subject: tribute, Liberty Desire and how it can end.
	var rules: Dictionary = state.diplomacy_rules.liberty
	var ours: bool = pact.a == state.player
	var led: bool = state.diplomacy_rules.pacts[pact.kind].get("led", false)
	var coins: float = SubjectMechanic.tribute(state, pact)
	_text("%s is %s of %s. Tribute: %d coins a month." % [state.countries[pact.b].name, state.diplomacy_rules.pacts[pact.kind].words, state.countries[pact.a].name, roundi(coins)])
	_text("Liberty Desire: %d of 100, moving toward %d. %s" % [roundi(pact.liberty), roundi(SubjectMechanic.target(state, pact)), reasons_text(SubjectMechanic.liberty_parts(state, pact))],
		Style.BAD if pact.liberty >= rules.restless else Style.TEXT)
	if not ours:
		add_child(_action("Demand freedom" if led else "Stop paying tribute", "" if WarMechanic.wars_of(state, state.player).is_empty() else "Wait until your war is over.", Commands.demand_freedom.bind(state, state.player),
			"They let you go or refuse, and refusing means war." if led else "It ends at once. Standing with them -%d, and they have a just cause for war." % state.diplomacy_rules.standing.stopped_tribute))
	elif pact.has("demand"):
		var left: int = maxi(0, int(state.diplomacy_rules.calls.months) - (PoliticsMechanic.months(state) - int(pact.demand)))
		_text("It demands its freedom. Months left to answer: %d." % left, Style.ACCENT)
		_pair("Set it free. Standing +%d" % state.diplomacy_rules.standing.set_free, "Refuse. This means war", Commands.answer_freedom.bind(state, state.player, pact.id, true), Commands.answer_freedom.bind(state, state.player, pact.id, false))
	else:
		add_child(_action("Set it free. Standing +%d" % state.diplomacy_rules.standing.set_free, "", Commands.answer_freedom.bind(state, state.player, pact.id, true),
			"At %d it pays half its tribute. At %d it demands its freedom." % [rules.restless, rules.demands_freedom]))
		if ClientMechanic.is_client_kind(state, pact.kind):
			_show_client(pact)


func _show_client(pact: Dictionary) -> void:
	## Turning a client into another type, and taking its land back.
	var types: Dictionary = state.client_rules.types
	_text(types[pact.kind].effect, Style.QUIET)
	var row := HFlowContainer.new()
	row.add_child(Style.label("Change it to", Style.QUIET))
	for type: String in types:
		if type != pact.kind:
			row.add_child(Style.small(_action(types[type].name, ClientMechanic.problem_with_change(state, pact, type), Commands.change_client.bind(state, state.player, pact.id, type), types[type].effect)))
	add_child(row)
	var early := ClientMechanic.problem_with_taking_back(state, pact)
	if early == "":
		add_child(_action("Take its land back", "", Commands.take_back_client.bind(state, state.player, pact.id), "Its land, people, soldiers and treasury become yours again."))
	else:
		add_child(_action("Take its land back by force. This means war", "" if WarMechanic.wars_of(state, state.player).is_empty() else "Wait until your war is over.",
			Commands.take_back_client.bind(state, state.player, pact.id, true), "%s\nThe war is for its capital, and your own people see it as unjust." % early))


func _pair(yes: String, no: String, on_yes: Callable, on_no: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_child(Style.seal(_action(yes, "", on_yes)))
	row.add_child(_action(no, "", on_no))
	add_child(row)


# --- Another nation ---

func _show_other() -> void:
	var other: Country = state.countries[country]
	var parts := DiplomacyMechanic.standing_parts(state, country, state.player)
	var points := clampf(DiplomacyMechanic.total(parts), -100.0, 100.0)
	_text("Your standing with them: %s of 100. %s" % [Style.signed(points), reasons_text(parts)], Style.GOOD if points > 10.0 else Style.BAD if points < -10.0 else Style.TEXT)
	_text("Trust in their word: %d of 100. Strength: %s men, and yours is %s." % [roundi(state.trust[country]), Style.number(WarRulerMechanic.power(state, country)), Style.number(WarRulerMechanic.power(state, state.player))])
	for pact in DiplomacyMechanic.pacts_of(state, country):
		_show_pact(pact)
	if WarMechanic.at_war(state, state.player, country):
		return
	for group: String in GROUPS:
		add_child(Style.label(GROUPS[group], Style.ACCENT))
		for kind: String in state.diplomacy_rules.pacts:
			if state.diplomacy_rules.pacts[kind].group == group and not state.diplomacy_rules.pacts[kind].get("client", false) and not state.diplomacy_rules.pacts[kind].get("founding", false):
				_show_kind(kind)
	_show_union()
	var gift: int = int(state.diplomacy_rules.actions.gift)
	add_child(_action("Send a gift of %d coins. Standing +%d" % [gift, state.diplomacy_rules.standing.gift], "" if state.countries[state.player].treasury >= gift else "You need %d coins." % gift,
		Commands.send_gift.bind(state, state.player, country), "Gifts add up to %d points at most." % state.diplomacy_rules.standing.gifts_most))
	if other.style == "native":
		var pieces: float = state.diplomacy_rules.actions.jewelry
		add_child(_action("Send %d jewelry (about %s coins). Standing +%d" % [int(pieces), Style.number(pieces * ClaimGiftMechanic.price(state, state.countries[state.player])), state.diplomacy_rules.standing.jewelry],
			DiplomacyMechanic.jewelry_problem(state, state.player, country), Commands.send_jewelry.bind(state, state.player, country),
			"Bought at your home market. Gifts add up to %d points at most." % state.diplomacy_rules.standing.gifts_most))
	if other.provinces.any(func(place: Province) -> bool: return place.lost_by.has(state.player)):
		add_child(_action("Give up your claim to land you lost to them. Standing +%d" % state.diplomacy_rules.standing.claim_dropped, "", Commands.give_up_claims.bind(state, state.player, country)))
	_show_land(other)
	_show_raids()


func _show_pact(pact: Dictionary) -> void:
	var partner := DiplomacyMechanic.partner(pact, country)
	var kind: Dictionary = state.diplomacy_rules.pacts[pact.kind]
	if kind.get("subject", false):
		if partner == state.player:
			_show_subject(pact)
		else:
			_text("%s is %s of %s." % [state.countries[pact.b].name, kind.words, state.countries[pact.a].name], Style.QUIET)
		return
	if partner != state.player:
		_text("%s with %s." % [DiplomacyMechanic.pact_text(state, pact), state.countries[partner].name], Style.QUIET)
		return
	var who := ""
	if kind.get("from_gives", false):
		who = " Given by %s." % ("you" if pact.a == state.player else state.countries[country].name)
	elif kind.get("to_gives", false):
		who = " The buyer is %s." % ("you" if pact.a == state.player else state.countries[country].name)
	_text("%s with you.%s%s" % [DiplomacyMechanic.pact_text(state, pact), who, " It ends in %d months." % (pact.ends - PoliticsMechanic.months(state)) if pact.ends >= 0 else ""], Style.GOOD)
	var row := HBoxContainer.new()
	if kind.notice > 0:
		if pact.ends < 0:
			row.add_child(Style.small(_action("End it in %d months" % kind.notice, "", Commands.end_agreement.bind(state, state.player, pact.id, false))))
		row.add_child(Style.small(_action("End it now. Trust -%d" % kind.breaks, "", Commands.end_agreement.bind(state, state.player, pact.id, true))))
	else:
		row.add_child(Style.small(_action("End it now", "", Commands.end_agreement.bind(state, state.player, pact.id, true))))
	add_child(row)


func _show_kind(kind: String) -> void:
	var rules: Dictionary = state.diplomacy_rules.pacts[kind]
	if rules.get("good", false):
		var goods: Array = state.goods.keys()
		if _good == "":
			_good = goods[0]
		_picker(goods, goods.map(func(good: String) -> String: return state.goods[good].name), _good, func(good: String) -> void: _good = good)
	if rules.get("target", false):
		var others := state.countries.keys().filter(func(id: String) -> bool: return not id in [country, state.player] and not state.countries[id].provinces.is_empty())
		if others.is_empty():
			return
		if not _target in others:
			_target = others[0]
		_picker(others, others.map(func(id: String) -> String: return "Against %s" % state.countries[id].name), _target, func(id: String) -> void: _target = id)
	var good := _good if rules.get("good", false) else ""
	var target := _target if rules.get("target", false) else ""
	var problem := DiplomacyMechanic.problem(state, state.player, country, kind, good, target)
	if problem == "You already have this agreement.":
		return
	var tip: String = rules.effect
	if problem == "" and not rules.get("free", false):
		var parts := DiplomacyMechanic.answer_parts(state, state.player, country, kind, good, target)
		var sum := roundi(DiplomacyMechanic.total(parts))
		var yes := DiplomacyMechanic.agrees(state, state.player, country, kind, good, target)
		tip += "\n%s\nTotal %d. Needs %d. They %s." % [reasons_text(parts), sum, rules.needs, "accept" if yes else "refuse"]
		if not yes:
			problem = tip
	elif problem != "":
		problem = "%s\n%s" % [rules.effect, problem]
	add_child(_action(rules.name, problem, Commands.offer_agreement.bind(state, state.player, country, kind, good, target), tip))


func _show_union() -> void:
	## Only for nations that could ever become one with yours.
	if state.countries[country].first_people == "" or state.countries[state.player].first_people == "" \
			or not MigrationMechanic.is_kindred(state, state.countries[state.player], state.countries[country].first_people, state.rules.castes.close_distance):
		return
	var problem := NationMechanic.union_problem(state, state.player, country)
	var parts := NationMechanic.union_parts(state, country, state.player)
	var tip := "%s\n%s\nTotal %d. Needs %d." % [NationMechanic.union_line(state, state.player, country), reasons_text(parts), roundi(DiplomacyMechanic.total(parts)), int(state.nation_rules.union.needs)]
	if problem == "" and not NationMechanic.wants_union(state, country, state.player):
		problem = tip
	add_child(_action("Become one nation", problem, Commands.propose_union.bind(state, state.player, country), tip))


func _picker(values: Array, names: Array, chosen: String, choose: Callable) -> OptionButton:
	var picker := OptionButton.new()
	picker.focus_mode = FOCUS_NONE
	for text: String in names:
		picker.add_item(text)
	picker.select(maxi(0, values.find(chosen)))
	picker.item_selected.connect(func(index: int) -> void:
		choose.call(values[index])
		refresh.call_deferred())
	add_child(picker)
	return picker


func _show_land(other: Country) -> void:
	## Buying a province, or asking for it or for money under threat of war.
	add_child(Style.label("Land and threats", Style.ACCENT))
	var places := WarMechanic.targets(state, state.player, country)
	if not places.is_empty():
		var ids := places.map(func(place: Province) -> String: return place.id)
		if not _land in ids:
			_land = ids[0]
		_picker(ids, places.map(func(place: Province) -> String: return place.name), _land, func(id: String) -> void: _land = id)
		var place: Province = state.provinces[_land]
		var problem := DiplomacyMechanic.sale_problem(state, state.player, place)
		var parts := DiplomacyMechanic.sale_parts(state, state.player, place)
		var needs: int = int(state.diplomacy_rules.actions.sale_needs)
		var tip := "%s\nTotal %d. Needs %d." % [reasons_text(parts), roundi(DiplomacyMechanic.total(parts)), needs]
		if problem == "" and DiplomacyMechanic.total(parts) < needs:
			problem = tip
		add_child(_action("Buy %s for %s coins" % [place.name, Style.number(DiplomacyMechanic.price_of(state, place))], problem, Commands.buy_province.bind(state, state.player, _land), tip))
		_show_threat("Demand %s" % place.name, {"kind": "province", "from": country, "province": _land, "to": state.player})
	if SubjectMechanic.problem(state, state.player, country, "tributary") == "":
		_show_threat("Demand tribute", {"kind": "tributary", "from": country})
	var coins := roundi(PeaceMechanic.half_year(state, country) * 2.0)
	if coins > 0 and other.treasury >= coins:
		_show_threat("Demand %s coins" % Style.number(coins), {"kind": "payment", "from": country, "halves": 2})


func _show_raids() -> void:
	## Only for nations whose customs allow raids, and neighbours they can reach.
	if not RaidMechanic.may(state, state.countries[state.player]):
		return
	var places := RaidMechanic.targets(state, state.player, country)
	if places.is_empty():
		return
	add_child(Style.label("Raids", Style.ACCENT))
	var ids := places.map(func(place: Province) -> String: return place.id)
	if not _raided in ids:
		_raided = ids[0]
	_picker(ids, places.map(func(place: Province) -> String: return place.name), _raided, func(id: String) -> void: _raided = id)
	var target: Province = state.provinces[_raided]
	var rules := RaidMechanic.rules(state)
	var tip := "Chance of success: %d%%. Captives if it succeeds: about %d, sold to your gentry.\nStanding with them -%d, and they have a just cause for war for %d years." % [
		roundi(RaidMechanic.chance(state, target) * 100.0), roundi(RaidMechanic.captives(state, state.player, target)), int(rules.standing), int(rules.cause_years)]
	var problem := RaidMechanic.problem(state, state.player, target)
	add_child(_action("Raid %s for captives. %d coins" % [target.name, int(rules.coins)], "%s\n%s" % [problem, tip] if problem != "" else "", Commands.raid.bind(state, state.player, _raided), tip))


func _show_threat(text: String, demand: Dictionary) -> void:
	var tip := "They give in when you are %.1f times as strong as they and their friends. If they refuse, your standing with them falls by %d." % [
		state.diplomacy_rules.actions["threat_" + String(demand.kind)], state.diplomacy_rules.standing.threat]
	tip += "\nThey would %s now." % ("give in" if DiplomacyMechanic.gives_in(state, state.player, country, demand) else "refuse")
	add_child(_action("%s under threat of war" % text, DiplomacyMechanic.threat_problem(state, state.player, country), Commands.threaten.bind(state, state.player, country, demand), tip))
