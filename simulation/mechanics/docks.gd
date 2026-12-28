class_name DocksMechanic
extends RefCounted
## Companies of people who wait in the homeland until a colony pays their passage and says where they will live.
## Good and bad years in the homeland change who waits and what they cost. All numbers and texts are in data/docks.json.
##
## Country.docks: {waiting: [company], calls: [month of each call], fleet: company or {}, year, until, war_ended, seen: {kind -> month}}
## A company: {kind, culture, people, leaves, crop}. A fleet adds lost, province and lands.


static func run(state: GameState) -> void:
	for country: Country in state.countries.values():
		if country.homeland and not country.provinces.is_empty():
			_run_country(state, country)


static func _run_country(state: GameState, country: Country) -> void:
	var now := PoliticsMechanic.months(state)
	var rules: Dictionary = state.docks_rules.rules
	if country.docks.is_empty():
		country.docks = {"waiting": [], "calls": [], "fleet": {}, "year": "", "until": now + int(rules.first_year_after_months), "war_ended": -100000, "seen": {}}
	var docks := country.docks
	docks.calls = docks.calls.filter(func(month: int) -> bool: return now - month < rules.call_fades_months)
	if now >= docks.until:
		_next_year(state, country)
	if not docks.fleet.is_empty() and now >= docks.fleet.lands:
		_land(state, country)
	docks.waiting = docks.waiting.filter(func(company: Dictionary) -> bool: return now < company.leaves and lets_in(state, country, company))
	var always: String = state.docks_rules.years.get(docks.year, {}).get("always", "")
	if always != "" and not _waits(docks, always):
		if docks.waiting.size() >= int(rules.waiting):
			docks.waiting.pop_front()
		_arrive_at_docks(state, country, always)
	while docks.waiting.size() < int(rules.waiting):
		var kind := _pick(state, country)
		if kind == "" or not _arrive_at_docks(state, country, kind):
			break


# --- The homeland ---

static func _next_year(state: GameState, country: Country) -> void:
	## Troubled and quiet years follow each other.
	var docks := country.docks
	var now := PoliticsMechanic.months(state)
	var years: Dictionary = state.docks_rules.years
	if docks.year != "":
		if years[docks.year].get("war", false):
			docks.war_ended = now
		docks.year = ""
		docks.until = now + _between(state, state.docks_rules.rules.quiet_months)
		state.log_event(country.id, "The homeland is quiet again.", "docks")
		return
	var weights: Array = years.values().map(func(year: Dictionary) -> float: return year.weight)
	docks.year = years.keys()[state.rng.rand_weighted(PackedFloat32Array(weights))]
	docks.until = now + _between(state, years[docks.year].months)
	state.log_event(country.id, "%s %s" % [years[docks.year].says, year_effects(state, docks.year)], "docks")


static func year_effects(state: GameState, id: String) -> String:
	## What these years change, in figures.
	var year: Dictionary = state.docks_rules.years[id]
	var companies: Dictionary = state.docks_rules.companies
	var lines := PackedStringArray()
	for kind: String in year.get("price", {}):
		var what := "Payment for taking" if companies[kind].get("price", 0) < 0 else "Price of"
		lines.append("%s %s %+d%%." % [what, companies[kind].name.to_lower(), roundi((year.price[kind] - 1.0) * 100.0)])
	for kind: String in year.get("people", {}):
		lines.append("Size of a company of %s %+d%%." % [companies[kind].name.to_lower(), roundi((year.people[kind] - 1.0) * 100.0)])
	if year.has("lost"):
		lines.append("Deaths at sea %+d%%." % roundi((year.lost - 1.0) * 100.0))
	if year.has("arrivals"):
		lines.append("Settlers who come unasked %+d%%." % roundi((year.arrivals - 1.0) * 100.0))
	return " ".join(lines)


static func arrivals(state: GameState, country: Country) -> float:
	## What these years do to the number of people who come unasked.
	return state.docks_rules.years.get(country.docks.get("year", ""), {}).get("arrivals", 1.0)


static func growth(state: GameState) -> float:
	## How much larger companies and ordinary arrivals are than in the first year.
	return pow(1.0 + state.docks_rules.rules.grows_yearly, state.calendar.year - state.rules.start.year)


# --- Who waits ---

static func _waits(docks: Dictionary, kind: String) -> bool:
	return docks.waiting.any(func(company: Dictionary) -> bool: return company.kind == kind)


