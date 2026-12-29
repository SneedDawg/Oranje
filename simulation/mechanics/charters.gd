class_name CharterMechanic
extends RefCounted
## A charter is a bargain between a state and one of its peoples. They serve it with a duty, and in return it protects
## them and their ways: one to three rights, and freedom from the faith law and from being absorbed. More rights, more service.
## Country.charters is culture -> {province, rights, duty, trade, since, done, coins, home_by, mustered}. It covers
## every province of the state in the same area as that province. Others resent it.
## Every number is in data/standing.json. No people has rules of its own here.


static func of(country: Country, culture: String) -> Dictionary:
	return country.charters.get(culture, {})


static func has_right(country: Country, culture: String, right: String) -> bool:
	return country.charters.has(culture) and right in country.charters[culture].rights


# --- Making one ---

static func propose(state: GameState, country: Country, culture: String, rights_less := 0) -> Dictionary:
	## The charter that fits how these people live, with the right they value most first.
	var about: Dictionary = StandingMechanic.shares(state, country).get(culture, {})
	if about.is_empty():
		return {}
	var place: Province = state.provinces[about.majority] if about.majority != "" else _home_of(state, country, culture, about.most)
	var trade := trade_of(state, place, culture)
	var peaceful := 0.0
	var soldiers := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if pop.culture == culture and pop.owner == 0:
				if WaysMechanic.practises(state, pop, "common_purse"):
					peaceful += pop.size
				else:
					soldiers += pop.size
	var rights := ["own_courts", "half_tax"]
	var duty := "soldiers"
	if peaceful > soldiers:
		rights = ["no_service", "protected_land"]
		duty = "payment"
	elif trade != "":
		rights = ["protected_land", "sole_trade", "half_tax"]
		duty = "sailors" if Routes.is_coast(state, place.id) else "payment"
	elif about.majority != "" and place.neighbours.any(func(id: String) -> bool: return not state.provinces[id].owner in ["", country.id]):
		rights = ["protected_land", "own_courts"]
		duty = "guard"
	if rights_less > 0 and rights.size() > 1:
		rights.pop_back()
	return draft(state, country, culture, place.id, rights, duty)


static func _home_of(state: GameState, country: Country, culture: String, otherwise: String) -> Province:
	## Where they are many both in number and next to everyone else.
	var best: Province = state.provinces[otherwise]
	var most := 0.0
	for province in country.provinces:
		var here: float = province.people_by("culture").get(culture, 0.0)
		var weight := here * here / maxf(province.population(), 1.0)
		if weight > most:
			most = weight
			best = province
	return best


static func draft(state: GameState, country: Country, culture: String, province: String, rights: Array, duty: String) -> Dictionary:
	var about: Dictionary = StandingMechanic.shares(state, country).get(culture, {})
	var place: Province = state.provinces[province]
	var trade := trade_of(state, place, culture)
	var charter := {"province": province, "rights": rights.duplicate(), "duty": duty, "trade": trade,
		"since": PoliticsMechanic.months(state), "done": -100000, "coins": 0.0, "home_by": -1, "mustered": []}
	if duty == "payment":
		charter.coins = roundf(about.get("people", 0.0) * state.standing.duties.payment.coins_yearly * service(state, charter))
	if not about.is_empty() and not lives_in(state, place, culture):   ## A new home. They bring their trade if the place has room for it.
		charter.home_by = charter.since + int(state.standing.charters.home_years) * 12
		if trade == "":
			trade = trade_of(state, _home_of(state, country, culture, about.most), culture)
			charter.trade = trade if trade != "" and place.slots.get(trade, 0) > 0 else ""
	return charter


static func covers(state: GameState, country: Country, charter: Dictionary, province: Province) -> bool:
	return province.owner == country.id and province.area == state.provinces[charter.province].area


static func borders(state: GameState, country: Country, charter: Dictionary, province: Province) -> bool:
	return province.neighbours.any(func(id: String) -> bool: return covers(state, country, charter, state.provinces[id]))


static func land_of(state: GameState, country: String, area: String) -> Array[Province]:
	## The provinces of an area that a country holds.
	var result: Array[Province] = []
	for id: String in state.area_provinces.get(area, []):
		if state.provinces[id].owner == country:
			result.append(state.provinces[id])
	return result


