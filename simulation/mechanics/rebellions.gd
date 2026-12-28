class_name RebellionMechanic
extends RefCounted
## What rebels win by the land they hold. Winning a province does not change the state: the rebels hold that province.
## Held provinces that touch and share a cause act as one, and how much they hold is their scale: local, regional or
## overthrow. If they keep a scale for long enough, they get what it is worth. See "scale" in revolts.json.
##
## Together they are a party, a Dictionary made afresh whenever it is needed: {revolts, provinces, lead, scale}. lead is
## the revolt with the most people behind it, and its demand speaks for all. The clock is kept in Revolt.since.
## It runs out sooner when they hold much of a nation that war has worn down: see haste.
## Revolts of enslaved people stay outside: see RevoltMechanic._win.

const SCALES := ["local", "regional", "overthrow"]


static func run(state: GameState) -> void:
	for country: Country in state.countries.values():
		country.fallen *= 1.0 - state.revolt_rules.sooner.fallen_fades
		for party in parties(state, country):
			_weigh(state, country, party)


# --- What they hold ---

static func is_held(state: GameState, province: String) -> bool:
	return state.revolts.has(province) and state.revolts[province].held


static func hold(state: GameState, province: Province) -> void:
	## They have beaten everyone who stood against them there.
	var revolt: Revolt = state.revolts[province.id]
	var country: Country = state.countries[province.owner]
	revolt.held = true
	revolt.group = revolt.id
	revolt.began_in = province.id
	revolt.since = {"local": PoliticsMechanic.months(state)}
	revolt.scale = "local"
	province.control = 0.0
	country.note_money("Lost to rebels", -minf(maxf(country.treasury, 0.0), RevoltMechanic.people_behind(state, province) * state.rules.revolts.coins_per_rebel))
	var party := party_of(state, province)
	var before := _join(state, party)
	var burned := EstateBuildingMechanic.burn(state, province, RevoltMechanic.rebels_in(state, province))
	RevoltMechanic._tell(state, province, "Rebels hold %s. The state gets no taxes and no soldiers from it.%s%s" % [province.name, burned,
		" If they hold on for %d months, %s." % [months_left(state, party), prize_text(state, country, party, "local")] if party.scale == "local" else ""], "rising")
	_announce(state, country, party, before)


static func parties(state: GameState, country: Country) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen := {}
	for province in country.provinces:
		if is_held(state, province.id) and not seen.has(province.id):
			var party := party_of(state, province)
			for place: Province in party.provinces:
				seen[place.id] = true
			result.append(party)
	return result


static func party_of(state: GameState, province: Province) -> Dictionary:
	## Everything held for the same cause that connects to this province. Rebels who still fight stand alone.
	var first: Revolt = state.revolts[province.id]
	var provinces: Array[Province] = [province]
	if first.held:
		var at := 0
		while at < provinces.size():
			for id in provinces[at].neighbours:
				if is_held(state, id) and not state.provinces[id] in provinces and state.revolts[id].country == first.country and cause_of(state.revolts[id]) == cause_of(first):
					provinces.append(state.provinces[id])
			at += 1
	var party := {"revolts": provinces.map(func(place: Province) -> Revolt: return state.revolts[place.id]), "provinces": provinces, "lead": first}
	var most := -1.0
	for place in provinces:
		var behind := RevoltMechanic.people_behind(state, place)
		if behind > most:
			most = behind
			party.lead = state.revolts[place.id]
	party.scale = _scale(state, state.countries[first.country], party) if first.held else "local"
	return party


static func cause_of(revolt: Revolt) -> String:
	## Revolts with the same cause join up.
	if revolt.demand.asks == "primary":
		return "state " + revolt.demand.culture
	if revolt.demand.asks == "leave" and revolt.kind != "national":
		return "leave"
	return " ".join([revolt.kind, revolt.culture, revolt.faith] + revolt.classes)


static func aim_of(revolt: Revolt) -> String:
	match revolt.demand.asks:
		"primary":
			return "state"
		"leave":
			return "leave"
		"bread", "taxes", "tariff", "granary", "subsidy", "divide":
			return "relief"
	return "law"


static func share_held(country: Country, party: Dictionary) -> float:
	## Share of the nation's people who live in the provinces they hold.
	var held := 0.0
	var all := 0.0
	for province in country.provinces:
		all += province.population()
		held += province.population() if province in party.provinces else 0.0
	return held / maxf(all, 1.0)