static func _pick(state: GameState, country: Country) -> String:
	## A kind that is not on the docks yet and that this country could take.
	var rules: Dictionary = state.docks_rules.rules
	var strange: bool = state.rng.randf() < rules.strange_chance
	var weights := {}
	for kind: String in state.docks_rules.companies:
		var entry: Dictionary = state.docks_rules.companies[kind]
		if entry.get("strange", false) == strange and not _waits(country.docks, kind) and _may_come(state, country, kind):
			weights[kind] = float(entry.weight)
	if weights.is_empty():
		return _first_regular(state, country) if strange else ""
	return weights.keys()[state.rng.rand_weighted(PackedFloat32Array(weights.values()))]


static func _first_regular(state: GameState, country: Country) -> String:
	for kind: String in state.docks_rules.companies:
		if not state.docks_rules.companies[kind].get("strange", false) and not _waits(country.docks, kind) and _may_come(state, country, kind):
			return kind
	return ""


static func _may_come(state: GameState, country: Country, kind: String) -> bool:
	var entry: Dictionary = state.docks_rules.companies[kind]
	var now := PoliticsMechanic.months(state)
	var rules: Dictionary = state.docks_rules.rules
	if entry.get("strange", false) and now - int(country.docks.seen.get(kind, -100000)) < rules.strange_gap_years * 12:
		return false
	match entry.get("needs", ""):
		"after_war":
			if now - int(country.docks.war_ended) > rules.after_war_months:
				return false
		"woods":
			if not country.provinces.any(func(province: Province) -> bool: return has_woods(state, province)):
				return false
	if entry.get("crop", false) and _best_crop(state, country, entry.people * growth(state)) == "":
		return false
	return ArrivalsMechanic.landing_place(state, country) != null and not _peoples(state, country, entry.from).is_empty()


static func _peoples(state: GameState, country: Country, from: String) -> Array[String]:
	## Which peoples could make up such a company today, from the waves of arrivals.json.
	var most := ""
	var yearly := 0.0
	var sent: Array[String] = []
	var others: Array[String] = []
	var refuge: Array[String] = []
	for wave: Dictionary in state.arrivals:
		var here: bool = wave.has("to") and country.id in wave.to
		if wave.get("vowed", false):
			continue
		if wave.get("sponsored", false):
			if not here:
				others.append(wave.culture)
				continue
			sent.append(wave.culture)
			if wave.yearly > yearly:
				yearly = wave.yearly
				most = wave.culture
		elif (here or not wave.has("to")) and not country.id in wave.get("never", []) and state.calendar.year >= wave.from and state.calendar.year <= wave.get("until", 9999):
			if FaithMechanic.usual_of(state, wave.culture, country.id) != country.faith:
				refuge.append(wave.culture)
	var found: Array[String] = []
	match from:
		"own":
			if most != "":
				found.append(most)
		"kin":
			found.assign(sent.filter(func(culture: String) -> bool: return culture != most))
		"stranger":
			found.assign(others.filter(func(culture: String) -> bool: return not culture in sent))
		"refuge":
			found = refuge
	found.assign(found.filter(func(culture: String) -> bool: return _admits(state, country, culture, from in ["own", "kin"])))
	return found


static func _admits(state: GameState, country: Country, culture: String, sent: bool) -> bool:
	## Whether the laws let them settle and worship. People the homeland sends may come unless the country is closed, as on ordinary ships.
	return ArrivalsMechanic.lets_in(state, country, culture, sent)


static func lets_in(state: GameState, country: Country, company: Dictionary) -> bool:
	return _admits(state, country, company.culture, state.docks_rules.companies[company.kind].from in ["own", "kin"])


static func _arrive_at_docks(state: GameState, country: Country, kind: String) -> bool:
	var entry: Dictionary = state.docks_rules.companies[kind]
	var peoples := _peoples(state, country, entry.from)
	if peoples.is_empty() or ArrivalsMechanic.landing_place(state, country) == null:
		return false
	var now := PoliticsMechanic.months(state)
	var company := {"kind": kind, "culture": peoples[state.rng.randi_range(0, peoples.size() - 1)], "people": entry.people * growth(state),
		"leaves": now + _between(state, state.docks_rules.rules.stays), "crop": ""}
	if entry.get("crop", false):
		company.crop = _best_crop(state, country, company.people)
	country.docks.waiting.append(company)
	if entry.get("strange", false):
		country.docks.seen[kind] = now
		state.log_event(country.id, "%s: %s" % [name_of(state, company), text_of(state, country, company)], "docks", "", company.culture)
	return true