static func has_coast(state: GameState, province: Province) -> bool:
	return land_of(state, province.owner, province.area).any(func(place: Province) -> bool: return Routes.is_coast(state, place.id))


static func area_name(state: GameState, province: String) -> String:
	return state.areas[state.provinces[province].area].name


static func place_name(state: GameState, province: String) -> String:
	## What the land of a charter is called in a sentence. Most areas share their name with their main province.
	return "the %s area" % area_name(state, province)


static func covered(state: GameState, province: String) -> String:
	## Names every province that a charter there covers.
	var place: Province = state.provinces[province]
	return "It covers %s." % Chronicle.join_words(land_of(state, place.owner, place.area).map(func(other: Province) -> String: return other.name))


static func lives_in(state: GameState, place: Province, culture: String) -> bool:
	## Whether enough of them live in that area to hold it as their own.
	var theirs := 0.0
	var all := 0.0
	for other in land_of(state, place.owner, place.area):
		theirs += other.people_by("culture").get(culture, 0.0)
		all += other.population()
	return theirs >= maxf(all * state.standing.charters.lapses_below, 1.0)


static func service(state: GameState, charter: Dictionary) -> float:
	## How much a duty weighs. Whoever holds more rights owes more.
	var steps: Array = state.standing.charters.service_by_rights
	return steps[clampi(charter.rights.size() - 1, 0, steps.size() - 1)]


static func keeps_ways(state: GameState, country: String, culture: String) -> bool:
	## The state protects the faith, the customs and the trade of a people with a charter.
	return country != "" and state.countries[country].charters.has(culture)


static func trade_of(state: GameState, province: Province, culture: String) -> String:
	## The mine, forest, fishery or works where most of them in this area earn their living, or "". Fields are not a trade.
	var working := {}
	var best := ""
	var people := 0.0
	for place in land_of(state, province.owner, province.area):
		for pop in place.pops:
			people += pop.size if pop.culture == culture and pop.owner == 0 else 0.0
			if pop.culture != culture or pop.job == "" or pop.owner != 0 or state.jobs[pop.job].building in ["none", "shore"] or state.jobs[pop.job].get("field", false):
				continue
			var site := WorkMechanic.site(state, pop.job)
			working[site] = working.get(site, 0.0) + pop.size
			if best == "" or working[site] > working[best]:
				best = site
	return best if best != "" and working[best] >= people * state.standing.charters.trade_from else ""


static func problem_with(state: GameState, country: Country, culture: String, charter: Dictionary) -> String:
	var rules: Dictionary = state.standing.charters
	if not StandingMechanic.of(state, country.id, culture) in ["tolerated", "accepted"]:
		return "Only a Tolerated or Accepted people can hold a charter."
	var about: Dictionary = StandingMechanic.shares(state, country).get(culture, {})
	if about.is_empty() or not StandingMechanic.can_be_named(state, about, culture):
		return "They are too few. A people needs %s." % StandingMechanic.size_needed(state)
	if charter.rights.is_empty() or charter.rights.size() > int(rules.most_rights):
		return "A charter has one to %d rights." % int(rules.most_rights)
	if charter.duty == "" and rules.duty_required:
		return "Every charter carries a duty."
	if "no_service" in charter.rights and charter.duty == "soldiers":
		return "They cannot be free from army service and owe soldiers."
	if "sole_trade" in charter.rights and charter.trade == "":
		return "They have no trade of their own there."
	if not state.provinces.has(charter.province) or state.provinces[charter.province].owner != country.id:
		return "The province is not yours."
	if charter.duty != "" and state.standing.duties[charter.duty].get("needs_coast", false) \
			and not has_coast(state, state.provinces[charter.province]):
		return "Sailors need an area on the coast."
	if country.charters.has(culture):
		return "They have a charter already."
	var place: Province = state.provinces[charter.province]
	if "protected_land" in charter.rights:
		for other: String in country.charters:
			if "protected_land" in country.charters[other].rights and covers(state, country, country.charters[other], place):
				return "The %s area is protected land of the %s." % [area_name(state, place.id), state.cultures[other].name]
	if not lives_in(state, place, culture):   ## A new home needs room, and somebody to go there.
		var going := new_home_people(state, country, culture, charter.province)
		var free := ResettleMechanic.room(state, country, place, culture)
		if free < going:
			return "%s has room for %d of them. A new home needs room for %d." % [place.name, roundi(free), roundi(going)]
		return ResettleMechanic.problem_with(state, country, culture, charter.province, going, false)
	return ""


