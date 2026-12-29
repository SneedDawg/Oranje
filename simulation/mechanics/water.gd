class_name WaterMechanic
extends RefCounted
## Rivers have one number each: their capacity. Great projects use it up: watered banks, long canals to dry land that
## the river does not touch, boats and great mills. Everything here counts whole rivers and never follows the water from
## one province to the next. Settings are in data/water.json and rivers in data/rivers.json.
## A project is {kind, river, area, provinces, water, price, payer, by, begun, done, neglect, works, drained}.
## The one being built is in Country.water_work, with {coins, months} still to go. Those that stand are in GameState.water.

const OWN_LAND := ["banks", "canal"]   ## Kinds that change the fields.


static func begin(state: GameState) -> void:
	## Works out which rivers each province lies on.
	state.river_at = {}
	for river: String in state.rivers:
		for id: String in state.rivers[river].provinces:
			if state.provinces.has(id):
				state.river_at.get_or_add(id, []).append(river)


# --- What a river can hold ---

static func capacity(state: GameState, river: String) -> int:
	## Water for projects this year.
	var full := int(state.rivers[river].capacity)
	return maxi(1, floori(full * state.water_rules.dry.river_keeps + 0.01)) if state.low_rivers.has(river) else full


static func used(state: GameState, river: String) -> int:
	## Water that projects take, counting those still being built.
	var total := 0
	for project: Dictionary in state.water.get(river, []):
		total += int(project.water)
	for country: Country in state.countries.values():
		if country.water_work.get("river", "") == river:
			total += int(country.water_work.water)
	return total


static func holders(state: GameState, country: Country) -> Array[String]:
	## A nation can build on its own land and on that of its subject states.
	var result: Array[String] = [country.id]
	for pact in SubjectMechanic.subjects(state, country.id):
		result.append(pact.b)
	return result


static func rain(state: GameState, id: String) -> float:
	return state.provinces[id].land.rain


static func bank(state: GameState, id: String) -> float:
	## The largest share of a province that ditches from one of its rivers can reach.
	var most := 0.0
	for river: String in state.river_at.get(id, []):
		most = maxf(most, state.rivers[river].provinces[id])
	return most


static func rivers_near(state: GameState, id: String) -> Array[String]:
	## Rivers through a province, or, if it has none and is dry, those a long canal could come from.
	var result: Array[String] = []
	result.assign(state.river_at.get(id, []))
	if result.is_empty() and rain(state, id) < state.water_rules.fields.canal_below:
		for other: String in state.provinces[id].neighbours:
			for river: String in state.river_at.get(other, []):
				if not river in result:
					result.append(river)
	return result


static func standing(state: GameState, id: String, kind: String) -> bool:
	## Whether a project of this kind already serves a province.
	return _served(state, kind).has(id)


static func _served(state: GameState, kind: String) -> Dictionary:
	var result := {}
	for river: String in state.water:
		for project: Dictionary in state.water[river]:
			if project.kind == kind:
				for id: String in project.provinces:
					result[id] = true
	return result


# --- Planning ---

static func plan(state: GameState, country: Country, kind: String, river: String, area: String) -> Dictionary:
	## A project, or empty where there is nothing to do. area is ignored for boats, which open a whole river.
	var rules: Dictionary = state.water_rules
	var entry: Dictionary = rules.projects[kind]
	var mine := holders(state, country)
	var on_river: Dictionary = state.rivers[river].provinces
	var served := _served(state, kind)
	var chosen: Array[String] = []
	var places := 0.0
	var ids: Array = on_river.keys() if kind == "boats" else state.area_provinces.get(area, [])
	for id: String in ids:
		if not state.provinces.has(id) or served.has(id):
			continue
		var province: Province = state.provinces[id]
		if not province.owner in mine:
			continue
		var gain := 0.0
		match kind:
			"banks":
				gain = _bank_places(state, province, on_river.get(id, 0.0))
				if gain <= 0.0:
					continue
			"canal":
				if state.river_at.has(id) or province.land.rain >= rules.fields.canal_below \
						or not province.neighbours.any(func(other: String) -> bool: return on_river.has(other) and state.provinces.has(other) and state.provinces[other].owner in mine):
					continue
				gain = LandMechanic.per_share(state, province) * rules.fields.canal_reaches
			"mills":
				if not on_river.has(id) or not _has_works(state, province):
					continue
		places += gain
		chosen.append(id)
	if chosen.is_empty() or kind in OWN_LAND and places < rules.fields.least_places:
		return {}
	var extends_one := false   ## More of the same work on the same river takes no more water.
	for project: Dictionary in state.water.get(river, []):
		if project.kind == kind and (kind == "boats" or project.area == area) and project.by == country.id:
			extends_one = true
	if kind == "boats" and not state.rivers[river].links.any(func(link: Array) -> bool:
			return (link[0] in chosen or served.has(link[0])) and (link[1] in chosen or served.has(link[1])) and (link[0] in chosen or link[1] in chosen)):
		return {}
	return {"kind": kind, "river": river, "area": "" if kind == "boats" else area, "provinces": chosen, "places": places,
		"water": 0 if extends_one else int(entry.water), "price": places * entry.price_per_place + chosen.size() * entry.price_per_province,
		"by": country.id, "neglect": 0, "works": true, "drained": {}}


