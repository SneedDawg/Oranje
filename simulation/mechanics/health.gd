class_name HealthMechanic
extends RefCounted
## Disease, and what towns do about it. Large towns without town works are foul, which slows their growth. Outbreaks
## begin more often in towns, pass on faster between them, and cross the sea between ports that trade. Hospitals save
## some of the sick around them.
## Rates are under disease in rules.json. Town works, quarantine stations and hospitals are under works in markets.json.


static func run(state: GameState) -> void:
	## Before anyone is born or dies this month.
	for province: Province in state.provinces.values():
		province.foul = foul(state, province)
	_spread(state)


# --- Towns ---

static func townspeople(province: Province) -> float:
	## Everyone but farmers, tribesmen and enslaved people.
	var total := 0.0
	for pop in province.pops:
		if pop.pop_class not in ["farmers", "tribesmen"] and pop.owner == 0:
			total += pop.size
	return total


static func is_town(state: GameState, province: Province) -> bool:
	return province.owner != "" and townspeople(province) >= state.rules.disease.town_from


static func dirt_left(state: GameState, province: Province, level := -1) -> float:
	## The share of foulness and risk that town works leave. level: as if they stood at that level.
	var levels: Array = state.market_rules.works.town
	return 1.0 - levels[TradeWorksMechanic.level(province, "town") if level < 0 else level].cleans


static func foul(state: GameState, province: Province, level := -1) -> float:
	## Added to the share of its people who die in a year.
	if province.owner == "":
		return 0.0
	var rules: Dictionary = state.rules.disease
	var over := maxf(0.0, townspeople(province) - rules.town_from) / 1000.0
	return minf(rules.foul_most, over * rules.foul_per_1000) * dirt_left(state, province, level)


static func draws(state: GameState, province: Province) -> float:
	## How many newcomers a healthy town draws, next to the usual number.
	return 1.0 + TradeWorksMechanic.rules(state, province, "town").draws


static func _size(state: GameState, province: Province, level := -1) -> float:
	## Thousands of townspeople, as far as they make outbreaks likelier.
	if not is_town(state, province):
		return 0.0
	return minf(state.rules.disease.town_most, townspeople(province) / 1000.0) * dirt_left(state, province, level)


# --- Outbreaks ---

static func chance_yearly(state: GameState, province: Province, level := -1) -> float:
	## The chance that an outbreak begins here by itself.
	var rules: Dictionary = state.rules.disease
	return rules.chance_yearly + rules.chance_per_1000 * _size(state, province, level) + rules.extra_chance_when_crowded * PopulationMechanic.jobless_share(state, province) \
		+ HeatingMechanic.outbreak_chance(state, province)


static func passes_on(state: GameState, from: Province, to: Province) -> float:
	## The chance in a month that a sick province gives it to its neighbour.
	var rules: Dictionary = state.rules.disease
	return (rules.spread_chance_monthly + rules.spread_per_1000 * maxf(_size(state, from), _size(state, to))) * _held_in(state, from)


static func by_sea(state: GameState, from: Province, to: Province) -> float:
	## The same between two ports. Less the further apart they are, and where a quarantine station receives the ships.
	if not TradeMechanic.may_trade(state, state.countries[from.owner], state.countries[to.owner]):
		return 0.0
	var rules: Dictionary = state.rules.disease
	return rules.sea_chance_monthly * pow(0.5, Routes.at_sea(state, from.id, to.id) / rules.sea_halves) * _held_in(state, from) \
		* (1.0 - TradeWorksMechanic.rules(state, to, "quarantine").stops)


static func _held_in(state: GameState, from: Province) -> float:
	return state.rules.disease.closed.spreads if from.closed else 1.0


static func is_port(state: GameState, province: Province) -> bool:
	return province.owner != "" and Routes.is_coast(state, province.id) and Routes.is_harbour(state, province.id)


static func _spread(state: GameState) -> void:
	var rules: Dictionary = state.rules.disease
	var sick_ports: Array[Province] = []
	for province: Province in state.provinces.values():
		if province.sick_months > 0 and is_port(state, province):
			sick_ports.append(province)
	var newly_sick: Array[Province] = []
	for province: Province in state.provinces.values():
		if province.sick_months > 0 or province.immune_months > 0:
			continue
		var chance := chance_yearly(state, province) / 12.0
		for neighbour in province.neighbours:
			if state.provinces[neighbour].sick_months > 0:
				chance += passes_on(state, state.provinces[neighbour], province)
		if not sick_ports.is_empty() and is_port(state, province):
			for port in sick_ports:
				chance += by_sea(state, port, province)
		if state.rng.randf() < chance:
			newly_sick.append(province)
	for province: Province in state.provinces.values():
		province.immune_months = max(0, province.immune_months - 1)
		if province.sick_months > 0:
			province.sick_months -= 1
			if province.sick_months == 0:
				province.outbreak_severity = 0.0
				province.immune_months = int(rules.immunity_months)
				state.log_event(province.owner, "The sickness in %s has passed.%s" % [province.name, " The town is open again." if province.closed else ""])
				province.closed = false
				_withdraw(state, province)
	for province in newly_sick:
		fall_sick(state, province)


