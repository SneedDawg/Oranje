class_name LawsPanel
extends VBoxContainer
## Three pages: the peoples, the assembly, and every law of the player's country with who is for or against a change. Also petitions and risings.
## The list of laws comes from "menu" in laws.json, so a new law appears here by itself.

signal order(action: Callable)
signal province_chosen(province: String)

var state: GameState
var _petition := VBoxContainer.new()
var _petition_text := Style.wrapped("", Style.TEXT)
var _grant: Button
var _risings := VBoxContainer.new()
var _laws := VBoxContainer.new()
var _assembly := AssemblyPage.new()
var _peoples := PeoplesPage.new()
var _pages := {}     ## Title -> what it shows.
var _page := "Laws"
var _page_buttons := HBoxContainer.new()
var _intro := Style.wrapped("")
var _rows := {}      ## kind -> {title, buttons, about, sides, compensate, enact}
var _wanted: HBoxContainer      ## How many people the state should hold.
var _wanted_text: Label
var _looked_at := {} ## kind -> the setting the player is reading about


func _init() -> void:
	add_child(Style.label("Laws", Style.TEXT, 22))
	_petition.add_child(Style.heading("Petition"))
	_petition.add_child(_petition_text)
	var answers := HBoxContainer.new()
	_grant = Style.button("Grant it", func() -> void:
		order.emit(func() -> String: return Commands.answer_petition(state, state.player, true)))
	answers.add_child(Style.seal(_grant))
	answers.add_child(Style.button("Refuse", func() -> void:
		order.emit(func() -> String: return Commands.answer_petition(state, state.player, false))))
	_petition.add_child(answers)
	add_child(_petition)
	add_child(_risings)
	add_child(_page_buttons)
	var group := ButtonGroup.new()
	var laws := VBoxContainer.new()
	_pages = {"Laws": laws, "Peoples": _peoples, "Assembly": _assembly}
	for title: String in _pages:
		var choice := Style.small(Style.button(title, open_page.bind(title)))
		choice.name = title
		choice.toggle_mode = true
		choice.button_group = group
		choice.size_flags_horizontal = SIZE_EXPAND_FILL
		_page_buttons.add_child(choice)
		add_child(_pages[title])
	for page: Variant in [_assembly, _peoples]:
		page.order.connect(func(action: Callable) -> void: order.emit(action))
	laws.add_child(_intro)
	_laws.add_theme_constant_override("separation", 10)
	laws.add_child(_laws)
	open_page("Laws")


func setup() -> void:
	Style.clear(_laws)
	_rows.clear()
	for kind: String in state.laws.menu:
		var box := VBoxContainer.new()
		var row := {"title": Style.heading(""), "buttons": HFlowContainer.new(), "about": Style.wrapped("", Style.TEXT),
			"sides": Style.wrapped(""), "compensate": CheckBox.new(), "enact": null, "box": box}
		row.enact = Style.button("", func() -> void:
			var law: String = _looked_at[kind]
			var pay: bool = row.compensate.visible and row.compensate.button_pressed
			order.emit(func() -> String: return _order_law(kind, law, pay)))
		Style.seal(row.enact)
		row.enact.size_flags_horizontal = SIZE_SHRINK_BEGIN
		row.compensate.focus_mode = FOCUS_NONE
		row.compensate.toggled.connect(func(_on: bool) -> void: refresh())
		for law: String in PoliticsMechanic.settings(state, kind):
			var button := Style.button(state.laws[kind][law].name, func() -> void:
				_looked_at[kind] = law
				refresh())
			button.toggle_mode = true
			button.name = law
			row.buttons.add_child(button)
		for part: String in ["title", "buttons", "about", "sides", "compensate", "enact"]:
			box.add_child(row[part])
		if kind == "slave_owners":
			box.add_child(_wanted_row())
		_laws.add_child(box)
		_rows[kind] = row


func _wanted_row() -> HBoxContainer:
	_wanted = HBoxContainer.new()
	for step: int in [-500, -100, 0, 100, 500]:
		if step == 0:
			_wanted_text = Style.label("", Style.TEXT)
			_wanted.add_child(_wanted_text)
			continue
		_wanted.add_child(Style.small(Style.button("%+d" % step, func() -> void:
			order.emit(func() -> String: return Commands.set_slaves_wanted(state, state.player, state.countries[state.player].slaves_wanted + step)))))
	return _wanted


func open_page(title: String) -> void:
	_page = title
	for page: String in _pages:
		_pages[page].visible = page == title
		(_page_buttons.get_node(page) as Button).set_pressed_no_signal(page == title)
	if state != null:
		refresh()


