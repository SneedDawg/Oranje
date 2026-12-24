class_name WarPanel
extends VBoxContainer
## War and peace, inside the Nations tab. For your own nation it lists your wars. For another it shows how it
## stands with you, and lets you attack it. Orders go out through the "order" signal.

signal order(action: Callable)

var state: GameState
var country := ""
var _wars := VBoxContainer.new()
var _attack := VBoxContainer.new()
var _aim := OptionButton.new()
var _about := Style.wrapped("", Style.TEXT)
var _declare: Button
var _aims: Array[Dictionary] = []   ## What each line of the picker stands for.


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
		order.emit(func() -> String: return Commands.declare_war(state, state.player, other, aim.aim, aim.province)))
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
	var ours := state.player in [war.attacker, war.defender]
	var side: String = state.player if ours else country
	var months: int = PoliticsMechanic.months(state) - war.since
	_wars.add_child(Style.wrapped("%s attacked %s %s ago. It wants %s.%s" % [state.countries[war.attacker].name, state.countries[war.defender].name,
		"1 month" if months == 1 else "%d months" % months, WarMechanic.aim_text(state, war), " Its own people think the war unjust." if war.unjust else ""], Style.TEXT))
	var score := WarMechanic.score(state, war, side)
	var parts: Array[String] = []
	for who: String in [side, WarMechanic.foe(war, side)]:
		var points := WarMechanic.score_parts(state, war, who)
		for part: String in points:
			parts.append("%s %+d" % [part if who == side else "%s: %s" % [state.countries[who].map_name, part.to_lower()], roundi(points[part] if who == side else -points[part])])
	_wars.add_child(Style.wrapped("War score for %s: %+d of 100.%s" % ["you" if side == state.player else state.countries[side].name, roundi(score), " " + ", ".join(parts) + "." if not parts.is_empty() else ""],
		Style.GOOD if score > 5.0 else Style.BAD if score < -5.0 else Style.TEXT))
	if not ours:
		return
	var id: int = war.id
	if not war.offer.is_empty():
		_wars.add_child(Style.wrapped("They offer peace: %s." % WarMechanic.terms_text(state, war, war.offer.terms), Style.ACCENT))
		var answers := HBoxContainer.new()
		answers.add_child(Style.seal(Style.button("Accept", func() -> void: order.emit(func() -> String: return Commands.answer_peace(state, state.player, id, true)))))
		answers.add_child(Style.button("Refuse", func() -> void: order.emit(func() -> String: return Commands.answer_peace(state, state.player, id, false))))
		_wars.add_child(answers)
	var win := "aim" if war.attacker == state.player else "payment"
	var lose := "payment" if win == "aim" else "aim"
	for terms: String in [win, "even", lose]:
		var imposed := WarMechanic.can_dictate(state, war, state.player, terms)
		var agreed := imposed or WarMechanic.would_accept(state, war, WarMechanic.foe(war, state.player), terms)
		var button := Style.button("%s: %s" % ["Impose peace" if imposed else "Offer peace", WarMechanic.terms_text(state, war, terms)], func() -> void:
			order.emit(func() -> String: return Commands.offer_peace(state, state.player, id, terms)))
		button.disabled = not agreed
		button.tooltip_text = "" if agreed else "They will not agree to this yet. At a war score of %d you can impose what you want%s." % [state.war_rules.score.dictate,
			", once you have held the province for %d months" % state.war_rules.score.hold_months if war.aim == "province" and win == "aim" else ""]
		_wars.add_child(Style.seal(button))


func _show_attack() -> void:
	_attack.visible = country != state.player and WarMechanic.between(state, country, state.player).is_empty()
	if not _attack.visible:
		return
	var problem := WarMechanic.problem(state, state.player, country)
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


func _describe() -> void:
	var aim := _aims[_aim.selected]
	var cause := WarMechanic.cause(state, state.player, country, aim.aim, aim.province)
	var soldiers := 0.0
	var ships := 0
	for unit in state.units_of(country):
		if NavyMechanic.is_ship(state, unit):
			ships += 1
		else:
			soldiers += unit.pop.size
	_about.text = "%s They have %s soldiers and %s under arms, and could raise about %s men." % [
		"A just cause: %s." % cause.to_lower() if cause != "" else "You have no just cause, so your own people will be angry for as long as the war lasts.",
		Style.number(soldiers), "1 frigate" if ships == 1 else "%d frigates" % ships, Style.number(WarRulerMechanic.power(state, country))]
	if country == state.hospital_rules.country:
		_about.text += " The light would go out for everyone, and their physicians would never come to you again."