static func _bank_places(state: GameState, province: Province, near: float) -> float:
	## Farmers' places that would be watered, and drained, along the river.
	var rules: Dictionary = state.water_rules.fields
	if near < rules.least_bank:
		return 0.0
	var watered: float = near if province.land.rain < rules.dry_below else 0.0
	return LandMechanic.per_share(state, province) * (watered + drained(state, province, near))


static func drained(state: GameState, province: Province, near: float) -> float:
	## Share of a province that would no longer be marsh.
	var rules: Dictionary = state.water_rules.fields
	return minf(province.land.wet * rules.drains, near) if province.land.wet >= rules.wet_from else 0.0


static func _has_works(state: GameState, province: Province) -> bool:
	return province.slots.keys().any(func(job: String) -> bool: return province.slots[job] > 0 and state.jobs[job].building == "works")


static func gain_in(state: GameState, province: Province) -> float:
	## Share by which water raises the crops of land it reaches.
	var rules: Dictionary = state.water_rules.fields
	return clampf(rules.dry_below - province.land.rain, 0.0, rules.most_gain)


static func reached(state: GameState, province: Province, kind: String) -> float:
	## Share of its fields that a project waters. The fields nearest to the water are the ones people use first.
	var share: float = bank(state, province.id) if kind == "banks" else float(state.water_rules.fields.canal_reaches)
	return minf(1.0, share / maxf(province.land.fields, 0.01))


static func payer_problem(state: GameState, country: Country, kind: String, payer: String) -> String:
	## Why someone will not pay for this kind of project, or "".
	var entry: Dictionary = state.water_rules.payers[payer]
	if not kind in entry.kinds:
		return "%s only pays for %s." % [entry.name, " and ".join(entry.kinds.map(func(other: String) -> String: return state.water_rules.projects[other].name.to_lower()))]
	if payer == "gentry":
		if state.laws.land[country.land_law].has("held_by"):
			return "Villages hold the land in common, so gentry cannot take a share of it."
		if country.estates.get("gentry", {}).get("people", 0.0) <= 0.0:
			return "%s has no gentry." % country.name
	if payer == "company" and not country.embraced.has("joint_stock"):
		return "You have not embraced %s." % state.institution_rules.institutions.joint_stock.name.to_lower()
	return ""


static func problem(state: GameState, country: Country, project: Dictionary, payer: String) -> String:
	## Why a planned project cannot begin, or "".
	if project.is_empty():
		return "There is nothing to build here."
	if not country.water_work.is_empty():
		return "You are already at work on one great water project."
	var free := int(state.rivers[project.river].capacity) - used(state, project.river)
	if project.water > free:
		return "It needs %d water, and %s has %d free." % [project.water, name_of(state, project.river), free]
	var why := payer_problem(state, country, project.kind, payer)
	if why != "":
		return why
	if country.treasury < monthly(state, project, payer) * 12.0:
		return "You need %d coins, the cost of the first year." % ceili(monthly(state, project, payer) * 12.0)
	return ""


static func monthly(state: GameState, project: Dictionary, payer: String) -> float:
	return project.price * state.water_rules.payers[payer].share / (state.water_rules.years * 12.0)


static func start(state: GameState, country: Country, project: Dictionary, payer: String) -> void:
	project.payer = payer
	project.begun = PoliticsMechanic.months(state)
	project.months = int(state.water_rules.years * 12)
	project.coins = monthly(state, project, payer)
	country.water_work = project
	state.log_event(country.id, "Work has begun: %s." % title(state, project), "routine", project.provinces[0])