static func _scale(state: GameState, country: Country, party: Dictionary) -> String:
	## Only rebels who want the state itself can overthrow it. The others get no more than a region is worth.
	## A people that wants to leave needs most of the area that backs it, however small that is in a large state.
	var rules: Dictionary = state.revolt_rules.scale
	var count: int = party.provinces.size()
	var share := share_held(country, party)
	var all := count >= country.provinces.size()
	if aim_of(party.lead) == "state" and (all or count >= rules.overthrow_provinces and share > rules.overthrow_share and state.provinces[country.capital] in party.provinces):
		return "overthrow"
	if all:
		return "regional"
	if aim_of(party.lead) == "leave":
		return "regional" if count >= rules.leaving_provinces and SympathyMechanic.share_of_area(state, country, party) >= rules.leaving_share else "local"
	return "regional" if count >= rules.regional_provinces and share >= rules.regional_share else "local"


# --- The clock ---

static func months_in_calm(state: GameState, party: Dictionary, scale: String) -> int:
	## What a state at peace gets. A people that wants to leave does not settle for less, but one province alone needs years.
	return int(state.revolt_rules.scale[_months_key(party, scale)])


static func months_needed(state: GameState, party: Dictionary, scale: String) -> int:
	return roundi(lerpf(months_in_calm(state, party, scale), state.revolt_rules.sooner[_months_key(party, scale)], haste(state, party)))


static func _months_key(party: Dictionary, scale: String) -> String:
	return "leaves_alone_months" if scale == "local" and aim_of(party.lead) == "leave" else "months"


static func haste(state: GameState, party: Dictionary) -> float:
	## 0 to 1: how much sooner the state gives way, for the land they hold, its ruin by war and its fallen soldiers.
	var rules: Dictionary = state.revolt_rules.sooner
	var country: Country = state.countries[party.lead.country]
	var share := share_held(country, party)
	var weight := clampf(inverse_lerp(rules.small, rules.large, share), 0.0, 1.0)
	if weight <= 0.0:
		return 0.0
	return weight * minf(1.0, rules.held_weight * minf(1.0, share / rules.held)
		+ rules.ruined_weight * minf(1.0, ruined(country, party) / rules.ruined)
		+ rules.fallen_weight * minf(1.0, fallen_share(state, country) / rules.fallen))


static func ruined(country: Country, party: Dictionary) -> float:
	## Share of the nation that is occupied or looted, or of the held provinces if that is more.
	var all := 0.0
	var harmed := 0.0
	var held := 0.0
	var held_harmed := 0.0
	for province in country.provinces:
		var people := province.population()
		var harm := 1.0 if province.occupier != "" else province.looted
		all += people
		harmed += people * harm
		if province in party.provinces:
			held += people
			held_harmed += people * harm
	return maxf(harmed / maxf(all, 1.0), held_harmed / maxf(held, 1.0))


static func fallen_share(state: GameState, country: Country) -> float:
	var men := 0.0
	for unit in state.units_of(country.id):
		if ArmyMechanic.kind(state, unit).category == "soldiers":
			men += unit.pop.size
	return country.fallen / maxf(maxf(country.fallen + men, state.population_of(country.id) * state.revolt_rules.sooner.least_army), 1.0)


static func months_left(state: GameState, party: Dictionary) -> int:
	## A time that was shortened never runs out without some months of notice.
	var now := PoliticsMechanic.months(state)
	var kept: int = now - int(party.lead.since.get(party.scale, now))
	var in_calm := maxi(0, months_in_calm(state, party, party.scale) - kept)
	var notice: int = int(state.revolt_rules.sooner.notice_months) - now + int(party.lead.told.get("soon", now))
	return mini(in_calm, maxi(maxi(0, notice), months_needed(state, party, party.scale) - kept))


static func _weigh(state: GameState, country: Country, party: Dictionary) -> void:
	var before := _join(state, party)
	if months_left(state, party) <= 0:
		settle(state, country, party, party.scale, true)
	else:
		_announce(state, country, party, before)
		_give_notice(state, country, party)


static func _give_notice(state: GameState, country: Country, party: Dictionary) -> void:
	## Once, when a shortened time is about to run out.
	var left := months_left(state, party)
	if party.lead.told.has("soon") or left > int(state.revolt_rules.sooner.notice_months) or months_needed(state, party, party.scale) >= months_in_calm(state, party, party.scale):
		return
	for revolt: Revolt in party.revolts:
		revolt.told.soon = PoliticsMechanic.months(state)
	RevoltMechanic._tell(state, state.provinces[party.lead.province], "%s cannot hold out against the rebels in %s much longer. In %d months %s." % [
		country.name, names_of(party), left, prize_text(state, country, party, party.scale)], "rising_spreads")