static func fall_sick(state: GameState, province: Province) -> void:
	## An outbreak begins here.
	var rules: Dictionary = state.rules.disease
	province.sick_months = int(rules.months)
	province.outbreak_severity = state.rng.randf_range(rules.kills_min, rules.kills_max) / rules.months
	province.outbreak_severity *= deaths_left(state, province)
	state.log_event(province.owner, "Disease has broken out in %s." % province.name, "trouble", province.id)
	if is_town(state, province):
		EventMechanic.fire(state, state.countries[province.owner], "town_sick", province.largest_culture(), province.id)


static func _withdraw(state: GameState, province: Province) -> void:
	## Nobody is asked about a sickness that has passed.
	if province.owner == "":
		return
	var country: Country = state.countries[province.owner]
	if country.event.get("id", "") == "town_sick" and country.event.province == province.id:
		country.event = {}
	country.urgent = country.urgent.filter(func(waiting: Dictionary) -> bool: return waiting.id != "town_sick" or waiting.province != province.id)


# --- Hospitals ---

static func hospitals(country: Country) -> int:
	return country.provinces.filter(func(province: Province) -> bool: return TradeWorksMechanic.level(province, "hospital") > 0).size()


static func nurses(state: GameState, country: Country) -> float:
	## Learned people the state pays who work in its hospitals. Hospitals come first, then schools and research.
	return minf(ClerisyMechanic.posts(country).state, hospitals(country) * state.market_rules.works.hospital[1].staff)


static func scholars(state: GameState, country: Country) -> float:
	## Those who are left to teach and inquire.
	return ClerisyMechanic.posts(country).state - nurses(state, country) - StateWorksMechanic.staff(state, country)


static func staffed(state: GameState, country: Country) -> float:
	## Share of the places in its hospitals that are filled. All of them share alike.
	return clampf(nurses(state, country) / maxf(hospitals(country) * state.market_rules.works.hospital[1].staff, 1.0), 0.0, 1.0)


static func heals(state: GameState, country: Country) -> float:
	## How many fewer die in an outbreak near a hospital with all its staff.
	var rules: Dictionary = state.market_rules.works.hospital[1]
	return rules.heals_then if ResearchMechanic.opened(state, country, rules.opened_by) else rules.heals


static func hospital_near(state: GameState, province: Province) -> Dictionary:
	## {province, days} of the nearest hospital of its nation that reaches it, or empty.
	if province.owner == "" or hospitals(state.countries[province.owner]) == 0:
		return {}
	var days := BarterMechanic.around(state, province, state.market_rules.works.hospital[1].reach_days)
	var result := {}
	for id: String in days:
		var place: Province = state.provinces[id]
		if place.owner == province.owner and TradeWorksMechanic.level(place, "hospital") > 0 and (result.is_empty() or days[id] < result.days):
			result = {"province": id, "days": days[id]}
	return result


static func served_from(state: GameState, province: Province) -> Array[Province]:
	## Its nation's provinces that a hospital here would reach and no other does.
	var result: Array[Province] = []
	for id: String in BarterMechanic.around(state, province, state.market_rules.works.hospital[1].reach_days):
		var place: Province = state.provinces[id]
		if place.owner == province.owner and hospital_near(state, place).is_empty():
			result.append(place)
	return result


static func deaths_left(state: GameState, province: Province) -> float:
	## The share of an outbreak's usual deaths that are left, with what the nation knows and its hospitals.
	if province.owner == "":
		return 1.0
	var country: Country = state.countries[province.owner]
	var left: float = country.effect("outbreaks") * ClientTypeMechanic.nursing(state, country)
	if not hospital_near(state, province).is_empty():
		left *= 1.0 - heals(state, country) * staffed(state, country)
	return left


# --- Closing a sick town ---

static func close(province: Province) -> void:
	if province.sick_months > 0:   ## It may have passed while the choice waited.
		province.closed = true


static func closed_towns(state: GameState) -> Dictionary:
	## Province -> true.
	var result := {}
	for province: Province in state.provinces.values():
		if province.closed:
			result[province.id] = true
	return result


static func militancy(state: GameState, province: Province) -> Dictionary:
	return {"The town is closed": state.rules.disease.closed.militancy} if province.closed else {}


static func answer_lines(state: GameState, province: Province, shut: bool) -> PackedStringArray:
	var result := PackedStringArray()
	if not shut:
		result.append("Nothing changes. Merchants keep trading.")
		return result
	var rules: Dictionary = state.rules.disease.closed
	result.append("Spread of the sickness from %s %d%%." % [province.name, roundi((rules.spreads - 1.0) * 100.0)])
	result.append("Until the sickness passes, about %d months, its merchants carry nothing%s." % [maxi(province.sick_months, 1),
		" and no cargo passes through its market or harbour" if state.markets.has(province.id) or is_port(state, province) else ""])
	var now := EffectMechanic.average_militancy(province.pops)
	result.append("Militancy in %s %+.1f while it is closed. %.1f → %.1f." % [province.name, rules.militancy, now, clampf(now + rules.militancy, 0.0, UnrestMechanic.MOST)])
	return result