static func name_of(state: GameState, river: String) -> String:
	return "the %s River" % state.rivers[river].name


static func title(state: GameState, project: Dictionary) -> String:
	## Such as "Water the banks in New Accord" or "Open the Alderbourne River to boats".
	var where: String = state.areas[project.area].name if project.area != "" else ""
	match project.kind:
		"boats":
			return "Open %s to boats" % name_of(state, project.river)
		"canal":
			return "Long canal to %s from %s" % [where, name_of(state, project.river)]
	return "%s in %s on %s" % [state.water_rules.projects[project.kind].name, where, name_of(state, project.river)]


# --- Each month ---

static func send_labour(state: GameState) -> void:
	## Forced labour takes farmers away from the fields along the river. Runs after PublicWorksMechanic.call_up.
	for country: Country in state.countries.values():
		if country.water_work.get("payer", "") != "forced":
			continue
		var share: float = state.water_rules.payers.forced.hands
		for id: String in country.water_work.provinces:
			var province: Province = state.provinces[id]
			if province.owner == "" or not province.public_work.is_empty():   ## Its farmers already serve on another work.
				continue
			for pop in province.pops:
				if pop.pop_class == "farmers" and pop.revolt == 0:
					pop.crew_share = share


static func collect_tolls(state: GameState) -> void:
	## Companies take a share of what their mills earn, and tolls from the boats.
	var now := PoliticsMechanic.months(state)
	for river: String in state.water:
		for project: Dictionary in state.water[river]:
			var terms: Dictionary = state.water_rules.payers[project.payer]
			if terms.toll_years == 0 or not project.works or now >= project.done + terms.toll_years * 12 or not state.countries.has(project.by):
				continue
			var money: float = project.price / 1000.0 * terms.boat_toll if project.kind == "boats" else 0.0
			if project.kind == "mills":
				for id: String in project.provinces:
					for pop in state.provinces[id].pops:
						if pop.job != "" and state.jobs[pop.job].building == "works":
							money += pop.income * terms.toll * pop.size
							pop.income *= 1.0 - terms.toll
			_pay_merchants(state.countries[project.by], money)


static func _pay_merchants(country: Country, money: float) -> void:
	var people := 0.0
	for province in country.provinces:
		people += province.people_in("merchants")
	if people <= 0.0 or money <= 0.0:
		return
	for province in country.provinces:
		for pop in province.pops:
			if pop.pop_class == "merchants":
				pop.income += money / people


static func run(state: GameState) -> void:
	_forget_dry_years(state)
	if state.calendar.month == int(state.water_rules.dry.month):
		_dry_years(state)
	for country: Country in state.countries.values():
		if not country.water_work.is_empty():
			_build(state, country)
	_keep_up(state)
	settle(state)


static func _build(state: GameState, country: Country) -> void:
	var work := country.water_work
	var mine := holders(state, country)
	work.provinces = work.provinces.filter(func(id: String) -> bool: return state.provinces[id].owner in mine)
	if work.provinces.is_empty():
		state.log_event(country.id, "The land has been lost, and work has ended: %s." % title(state, work), "trouble")
		country.water_work = {}
		return
	if country.treasury < work.coins:   ## Work stands still until there is money.
		work.waits = true
		return
	work.waits = false
	country.note_money("Water works", -work.coins)
	work.months -= 1
	if work.months > 0:
		return
	country.water_work = {}
	_finish(state, country, work)


static func _finish(state: GameState, country: Country, work: Dictionary) -> void:
	work.done = PoliticsMechanic.months(state)
	for key: String in ["months", "coins", "waits"]:
		work.erase(key)
	for id: String in work.provinces:
		var province: Province = state.provinces[id]
		var land := province.land
		if work.kind == "banks":
			var dry: float = drained(state, province, bank(state, id))
			land.wet -= dry
			work.drained[id] = dry
		var share: float = state.water_rules.payers[work.payer].land
		if share > 0.0 and work.kind in OWN_LAND and not province.owners.is_empty():
			var better: float = reached(state, province, work.kind) if gain_in(state, province) > 0.0 else 0.0
			OwnersMechanic.hand_out(state, state.countries[province.owner], province, share * better, "gentry")
	state.water.get_or_add(work.river, []).append(work)
	state.log_event(country.id, "Finished: %s." % title(state, work), "land", work.provinces[0])
	state.log_abroad(country.id, "%s has finished a great work. %s." % [country.name, title(state, work)], work.provinces[0])