static func haste_text(state: GameState, party: Dictionary) -> String:
	## Why they need less time, or "".
	var calm := months_in_calm(state, party, party.scale)
	var needed := months_needed(state, party, party.scale)
	if needed >= calm:
		return ""
	var country: Country = state.countries[party.lead.country]
	return "Time they must hold on: -%d%%. %d → %d months. They hold %d%% of the people, %d%% of the land's people suffer occupation or looting, and %d%% of the soldiers fell lately." % [
		roundi(100.0 * (calm - needed) / calm), calm, needed, roundi(share_held(country, party) * 100.0), roundi(ruined(country, party) * 100.0), roundi(fallen_share(state, country) * 100.0)]


static func _join(state: GameState, party: Dictionary) -> int:
	## Sets their common clocks and returns the number of the scale they had before. A higher scale starts a clock of
	## its own. Losing provinces brings them back to the clock of the scale below.
	var now := PoliticsMechanic.months(state)
	var before := 0
	var oldest: Revolt = party.lead
	var since := {}
	for revolt: Revolt in party.revolts:
		before = maxi(before, SCALES.find(revolt.scale))
		if revolt.group < oldest.group:
			oldest = revolt
		for i in SCALES.find(party.scale) + 1:
			since[SCALES[i]] = mini(since.get(SCALES[i], now), revolt.since.get(SCALES[i], now))
	for revolt: Revolt in party.revolts:
		revolt.since = since.duplicate()
		revolt.scale = party.scale
		revolt.group = oldest.group
		revolt.began_in = oldest.began_in
	return before


static func _announce(state: GameState, country: Country, party: Dictionary, before: int) -> void:
	if SCALES.find(party.scale) <= before:
		return
	RevoltMechanic._tell(state, state.provinces[party.lead.province], "Rebels now hold %s, with %d%% of the people of %s. They want %s. If they keep this for %d months, %s." % [
		names_of(party), roundi(share_held(country, party) * 100.0), country.name, RevoltMechanic.demand_text(state, party.lead.demand),
		months_left(state, party), prize_text(state, country, party, party.scale)], "rising_spreads")


static func names_of(party: Dictionary) -> String:
	var names: Array = party.provinces.map(func(place: Province) -> String: return place.name)
	if names.size() == 1:
		return names[0]
	return "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]


# --- What they get ---

static func prize_text(state: GameState, country: Country, party: Dictionary, scale: String, by_force := true) -> String:
	## A whole clause. by_force: they hold out for it, rather than being offered terms.
	var demand: Dictionary = party.lead.demand
	var many: bool = party.provinces.size() > 1
	if scale == "local":
		if by_force and aim_of(party.lead) == "leave":
			var home := NationMechanic.home_of(state, country.id, party)
			var nation := NationMechanic.plan(state, country, party) if home == "" else {}
			if not nation.is_empty():
				var more: int = nation.land.size() - party.provinces.size()
				return "%s %s the state%s to found %s" % [names_of(party), "leave" if many else "leaves",
					", with %s nearby that %s them," % ["1 more province" if more == 1 else "%d more provinces" % more, "backs" if more == 1 else "back"] if more > 0 else "", nation.name]
			return "%s %s the state%s" % [names_of(party), "leave" if many else "leaves", " and %s %s" % ["join" if many else "joins", state.countries[home].name] if home != "" else ""]
		return "%s %s local liberties%s" % [names_of(party), "win" if many else "wins", ", and the large estates there are divided among farmers" if demand.asks == "divide" else ""]
	match aim_of(party.lead):
		"relief":
			var relief := _relief(state, country, party)
			return "they win %s%s" % [RevoltMechanic.demand_text(state, relief) if not relief.is_empty() else "local liberties", ", and the large estates there are divided among farmers" if demand.asks == "divide" else ""]
		"leave":
			return prize_text(state, country, {"lead": party.lead, "provinces": party.provinces}, "local")
		"state":
			if scale == "regional":
				var next := EffectMechanic.next_standing(state, country, demand.culture, 1)
				if next == StandingMechanic.of(state, country.id, demand.culture):
					return "they win local liberties"
				return "the standing of the %s rises to %s" % [state.cultures[demand.culture].name, state.standing.standings[next].name]
			return "%s becomes the state of the %s" % [country.name, state.cultures[demand.culture].name]
	return "they win %s" % RevoltMechanic.demand_text(state, demand)


