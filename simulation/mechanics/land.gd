class_name LandMechanic
extends RefCounted
## Woods, fields and improved fields. People clear and improve land with their spare months, the state can pay for
## more, and land that nobody keeps up goes back to the wild. Who owns it is in OwnersMechanic.
## Province.land is a plain Dictionary. trees, wet, fields and scrub are shares of the province, and what is left is open
## ground. improved is the part of the fields that has been manured, walled or drained, and intensive is the part of that
## worked like gardens. built is land under towns. All numbers are in data/land.json.

const COSTLY := ["drain", "terrace", "intensive"]   ## Works beyond clearing. See costly in land.json.
const MADE_LATER := ["intensive", "drained", "terraced", "built", "held", "hunting", "hunted", "taught"]   ## Zero at the start, and in older saves.


static func begin(state: GameState, province: Province, measured: Dictionary) -> void:
	## The fields people work at the start are cut out of the woods, and out of the marsh where that is not enough.
	var rules: Dictionary = state.land_rules.fields
	var land := {
		"size": measured.size / rules.typical_size, "trees": float(measured.trees), "wet": float(measured.wet),
		"steep": float(measured.steep), "rain": float(measured.rain),
		"fields": 0.0, "improved": 0.0, "scrub": 0.0,   ## scrub: fields gone wild that are not woods yet.
		"woods": 0.0,      ## Trees at the start. Timber places shrink with them.
		"intensive": 0.0,  ## Part of the improved fields.
		"drained": 0.0,    ## Fields that the state won from the marsh.
		"terraced": 0.0,   ## Slopes that can be ploughed since the state had them terraced.
		"built": 0.0,      ## Under towns and what belongs to them.
		"held": 0.0,       ## Wild land set aside for farms under way. See FarmMechanic.
		"hunting": 0.0,    ## Wild land set aside for Tribesmen. Nobody may clear it.
		"hunted": 0.0,     ## Share left wild that its Tribesmen are used to. See TribeMechanic.
		"taught": 0.0,     ## Month in which they stop being taught to farm.
		"planted": {},     ## Crop -> places on farms and plantations that somebody paid for.
		"soil": 1.0,       ## Grain per field next to fresh soil.
		"unpaid": 0.0,     ## Share of the upkeep that went unpaid last month.
		"neglect": 0.0,    ## 0 to 1, how long that has gone on.
		"worth": 0.0,      ## Coins its fields, woods and mines earn in a month.
		"earned": 0.0,     ## The same, this month so far.
		"gained": 0.0,     ## Room for people gained and lost over the last twelve months or so.
		"lost": 0.0,
	}
	province.land = land
	_fit(state, province, province.people_in("farmers") + province.people_in("enslaved"))
	land.woods = land.trees
	land.soil = _soil_goal(state, province)


static func _fit(state: GameState, province: Province, farmers: float) -> void:
	## Makes sure that everyone who farms here has fields, as when a people joins a nation with its own land.
	var rules: Dictionary = state.land_rules.fields
	var land := province.land
	var places: float = farmers * (1.0 + rules.spare_at_start) + 50.0
	if places <= room(state, province):
		return
	var most: float = 1.0 - rules.never_farmed
	var plain := places / per_share(state, province)   ## Share of the province if none of it were improved.
	var improved: float = minf(plain / most, 1.0) * rules.most_improved_at_start
	var fields: float = plain / (1.0 + improved * rules.improved_adds)
	if fields > most:   ## Crowded land has to be better land.
		fields = most
		improved = clampf((plain / most - 1.0) / rules.improved_adds, 0.0, 1.0)
	land.fields = maxf(land.fields, fields)
	land.improved = maxf(land.improved, fields * improved)
	var open: float = 1.0 - land.trees - land.wet - land.scrub - land.fields
	for kind: String in ["scrub", "trees", "wet"]:
		var cut: float = clampf(-open, 0.0, land[kind])
		land[kind] -= cut
		open += cut


# --- What the land holds ---

static func per_share(state: GameState, province: Province) -> float:
	## Farmers the whole province could keep busy if it were all plain fields.
	return state.land_rules.fields.people_per_province * province.land.size


static func room(state: GameState, province: Province) -> float:
	## Farmers its fields can keep busy, whatever they grow. The farms of the state are closed to them.
	var land := province.land
	return maxf(0.0, per_share(state, province) * (1.0 - EstateBuildingMechanic.park(state, province)) * (land.fields + land.improved * state.land_rules.fields.improved_adds \
		+ minf(land.intensive, land.improved) * state.land_rules.costly.intensive_adds) - StateFarmMechanic.places(state, province))