static func _keep_up(state: GameState) -> void:
	## Whoever holds the first of its provinces pays. Unpaid works fall apart.
	for river: String in state.water.keys():
		for project: Dictionary in state.water[river].duplicate():
			var owner: String = state.provinces[project.provinces[0]].owner
			var bill: float = project.price * state.water_rules.upkeep_yearly / 12.0
			if owner != "" and state.countries[owner].treasury >= bill:
				state.countries[owner].note_money("Water upkeep", -bill)
				project.neglect = maxi(0, project.neglect - 1)
				continue
			project.neglect += 1
			if project.neglect >= state.water_rules.neglect_months:
				give_up(state, project)
				state.log_event(owner, "Without upkeep it has fallen apart: %s." % title(state, project), "trouble", project.provinces[0])


static func give_up(state: GameState, project: Dictionary) -> void:
	## Its water is free again, and drained land goes back to marsh as far as nobody farms it.
	state.water[project.river].erase(project)
	for id: String in project.drained:
		var province: Province = state.provinces[id]
		province.land.wet += minf(project.drained[id], LandMechanic.open_ground(province))


static func settle(state: GameState) -> void:
	## Decides which projects have water this month and what they do to each province.
	for id: String in state.water_touched:
		var province: Province = state.provinces[id]
		province.watered = 0.0
		province.mill_gain = 0.0
		province.parched = false
	state.water_touched = {}
	var ways := {}
	for river: String in state.water:
		var kept := working(state, river)
		var open := {}
		for project: Dictionary in state.water[river]:
			project.works = kept.has(project)
			for id: String in project.provinces:
				var province: Province = state.provinces[id]
				state.water_touched[id] = true
				if project.kind in OWN_LAND and gain_in(state, province) > 0.0:
					if project.works:
						province.watered = maxf(province.watered, reached(state, province, project.kind))
					else:
						province.parched = true
				elif project.kind == "mills" and project.works:
					province.mill_gain = state.water_rules.mills_add
				elif project.kind == "boats" and project.works:
					open[id] = true
		for link: Array in state.rivers[river].links:
			if open.has(link[0]) and open.has(link[1]):
				ways[Travel.road_key(link[0], link[1])] = true
	state.boat_ways = ways   ## Markets notice when they next measure their roads.


static func working(state: GameState, river: String, choosing := "", keeps := "") -> Array:
	## The projects that get water. Each nation says which kind goes first, and otherwise the oldest do.
	## choosing and keeps: what would happen if that country chose this kind.
	var all: Array = state.water.get(river, [])
	var left := capacity(state, river)
	var first: Dictionary = state.low_rivers.get(river, {})
	var order := range(all.size())
	var rank := func(i: int) -> int:
		var wanted: String = keeps if all[i].by == choosing else first.get(all[i].by, "")
		return i if wanted != "" and wanted == use_of(all[i].kind) else i + 1000
	order.sort_custom(func(a: int, b: int) -> bool: return rank.call(a) < rank.call(b))
	var result := []
	for i: int in order:
		if all[i].water <= left:
			left -= int(all[i].water)
			result.append(all[i])
	## Later additions to a project take no water of their own, so they share its fate.
	return result.filter(func(project: Dictionary) -> bool: return project.water > 0 or result.any(func(other: Dictionary) -> bool:
		return other.water > 0 and other.kind == project.kind and other.area == project.area and other.by == project.by))


static func use_of(kind: String) -> String:
	return "fields" if kind in OWN_LAND else kind


# --- Dry years ---

static func is_dry(state: GameState, id: String) -> bool:
	return state.dry_regions.has(state.areas[state.provinces[id].area].region)


static func _forget_dry_years(state: GameState) -> void:
	var now := PoliticsMechanic.months(state)
	for region: String in state.dry_regions.keys():
		if now >= state.dry_regions[region]:
			state.dry_regions.erase(region)
	for river: String in state.low_rivers.keys():
		if not _is_low(state, river):
			state.low_rivers.erase(river)


