class_name Alerts
extends RefCounted
## What the player should know of right now: the stamps at the top of the map. Only reads the state.
## An alert is a condition that lasts, unlike news, which is told once. See data/alerts.json for the kinds.
##
## Each item is {key, level, title, text, province}. The same trouble keeps its key. A dismissed item returns when its level rises.

const EVERY_DAY := ["rebellion", "landing"]   ## The others only change with the month.


static func find(state: GameState, kind: String) -> Array[Dictionary]:
	var country: Country = state.countries[state.player]
	match kind:
		"rebellion": return _rebellions(state, country)
		"landing": return _landings(state, country)
		"treasury": return _treasury(state, country)
		"food": return _food(state, country)
		"army": return _armies(state, country)
		"answer": return _answers(state, country)
		"vote": return _votes(state, country)
		"research": return _research(state, country)
	return []


static func _item(key: String, level: int, title: String, text: String, province := "") -> Dictionary:
	return {"key": key, "level": level, "title": title, "text": text, "province": province}


static func _rebellions(state: GameState, country: Country) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rules: Dictionary = state.rules.revolts
	var near: float = rules.militancy - state.alert_rules.rules.near_militancy
	for province in country.provinces:
		if state.revolts.has(province.id):
			var revolt: Revolt = state.revolts[province.id]
			if revolt.gathering > 0:
				result.append(_item("rebellion " + province.id, 1, province.name, "%s is being prepared. It breaks out in %d days. %d of your soldiers there would prevent it. %d are there now." % [
					RevoltMechanic.kind_name(state, revolt), revolt.gathering, RevoltMechanic.men_to_prevent(state, province), roundi(RevoltMechanic.soldiers_in(state, province))], province.id))
			continue
		if not RevoltMechanic.may_rise(state, province):
			continue
		var angry := {false: 0.0, true: 0.0}   ## Owned or not -> people, as in RevoltMechanic.
		var most := {false: null, true: null}  ## The largest pop among them.
		var free := 0.0
		for pop in province.pops:
			var owned := SlaveryMechanic.is_owned(state, pop)
			free += 0.0 if owned else pop.size
			if pop.militancy >= near and not WaysMechanic.refuses_weapons(state, pop):
				angry[owned] += pop.size
				if most[owned] == null or pop.size > most[owned].size:
					most[owned] = pop
		for owned: bool in angry:
			if angry[owned] < rules.min_people or not owned and angry[owned] < free * rules.min_share:
				continue
			result.append(_item("rebellion " + province.id, 0, province.name, "%s people have militancy %.1f or more. The largest group is %s %s. They can plan a rebellion at %.1f." % [
				_thousands(angry[owned]), near, state.cultures[most[owned].culture].name, String(state.classes[most[owned].pop_class].name).to_lower(), rules.militancy], province.id))
			break
	return result


static func _landings(state: GameState, country: Country) -> Array[Dictionary]:
	var groups := {}   ## [province, nation] -> [men, last month in which some of them landed].
	for unit: ArmyUnit in state.units.values():
		if unit.landed_in == "" or unit.landed_in != unit.province() or unit.at_sea or unit.country == country.id or not state.countries.has(unit.country):
			continue
		if state.provinces[unit.landed_in].owner != country.id or WarMechanic.together(state, unit.country, country.id):
			continue
		var sums: Array = groups.get_or_add([unit.landed_in, unit.country], [0.0, 0])
		sums[0] += unit.pop.size
		sums[1] = maxi(sums[1], unit.landed_month)
	var result: Array[Dictionary] = []
	for group: Array in groups:
		var place: Province = state.provinces[group[0]]
		var war := "You are at war with them." if WarMechanic.at_war(state, country.id, group[1]) else "You are not at war with them."
		result.append(_item("landing %s %s" % group, groups[group][1], place.name, "%s men of %s. %s You have %d soldiers there." % [
			_thousands(groups[group][0]), state.countries[group[1]].name, war, roundi(RevoltMechanic.soldiers_in(state, place))], place.id))
	return result


static func monthly_loss(state: GameState, country: Country) -> float:
	## What a usual month costs the state beyond its income, going by last month. Below 0 if it gains.
	var books := country.books()
	var loss := RulerMechanic.usual_costs(books)
	for line: String in books:
		if books[line] > 0.0 and not line in state.alert_rules.rules.one_off_income:
			loss -= books[line]
	return loss