static func _best_crop(state: GameState, country: Country, people: float) -> String:
	## What the homeland buys and your market has most of, by worth.
	var market := state.home_market(country)
	var best := ""
	var most := 0.0
	for good: String in state.homeland.buys:
		var worth: float = market.stock[good] * state.goods[good].base_price
		if worth > most and state.goods[good].type != "Mineral" and _crop_amount(state, good, people) <= market.stock[good] * (1.0 - state.docks_rules.rules.crop_left):
			most = worth
			best = good
	return best


static func _crop_amount(state: GameState, good: String, people: float) -> float:
	return people * state.docks_rules.rules.crop_worth / state.goods[good].base_price


static func _between(state: GameState, limits: Array) -> int:
	return state.rng.randi_range(int(limits[0]), int(limits[1]))


# --- What they cost ---

static func people_of(state: GameState, country: Country, company: Dictionary) -> int:
	## How many would sail, to the nearest ten.
	return roundi(company.people * _year(state, country).get("people", {}).get(company.kind, 1.0) / 10.0) * 10


static func lost(state: GameState, country: Country, company: Dictionary) -> float:
	return minf(0.5, state.docks_rules.companies[company.kind].lost * _year(state, country).get("lost", 1.0))


static func price_each(state: GameState, country: Country, company: Dictionary) -> float:
	## Coins for one person. Below 0 when the homeland pays.
	var entry: Dictionary = state.docks_rules.companies[company.kind]
	if entry.get("crop", false) or entry.has("fare"):
		return 0.0
	var price: float = entry.price * _year(state, country).get("price", {}).get(company.kind, 1.0)
	return price if price <= 0.0 else price * dearer(state, country) * good_name(state, country)


static func price(state: GameState, country: Country, company: Dictionary) -> float:
	var entry: Dictionary = state.docks_rules.companies[company.kind]
	if entry.has("fare"):
		return entry.fare * company.people / entry.people
	return price_each(state, country, company) * people_of(state, country, company)


static func crop_price(state: GameState, country: Country, company: Dictionary) -> float:
	## How much of the crop the market gives up, or 0.
	return 0.0 if company.crop == "" else _crop_amount(state, company.crop, people_of(state, country, company))


static func dearer(state: GameState, country: Country, one_more := false) -> float:
	## What earlier calls do to the price.
	var rules: Dictionary = state.docks_rules.rules
	var now := PoliticsMechanic.months(state)
	var calls := 1.0 if one_more else 0.0
	for month: int in country.docks.get("calls", []):
		calls += 1.0 - (now - month) / float(rules.call_fades_months)
	return 1.0 + rules.dearer_per_call * calls


static func good_name(state: GameState, country: Country) -> float:
	## People ask less to go where working people live well.
	var rules: Dictionary = state.docks_rules.rules
	return clampf(pow(ArrivalsMechanic.appeal(state, country), -rules.good_name), rules.good_name_range[0], rules.good_name_range[1])


static func _year(state: GameState, country: Country) -> Dictionary:
	return state.docks_rules.years.get(country.docks.get("year", ""), {})


# --- Calling them ---

static func has_woods(state: GameState, province: Province) -> bool:
	return province.land.trees >= 0.3 and LandMechanic.timber_left(province) > 0.0


static func problem(state: GameState, country: Country, at: int, province: Province) -> String:
	if not country.homeland:
		return "No homeland sends you settlers."
	if country.docks.is_empty() or at < 0 or at >= country.docks.waiting.size():
		return "That company has sailed elsewhere."
	var company: Dictionary = country.docks.waiting[at]
	if not country.docks.fleet.is_empty():
		return "A fleet is at sea. You can call the next company when it has landed."
	if ArrivalsMechanic.landing_place(state, country) == null:
		return "You have no coast where they could land."
	if province == null or province.owner != country.id:
		return "They can only settle in one of your provinces."
	if state.revolts.has(province.id) or province.occupier != "":
		return "%s is in the hands of others." % province.name
	if state.docks_rules.companies[company.kind].get("needs", "") == "woods" and not has_woods(state, province):
		return "They need a province with woods."
	var coins := price(state, country, company)
	if coins > 0.0 and country.treasury < coins:
		return "You need %d coins." % ceili(coins)
	if company.crop != "" and state.home_market(country).stock[company.crop] < crop_price(state, country, company):
		return "The market of your capital has too little %s." % state.goods[company.crop].name.to_lower()
	return ""