static func new_home_people(state: GameState, country: Country, culture: String, province: String) -> float:
	## How many the state brings to a new home when it grants a charter.
	var rules: Dictionary = state.standing.charters
	return maxf(rules.home_people, roundf(ResettleMechanic.elsewhere(state, country, culture, province) * rules.home_share / 100.0) * 100.0)


static func grant(state: GameState, country: Country, culture: String, charter: Dictionary) -> void:
	country.charters[culture] = charter
	country.broken_charters.erase(culture)
	if charter.home_by >= 0:
		ResettleMechanic.begin(state, country, culture, charter.province, new_home_people(state, country, culture, charter.province), false)
	if "sole_trade" in charter.rights and country.estates.has("merchants"):
		EstateMechanic.remember(state, country.estates.merchants, "A sole right to a trade", state.standing.rights.sole_trade.merchants)
	var text := "The %s have a charter from %s. They hold %s in %s." % [state.cultures[culture].name, country.name,
		Chronicle.join_words(charter.rights.map(func(right: String) -> String: return state.standing.rights[right].name.to_lower())), place_name(state, charter.province)]
	state.log_event(country.id, text, "standing", charter.province, culture)
	state.log_abroad(country.id, text, charter.province, culture)


static func break_it(state: GameState, country: Country, culture: String) -> void:
	country.charters.erase(culture)
	country.broken_charters[culture] = PoliticsMechanic.months(state)
	RevoltMechanic.spark(state, country, "national", culture)
	EffectMechanic.leave(state, country, {"who": {"culture": culture}}, state.standing.charters.broken_leave, true)
	var text := "%s has broken its charter with the %s. Whole families are leaving." % [country.name, state.cultures[culture].name]
	state.log_event(country.id, text, "standing", "", culture)
	state.log_abroad(country.id, text, "", culture)


static func check(state: GameState, country: Country) -> void:
	## A charter lapses when its people are gone from the area, all of that land is lost, or their standing falls too low.
	for culture: String in country.charters.keys():
		var charter: Dictionary = country.charters[culture]
		var place: Province = state.provinces[charter.province]
		if place.owner != country.id:   ## The rest of the area is still theirs, as long as the state holds any of it.
			for other in land_of(state, country.id, place.area):
				if place.owner != country.id or other.people_by("culture").get(culture, 0.0) > place.people_by("culture").get(culture, 0.0):
					place = other
					charter.province = other.id
		if place.owner == country.id and (lives_in(state, place, culture) or PoliticsMechanic.months(state) < charter.home_by) \
				and StandingMechanic.of(state, country.id, culture) in ["tolerated", "accepted"]:
			continue
		country.charters.erase(culture)
		_send_home(state, country, charter)
		var text := "The charter of the %s in %s has lapsed." % [state.cultures[culture].name, place_name(state, place.id)]
		if place.owner != country.id:   ## The state owed them protection.
			for pop in EffectMechanic.theirs(state, country, {"who": {"culture": culture}}):
				UnrestMechanic.stir(pop, state.standing.charters.not_protected)
			text = "%s has failed to protect the land of the %s in %s. Their charter is over." % [country.name, state.cultures[culture].name, place_name(state, place.id)]
		state.log_event(country.id, text, "standing", place.id, culture)


static func run(state: GameState) -> void:
	for country: Country in state.countries.values():
		if country.charters.is_empty():
			continue
		check(state, country)
		var now := PoliticsMechanic.months(state)
		for culture: String in country.charters:
			var charter: Dictionary = country.charters[culture]
			if charter.duty == "soldiers":
				_muster(state, country, culture, charter)
			match charter.duty:
				"payment":
					if (now - int(charter.since)) % 12 == 11:
						country.note_money("Charter payments", charter.coins)
						charter.done = now
				"soldiers", "sailors", "guard":
					if AssemblyMechanic.at_war(state, country) and (charter.duty == "guard" or not serving(state, country, culture, charter.duty).is_empty()):
						charter.done = now