static func _relief(state: GameState, country: Country, party: Dictionary) -> Dictionary:
	## What a region in want wins for the whole nation: what it asked for, or else a lower tax for most of them.
	if not party.lead.demand.asks in ["bread", "divide"]:
		return party.lead.demand
	var by_class := {}
	for revolt: Revolt in party.revolts:
		for pop in RevoltMechanic._everyone(state, state.provinces[revolt.province], revolt):
			by_class[pop.pop_class] = by_class.get(pop.pop_class, 0.0) + pop.size
	var most := FaithMechanic.largest(by_class)
	return PoliticsMechanic.tax_cut(state, country, most) if country.estates.has(most) else {}


static func settle(state: GameState, country: Country, party: Dictionary, scale: String, by_force: bool) -> void:
	## Gives them what this scale is worth and ends their revolt everywhere.
	var lead: Revolt = party.lead
	var place: Province = state.provinces[lead.province]
	var relief := _relief(state, country, party) if aim_of(lead) == "relief" else {}
	var prize := prize_text(state, country, party, scale, by_force)
	var leaves := aim_of(lead) == "leave" and (scale != "local" or by_force)
	var home := NationMechanic.home_of(state, country.id, party) if leaves else ""
	var nation := NationMechanic.plan(state, country, party) if leaves and home == "" else {}
	if by_force and nation.is_empty():   ## A new nation makes news of its own.
		RevoltMechanic._tell(state, place, "The rebels have held out in %s. The state gives way: %s." % [names_of(party), prize], "rising_over" if scale == "local" else "rising_won")
	for revolt: Revolt in party.revolts:
		var province: Province = state.provinces[revolt.province]
		RevoltMechanic._send_home(state, province, revolt)
		var rebels := RevoltMechanic.rebels_in(state, province)
		RevoltMechanic._end(state, province)
		for pop in rebels:
			UnrestMechanic.stir(pop, -state.rules.revolts.terms_calm)
	if lead.demand.asks == "divide":
		for province: Province in party.provinces:
			RevoltMechanic._concede(state, province, lead, by_force)
	if not nation.is_empty():
		NationMechanic.break_away(state, country, nation)
		return
	if leaves:
		lead.demand.to = home
		for province: Province in party.provinces:
			RevoltMechanic._concede(state, province, lead, by_force)
		return
	var won := scale != "local"
	if won:
		match aim_of(lead):
			"relief":
				won = not relief.is_empty()
				if won:
					PoliticsMechanic.grant(state, country, relief, true)
			"law":
				RevoltMechanic._concede(state, place, lead, by_force)
			"state":
				if scale == "overthrow":
					RevoltMechanic._concede(state, place, lead, by_force)
				else:
					var next := EffectMechanic.next_standing(state, country, lead.demand.culture, 1)
					won = next != StandingMechanic.of(state, country.id, lead.demand.culture)
					if won:
						StandingMechanic.set_exception(state, country, lead.demand.culture, next)
	if not won:
		for revolt: Revolt in party.revolts:
			give_liberties(state.provinces[revolt.province], revolt.kind, PoliticsMechanic.months(state))


# --- Local liberties ---

static func give_liberties(province: Province, kind: String, month: int) -> void:
	var kinds: Array = province.liberties.get("kinds", [])
	if not kind in kinds:
		kinds.append(kind)
	province.liberties = {"since": province.liberties.get("since", month), "kinds": kinds}


static func tax_share(state: GameState, province: Province) -> float:
	return 1.0 if province.liberties.is_empty() else float(state.revolt_rules.scale.liberties_tax)


static func most_control(state: GameState, province: Province) -> float:
	if is_held(state, province.id):
		return 0.0
	return 1.0 if province.liberties.is_empty() else float(state.revolt_rules.scale.liberties_control)


static func calm(state: GameState, context: Dictionary, province: Province, points: Dictionary) -> void:
	## Takes out what they rose for. Hunger itself still angers.
	var kinds: Dictionary = context.get("cause_kinds", {})
	for cause: String in points.keys():
		if points[cause] > 0.0 and kinds.get(cause, UnrestMechanic.KINDS.get(cause, "")) in province.liberties.kinds and not cause in state.revolt_rules.scale.still_angers:
			points.erase(cause)


static func end_liberties(state: GameState, country: Country, province: Province) -> void:
	for kind: String in province.liberties.kinds:
		RevoltMechanic.spark(state, country, kind, province.largest_culture())
	province.liberties = {}
