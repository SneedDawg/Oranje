class_name MomentMechanic
extends RefCounted
## Hard choices that the settler peoples bring, once for each nation, and what each answer does afterwards.
## The nation's current choice is Country.moment, and its answers are in Country.answers. Every number and text is in
## data/moments.json, and effects are looked up there each time, so changes to the file also reach saved games.


static func run(state: GameState) -> void:
	var rules: Dictionary = state.moments.rules
	var now := PoliticsMechanic.months(state)
	for country: Country in state.countries.values():
		if country.provinces.is_empty():
			continue
		_pay_upkeep(state, country)
		_watch_settlers(state, country)
		if country.moment.is_empty():
			_look_for_one(state, country)
		if country.moment.is_empty():
			continue
		if country.id != state.player:
			answer(state, country, _rulers_choice(state, country))
		elif now - country.moment.month >= rules.answer_within_months:
			answer(state, country, state.moments.moments[country.moment.id].otherwise)


# --- When a moment comes ---

static func _look_for_one(state: GameState, country: Country) -> void:
	var rules: Dictionary = state.moments.rules
	var now := PoliticsMechanic.months(state)
	if country.next_moment == 0:
		country.next_moment = now + int(rules.first_after_months)
	if now < country.next_moment:
		return
	for id: String in state.moments.moments:
		if country.answers.has(id):
			continue
		var place := _place_for(state, country, id)
		if place == null:
			continue
		var moment: Dictionary = state.moments.moments[id]
		var outside: bool = moment.when.type == "squatters"
		country.moment = {"id": id, "province": place.id, "month": now, "culture": "",
			"people": roundi(_squatters_in(country, place) if outside else _people(state, country, id))}
		country.moment.culture = _main_culture(state, country, id, place if outside else null)
		country.next_moment = now + int(rules.gap_months)
		if country.id == state.player:
			state.log_event(country.id, text(state, country), "moment", place.id, country.moment.culture)
		return


static func _place_for(state: GameState, country: Country, id: String) -> Province:
	## Where the moment happens, or null while it has no reason to.
	var when: Dictionary = state.moments.moments[id].when
	if when.type == "squatters":
		var most: Province = null
		for own in country.provinces:
			for neighbour in own.neighbours:
				var place: Province = state.provinces.get(neighbour)
				if place != null and place.owner == "" and _squatters_in(country, place) >= when.people \
						and _squatters_in(country, place) < place.population() \
						and (most == null or _squatters_in(country, place) > _squatters_in(country, most)):
					most = place
		return most
	if _people(state, country, id) < when.people:
		return null
	if when.type == "muster" and state.units_of(country.id).is_empty() \
			and not state.wars.values().any(func(war: Dictionary) -> bool: return country.id in [war.attacker, war.defender]):
		return null
	var best: Province = null
	var most_people := 0.0
	for province in country.provinces:
		if when.type == "burned_timber" and not province.burns.any(func(burn: Dictionary) -> bool:
				return burn.timber and PoliticsMechanic.months(state) - burn.month < 12):
			continue
		var people := 0.0
		for pop in province.pops:
			if is_theirs(state, id, pop):
				people += pop.size
		if people > most_people:
			most_people = people
			best = province
	return best


static func _rulers_choice(state: GameState, country: Country) -> String:
	var moment: Dictionary = state.moments.moments[country.moment.id]
	var listens: float = state.rulers.get(country.ruler, {}).get("listens", 0.5)
	for choice in choices(state, country):
		var suits: Array = moment.answers[choice].suits
		if listens >= suits[0] and listens <= suits[1] and problem_with(state, country, choice) == "":
			return choice
	return moment.otherwise


# --- Whom it is about ---

static func is_theirs(state: GameState, id: String, pop: Pop) -> bool:
	var moment: Dictionary = state.moments.moments[id]
	if pop.owner != 0:
		return false
	return pop.culture == moment.culture if moment.has("culture") else WaysMechanic.practises(state, pop, moment.way)


