class_name WarPanel
extends VBoxContainer
## War and peace, inside the Nations tab. For your own nation it lists your wars. For another it shows how it
## stands with you, and lets you attack it. Orders go out through the "order" signal.

signal order(action: Callable)
signal war_chosen(id: int)

const CONDUCT := {"spare": "Spare the people", "loot": "Loot", "captives": "Loot and take captives"}

var state: GameState
var country := ""
var _wars := VBoxContainer.new()
var _attack := VBoxContainer.new()
var _aim := OptionButton.new()
var _about := Style.wrapped("", Style.TEXT)
var _declare: Button
var _aims: Array[Dictionary] = []   ## What each line of the picker stands for.
var _picked := {}   ## War id -> demands ticked at the peace table, as text -> demand.


func _init() -> void:
	add_child(Style.heading("War and peace"))
	add_child(_wars)
	add_child(_attack)
	_aim.focus_mode = FOCUS_NONE
	_aim.item_selected.connect(func(_index: int) -> void: _describe())
	_attack.add_child(_aim)
	_attack.add_child(_about)
	_declare = Style.button("Declare war", func() -> void:
		var aim := _aims[_aim.selected]
		var other := country
		order.emit(func() -> String: return Commands.declare_war(state, state.player, other, aim.aim, aim.province, true)))
	_attack.add_child(Style.seal(_declare))


func refresh() -> void:
	Style.clear(_wars)
	var shown := WarMechanic.wars_of(state, country)
	for war in shown:
		_show_war(war)
	if shown.is_empty():
		_wars.add_child(Style.wrapped("At peace.", Style.QUIET))
	_show_attack()


func _show_war(war: Dictionary) -> void:
	var ours := WarMechanic.side_of(war, state.player) != ""
	var side: String = state.player if ours else country
	var months: int = PoliticsMechanic.months(state) - war.since
	_wars.add_child(Style.wrapped("%s attacked %s %s ago. It wants %s.%s" % [state.countries[war.attacker].name, state.countries[war.defender].name,
		"1 month" if months == 1 else "%d months" % months, WarMechanic.aim_text(state, war), " Its own people think the war unjust." if war.unjust else ""], Style.TEXT))
	for group: Array in [[war.attackers, "Fighting with %s: %s."], [war.defenders, "Fighting with %s: %s."]]:
		if group[0].size() > 1:
			_wars.add_child(Style.wrapped(group[1] % [state.countries[group[0][0]].name, _names(group[0].slice(1))], Style.TEXT))
	var score := WarMechanic.score(state, war, side)
	var parts: Array[String] = []
	for who: String in [side, WarMechanic.foe(war, side)]:
		var points := WarMechanic.score_parts(state, war, who)
		for part: String in points:
			parts.append("%s %+d" % [part if who == side else "%s: %s" % [state.countries[who].map_name, part.to_lower()], roundi(points[part] if who == side else -points[part])])
	_wars.add_child(Style.wrapped("War score for %s: %+d of 100.%s" % ["your side" if ours else state.countries[side].name, roundi(score), " " + ", ".join(parts) + "." if not parts.is_empty() else ""],
		Style.GOOD if score > 5.0 else Style.BAD if score < -5.0 else Style.TEXT))
	_wars.add_child(WarsPage.open_button("Record of this war", war.id, war_chosen))
	if not ours:
		var problem := DiplomacyMechanic.mediation_problem(state, state.player, war)
		var button := Style.button("Mediate an even peace", _give.bind(Commands.mediate.bind(state, state.player, war.id)))
		button.disabled = problem != ""
		button.tooltip_text = problem
		_wars.add_child(button)
		return
	_show_conduct(war)
	if WarMechanic.leads(war, state.player):
		_show_help(war)
		_show_offer(war)
		_show_table(war, score)
	else:
		_wars.add_child(Style.wrapped("%s leads your side and makes the peace." % state.countries[WarMechanic.leader(war, state.player)].name))
		var leave := Style.button("Make your own peace. Trust -%d" % state.diplomacy_rules.trust.left_war, _give.bind(Commands.leave_war.bind(state, state.player, war.id)))
		_wars.add_child(Style.seal(leave))