static func call_company(state: GameState, country: Country, at: int, province: Province) -> void:
	var docks := country.docks
	var company: Dictionary = docks.waiting[at]
	var entry: Dictionary = state.docks_rules.companies[company.kind]
	var fleet := company.duplicate()
	fleet.people = float(people_of(state, country, company))
	fleet.lost = lost(state, country, company)
	fleet.province = province.id
	fleet.lands = PoliticsMechanic.months(state) + (1 if entry.get("here", false) else int(state.docks_rules.rules.months_at_sea))
	var coins := price(state, country, company)
	if coins != 0.0:
		country.note_money("Settlers' passage", -coins)
	if company.crop != "":
		state.home_market(country).take(company.crop, crop_price(state, country, company), country.id)
	docks.waiting.remove_at(at)
	docks.fleet = fleet
	docks.calls.append(PoliticsMechanic.months(state))
	for estate: String in entry.get("estates", {}):
		if country.estates.has(estate):
			EstateMechanic.remember(state, country.estates[estate], "You brought over settlers: %s" % name_of(state, company).to_lower(), entry.estates[estate])


static func _land(state: GameState, country: Country) -> void:
	var fleet: Dictionary = country.docks.fleet
	var harbour := ArrivalsMechanic.landing_place(state, country)
	if harbour == null or not lets_in(state, country, fleet):
		country.docks.fleet = {}
		var back := maxf(0.0, price(state, country, fleet))   ## At today's price.
		country.note_money("Settlers' passage", back)
		state.log_event(country.id, "The fleet found no harbour open to it and turned back. You get %d coins back." % roundi(back), "docks")
		return
	country.docks.fleet = {}
	var entry: Dictionary = state.docks_rules.companies[fleet.kind]
	var place: Province = state.provinces[fleet.province]
	if place.owner != country.id or state.revolts.has(place.id) or place.occupier != "":
		place = harbour
	var died: float = fleet.people * fleet.lost
	var landed: float = fleet.people - died
	var total := 0.0
	for pop_class: String in entry.classes:
		total += entry.classes[pop_class]
	for pop_class: String in entry.classes:
		_settle(state, country, place, fleet, entry, pop_class, landed * entry.classes[pop_class] / total)
	if entry.has("brides"):
		var now := PoliticsMechanic.months(state)
		place.weddings.append({"brides": landed * entry.brides, "until": now + int(state.docks_rules.rules.wedding_months)})
	MigrationMechanic.note_movement(state, country.id, "by_ship", fleet.culture, landed)
	RecordsMechanic.count_landing(state, place, landed)
	var before := place.population() - landed
	var text := "Settled in %s: %s, %d people. Population %s%d → %d." % [place.name, name_of(state, fleet).to_lower(), roundi(landed),
		"%+d%%. " % roundi(landed / before * 100.0) if before >= 1.0 else "", roundi(before), roundi(before + landed)]
	if died >= 1.0:
		text += " %d of %d died at sea." % [roundi(died), roundi(fleet.people)]
	state.log_event(country.id, text, "docks", place.id, fleet.culture)
	var sick: float = entry.get("sickness", state.docks_rules.rules.sickness) * (1.0 - TradeWorksMechanic.rules(state, harbour, "quarantine").stops)
	if state.rng.randf() < sick and harbour.sick_months == 0 and harbour.immune_months == 0:
		HealthMechanic.fall_sick(state, harbour)


static func _settle(state: GameState, country: Country, place: Province, fleet: Dictionary, entry: Dictionary, pop_class: String, people: float) -> void:
	if people < 1.0:
		return
	var pop := state.add_pop(fleet.culture, Genes.vary(state, state.cultures[fleet.culture].genes), pop_class, place.id, people)
	var needs := MarketMechanic.needs_at(state, place, pop_class)
	pop.usual_income = needs
	pop.savings = needs * state.docks_rules.rules.months_of_money
	pop.militancy = minf(UnrestMechanic.MOST, pop.militancy + entry.get("militancy", 0.0))
	pop.expected = entry.get("expects", pop.expected)
	InstitutionMechanic.bring(state, people, place, InstitutionMechanic.from_ships(state))


# --- Weddings ---