static func _theirs(state: GameState, country: Country, id: String) -> Array[Pop]:
	var result: Array[Pop] = []
	for province in country.provinces:
		for pop in province.pops:
			if is_theirs(state, id, pop):
				result.append(pop)
	return result


static func _people(state: GameState, country: Country, id: String) -> float:
	var people := 0.0
	for pop in _theirs(state, country, id):
		people += pop.size
	return people


static func _squatters_in(country: Country, place: Province) -> float:
	var people := 0.0
	for pop in place.pops:
		if pop.came_from == country.id:
			people += pop.size
	return people


static func _main_culture(state: GameState, country: Country, id: String, outside: Province) -> String:
	## Neighbours may have learned a way, so the most numerous people gives the moment its name and face.
	var pops := _theirs(state, country, id)
	if outside != null:
		pops = outside.pops.filter(func(pop: Pop) -> bool: return pop.came_from == country.id)
	var people := {}
	var most := ""
	for pop in pops:
		people[pop.culture] = people.get(pop.culture, 0.0) + pop.size
		if most == "" or people[pop.culture] > people[most]:
			most = pop.culture
	return most


# --- Answering ---

static func choices(state: GameState, country: Country) -> Array:
	if country.moment.is_empty():
		return []
	var answers: Dictionary = state.moments.moments[country.moment.id].answers
	return answers.keys().filter(func(choice: String) -> bool: return not answers[choice].get("hidden", false))


static func problem_with(state: GameState, country: Country, choice: String) -> String:
	if not choice in choices(state, country):
		return "There is no such choice to make now."
	var price := _price(state, country, country.moment.id, choice)
	if price > country.treasury:
		return "You need %d coins." % ceili(price)
	return ""


static func answer(state: GameState, country: Country, choice: String) -> void:
	var moment := country.moment
	country.moment = {}
	_carry_out(state, country, moment, choice)


static func break_answer(state: GameState, country: Country, id: String) -> void:
	var record: Dictionary = country.answers[id]
	_carry_out(state, country, record, state.moments.moments[id].answers[record.answer].breaks)


static func _carry_out(state: GameState, country: Country, moment: Dictionary, choice: String) -> void:
	var record := {"id": moment.id, "answer": choice, "month": PoliticsMechanic.months(state), "date": state.calendar.text(),
		"province": moment.province, "culture": moment.culture}
	var price := _price(state, country, moment.id, choice)
	country.answers[moment.id] = record
	if price > 0.0:
		country.note_money("Payment to the %s" % state.cultures[moment.culture].name, -minf(price, maxf(country.treasury, 0.0)))
	for effect: Dictionary in _effects(state, moment.id, choice):
		if effect.type == "estates":
			for estate: String in effect.estates:
				if country.estates.has(estate):
					EstateMechanic.remember(state, country.estates[estate], effect.why, effect.points)
		elif effect.type == "leave":
			_leave(state, country, moment.id, effect)
	var news := fill(state, country, record, state.moments.moments[moment.id].answers[choice].done)
	state.log_event(country.id, news, "culture", moment.province, moment.culture)
	state.log_abroad(country.id, news, moment.province, moment.culture)


static func _effects(state: GameState, id: String, choice: String) -> Array:
	return state.moments.moments[id].answers[choice].effects


static func _price(state: GameState, country: Country, id: String, choice: String) -> float:
	for effect: Dictionary in _effects(state, id, choice):
		if effect.type == "price":
			return maxf(effect.least, effect.coins * _people(state, country, id))
	return 0.0


# --- Leaving ---

static func _leave(state: GameState, country: Country, id: String, effect: Dictionary) -> void:
	var pops := _theirs(state, country, id)
	var leaving: float = _people(state, country, id) * effect.share
	while leaving >= 1.0 and not pops.is_empty():
		var pop: Pop = pops.pop_at(state.rng.randi_range(0, pops.size() - 1))
		if pop.governs or pop.revolt != 0:
			continue
		var from: Province = state.provinces[pop.province]
		var to: Province = _abroad(state, country, pop) if effect.to == "abroad" else null
		if to == null:
			to = _open_land(state, from)
		if to == null:
			return   ## There is nowhere to go.
		if pop.size > leaving:
			var twin := state.add_pop(pop.culture, pop.genes, pop.pop_class, from.id, 0.0)
			pop.split_off(leaving, twin)
			pop = twin
		leaving -= pop.size
		MigrationMechanic._settle(state, pop, from, to)