func refresh() -> void:
	var country: Country = state.countries[state.player]
	_intro.text = "Choose a setting to see what it does and who wants it. " + ("The %s votes on every change except the border law." % country.assembly_name if AssemblyMechanic.exists(country) else "You decide alone.")
	_assembly.state = state
	_peoples.state = state
	if _page == "Peoples":
		_peoples.refresh()
	if _page == "Assembly":
		_assembly.refresh()
	_show_petition()
	_show_risings()
	for kind: String in _rows:
		_rows[kind].box.visible = PoliticsMechanic.matters(state, state.countries[state.player], kind)
		_show_law(kind)


func _show_petition() -> void:
	var country: Country = state.countries[state.player]
	_petition.visible = not country.petition.is_empty()
	if country.petition.is_empty():
		return
	var months: int = maxi(0, country.petition.until - PoliticsMechanic.months(state))
	_petition_text.text = "%s\nNo answer within %d months counts as a refusal." % [PoliticsMechanic.petition_text(state, country.petition), months]
	_grant.text = "Grant it"


func _show_risings() -> void:
	Style.clear(_risings)
	for province in state.provinces_of(state.player):
		if not state.revolts.has(province.id):
			continue
		if _risings.get_child_count() == 0:
			_risings.add_child(Style.heading("Revolts"))
		var text := Style.wrapped("%s: %s" % [province.name, rising_text(state, province)], Style.BAD)
		_risings.add_child(text)
		var go := Style.button("Show %s" % province.name, func() -> void: province_chosen.emit(province.id))
		go.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_risings.add_child(go)


static func rising_text(state: GameState, province: Province) -> String:
	var revolt: Revolt = state.revolts[province.id]
	var people := Style.number(RevoltMechanic.people_behind(state, province))
	var wants := RevoltMechanic.demand_text(state, revolt.demand)
	if revolt.gathering > 0:
		return "%s. %s people are preparing to rise in %d days. They want %s. About %d will take up arms. %d soldiers standing here by then will prevent it. There are %d now." % [
			RevoltMechanic.kind_name(state, revolt), people, revolt.gathering, wants, roundi(RevoltMechanic.would_arm(state, province)),
			RevoltMechanic.men_to_prevent(state, province), roundi(RevoltMechanic.soldiers_in(state, province))]
	var both := RevoltMechanic.strength(state, province)
	if revolt.held:
		return _held_text(state, province, revolt, both.rebels)
	var going := "Neither side is winning"
	if state.battles.has(province.id):
		going = "They are in battle with your soldiers" if revolt.country == state.player else "They are in battle"
	elif absf(revolt.progress) > state.rules.revolts.ends_at * 0.2:
		going = "The rebels are winning" if revolt.progress > 0.0 else "The rebels are losing"
	return "%s. %s people have risen, %d of them in arms. They want %s. Their strength is %d against %d. %s. Soldiers who beat them in battle end the revolt." % [
		RevoltMechanic.kind_name(state, revolt), people, roundi(RevoltMechanic.men_in_arms(state, revolt)), wants, roundi(both.rebels), roundi(both.defenders), going]


static func _held_text(state: GameState, province: Province, revolt: Revolt, strength: float) -> String:
	var country: Country = state.countries[province.owner]
	var party := RebellionMechanic.party_of(state, province)
	var lines := ["%s. Rebels hold %s, with %d%% of the people of %s." % [RevoltMechanic.kind_name(state, revolt), RebellionMechanic.names_of(party),
		roundi(RebellionMechanic.share_held(country, party) * 100.0), country.name]]
	lines.append("They want %s." % RevoltMechanic.demand_text(state, party.lead.demand))
	lines.append(SympathyMechanic.text(state, country, party))
	lines.append("Taxes from here: -100%.")
	lines.append("In %d months %s." % [RebellionMechanic.months_left(state, party), RebellionMechanic.prize_text(state, country, party, party.scale)])
	var sooner := RebellionMechanic.haste_text(state, party)
	if sooner != "":
		lines.append(sooner)
	lines.append("%d rebels stand here with a strength of %d. Soldiers who beat them take the province back." % [roundi(FortMechanic.men_in(RevoltMechanic.bands_at_home(state, revolt))), roundi(strength)])
	if revolt.target != "":
		lines.append("Their army marches on %s." % state.provinces[revolt.target].name)
	return "\n".join(lines)