static func open_ground(province: Province) -> float:
	return maxf(0.0, 1.0 - province.land.trees - province.land.wet - province.land.fields - province.land.scrub - province.land.built)


static func farmable(state: GameState, province: Province) -> float:
	## The most of the province that fields could cover now, without draining marsh or terracing slopes.
	var rules: Dictionary = state.land_rules.fields
	var land := province.land
	return maxf(land.fields, 1.0 - land.wet - land.built - rules.never_farmed - maxf(0.0, land.steep * rules.steep_loses - land.terraced))


static func townspeople(state: GameState, province: Province) -> float:
	## Everyone who lives from something other than the land.
	var total := 0.0
	for pop in province.pops:
		if pop.pop_class not in ["farmers", "tribesmen", "enslaved"] if pop.job == "" else state.jobs[pop.job].building not in ["land", "mine", "shore", "state"]:
			total += pop.size
	return total


static func left_to_clear(state: GameState, province: Province) -> float:
	return maxf(0.0, farmable(state, province) - province.land.fields - province.land.held - province.land.hunting)


static func soil(province: Province) -> float:
	return province.land.get("soil", 1.0)


static func timber_left(province: Province) -> float:
	## Share of the timber places that still have trees.
	return 1.0 if province.land.woods <= 0.0 else clampf(province.land.trees / province.land.woods, 0.0, 1.0)


static func farm_hands(state: GameState, province: Province) -> Dictionary:
	## {working, idle}: people in the fields, and farmers with no land to work.
	var working := 0.0
	var idle := 0.0
	for pop in province.pops:
		if pop.job != "":
			if state.jobs[pop.job].get("field", false):
				working += pop.size
		elif pop.pop_class in ["farmers", "enslaved"]:
			idle += pop.size
	return {"working": working, "idle": idle}


static func in_words(state: GameState, province: Province) -> String:
	## One sentence: how good the land is, and what holds it back.
	var land := province.land
	var richness := "Rich" if province.fertility >= 1.15 else ("Good" if province.fertility >= 1.0 else ("Plain" if province.fertility >= 0.9 else "Poor"))
	var text := "%s soil" % richness
	if land.wet >= 0.15:
		text += ", held back by standing water on %d%% of the land" % roundi(land.wet * 100.0)
	elif land.trees >= 0.5 and left_to_clear(state, province) > 0.05:
		text += ", still %d%% under trees" % roundi(land.trees * 100.0)
	elif land.steep >= 0.1:
		text += ", with slopes too steep to plough on %d%% of the land" % roundi(land.steep * 100.0)
	elif left_to_clear(state, province) < 0.05:
		text += ", and hardly any left to clear"
	elif land.fields < 0.4:
		text += ", most of it open and unused"
	if land.neglect > 0.15:
		text += ". Fields are going wild because their owners cannot keep them up"
	return text + "."


# --- Each month ---

static func pay_upkeep(state: GameState) -> void:
	## After taxes: whoever owns improved land keeps it up from what is left. Farmers eat first.
	for country: Country in state.countries.values():
		for province in country.provinces:
			var unpaid := 0.0
			var bill := upkeep_bill(state, province)
			if bill > 0.0:
				var needs := MarketMechanic.needs_at(state, province, "farmers")
				for owner: String in province.owners:
					unpaid += province.owners[owner] * _pay_share(state, country, province, owner, bill * province.owners[owner], needs)
			province.land.unpaid = unpaid


static func upkeep_bill(state: GameState, province: Province) -> float:
	## Coins a month for all improved land here.
	var rules: Dictionary = state.land_rules
	var land := province.land
	var costly: float = land.intensive * rules.costly.intensive_adds + land.drained + land.terraced
	return per_share(state, province) * (land.improved * (1.0 + rules.fields.improved_adds) + costly * rules.upkeep.costly) * rules.upkeep.coins