func _show_conduct(war: Dictionary) -> void:
	## One order for the whole war: what your soldiers do to the people of enemy land.
	_wars.add_child(Style.label("Your soldiers on enemy land", Style.QUIET))
	var now := LootingMechanic.order_of(war, state.player)
	var row := HFlowContainer.new()
	for conduct: String in LootingMechanic.ORDERS:
		var problem := LootingMechanic.problem(state, state.player, conduct)
		var button := Style.small(Style.button(CONDUCT[conduct], _give.bind(Commands.set_conduct.bind(state, state.player, war.id, conduct))))
		button.toggle_mode = true
		button.button_pressed = conduct == now
		button.disabled = problem != ""
		button.tooltip_text = problem if problem != "" else _conduct_text(war, conduct)
		row.add_child(button)
	_wars.add_child(row)
	_wars.add_child(Style.wrapped(_conduct_text(war, now)))


func _conduct_text(war: Dictionary, conduct: String) -> String:
	var rules: Dictionary = state.war_rules.looting
	if conduct == "spare":
		return "They leave people and their coins alone. They still take the food that your supply lines do not bring."
	var text := "In a month, 1 soldier for every %d people strips a place: %d%% of its coins go to your treasury, %d%% of its people are killed" % [roundi(1.0 / rules.soldiers_per_inhabitant), roundi(rules.savings * 100.0), roundi(rules.dead * 100.0)]
	if conduct == "captives":
		text += " and %d%% are taken as slaves" % roundi(rules.captives_taken * 100.0)
	text += ". Militancy there +%d. A place recovers over %d years." % [rules[conduct].militancy, rules.recovers_years]
	var enemy: Country = state.countries[WarMechanic.foe(war, state.player)]
	var place: Province = state.provinces.get(enemy.capital)
	if place == null or place.owner != enemy.id:
		if enemy.provinces.is_empty():
			return text
		place = enemy.provinces[0]
	if conduct == "captives" and LootingMechanic.done(state, state.countries[state.player], place, conduct) != "captives":
		text += " Your own people and their kin are never taken, so nobody in %s would be." % place.name
	var costs := LootingMechanic.infamy(state, state.player, place, conduct)
	var ids := costs.keys().filter(func(id: String) -> bool: return costs[id] >= 0.5)
	ids.sort_custom(func(a: String, b: String) -> bool: return costs[a] > costs[b])
	var parts := ids.map(func(id: String) -> String: return "%s -%d" % [state.countries[id].map_name, roundi(costs[id])])
	return text + " Infamy lowers your standing for each place stripped. For a place like %s: %s. At most -%d with one nation, fading over %d years." % [
		place.name, ", ".join(parts) if not parts.is_empty() else "nobody minds", rules.infamy_most, state.diplomacy_rules.standing.memory_years]


func _give(action: Callable) -> void:
	order.emit(action)


func _names(ids: Array) -> String:
	return Chronicle.join_words(ids.map(func(id: String) -> String: return state.countries[id].name))


func _show_help(war: Dictionary) -> void:
	for friend in DiplomacyMechanic.allies(state, state.player):
		if WarMechanic.side_of(war, friend) != "":
			continue
		var problem := DiplomacyMechanic.call_problem(state, war, state.player, friend)
		var reasons := DiplomacyMechanic.call_parts(state, war, state.player, friend)
		if problem == "" and not DiplomacyMechanic.joins(state, war, state.player, friend):
			problem = "They would refuse. %s" % DiplomacyPanel.reasons_text(reasons)
		var button := Style.button("Ask %s to join" % state.countries[friend].name, _give.bind(Commands.ask_for_help.bind(state, state.player, war.id, friend)))
		button.disabled = problem != ""
		button.tooltip_text = problem if problem != "" else DiplomacyPanel.reasons_text(reasons)
		_wars.add_child(button)