func _show_law(kind: String) -> void:
	var row: Dictionary = _rows[kind]
	var country: Country = state.countries[state.player]
	var now := PoliticsMechanic.current(state, country, kind)
	var law: String = _looked_at.get(kind, now)
	var choices := PoliticsMechanic.choices(state, country, kind)
	if kind == "slave_owners":
		_wanted.visible = SlaveryMechanic.may_own(state, country, "state")
		_wanted_text.text = "Buy until the state holds %s" % Style.number(country.slaves_wanted)
	row.title.text = "%s: %s" % [state.laws.menu[kind].name, state.laws[kind][now].name]
	for button: Button in row.buttons.get_children():
		button.set_pressed_no_signal(button.name == law)
		button.visible = String(button.name) in choices
	row.about.text = state.laws[kind][law].description + _numbers(kind, country)
	if PoliticsMechanic.kept_law(state, country, kind) != "":
		row.about.text += " " + state.laws.societies[country.society].why
	row.enact.visible = law != now
	row.sides.visible = law != now
	row.compensate.visible = false
	if law == now:
		return
	var sides := PoliticsMechanic.sides(state, country.id, kind, law)
	row.sides.text = "For, %d%% of influence: %s\nAgainst, %d%%: %s" % [roundi(sides["for"] * 100.0), _names(sides.supporters),
		roundi(sides["against"] * 100.0), _names(sides.opponents)]
	var cost := 0.0
	var ends_it: bool = kind == "slavery" and not state.laws.slavery[law].allowed or kind == "slave_owners" and law == "state"
	var owed := SlaveryMechanic.compensation(state, country.id) if ends_it else 0.0
	if owed > 0.0:
		row.compensate.visible = true
		row.compensate.text = "Pay the owners %s coins, so that they are less angry" % Style.number(owed)
		if row.compensate.button_pressed:
			cost = owed
	var name: String = state.laws[kind][law].name
	if PoliticsMechanic.is_by_order(state, kind):
		row.sides.text += "\nYou can change this at any time, without a vote."
	if not AssemblyMechanic.exists(country) or PoliticsMechanic.is_by_order(state, kind):
		row.enact.text = "Enact: %s" % name
		row.enact.disabled = country.treasury < cost
		return
	var issue := AssemblyMechanic.with_votes({"asks": "law", "kind": kind, "law": law, "compensate": cost > 0.0}, 1)
	row.sides.text += "\nIn the %s: %d%% for it, if you bring it and it voted today." % [country.assembly_name, roundi(AssemblyMechanic.tally(state, country, issue).yes * 100.0)]
	var brought: Dictionary = country.assembly.get("yours", {})
	row.enact.text = "Bring to the %s: %s" % [country.assembly_name, name]
	if not brought.is_empty():
		row.sides.text += " You already bring: %s. This would replace it." % AssemblyMechanic.title(state, brought)


func _order_law(kind: String, law: String, pay: bool) -> String:
	var country: Country = state.countries[state.player]
	if AssemblyMechanic.exists(country) and not PoliticsMechanic.is_by_order(state, kind):
		return Commands.bring_issue(state, country.id, {"asks": "law", "kind": kind, "law": law, "compensate": pay})
	return Commands.change_law(state, country.id, kind, law, pay)


static func _names(groups: Dictionary) -> String:
	## The heaviest groups first.
	if groups.is_empty():
		return "nobody"
	var names := groups.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return groups[a] > groups[b])
	return ", ".join(names.slice(0, 5)) + (" and others" if names.size() > 5 else "")


func _offices(country: Country) -> String:
	## Who would be paid for the offices of the state under the law looked at.
	var shares: Dictionary = state.rules.paid_work.offices[_looked_at.get("rank", country.rank_law)]
	var words: Array[String] = []
	for pop_class: String in shares:
		words.append("%s %d%%" % [state.classes[pop_class].name.to_lower(), roundi(shares[pop_class] * 100.0)])
	return "\nPay for the offices of the state, after what they buy, goes to: %s." % ", ".join(words)