static func _is_low(state: GameState, river: String) -> bool:
	var dry := 0
	var all := 0
	for id: String in state.rivers[river].provinces:
		if state.provinces.has(id):
			all += 1
			dry += int(is_dry(state, id))
	return dry > 0 and dry * 2 >= all


static func _dry_years(state: GameState) -> void:
	var rules: Dictionary = state.water_rules.dry
	var rains := {}   ## Region -> [rain added up, provinces].
	for province: Province in state.provinces.values():
		var sum: Array = rains.get_or_add(state.areas[province.area].region, [0.0, 0])
		sum[0] += province.land.rain
		sum[1] += 1
	for region: String in rains:
		var chance: float = remap(clampf(rains[region][0] / rains[region][1], rules.dry_rain, rules.wet_rain), rules.dry_rain, rules.wet_rain, rules.chance_dry, rules.chance_wet)
		if state.rng.randf() < chance:
			make_dry(state, region)
	for river: String in state.rivers:
		if not state.low_rivers.has(river) and _is_low(state, river):
			state.low_rivers[river] = {}
			_ask(state, river)


static func make_dry(state: GameState, region: String) -> void:
	state.dry_regions[region] = PoliticsMechanic.months(state) + 12
	for country: Country in state.countries.values():
		for province in country.provinces:
			if state.areas[province.area].region == region and harvest_lost(state, province) > 0.05:
				state.log_event(country.id, "The rains have failed in %s. Harvests on dry land will be poor this year." % state.regions[region].name, "trouble", province.id)
				break


static func harvest_lost(state: GameState, province: Province) -> float:
	## Share of the harvest a dry year takes. Watered land loses less.
	if not is_dry(state, province.id):
		return 0.0
	var rules: Dictionary = state.water_rules.dry
	var top: float = state.water_rules.fields.dry_below
	return rules.harm * clampf((top - province.land.rain) / (top - rules.worst_rain), 0.0, 1.0) * (1.0 - rules.protects * province.watered)


static func _ask(state: GameState, river: String) -> void:
	## A nation decides who goes without only if that changes something.
	for country: Country in state.countries.values():
		var uses := uses_of(state, country, river)
		if uses.size() < 2 or working(state, river).size() == state.water[river].size():
			continue
		var place: Province = null
		for id: String in state.rivers[river].provinces:
			if state.provinces.has(id) and state.provinces[id].owner == country.id and (place == null or state.provinces[id].population() > place.population()):
				place = state.provinces[id]
		if place != null and place.population() > 0.0:
			EventMechanic.fire(state, country, "river_low", place.largest_culture(), place.id, {"river": river, "river_name": state.rivers[river].name})


static func uses_of(state: GameState, country: Country, river: String) -> Dictionary:
	## Fields, boats or mills -> true, for what a nation has built on a river.
	var result := {}
	for project: Dictionary in state.water.get(river, []):
		if project.by == country.id:
			result[use_of(project.kind)] = true
	return result


static func choose(state: GameState, country: Country, river: String, use: String) -> void:
	## The answer to the event: this use gets its water first.
	if state.low_rivers.has(river):
		state.low_rivers[river][country.id] = use
		settle(state)


static func choice_lines(state: GameState, country: Country, river: String, use: String) -> PackedStringArray:
	var kept := working(state, river, country.id, use)
	var result := PackedStringArray()
	for project: Dictionary in state.water.get(river, []):
		if project.by == country.id:
			result.append("%s: %s." % [title(state, project), "keeps its water" if kept.has(project) else "stands dry until %s" % _next_may(state)])
	return result


static func _next_may(state: GameState) -> String:
	return "next %s" % Calendar.MONTH_NAMES[int(state.water_rules.dry.month) - 1]


# --- What other rules ask ---

static func crops(state: GameState, province: Province) -> float:
	## What crops give here next to the same land without water works.
	return 1.0 + province.watered * gain_in(state, province) if province.watered > 0.0 else 1.0


static func river_power_bonus(state: GameState, province: Province, job: String) -> float:
	## Natural water-wheel bonus for non-fishing works on a river, superseded only by fuel-driven machines.
	var entry: Dictionary = state.jobs[job]
	if entry.building != "works" or entry.makes == "fish" or not state.river_at.has(province.id):
		return 0.0
	var site := WorkMechanic.site(state, job)
	if MethodMechanic.method_now(state, province, site) == "machines" and MethodMechanic.power(state, province, site) == "fuel":
		return 0.0
	return float(state.water_rules.river_power)