static func _pay_share(state: GameState, country: Country, province: Province, owner: String, bill: float, needs: float) -> float:
	## One class pays for its land here. Returns the share it could not pay.
	if owner == "state":
		country.note_money("Upkeep of state land", -minf(bill, maxf(0.0, country.treasury)))
		return 0.0 if country.treasury > 0.0 else 1.0
	if OwnersMechanic.has(state, country, owner, "keeps_up"):
		return 0.0
	var pop_class := "farmers" if owner == "kept" else owner
	var people := 0.0
	for pop in province.pops:
		if pop.pop_class == pop_class:
			people += pop.size
	if people <= 0.0:
		return 0.0   ## Owners who live elsewhere pay from rents that were taken before.
	var each := bill / people
	var spared: float = needs * state.land_rules.upkeep.can_pay_above
	var failed := 0.0
	for pop in province.pops:
		if pop.pop_class == pop_class:
			if pop.income - each < spared:
				failed += pop.size
			else:
				pop.income -= each
	return failed / people


static func cannot_keep_up(state: GameState, country: Country, rate: float) -> float:
	## Share of farm families who could not keep up their land under another tax on farmers. For the Estates tab.
	var now := country.tax_on("farmers")
	var failed := 0.0
	var all := 0.0
	for province in country.provinces:
		var people := province.people_in("farmers")
		if people <= 0.0:
			continue
		var needs: float = MarketMechanic.needs_at(state, province, "farmers") * state.land_rules.upkeep.can_pay_above
		var each: float = upkeep_bill(state, province) * (province.owners.get("farmers", 0.0) + province.owners.get("kept", 0.0)) / people
		for pop in province.pops:
			if pop.pop_class == "farmers":
				all += pop.size
				if pop.usual_income * (1.0 - rate * province.control) / maxf(0.1, 1.0 - now * province.control) - each < needs:
					failed += pop.size
	return failed / maxf(all, 1.0)


static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	for province in country.provinces:
		_live_on(state, country, province)
	OwnersMechanic.run_country(state, country)


static func _live_on(state: GameState, country: Country, province: Province) -> void:
	var land := province.land
	land.worth = lerpf(land.worth, land.earned, 0.1)
	land.earned = 0.0
	land.gained *= 11.0 / 12.0
	land.lost *= 11.0 / 12.0
	var hands := farm_hands(state, province)
	_clear(state, country, province, {"working": hands.working, "idle": hands.idle + WorkMechanic.jobless(state, province, "labourers")})   ## Labourers without work clear land for themselves too.
	_build_up(state, country, province)
	_go_wild(state, province, hands)
	land.soil = lerpf(land.soil, _soil_goal(state, province), 1.0 / (state.land_rules.soil.settles_years * 12.0))


static func _clear(state: GameState, country: Country, province: Province, hands: Dictionary) -> void:
	## Whoever is short of land clears more. As the last wild land goes, they improve what they have instead.
	var rules: Dictionary = state.land_rules.clearing
	var law: Dictionary = state.laws.land[country.land_law]
	var everyone: float = hands.working + hands.idle
	var goal: float = everyone * (1.0 + law.get("wanted_spare", rules.wanted_spare)) + state.land_rules.fields.spare_people
	var want := clampf((goal - room(state, province)) / maxf(everyone * 0.1, 100.0), 0.0, 1.0)
	if want <= 0.0 or everyone <= 0.0 or state.revolts.has(province.id):
		return
	var months: float = (hands.working + hands.idle * rules.idle_work) * want / 12.0
	var most := farmable(state, province)
	var full: float = clampf(province.land.fields / maxf(most, 0.01), 0.0, 1.0)
	var spare_hands := months * (1.0 - full * full)
	add_fields(state, country, province, spare_hands * rules.rate_yearly * _ease(state, province) * law.get("clearing", 1.0) * country.effect("clearing"))
	var by_owners: float = province.owners.get("farmers", 0.0) + province.owners.get("kept", 0.0)
	var keen: float = lerpf(rules.landlord_improves, 1.0, by_owners) + EstateBuildingMechanic.improves(state, province)
	keen *= law.get("improving", 1.0)
	improve(state, province, months * full * full * rules.improve_yearly * keen)
	_plant_gardens(state, province, months * full * full * rules.improve_yearly)


static func _plant_gardens(state: GameState, province: Province, places: float) -> void:
	## A town pays for vegetables, milk and hay, so farmers near it work their best fields like gardens.
	var towns: Dictionary = state.land_rules.towns
	var people := townspeople(state, province)
	if people < towns.gardens_from:
		return
	var each: float = per_share(state, province) * state.land_rules.costly.intensive_adds
	var goal: float = minf(people * towns.gardens / each, province.land.improved)
	var share: float = clampf(goal - province.land.intensive, 0.0, places / each)
	province.land.intensive += share
	province.land.gained += share * each