func _numbers(kind: String, country: Country) -> String:
	## Who the law as it stands now holds down.
	match kind:
		"rank":
			return _offices(country)
		"land":
			return _land_grants(country)
		"border":
			return _beyond_the_border(country)
		"meetings":
			var law: String = _looked_at.get("meetings", country.meeting_law)
			return " %s %+d%%. Satisfaction of every estate %+d." % [state.estate_rules.effect_words.control, roundi(state.laws.meetings[law].control * 100.0),
				roundi(state.laws.views.meetings.farmers.get(law, 0.0) * state.estate_rules.rules.law_points)]
		"slavery":
			var enslaved := 0.0
			for province in country.provinces:
				for pop in province.pops:
					if SlaveryMechanic.is_owned(state, pop):
						enslaved += pop.size
			return " %s people here are enslaved." % Style.number(enslaved) if enslaved > 0.0 else ""
		"slave_owners":
			return _owners(country)
		"wardship":
			return WardshipMechanic.law_text(state, country, _looked_at.get("wardship", country.wardship_law))
		"slave_trade":
			return _captives(country)
		"faith":
			return _faith_law(country)
		"castes":
			return _limits(country)
		"peoples":
			return _standings(country)
		"household":
			return HouseholdMechanic.law_text(state, country, _looked_at.get("household", country.household_law))
		"works":
			var sums := WorksOwnerMechanic.summary(state, country)
			return " Last month %s coins of profit left for other nations, and your merchants received %s from abroad. The Ledger lists all works." % [Style.number(sums.abroad), Style.number(sums.from_abroad)]
		"drink":
			return "\n".join(PackedStringArray([""]) + IntoxicantMechanic.law_lines(state, country, _looked_at.get("drink", country.drink_law))) + LawEffectMechanic.law_text(state, country, kind, _looked_at.get("drink", country.drink_law))
		"mining":
			var sum := 0.0
			for province in country.provinces:
				sum += province.royalty
			return " Royalties came to %s coins last month." % Style.number(sum) if sum > 0.0 else ""
		"rank", "press", "trade":
			return LawEffectMechanic.law_text(state, country, kind, _looked_at.get(kind, PoliticsMechanic.current(state, country, kind)))
	return ""


func _standings(country: Country) -> String:
	## Who would move, and how angry it would make them, if this setting became the law.
	var law: String = _looked_at.get("peoples", country.peoples_law)
	var text := ""
	if law != country.peoples_law and country.first_people != "":
		var change := StandingMechanic.points(state, country, "primary", law) - StandingMechanic.points(state, country, "primary")
		text += "\n%s: militancy %+.1f." % [state.cultures[country.first_people].name, change]
	var shares := StandingMechanic.shares(state, country)
	var cultures: Array = shares.keys().filter(func(culture: String) -> bool: return shares[culture].share >= 0.01)
	cultures.sort_custom(func(a: String, b: String) -> bool: return shares[a].people > shares[b].people)
	for line in EffectMechanic.standing_lines(state, country, cultures, country.first_people, law, country.exceptions):
		text += "\n" + line
	return text


func _land_grants(country: Country) -> String:
	## Whose privilege the setting on show is.
	var law: Dictionary = state.laws.land[_looked_at.get("land", country.land_law)]
	var text := " It is nobody's privilege."
	if law.has("estate"):
		var privilege: Dictionary = state.estate_rules.estates[law.estate].privileges[law.privilege]
		text = " It counts as a privilege of the %s, who gain weight for as long as it lasts." % EstateMechanic.name_of(state, law.estate)
		for effect: String in privilege.effects:
			text += " %s %+d%%." % [state.estate_rules.effect_words[effect], roundi(privilege.effects[effect] * 100.0)]
	text += " Speed at which people clear land %+d%%." % roundi((law.clearing - 1.0) * 100.0) if law.clearing != 1.0 else ""
	text += " Speed at which they improve fields %+d%%." % roundi((law.improving - 1.0) * 100.0) if law.improving != 1.0 else ""
	text += " Grain from each field %+d%%." % roundi(law.soil * 100.0) if law.has("soil") else ""
	return text


func _faith_law(country: Country) -> String:
	## What the setting on show does, and how many people it touches.
	var law: Dictionary = state.laws.faith[_looked_at.get("faith", country.faith_law)]
	var people := FaithMechanic.in_country(country)
	var total := 0.0
	for faith: String in people:
		total += people[faith]
	var text := " The state follows %s. %s of the people have another faith." % [FaithMechanic.phrase(state, country.faith), Style.share(total - people.get(country.faith, 0.0), total)]
	if law.get("anger", 0.0) > 0.0:
		text += " Militancy of other faiths up to %+.1f." % law.anger
	if law.get("devout_anger", 0.0) > 0.0:
		text += " Militancy of the state's own faith up to %+.1f where other faiths are strong." % law.devout_anger
	if law.get("extra_tax", 0.0) > 0.0:
		text += " Tax on other faiths %+d%%." % roundi(law.extra_tax * 100.0)
	if law.get("conversion", 1.0) != 1.0:
		text += " Speed of conversion to the state's faith %+d%%." % roundi((law.conversion - 1.0) * 100.0)
	if law.get("arrivals", 1.0) != 1.0:
		text += " Newcomers of other faiths %+d%%." % roundi((law.arrivals - 1.0) * 100.0)
	if law.get("control", 0.0) != 0.0:
		text += " Control %+d%% where everyone shares the state's faith." % roundi(law.control * 100.0)
	if law.get("bars_office", false):
		text += " Only the state's faith may hold office."
	return text