static func output(state: GameState, province: Province, job: String) -> float:
	## The same for a job other than growing grain, which HarvestMechanic counts through the soil.
	var entry: Dictionary = state.jobs[job]
	if entry.get("field", false):
		return crops(state, province)
	if entry.building == "works":
		return 1.0 + province.mill_gain + river_power_bonus(state, province, job) if entry.makes != "fish" else 1.0
	if job == FishingMechanic.SHORE and state.river_at.has(province.id) and not Routes.is_coast(state, province.id):
		return 1.0 - state.water_rules.fish_lost * fullness(state, province.id)
	return 1.0


static func fullness(state: GameState, id: String) -> float:
	## How much of the water of its fullest river is taken, 0 to 1.
	var most := 0.0
	for river: String in state.river_at.get(id, []):
		most = maxf(most, float(used(state, river)) / state.rivers[river].capacity)
	return minf(most, 1.0)


static func militancy(state: GameState, country: Country, pop: Pop) -> Dictionary:
	## Cause -> points.
	var result := {}
	var work := country.water_work
	if work.get("payer", "") == "forced" and pop.pop_class in ["farmers", "labourers"] and pop.province in work.provinces:
		result["Forced labour on the river"] = state.water_rules.payers.forced.militancy
	if pop.pop_class == "farmers" and state.provinces[pop.province].parched:
		result["No water for the fields"] = state.water_rules.dry.parched
	return result


# --- Computer rulers ---

static func rule(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Once a year: the project that earns most over `pays_back_years`, after its price, and still fits the river.
	if not country.water_work.is_empty() or RulerMechanic.months_saved(country) < ruler.saves:
		return
	var rules: Dictionary = state.water_rules.rulers
	var most: float = country.budget.get("Taxes", 0.0) * rules.of_taxes
	var best := {}
	var most_earned := 0.0
	var best_payer := ""
	for found: Dictionary in possible(state, country):
		var spare: int = int(rules.keeps_spare) if state.rivers[found.river].capacity >= rules.spare_from else 0
		if used(state, found.river) + found.water + spare > state.rivers[found.river].capacity:
			continue
		var worth := yearly_worth(state, country, found)
		for payer: String in ["company", "gentry", "state"]:
			if payer == "gentry" and ruler.listens < rules.takes_gentry_below:
				continue
			if monthly(state, found, payer) > most or problem(state, country, found, payer) != "":
				continue
			var earned: float = worth * rules.pays_back_years - found.price * state.water_rules.payers[payer].share
			if earned > most_earned:
				best = found
				most_earned = earned
				best_payer = payer
	if not best.is_empty():
		start(state, country, best, best_payer)


static func possible(state: GameState, country: Country) -> Array[Dictionary]:
	## Every project a nation could plan today, whether or not there is water and money for it.
	var seen := {}
	var result: Array[Dictionary] = []
	for owner in holders(state, country):
		for province: Province in state.countries[owner].provinces:
			for river in rivers_near(state, province.id):
				for kind: String in state.water_rules.projects:
					var area := "" if kind == "boats" else province.area
					var key := "%s %s %s" % [kind, river, area]
					if seen.has(key):
						continue
					seen[key] = true
					var found := plan(state, country, kind, river, area)
					if not found.is_empty():
						result.append(found)
	return result


static func yearly_worth(state: GameState, country: Country, project: Dictionary) -> float:
	## Coins that people and the state could gain in a year. A rough guess, for rulers only.
	var total := 0.0
	var grain: float = WorkMechanic.made_by(country, state.jobs.grain_farm) * state.home_market(country).prices.grain * 12.0
	for id: String in project.provinces:
		var province: Province = state.provinces[id]
		match project.kind:
			"banks", "canal":
				total += LandMechanic.farm_hands(state, province).working * reached(state, province, project.kind) * gain_in(state, province) * grain
			"mills":
				for pop in province.pops:
					if pop.job != "" and state.jobs[pop.job].building == "works":
						total += pop.size * pop.usual_income * state.water_rules.mills_add * 12.0
				total += MethodMechanic.gain_from_power(state, province) * 12.0   ## Mills can drive machines.
			"boats":
				total += province.taxable * (1.0 - province.control) * 6.0
	return total