static func built_goal(state: GameState, country: Country, province: Province) -> float:
	## Share of the province that a town of this many people covers in the end.
	var towns: Dictionary = state.land_rules.towns
	var km2: float = townspeople(state, province) / 1000.0 * towns.km2_per_1000
	for tech: String in towns.spread:
		if country.techs.has(tech):
			km2 *= towns.spread[tech]
	return minf(km2 / province.km2, towns.most)


static func _build_up(state: GameState, country: Country, province: Province) -> void:
	## Towns spread over the fields around them, and over wild land for the rest.
	var towns: Dictionary = state.land_rules.towns
	var land := province.land
	var goal := built_goal(state, country, province)
	if goal <= land.built:
		var empty: float = minf(land.built - goal, land.built / (towns.shrinks_years * 12.0))
		land.built -= empty
		land.scrub += empty
		return
	var before := room(state, province)
	var grown: float = minf(goal - land.built, goal / (towns.grows_years * 12.0))
	var wild: float = minf(grown * (1.0 - towns.from_fields), open_ground(province) + land.trees + land.scrub)
	var farmed: float = minf(grown - wild, land.fields)
	_lose_fields(land, farmed)
	land.built += farmed + wild
	for kind: String in ["scrub", "trees"]:   ## What these cannot give comes off the open ground.
		var cut: float = minf(land[kind], maxf(0.0, land.built + land.fields + land.trees + land.scrub + land.wet - 1.0))
		land[kind] -= cut
	land.lost += before - room(state, province)


static func _lose_fields(land: Dictionary, share: float) -> void:
	## Takes fields of every kind alike. The caller says what becomes of them.
	var left: float = 1.0 - share / maxf(land.fields, 0.000001)
	for kind: String in ["fields", "improved", "intensive", "drained"]:
		land[kind] *= left
	FarmMechanic.shrink(land, left)


static func _ease(state: GameState, province: Province) -> float:
	## How quickly the next piece of wild land can be cleared. Scrub and open ground go first.
	var rules: Dictionary = state.land_rules.clearing
	var ease: float = rules.old_ease if province.land.scrub > 0.001 else (rules.open_ease if open_ground(province) > state.land_rules.fields.never_farmed + 0.001 else rules.wood_ease)
	return ease / (1.0 + province.land.steep * rules.steep_slows)


static func add_fields(state: GameState, country: Country, province: Province, places: float, new_owner := "") -> float:
	## Turns wild land into fields with room for this many farmers. The land law decides whose they are, unless an
	## owner is named. Returns the room really made.
	var made := break_ground(state, province, places)
	if made <= 0.0:
		return 0.0
	OwnersMechanic.hand_out(state, country, province, made / maxf(room(state, province), 1.0), new_owner)
	if state.laws.land[country.land_law].get("sold", false) and new_owner == "":
		country.note_money("Sale of new land", made * state.land_rules.owners.sale_price)
	return made


static func break_ground(state: GameState, province: Province, places: float) -> float:
	## The same, whoever will own them.
	var land := province.land
	var share: float = minf(places / per_share(state, province), left_to_clear(state, province))
	if share <= 0.0:
		return 0.0
	var from_open: float = maxf(0.0, open_ground(province) - state.land_rules.fields.never_farmed)
	var left := share
	var cut: float = minf(left, land.scrub)
	land.scrub -= cut
	left -= cut
	left -= minf(left, from_open)
	land.trees = maxf(0.0, land.trees - left)
	land.fields += share
	land.gained += share * per_share(state, province)
	return share * per_share(state, province)


static func improve(state: GameState, province: Province, places: float) -> void:
	var land := province.land
	var share: float = minf(places / per_share(state, province) / state.land_rules.fields.improved_adds, land.fields - land.improved)
	if share > 0.0:
		land.improved += share
		land.gained += places