static func _treasury(state: GameState, country: Country) -> Array[Dictionary]:
	if country.books().is_empty():
		return []
	var loss := monthly_loss(state, country)
	var months := maxf(country.treasury, 0.0) / maxf(loss, 0.001)
	var level := 0
	for at: float in state.alert_rules.rules.treasury_months:
		level += 1 if months <= at else 0
	if loss < 1.0 or level == 0:
		return []
	var title := "Empty now" if months < 0.5 else "Empty in %d month%s" % [maxi(1, roundi(months)), "" if roundi(months) <= 1 else "s"]
	return [_item("treasury", level, title, "Loss in a usual month: %s coins. The treasury holds %s." % [_thousands(loss), _thousands(country.treasury)])]


static func _food(state: GameState, country: Country) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for area: String in country.food_short:
		var short: Dictionary = country.food_short[area]
		result.append(_item("food " + area, 0, state.areas[area].name, "Its stores will last %.1f months. It cannot feed itself, and little grain arrives." % short.months, short.province))
	return result


static func _armies(state: GameState, country: Country) -> Array[Dictionary]:
	var groups := {}   ## Province -> units.
	for unit in state.units_of(country.id):
		if unit.warned and not unit.at_sea and state.provinces[unit.province()].owner != country.id:
			groups.get_or_add(unit.province(), []).append(unit)
	var result: Array[Dictionary] = []
	for id: String in groups:
		var men := 0.0
		var fed := 0.0
		for unit: ArmyUnit in groups[id]:
			men += unit.pop.size
			fed += unit.pop.size * unit.pop.food
		result.append(_item("army " + id, 1 if fed < men * 0.5 else 0, state.provinces[id].name, ("%s men. They ate %d%% of what they need last month. %s" % [
			_thousands(men), roundi(100.0 * fed / maxf(men, 1.0)), SeaLaneMechanic.weakest_link(state, groups[id][0])]).strip_edges(), id))
	return result


static func _answers(state: GameState, country: Country) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var now := PoliticsMechanic.months(state)
	var soon: int = int(state.alert_rules.rules.answer_months)
	if not country.event.is_empty():
		var left := int(state.events.rules.answer_within_months) - now + int(country.event.month)
		if left <= soon:
			result.append(_item("event %s %d" % [country.event.id, int(country.event.month)], 0, EventMechanic.title(state, country, country.event), "%s Without an answer, the choice is: %s." % [
				_time_left(left), EventMechanic.label(state, country, country.event, state.events.events[country.event.id].otherwise)]))
	if not country.petition.is_empty():
		var left := int(country.petition.until) - now
		if left <= soon:
			result.append(_item("petition %d" % int(country.petition.until), 0, "A petition", "%s %s Without an answer, it is refused." % [PoliticsMechanic.petition_text(state, country.petition), _time_left(left)]))
	return result


static func _votes(state: GameState, country: Country) -> Array[Dictionary]:
	if not AssemblyMechanic.exists(country) or not country.assembly.get("opened", false) or PoliticsMechanic.months(state) < int(country.assembly.until) - 1:
		return []
	var words := AssemblyMechanic.about_to_pass(state, country)
	if words.is_empty():
		return []
	return [_item("vote %d" % int(country.assembly.until), 0, "The " + country.assembly_name, "About to pass:\n" + "\n".join(words))]


static func _research(state: GameState, country: Country) -> Array[Dictionary]:
	if not country.queue.is_empty() or country.researched.get("points", 0.0) <= 0.0:
		return []
	var tech: String = country.researched.tech
	if tech == "":
		return []   ## There is nothing it could learn.
	return [_item("research", 0, "Learning", "Your scholars choose for themselves. They now work on %s, with %.1f points a month." % [ResearchMechanic.about(state, tech).name, country.researched.points])]


static func _time_left(months: int) -> String:
	return "Your answer is due this month." if months <= 0 else "Your answer is due in %d month%s." % [months, "" if months == 1 else "s"]


static func _thousands(value: float) -> String:
	var digits := str(absi(roundi(value)))
	for at in range(digits.length() - 3, 0, -3):
		digits = digits.insert(at, ",")
	return ("-" if roundi(value) < 0 else "") + digits