static func _muster(state: GameState, country: Country, culture: String, charter: Dictionary) -> void:
	## When war comes they raise the companies they owe, one a month, with their own weapons. In peace these go home.
	if not AssemblyMechanic.at_war(state, country):
		_send_home(state, country, charter)
		return
	if serving(state, country, culture, charter.duty).size() >= units_owed(state, country, culture, charter):
		return
	var places: Array[Province] = [state.provinces[charter.province]]
	places.append_array(country.provinces.filter(func(place: Province) -> bool: return place.id != charter.province))
	for place in places:
		if state.revolts.has(place.id) or place.occupier != "":
			continue
		for pop in place.pops:
			if pop.culture != culture or pop.owner != 0 or not pop.pop_class in ["farmers", "labourers", "tribesmen"]:
				continue
			var made := Commands.raise_unit(state, country.id, pop.id, "company", true)
			if made == "":
				charter.mustered.append(pop.unit)
				return


static func _send_home(state: GameState, country: Country, charter: Dictionary) -> void:
	for id: int in charter.mustered.duplicate():
		if not state.units.has(id) or Commands.disband_unit(state, country.id, id) == "":
			charter.mustered.erase(id)


static func settlers_owed(state: GameState, country: Country, culture: String) -> float:
	## People a year who go wherever the state sends them, if that is their duty.
	var charter := of(country, culture)
	return _settlers(state, country, culture, charter) if charter.get("duty", "") == "settlers" else 0.0


static func _settlers(state: GameState, country: Country, culture: String, charter: Dictionary) -> float:
	return maxf(_people(country, culture) * state.standing.duties.settlers.share_yearly * service(state, charter), state.rules.pops.normal_size)


# --- What rights and duties do ---