static func _go_wild(state: GameState, province: Province, hands: Dictionary) -> void:
	## Improved land falls back to fields, fields to scrub and scrub to woods, wherever hands or money are missing.
	var rules: Dictionary = state.land_rules.upkeep
	var land := province.land
	var before := room(state, province)
	land.neglect = move_toward(land.neglect, land.unpaid, 1.0 / rules.gives_up_months)
	var used: float = (hands.working + hands.idle) * (1.0 + rules.idle_from) + state.land_rules.fields.spare_people
	var empty := clampf(1.0 - used / maxf(before, 1.0), 0.0, 1.0)
	var slipping := maxf(empty, land.neglect)
	land.improved = maxf(0.0, land.improved * (1.0 - slipping / (rules.improved_lost_years * 12.0)))
	var gone: float = land.fields * maxf(empty, land.neglect * 0.5) / (rules.fields_lost_years * 12.0)
	FarmMechanic.shrink(land, 1.0 - gone / maxf(land.fields, 0.000001))
	land.fields -= gone
	land.improved = minf(land.improved, land.fields)
	land.intensive = minf(land.intensive * (1.0 - slipping / (rules.improved_lost_years * 12.0)), land.improved)
	land.scrub += gone
	_give_back(land, slipping / (rules.improved_lost_years * 12.0))
	var woods: float = minf(land.scrub, land.scrub / (rules.woods_return_years * 12.0))
	if land.trees < land.woods:
		land.scrub -= woods
		land.trees += woods
	land.lost += before - room(state, province)


static func _give_back(land: Dictionary, part: float) -> void:
	## Ditches silt up and terraces slide wherever nobody keeps them.
	var flooded: float = minf(land.drained * part, land.fields)
	var slid: float = minf(land.terraced * part, land.fields - flooded)
	land.drained -= flooded
	land.terraced -= land.terraced * part
	land.fields -= flooded + slid
	land.wet += flooded
	land.scrub += slid
	land.improved = minf(land.improved, land.fields)
	land.intensive = minf(land.intensive, land.improved)


static func _soil_goal(state: GameState, province: Province) -> float:
	var rules: Dictionary = state.land_rules.soil
	var land := province.land
	var resting: float = 1.0 - land.fields / maxf(farmable(state, province), 0.01)
	var custom: float = state.laws.land[state.countries[province.owner].land_law].get("soil", 0.0) if province.owner != "" else 0.0
	return clampf(rules.base + custom + rules.rest * resting + rules.manure * land.improved / maxf(land.fields, 0.001) \
		- rules.rain_washes * land.steep * land.rain, rules.least, rules.most)


# --- Clearing that the state or an estate pays for ---

static func plan(state: GameState, province: Province, kind := "clear") -> Dictionary:
	## The next work of a kind here: {title, places, share, coins, months, labour}, or empty if there is nothing worth it.
	var rules: Dictionary = state.land_rules.works
	if kind != "clear":
		return _plan_costly(state, province, kind)
	var share: float = minf(farmable(state, province) * rules.share, left_to_clear(state, province))
	var places: float = share * per_share(state, province)
	if places < rules.least_places:
		return {}
	var land := province.land
	var easy: float = clampf(land.scrub + open_ground(province) - state.land_rules.fields.never_farmed, 0.0, share)
	return {"title": "Fell the woods" if easy < share * 0.5 else "Break new ground", "places": places, "share": share,
		"coins": places * price_per_place(state, province, easy / share), "months": int(rules.months), "labour": places * rules.labour_per_place}


static func _plan_costly(state: GameState, province: Province, kind: String) -> Dictionary:
	var rules: Dictionary = state.land_rules.costly
	var land := province.land
	var done: float = {"drain": land.drained, "terrace": land.terraced, "intensive": land.intensive}[kind]
	var left := 0.0
	match kind:
		"drain":
			left = land.wet
		"terrace":
			if left_to_clear(state, province) < rules.terrace.flat_left:
				left = maxf(0.0, land.steep * state.land_rules.fields.steep_loses * rules.terrace.share - done)
		"intensive":
			left = maxf(0.0, land.improved - done)
	var whole: float = farmable(state, province) if kind == "intensive" else done + left
	var share: float = minf(whole * state.land_rules.works.share, left)
	var places: float = share * per_share(state, province) * (rules.intensive_adds if kind == "intensive" else 1.0)
	if places < state.land_rules.works.least_places:
		return {}
	var price: float = rules[kind].coins * pow(rules.dearer, floorf(3.0 * done / whole + 0.05)) * _site_price(state, province)
	if kind == "drain" and province.owner != "":
		price *= state.countries[province.owner].effect("drain_price")
	return {"title": rules[kind].title, "places": places, "share": share, "coins": places * price,
		"months": int(state.land_rules.works.months), "labour": places * rules[kind].labour}