static func _open_land(state: GameState, from: Province) -> Province:
	## The nearest land without a state that can feed them.
	var seen := {from.id: true}
	var next: Array[Province] = [from]
	while not next.is_empty():
		var place: Province = next.pop_front()
		if place.owner == "" and not MigrationMechanic._frontier(state, place).is_empty():
			return place
		for neighbour in place.neighbours:
			if state.provinces.has(neighbour) and not seen.has(neighbour):
				seen[neighbour] = true
				next.append(state.provinces[neighbour])
	return null


static func _abroad(state: GameState, country: Country, pop: Pop) -> Province:
	## The harbour of a nation that lets them in and has not wronged them, first of all one where kin live.
	var best: Country = null
	var most := -1.0
	for other: Country in state.countries.values():
		if other == country or other.provinces.is_empty() or ArrivalsMechanic.landing_place(state, other) == null \
				or ships(state, other, pop.culture) == 0.0 or _must_serve(state, other):
			continue
		var peoples := {}
		var kin := 0.0
		for province in other.provinces:
			for neighbour in province.pops:
				peoples[neighbour.culture] = true
				if neighbour.culture == pop.culture:
					kin += neighbour.size
		if MigrationMechanic.may_settle(state, other, pop.culture, peoples) and kin > most:
			most = kin
			best = other
	return ArrivalsMechanic.landing_place(state, best) if best != null else null


# --- What an answer does to other rules ---

static func _active(state: GameState, country: Country, type: String) -> Array[Dictionary]:
	## The effects of one type that still last: [{effect, record}].
	var result: Array[Dictionary] = []
	for id: String in country.answers:
		var record: Dictionary = country.answers[id]
		for effect: Dictionary in _effects(state, id, record.answer):
			if effect.type == type and not (effect.has("years") and PoliticsMechanic.months(state) - record.month >= effect.years * 12):
				result.append({"effect": effect, "record": record})
	return result