static func militancy(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## The calm of those who hold a charter, and what others think of it.
	var country: Country = context.country
	var result := {}
	var rules: Dictionary = state.standing.charters
	var now := PoliticsMechanic.months(state)
	if country.broken_charters.has(pop.culture):
		var left: float = 1.0 - (now - country.broken_charters[pop.culture]) / (rules.broken_years * 12.0)
		if left > 0.0:
			result["You broke their charter"] = rules.broken * left
	if country.charters.is_empty():
		return result
	if country.charters.has(pop.culture):
		var calm := 0.0
		for right: String in country.charters[pop.culture].rights:
			calm += state.standing.rights[right].militancy
		result["Their charter"] = calm
	var resent := 0.0
	var whose := ""
	var most := 0.0
	for culture: String in country.charters:
		if culture == pop.culture:
			continue
		var points := resentment(state, country, culture, pop)
		resent += points
		if points > most:
			most = points
			whose = culture
	if resent > 0.0:
		result["Charter of the %s" % state.cultures[whose].name] = minf(resent, rules.most)
	return result


static func resentment(state: GameState, country: Country, culture: String, pop: Pop) -> float:
	var rules: Dictionary = state.standing.charters
	var charter: Dictionary = country.charters[culture]
	var at: Province = state.provinces[pop.province]
	var here := covers(state, country, charter, at)
	var near := not here and borders(state, country, charter, at)
	var points := 0.0
	if here or near:
		for right: String in charter.rights:
			var entry: Dictionary = state.standing.rights[right]
			var minds := true
			match entry.get("resent_who", "all"):
				"landless":
					minds = pop.pop_class in ["farmers", "labourers"]
				"workers":
					minds = pop.pop_class == "labourers"
			if minds:
				points += entry.get("resent_here" if here else "resent_near", 0.0)
	if StandingMechanic.of(state, country.id, pop.culture) in ["outlawed", "disfavoured"]:
		points += rules.any
	if pop.living_standard < rules.poor_below:
		points *= rules.poor_times
	var now := PoliticsMechanic.months(state)
	if now - charter.done <= rules.done_years * 12:
		points *= rules.done_times
	if now - charter.since >= rules.custom_years * 12:
		points *= rules.custom_times
	return points


static func tax_share(state: GameState, country: Country, pop: Pop) -> float:
	return state.standing.rights.half_tax.tax if has_right(country, pop.culture, "half_tax") else 1.0


static func joins(state: GameState, country: String, culture: String) -> float:
	return state.standing.charters.joins if state.countries[country].charters.has(culture) else 1.0


static func ships(state: GameState, country: Country, culture: String) -> float:
	## Arrivals of a people from overseas next to normal.
	if country.broken_charters.has(culture) and PoliticsMechanic.months(state) - country.broken_charters[culture] < state.standing.charters.no_ships_years * 12:
		return 0.0
	return state.standing.charters.ships if country.charters.has(culture) else 1.0


static func control(state: GameState, province: Province) -> float:
	## Added to the control a province is heading for.
	var country: Country = state.countries[province.owner]
	var sum := 0.0
	for culture: String in country.charters:
		if covers(state, country, country.charters[culture], province) and "own_courts" in country.charters[culture].rights:
			sum += state.standing.rights.own_courts.control
	return sum


static func bars(state: GameState, province: Province) -> Array[Dictionary]:
	## What newcomers of other peoples cannot take up here: [{culture, land, trade}]. Asked once for each province.
	var result: Array[Dictionary] = []
	if province.owner == "":
		return result
	var country: Country = state.countries[province.owner]
	var charters := country.charters
	for culture: String in charters:
		var charter: Dictionary = charters[culture]
		if covers(state, country, charter, province) and ("protected_land" in charter.rights or "sole_trade" in charter.rights):
			result.append({"culture": culture, "land": "protected_land" in charter.rights, "trade": charter.trade if "sole_trade" in charter.rights else ""})
	return result


static func open_to(state: GameState, barred: Array[Dictionary], culture: String, free: Dictionary) -> Dictionary:
	## Free places, less those that a charter keeps for another people.
	var open := free
	for bar in barred:
		if bar.culture == culture:
			continue
		if open == free:
			open = free.duplicate()
		for site: String in open:
			if site == bar.trade or bar.land and (site == WorkMechanic.FIELDS or state.jobs[site].building in ["land", "mine", "shore"] or state.jobs[site].get("harbour", false)):
				open[site] = minf(open[site], 0.0)
	return open


static func output(state: GameState, pop: Pop) -> float:
	## Those with the sole right to a trade make more of it.
	var owner: String = state.provinces[pop.province].owner
	if owner == "" or pop.job == "":
		return 1.0
	var charter := of(state.countries[owner], pop.culture)
	if charter.is_empty() or not covers(state, state.countries[owner], charter, state.provinces[pop.province]) or not "sole_trade" in charter.rights or WorkMechanic.site(state, pop.job) != charter.trade:
		return 1.0
	return state.standing.rights.sole_trade.output


static func refuses_service(state: GameState, pop: Pop) -> bool:
	var owner: String = state.provinces[pop.province].owner
	return owner != "" and has_right(state.countries[owner], pop.culture, "no_service")


static func serving(state: GameState, country: Country, culture: String, duty: String) -> Array[ArmyUnit]:
	## Units of a people that its charter covers.
	var entry: Dictionary = state.standing.duties[duty]
	var result: Array[ArmyUnit] = []
	if not entry.has("category"):
		return result
	var most := units_owed(state, country, culture, country.charters[culture])
	for unit in state.units_of(country.id):
		if result.size() < most and unit.pop.culture == culture and ArmyMechanic.kind(state, unit).category == entry.category:
			result.append(unit)
	return result


static func units_owed(state: GameState, country: Country, culture: String, charter: Dictionary) -> int:
	return maxi(1, floori(_people(country, culture) * service(state, charter) / state.standing.duties[charter.duty].per_people))


static func _people(country: Country, culture: String) -> float:
	var people := 0.0
	for province in country.provinces:
		people += province.people_by("culture").get(culture, 0.0)
	return people


static func kept_by_charter(state: GameState, country: Country) -> Dictionary:
	## Units the state does not pay this month -> true. In war it pays them like all others.
	var result := {}
	if country.charters.is_empty() or AssemblyMechanic.at_war(state, country):
		return result
	for culture: String in country.charters:
		var duty: String = country.charters[culture].duty
		if duty in ["soldiers", "sailors"]:
			for unit in serving(state, country, culture, duty):
				result[unit] = true
	return result


static func siege_time(state: GameState, province: Province) -> float:
	## How much longer an enemy needs to take this province.
	var country: Country = state.countries[province.owner]
	for culture: String in country.charters:
		var charter: Dictionary = country.charters[culture]
		if charter.duty == "guard" and (covers(state, country, charter, province) or borders(state, country, charter, province)):
			return siege_with(state, charter)
	return 1.0


static func siege_with(state: GameState, charter: Dictionary) -> float:
	return 1.0 + (state.standing.duties.guard.siege - 1.0) * service(state, charter)


# --- Words ---

static func right_text(state: GameState, charter: Dictionary, right: String) -> String:
	var trade := "trade"
	if charter.trade != "":
		var job: Dictionary = state.jobs[charter.trade]
		trade = String(job.get("building_name", job.name)).get_slice(" (", 0).to_lower()
	return state.standing.rights[right].about.format({"place": place_name(state, charter.province), "trade": trade})


static func duty_text(state: GameState, country: Country, culture: String, charter: Dictionary) -> String:
	if charter.duty == "":
		return "They owe nothing in return."
	var count := 0
	if charter.duty == "settlers":
		count = roundi(_settlers(state, country, culture, charter))
	elif state.standing.duties[charter.duty].has("per_people"):
		count = units_owed(state, country, culture, charter)
	return state.standing.duties[charter.duty].about.format({"place": place_name(state, charter.province), "coins": roundi(charter.coins), "count": count, "times": "%.1f" % siege_with(state, charter)}) \
		.replace("1 companies", "1 company").replace("1 ships", "1 ship")


static func calm_of(state: GameState, charter: Dictionary) -> float:
	var sum := 0.0
	for right: String in charter.rights:
		sum += state.standing.rights[right].militancy
	return sum


static func lines(state: GameState, country: Country, culture: String, charter: Dictionary, brief := false) -> PackedStringArray:
	## What a charter would change, with numbers. brief only names the rights.
	var result := PackedStringArray()
	if brief:
		result.append("Rights in %s: %s." % [place_name(state, charter.province), Chronicle.join_words(charter.rights.map(func(right: String) -> String: return state.standing.rights[right].name.to_lower()))])
	for right: String in [] if brief else charter.rights:
		result.append("%s. %s" % [state.standing.rights[right].name, right_text(state, charter, right)])
	if charter.duty != "":
		result.append(("Duty: %s. %s" if brief else "In return: %s. %s") % [state.standing.duties[charter.duty].name.to_lower(), duty_text(state, country, culture, charter)])
	if not brief:
		result.append("Their ways are protected. They keep their faith and customs, and the faith law does not touch them.")
	if charter.home_by >= 0:
		result.append("The %s area becomes their new home. %d are invited to move there at %d coins each, and have until %d." % [area_name(state, charter.province),
			roundi(new_home_people(state, country, culture, charter.province)), roundi(state.standing.resettling.invited_coins), (int(charter.home_by) - 1) / 12])
	var now := EffectMechanic.average_militancy(EffectMechanic.theirs(state, country, {"who": {"culture": culture}}))
	var calm := calm_of(state, charter)
	result.append("Militancy of the %s %+.1f. %.1f → %.1f." % [state.cultures[culture].name, calm, now, clampf(now + calm, 0.0, UnrestMechanic.MOST)])
	var had: Dictionary = country.charters.get(culture, {})
	country.charters[culture] = charter   ## Only for a look at what the neighbours would feel.
	var angriest := 0.0
	var who := ""
	var looked := {}
	for place in land_of(state, country.id, state.provinces[charter.province].area):
		looked[place.id] = true
		for id in place.neighbours:
			looked[id] = true
	for id: String in looked:
		var place: Province = state.provinces[id]
		if place.owner != country.id:
			continue
		for pop in place.pops:
			if pop.culture == culture or pop.owner != 0:
				continue
			var points := minf(resentment(state, country, culture, pop), state.standing.charters.most)
			if points > angriest:
				angriest = points
				who = "%s %s in %s" % [state.cultures[pop.culture].name, state.classes[pop.pop_class].name.to_lower(), place.name]
	if had.is_empty():
		country.charters.erase(culture)
	else:
		country.charters[culture] = had
	if angriest > 0.0:
		result.append("Others resent it, most of all the %s. Militancy %+.1f." % [who, angriest])
	return result