static func after_work(state: GameState, province: Province, work: Dictionary) -> Dictionary:
	## {trees}: what a planned work leaves standing.
	var easy: float = province.land.scrub + maxf(0.0, open_ground(province) - state.land_rules.fields.never_farmed)
	return {"trees": maxf(0.0, province.land.trees - maxf(0.0, work.share - easy))}


static func price_per_place(state: GameState, province: Province, easy := 0.0) -> float:
	var rules: Dictionary = state.land_rules.works
	var clearing: Dictionary = state.land_rules.clearing
	var price: float = rules.coins_per_place * lerpf(1.0, 1.0 / clearing.open_ease, easy) * (1.0 + province.land.steep * clearing.steep_slows)
	return price * _site_price(state, province)


static func _site_price(state: GameState, province: Province) -> float:
	var price := 1.0
	if province.harbour == 0 and PublicWorksMechanic.roads_of(state, province).is_empty():
		price = state.land_rules.works.no_road
	return price * (state.countries[province.owner].effect("building") if province.owner != "" else 1.0)


static func may_pay(state: GameState, country: Country) -> bool:
	## Whether the land law lets the state or an estate pay for clearing.
	return not state.laws.land[country.land_law].get("no_paid_works", false)


static func crews(state: GameState, country: Country) -> Array:
	## [works under way, the most it can have].
	var rules: Dictionary = state.land_rules.works
	var busy := 0
	var most := int(rules.crews)
	for province in country.provinces:
		busy += int(province.public_work.get("kind", "") == "land")
		most += int(province.has_seat)
	return [busy, most + (int(rules.town_crew) if country.land_law == rules.town_law else 0)]


static func problem_with_clearing(state: GameState, country: Country, province: Province, kind := "clear") -> String:
	if not may_pay(state, country):
		return "Land law: %s. Villages clear their own land, and nobody can pay for more." % state.laws.land[country.land_law].name
	if kind == "intensive" and not country.techs.has(state.land_rules.costly.intensive.tech):
		return "Paid intensive fields need the tech %s." % ResearchMechanic.about(state, state.land_rules.costly.intensive.tech).name
	if plan(state, province, kind).is_empty() and kind != "clear":
		return "There is too little of this work left in %s." % province.name
	if plan(state, province, kind).is_empty():
		return "There is too little left to clear in %s." % province.name
	if not province.public_work.is_empty():
		return "%s is already at work on something else." % province.name
	var busy := crews(state, country)
	if busy[0] >= busy[1]:
		return "All %d of your crews are at work on land elsewhere. Each governor brings one more." % busy[1]
	return ""


static func finish_work(state: GameState, country: Country, province: Province, places: float, kind := "clear") -> void:
	var land := province.land
	var made := 0.0
	if kind == "intensive":
		var each: float = per_share(state, province) * state.land_rules.costly.intensive_adds
		var share: float = minf(places / each, maxf(0.0, land.improved - land.intensive))
		land.intensive += share
		land.gained += share * each
		state.log_event(country.id, "Fields in %s are intensive now, with room for %d more farmers." % [province.name, roundi(share * each)], "land", province.id)
		return
	if kind == "drain":
		var share: float = minf(places / per_share(state, province), land.wet)
		land.wet -= share
		land.drained += share
		land.fields += share
		made = share * per_share(state, province)
		land.gained += made
		OwnersMechanic.hand_out(state, country, province, made / maxf(room(state, province), 1.0), "")
	else:
		if kind == "terrace":
			land.terraced += places / per_share(state, province)
		made = add_fields(state, country, province, places)
	state.log_event(country.id, "New fields in %s are ready, with room for %d farmers. %s" % [province.name, roundi(made),
		OwnersMechanic.who_gets(state, country, province)], "land", province.id)


# --- Other rules that touch the land ---

static func join_nation(state: GameState, province: Province) -> void:
	## Land without a state has no owners on paper. When a nation takes it in, its people get what a treaty keeps for
	## them, or their fields go to whoever the land law favours. Runs after ClaimMechanic has settled the terms.
	_fit(state, province, province.people_in("farmers"))
	if not province.treaty.is_empty() and TribeMechanic.people(province) > 0.0:
		province.land.hunting = left_to_clear(state, province) * state.claims_rules.treaty.land_kept
	province.land.soil = _soil_goal(state, province)
	province.land.worth = OwnersMechanic.guess_worth(state, province)