static func militancy(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## Cause -> points, for UnrestMechanic.
	var country: Country = context.country
	var result := {}
	if country.answers.is_empty():
		return result
	if not context.has("moments"):
		context.moments = _active(state, country, "militancy")
	for entry: Dictionary in context.moments:
		var id: String = entry.record.id
		var hit := is_theirs(state, id, pop)
		if entry.effect.whose == "neighbours":
			hit = not hit and pop.owner == 0 and state.provinces[pop.province].pops.any(func(other: Pop) -> bool: return is_theirs(state, id, other))
		if hit:
			result[entry.effect.why] = result.get(entry.effect.why, 0.0) + entry.effect.points
	return result


static func tax_share(state: GameState, country: Country, pop: Pop) -> float:
	## What this pop pays next to others. Usually 1.
	var share := 1.0
	if not country.answers.is_empty():
		for entry in _active(state, country, "taxes"):
			if is_theirs(state, entry.record.id, pop):
				share *= entry.effect.times
	return share


static func rights(state: GameState, country: Country) -> Array[Dictionary]:
	## What whole peoples were promised, whatever their estate: [{who, people, right, since}].
	var result: Array[Dictionary] = []
	for id: String in country.answers:
		var record: Dictionary = country.answers[id]
		var entry: Dictionary = state.moments.moments[id]
		if entry.answers[record.answer].has("right"):
			var who := fill(state, country, record, entry.them)
			result.append({"who": who.left(1).to_upper() + who.substr(1), "people": _people(state, country, id),
				"right": entry.answers[record.answer].right, "since": record.date})
	return result


static func collect_fees(state: GameState) -> void:
	## Runs straight after the taxes.
	for country: Country in state.countries.values():
		for entry in _active(state, country, "fee"):
			var total := 0.0
			for pop in _theirs(state, country, entry.record.id):
				var fee: float = pop.income * entry.effect.share * state.provinces[pop.province].control
				pop.income -= fee
				total += fee * pop.size
			country.note_money(entry.effect.label, total)


static func _pay_upkeep(state: GameState, country: Country) -> void:
	for entry in _active(state, country, "upkeep"):
		country.note_money(entry.effect.label, -minf(entry.effect.coins, maxf(country.treasury, 0.0)))


static func ships(state: GameState, country: Country, culture: String) -> float:
	## How many of a people sail for this country, next to normal.
	var share := 1.0
	if not country.answers.is_empty():
		for entry in _active(state, country, "ships"):
			if state.moments.moments[entry.record.id].get("culture", "") == culture:
				share *= entry.effect.times
	return share


static func may_burn(state: GameState, country: Country, timber: bool) -> bool:
	for entry in _active(state, country, "burning"):
		if entry.effect.rule == "stop" or timber:
			return false
	return true


static func must_serve(state: GameState, pop: Pop) -> bool:
	var owner: String = state.provinces[pop.province].owner
	return owner != "" and _must_serve(state, state.countries[owner])


static func _must_serve(state: GameState, country: Country) -> bool:
	return not _active(state, country, "serve").is_empty()


static func welcome(state: GameState, country: Country, province: Province) -> Dictionary:
	## Reason -> points, for ClaimMechanic.
	var reasons := {}
	for entry in _active(state, country, "welcome"):
		if (entry.effect.where == "here") == (entry.record.province == province.id):
			reasons[entry.effect.why] = float(entry.effect.points)
	for id: String in country.answers:
		var record: Dictionary = country.answers[id]
		if record.get("own_laws", false) and record.province == province.id:
			for effect: Dictionary in _effects(state, id, record.answer):
				if effect.type == "own_laws":
					reasons[effect.why] = float(effect.points)
	return reasons


static func _watch_settlers(state: GameState, country: Country) -> void:
	## Left alone for long enough, settlers outside the border stop thinking of it as theirs.
	for id: String in country.answers:
		var record: Dictionary = country.answers[id]
		if record.get("own_laws", false):
			continue
		var place: Province = state.provinces[record.province]
		for effect: Dictionary in _effects(state, id, record.answer):
			if effect.type != "own_laws" or place.owner != "" or PoliticsMechanic.months(state) - record.month < effect.years * 12 \
					or _squatters_in(country, place) < effect.people:
				continue
			record.own_laws = true
			for pop in place.pops:
				if pop.came_from == country.id:
					pop.came_from = ""
			state.log_event(country.id, "The settlers in %s have written laws of their own. They no longer count as people of %s." % [place.name, country.name],
				"squatters", place.id, record.culture)


# --- Words ---

static func fill(state: GameState, country: Country, moment: Dictionary, words: String) -> String:
	return words.format({"who": state.cultures[moment.culture].name, "place": state.provinces[moment.province].name,
		"people": moment.get("people", 0), "country": country.map_name if country.map_name != "" else country.name})


static func title(state: GameState, country: Country, moment: Dictionary) -> String:
	return fill(state, country, moment, state.moments.moments[moment.id].title)


static func text(state: GameState, country: Country) -> String:
	return fill(state, country, country.moment, state.moments.moments[country.moment.id].text)


static func label(state: GameState, country: Country, moment: Dictionary, choice: String) -> String:
	return fill(state, country, moment, state.moments.moments[moment.id].answers[choice].label)


static func card(state: GameState, country: Country) -> Dictionary:
	## The waiting moment as a notice.
	return {"date": state.calendar.text(), "text": text(state, country), "kind": "moment", "province": country.moment.province, "culture": country.moment.culture}


static func effect_lines(state: GameState, country: Country, moment: Dictionary, choice: String) -> PackedStringArray:
	## What the answer changes, with today's numbers before and after.
	var lines := PackedStringArray()
	var id: String = moment.id
	var name := fill(state, country, moment, state.moments.moments[id].them)
	var people := _people(state, country, id)
	for effect: Dictionary in _effects(state, id, choice):
		var lasting := " for %d years" % int(effect.years) if effect.has("years") else ""
		if effect.get("years", 0) == 1:
			lasting = " for 1 year"
		match effect.type:
			"militancy":
				var pops := _theirs(state, country, id) if effect.whose == "them" else _neighbours(state, country, id)
				var now := _average_militancy(pops)
				lines.append("Militancy of %s %+.1f%s. %.1f → %.1f." % ["the " + name if effect.whose == "them" else "their neighbours", effect.points, lasting,
					now, clampf(now + effect.points, 0.0, UnrestMechanic.MOST)])
			"estates":
				for id_of_estate: String in effect.estates:
					if country.estates.has(id_of_estate):
						var estate: Dictionary = country.estates[id_of_estate]
						var after := clampf(estate.satisfaction + effect.points * 0.5 * EstateMechanic.trait_of(state, estate, "swing", 1.0), 0.0, 100.0)
						lines.append("%s satisfaction %+d. %d → %d." % [EstateMechanic.name_of(state, id_of_estate).capitalize(),
							roundi(after) - roundi(estate.satisfaction), roundi(estate.satisfaction), roundi(after)])
			"leave":
				lines.append("%d%% of the %s leave for %s. %d → %d people." % [roundi(effect.share * 100.0), name,
					"other nations" if effect.to == "abroad" else "land without a state", roundi(people), roundi(people * (1.0 - effect.share))])
			"burning":
				lines.append("No more woods are burned." if effect.rule == "stop" else "Timber woods are no longer burned. Wild woods still are.")
			"upkeep":
				lines.append("%s cost %d coins a month." % [effect.label, int(effect.coins)])
			"price":
				var price := _price(state, country, id, choice)
				lines.append("Costs %d coins. Treasury %d → %d." % [roundi(price), roundi(country.treasury), roundi(country.treasury - price)])
			"taxes":
				var tax := _monthly_tax(state, country, id)
				lines.append("Taxes from the %s %+d%%. %d → %d coins a month." % [name, roundi((effect.times - 1.0) * 100.0), roundi(tax), roundi(tax * effect.times)])
			"ships":
				lines.append("%s arrivals by ship %+d%%%s." % [name, roundi((effect.times - 1.0) * 100.0), lasting])
			"fee":
				var income := 0.0
				for pop in _theirs(state, country, id):
					income += pop.usual_income * pop.size * state.provinces[pop.province].control
				lines.append("They pay %d%% of their income each month, about %d coins." % [roundi(effect.share * 100.0), roundi(income * effect.share)])
			"serve":
				lines.append("They can be raised as soldiers.")
			"welcome":
				lines.append("Welcome when you claim %s %+d%s." % [state.provinces[moment.province].name if effect.where == "here" else "any other land", int(effect.points), lasting])
			"own_laws":
				lines.append("Nothing changes for %d years. After that, if %d or more live there, they write their own laws: they stop counting as your people, and welcome when you claim %s %+d." % [
					int(effect.years), int(effect.people), state.provinces[moment.province].name, int(effect.points)])
	return lines


static func _neighbours(state: GameState, country: Country, id: String) -> Array[Pop]:
	var result: Array[Pop] = []
	for province in country.provinces:
		if province.pops.any(func(pop: Pop) -> bool: return is_theirs(state, id, pop)):
			result.append_array(province.pops.filter(func(pop: Pop) -> bool: return pop.owner == 0 and not is_theirs(state, id, pop)))
	return result


static func _average_militancy(pops: Array[Pop]) -> float:
	var anger := 0.0
	var people := 0.0
	for pop in pops:
		anger += pop.militancy * pop.size
		people += pop.size
	return anger / maxf(people, 1.0)


static func _monthly_tax(state: GameState, country: Country, id: String) -> float:
	## About what they pay now. Incomes are counted after tax.
	var total := 0.0
	for pop in _theirs(state, country, id):
		var rate := country.tax_on(pop.pop_class)
		total += pop.usual_income * pop.size / (1.0 - rate) * rate * state.provinces[pop.province].control
	return total