func _show_offer(war: Dictionary) -> void:
	if war.offer.is_empty():
		return
	_wars.add_child(Style.wrapped("They offer peace: %s." % PeaceMechanic.terms_text(state, war.offer.terms), Style.ACCENT))
	var answers := HBoxContainer.new()
	answers.add_child(Style.seal(Style.button("Accept", _give.bind(Commands.answer_peace.bind(state, state.player, war.id, true)))))
	answers.add_child(Style.button("Refuse", _give.bind(Commands.answer_peace.bind(state, state.player, war.id, false))))
	_wars.add_child(answers)


func _show_table(war: Dictionary, score: float) -> void:
	## The peace table: tick demands up to the war score.
	var enemy := WarMechanic.foe(war, state.player)
	var even := Style.button("Offer an even peace. Nothing changes hands", _give.bind(Commands.offer_peace.bind(state, state.player, war.id, PeaceMechanic.even())))
	even.disabled = not PeaceMechanic.would_accept(state, war, enemy, PeaceMechanic.even())
	even.tooltip_text = "They will not agree to this yet." if even.disabled else ""
	if score <= 0.0:
		var terms := PeaceMechanic.choose(state, war, enemy)
		if not terms.demands.is_empty():
			var give := Style.button("Give them what they want", _give.bind(Commands.offer_peace.bind(state, state.player, war.id, terms)))
			_wars.add_child(Style.wrapped("They would settle for this: %s." % PeaceMechanic.terms_text(state, terms)))
			give.disabled = not PeaceMechanic.would_accept(state, war, enemy, terms)
			_wars.add_child(Style.seal(give))
		_wars.add_child(even)
		return
	var picked: Dictionary = _picked.get_or_add(war.id, {})
	var known := {}
	var grid := GridContainer.new()
	grid.columns = 2
	Style.ledger(grid)
	grid.add_child(Style.label("Demands", Style.QUIET))
	grid.add_child(Style.label("Cost", Style.QUIET))
	for demand in PeaceMechanic.options(state, war, state.player):
		var text := PeaceMechanic.demand_text(state, demand, state.player)
		known[text] = demand
		var box := CheckBox.new()
		box.text = text
		box.focus_mode = FOCUS_NONE
		box.set_pressed_no_signal(picked.has(text))
		box.toggled.connect(func(on: bool) -> void:
			if on:
				if demand.kind == "payment":   ## One payment at a time.
					for other: String in picked.keys():
						if picked[other].kind == "payment":
							picked.erase(other)
				picked[text] = demand
			else:
				picked.erase(text)
			refresh.call_deferred())
		grid.add_child(box)
		var price := Style.label(str(PeaceMechanic.cost(state, war, state.player, demand)))
		if demand.kind == "province":
			box.tooltip_text = PeaceMechanic.price_text(state, war, state.player, state.provinces[demand.province])
			price.tooltip_text = box.tooltip_text
			price.mouse_filter = MOUSE_FILTER_STOP
		if demand.kind == "client":
			var names: Array = demand.provinces.map(func(province: String) -> String: return state.provinces[province].name)
			box.tooltip_text = "It would hold %s. %s" % [Chronicle.join_words(names), state.client_rules.types[demand.type].effect]
		grid.add_child(price)
	for text: String in picked.keys():
		if not known.has(text):
			picked.erase(text)
	_wars.add_child(grid)
	var terms := {"winner": state.player, "demands": picked.values()}
	var years := PeaceMechanic.truce_years(state, war, terms)
	_wars.add_child(Style.wrapped("Total %d of %d. Truce %d years." % [PeaceMechanic.total(state, war, terms), floori(score), years], Style.TEXT))
	var problem := PeaceMechanic.problem(state, war, terms)
	var imposed := PeaceMechanic.can_impose(state, war, state.player, terms)
	if picked.is_empty():
		problem = "Tick at least one demand."
	elif problem == "" and not imposed and not PeaceMechanic.would_accept(state, war, enemy, terms):
		problem = "They agree to these terms at a war score of %d. At %d you can impose them." % [ceili(PeaceMechanic.gives_in_at(state, war, enemy, terms)), state.war_rules.peace.imposed_at]
	var send := Style.button("Impose peace" if imposed else "Demand peace", _give.bind(Commands.offer_peace.bind(state, state.player, war.id, terms)))
	send.disabled = problem != ""
	if problem != "":
		_wars.add_child(Style.wrapped(problem))
	_wars.add_child(Style.seal(send))
	_wars.add_child(even)