static func count_weddings(state: GameState, first := 0, last := 1 << 30) -> void:
	## Shares the children of the brides among everyone free in the province.
	var now := PoliticsMechanic.months(state)
	var all_provinces := state.province_list()
	for i in range(first, mini(last, all_provinces.size())):
		var province: Province = all_provinces[i]
		province.wedding_births = 0.0
		if province.weddings.is_empty():
			continue
		province.weddings = province.weddings.filter(func(group: Dictionary) -> bool: return now < group.until)
		var free := 0.0
		for pop in province.pops:
			free += pop.size if not SlaveryMechanic.is_owned(state, pop) else 0.0
		for group: Dictionary in province.weddings:
			province.wedding_births += group.brides * state.docks_rules.rules.wedding_births / maxf(free, 1.0)


# --- Words ---

static func name_of(state: GameState, company: Dictionary) -> String:
	return state.docks_rules.companies[company.kind].name.format({"crop": _crop_name(state, company)})


static func text_of(state: GameState, country: Country, company: Dictionary) -> String:
	var harbour := ArrivalsMechanic.landing_place(state, country)
	return state.docks_rules.companies[company.kind].text.format({"people": state.cultures[company.culture].name, "crop": _crop_name(state, company),
		"faith": FaithMechanic.phrase(state, FaithMechanic.usual_of(state, company.culture, country.id)), "place": harbour.name if harbour != null else "sea"})


static func lines(state: GameState, country: Country, company: Dictionary, province: Province) -> PackedStringArray:
	## What calling a company would do, for the interface.
	var entry: Dictionary = state.docks_rules.companies[company.kind]
	var rules: Dictionary = state.docks_rules.rules
	var people := people_of(state, country, company)
	var landed := roundi(people * (1.0 - lost(state, country, company)))
	var text := PackedStringArray()
	var coins := price(state, country, company)
	if company.crop != "":
		text.append("Price: %d %s from the market of your capital." % [roundi(crop_price(state, country, company)), _crop_name(state, company)])
	elif coins < 0.0:
		text.append("The homeland pays you %d coins, %.1f for each person." % [roundi(-coins), -coins / people])
	elif coins > 0.0:
		text.append("Price: %d coins, %.1f for each person." % [ceili(coins), coins / people])
	else:
		text.append("No price.")
	if entry.get("here", false):
		text.append("They land next month.")
	else:
		text.append("They land in %d months. Deaths at sea %d%%. %d → %d." % [int(rules.months_at_sea), roundi((1.0 - float(landed) / people) * 100.0), people, landed])
	if province != null:
		var here := province.population()
		text.append("Population of %s %s%d → %d." % [province.name, "%+d%%. " % roundi(landed / here * 100.0) if here >= 1.0 else "", roundi(here), roundi(here) + landed])
	if entry.has("brides"):
		var brides: float = landed * entry.brides
		text.append("Births there: about %d more a year for %d years." % [roundi(brides * rules.wedding_births), int(rules.wedding_months) / 12])
	if entry.get("militancy", 0.0) > 0.0:
		text.append("Militancy on landing +%d. It settles with time." % roundi(entry.militancy))
	if entry.has("sickness"):
		text.append("Chance of an outbreak in the harbour: %d%%. A quarantine station lowers it." % roundi(entry.sickness * 100.0))
	for estate: String in entry.get("estates", {}):
		text.append("Satisfaction of the %s %+d." % [EstateMechanic.name_of(state, estate), roundi(entry.estates[estate] * 0.5)])
	return text


static func _crop_name(state: GameState, company: Dictionary) -> String:
	return state.goods[company.crop].name.to_lower() if company.crop != "" else ""


# --- Computer rulers ---

static func rule(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Once a year: calls a company it can pay for, to the province with the most room.
	var rules: Dictionary = state.docks_rules.rulers
	if not country.homeland or country.docks.is_empty() or not country.docks.fleet.is_empty() or state.rng.randf() >= rules.chance:
		return
	var spare: float = country.treasury - RulerMechanic.monthly_costs(country) * ruler.saves - country.center_fund
	var choices: Array[int] = []
	for i in country.docks.waiting.size():
		var kind: String = country.docks.waiting[i].kind
		if price(state, country, country.docks.waiting[i]) <= spare and not (ruler.strangers == "guard" and state.docks_rules.companies[kind].from in ["refuge", "stranger"]):
			choices.append(i)
	if choices.is_empty():
		return
	var pick := choices[state.rng.randi_range(0, choices.size() - 1)]
	var best: Province = null
	var most: float = rules.least_room
	for province in country.provinces:
		var room := SettlingMechanic.free_land(state, province)
		if room > most and problem(state, country, pick, province) == "":
			most = room
			best = province
	if best != null:
		Commands.call_company(state, country.id, pick, best.id)