func _beyond_the_border(country: Country) -> String:
	## What the setting on show does, with today's numbers.
	var law: Dictionary = state.laws.border[_looked_at.get("border", country.border_law)]
	var rules: Dictionary = state.settling_rules
	var text := ""
	if law.leaves != 1.0:
		text += " People who settle beyond the border %+d%%." % roundi((law.leaves - 1.0) * 100.0)
	if law.has("welcome_where_settled"):
		text += " Welcome when you claim land your people have settled %+d." % int(law.welcome_where_settled)
	if law.get("leaves_alone", false):
		text += " After %d years, settlers who number %d or more in a province write their own laws. They stop counting as your people, and welcome there %+d." % [int(rules.own_laws.years), int(rules.own_laws.people), int(rules.own_laws.welcome)]
	if law.get("forbids", false):
		var men := SettlingMechanic.soldiers(state, country)
		var needed := SettlingMechanic.soldiers_needed(state, country)
		text += " With your %d soldiers, %d%% of settlers are turned back. With %d soldiers, %d%% are." % [roundi(men),
			roundi(lerpf(rules.forbidden.without_soldiers, rules.forbidden.most, clampf(men / maxf(needed, 1.0), 0.0, 1.0)) * 100.0), roundi(needed), roundi(rules.forbidden.most * 100.0)]
	return text + "\nTrust of native peoples moves towards %s. It is %s now, and is added to the welcome in every claim." % ["%+d" % int(law.trust) if law.trust != 0 else "0", "%+d" % roundi(country.trust) if roundi(country.trust) != 0 else "0"]


func _owners(country: Country) -> String:
	## Who holds people now, and what they brought the treasury last month.
	var by_state := StateSlaveryMechanic.held(country)
	var by_gentry := -by_state
	for province in country.provinces:
		for pop in province.pops:
			by_gentry += pop.size if pop.owner != 0 else 0.0
	var text := " Gentry hold %s people and the state holds %s." % [Style.number(by_gentry), Style.number(by_state)]
	if by_state > 0.0:
		text += "\nLast month they earned the state %s coins, and food, clothes and overseers cost %s. %d of them did public works, where they take no wages." % [
			Style.number(country.books().get("Work of enslaved people", 0.0)), Style.number(-country.books().get("Keep of enslaved people", 0.0)), roundi(StateSlaveryMechanic.on_works(country))]
	if SlaveryMechanic.may_own(state, country, "state"):
		text += "\nPeople held by the state produce %d%% less than those held by gentry." % roundi((1.0 - state.rules.slavery.state_output) * 100.0)
		if country.slave_trade_law == "banned":
			text += " The slave trade law is Banned, so the state can only buy people for whom gentry have no work."
		else:
			text += " A person from overseas costs it about %d coins now." % roundi(SlaveTradeMechanic.overseas_price(state))
	var barred := StateSlaveryMechanic.months_barred(state, country)
	if barred > 0 and country.slave_owners_law != "gentry":
		text += "\nThe state took people without paying. It cannot sell them back for another %d months." % barred
	return text


func _captives(country: Country) -> String:
	var text := " A buyer pays about %d coins for each person here now." % roundi(SlaveTradeMechanic.price_in(state, country))
	for year: Array in [[country.movement, "This year"], [country.movement_last_year, "Last year"]]:
		var landed := 0.0
		var died := 0.0
		for culture: String in year[0].by_force:
			landed += year[0].by_force[culture]
			died += year[0].died_crossing[culture]
		if landed > 0.0:
			text += "\n%s %s captives were landed. %s more died on the crossing." % [year[1], Style.number(landed), Style.number(died)]
	return text


func _limits(country: Country) -> String:
	## Lists which groups the law holds back, and the highest class each can rise to.
	var held := {}
	var seen := {}
	for province in country.provinces:
		for pop in province.pops:
			if seen.has(pop.culture):
				continue
			seen[pop.culture] = true
			var highest := ""
			for pop_class: String in state.classes:
				if not state.classes[pop_class].get("owned", false) and CasteMechanic.may_enter(state, country.id, pop.culture, state.classes.keys()[0], pop_class):
					highest = pop_class
			if state.classes[highest].rank < ContactMechanic.top_rank(state):
				held.get_or_add(highest, []).append(state.cultures[pop.culture].name)
	var text := ""
	for pop_class: String in held:
		text += "\nToday these can rise no higher than %s: %s." % [state.classes[pop_class].name.to_lower(), Chronicle.join_words(held[pop_class])]
	return text