func _show_attack() -> void:
	_attack.visible = country != state.player and WarMechanic.between(state, country, state.player).is_empty()
	if not _attack.visible:
		return
	var problem := WarMechanic.problem(state, state.player, country, true)
	_declare.text = "Break the truce and declare war" if WarMechanic.truce_months(state, state.player, country) > 0 else "Declare war"
	_aim.visible = problem == ""
	_declare.visible = problem == ""
	if problem != "":
		_about.text = problem
		return
	var chosen := _aim.selected
	var before: Array[Dictionary] = _aims.duplicate()
	_aims.clear()
	for province in WarMechanic.targets(state, state.player, country):
		_aims.append({"aim": "province", "province": province.id})
	_aims.append({"aim": "payment", "province": ""})
	if before != _aims:
		_aim.clear()
		for aim in _aims:
			_aim.add_item("Take " + state.provinces[aim.province].name if aim.aim == "province" else "Make them pay")
		_aim.select(0)
	elif chosen >= 0:
		_aim.select(chosen)
	_describe()


func _unjust_text(why: String) -> String:
	## What a war without a just cause costs, before the player starts it.
	var costs := DiplomacyMechanic.unjust_war_costs(state, state.player)
	var before := 0.0
	var after := 0.0
	for id: String in costs:
		var standing := DiplomacyMechanic.standing(state, id, state.player)
		before += standing / costs.size()
		after += maxf(standing - costs[id], -100.0) / costs.size()
	var rules: Dictionary = state.diplomacy_rules.standing
	var anger: Dictionary = state.war_rules.anger
	var times: float = anger.broke_truce if WarMechanic.truce_months(state, state.player, country) > 0 else 1.0
	return "%s Standing -%d with nations within your reach and -%d with all others, fading over %d years. Average standing %d → %d. Militancy of your people +%.1f at once and +%.1f for as long as the war lasts." % [
		why, rules.unjust_near, rules.unjust_far, rules.memory_years, roundi(before), roundi(after), anger.unjust_at_once * times, anger.unjust * times]


func _describe() -> void:
	var aim := _aims[_aim.selected]
	var cause := WarMechanic.cause(state, state.player, country, aim.aim, aim.province)
	var truce := WarMechanic.truce_months(state, state.player, country)
	var soldiers := 0.0
	var ships := 0
	for unit in state.units_of(country):
		if NavyMechanic.is_ship(state, unit):
			ships += 1
		else:
			soldiers += unit.pop.size
	_about.text = "%s They have %s soldiers and %s under arms, and could raise about %s men." % [
		_unjust_text("Attacking during a truce is unjust.") if truce > 0 else "A just cause: %s." % cause.to_lower() if cause != "" else _unjust_text("You have no just cause."),
		Style.number(soldiers), "1 warship" if ships == 1 else "%d warships" % ships, Style.number(WarRulerMechanic.power(state, country))]
	var helpers := DiplomacyMechanic.defenders(state, country, state.player)
	if not helpers.is_empty():
		_about.text += " %s would be called to defend them." % _names(helpers)
	if truce > 0:
		_about.text += " Your truce lasts another %d months. Breaking it costs %d trust." % [truce, state.diplomacy_rules.trust.truce]
	if country == state.hospital_rules.country:
		_about.text += " The light would go out for everyone, and their physicians would never come to you again."
