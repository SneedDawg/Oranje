class_name EstateBuildingMechanic
extends RefCounted
## What estates build for themselves and keep: manors of the gentry, and grain mills of whichever estate owns most of the
## land in a province. EstateProjects decides when, and pays from the purse of the estate.
## Numbers are under "buildings" in data/estates.json.

const MANOR := "manor"
const MILL := "mill"
const KINDS: Array[String] = [MANOR, MILL]


static func rules(state: GameState, kind: String) -> Dictionary:
	return state.estate_rules.buildings[kind]


static func begin(state: GameState) -> void:
	## When a game starts, a manor stands wherever the gentry already meet the conditions. Runs after the estates exist.
	for country: Country in state.countries.values():
		var any := false
		for province in country.provinces:
			if province.people_in("gentry") > 0.0 and problem_with_manor(state, country, province) == "":
				province.manor = 1
				any = true
		if any:
			var targets := ControlMechanic.targets_of(state, country)
			for province in country.provinces:
				if province.manor > 0:
					province.control_target = targets[province.id]
					province.control = targets[province.id]


# --- Names ---

static func name_of(state: GameState, country: Country, kind: String) -> String:
	## Every people has its own word for a manor.
	var names: Dictionary = rules(state, kind).get("names", {})
	if state.cultures.has(country.first_people):
		for speaker in PlaceNames.speakers(state, country.first_people):
			if names.has(speaker):
				return names[speaker]
	return rules(state, kind).name


static func title_of(state: GameState, country: Country, kind: String, level := 1) -> String:
	## Such as "Seigneury, level 2".
	return name_of(state, country, kind) + (", level %d" % level if kind == MANOR else "")


# --- Manors ---

static func about_level(state: GameState, level: int) -> Dictionary:
	return rules(state, MANOR).levels[level - 1]


static func top_level(state: GameState) -> int:
	return rules(state, MANOR).levels.size()


static func problem_with_manor(state: GameState, country: Country, province: Province) -> String:
	## Why the gentry would not build one here, or raise the one that stands, or "".
	var share: float = province.owners.get("gentry", 0.0)
	var numbers := rules(state, MANOR)
	var name := name_of(state, country, MANOR).to_lower()
	if not country.estates.has("gentry"):
		return "This nation has no gentry."
	if province.manor >= top_level(state):
		return "It cannot grow further."
	if province.people_in("gentry") > 0.0:
		return "" if share >= numbers.least_land else "The gentry build a %s where they own %d%% of the land. Here they own %d%%." % [name, roundi(numbers.least_land * 100.0), floori(share * 100.0)]
	if share < numbers.new_home_land:
		return "No gentry live here. Some would come and build a %s if they owned %d%% of the land. They own %d%%." % [name, roundi(numbers.new_home_land * 100.0), floori(share * 100.0)]
	return "" if newcomers(state, country, province) != null else "No gentry live here, and none elsewhere can be spared."


static func newcomers(state: GameState, country: Country, province: Province) -> Pop:
	## Gentry who could move here from the province where most of them live. They keep whoever they own, so they go
	## only where that is allowed.
	var numbers := rules(state, MANOR)
	var from: Province = null
	var most: float = numbers.settlers * 2.0 - 0.5   ## As many must stay behind.
	for other in country.provinces:
		var people := other.people_in("gentry")
		if other != province and people > most and other.occupier == "" and not state.revolts.has(other.id):
			most = people
			from = other
	var best: Pop = null
	if from != null:
		for pop in from.pops:
			if pop.pop_class == "gentry" and not pop.governs and pop.revolt == 0 and pop.size >= numbers.settlers and (best == null or pop.size > best.size) \
					and (SlaveryMechanic.is_allowed_in(state, province) or SlaveryMechanic.people_of(state, pop).is_empty()):
				best = pop
	return best


static func control(state: GameState, country: Country, province: Province) -> float:
	## Points of control a manor adds, or takes away while the gentry are discontent.
	if province.manor <= 0 or not country.estates.has("gentry"):
		return 0.0
	var points: float = about_level(state, province.manor).control
	return points if country.estates.gentry.satisfaction >= rules(state, MANOR).loyal_from else -points


static func hold(state: GameState, country: Country, targets: Dictionary, but := "") -> void:
	## targets: province id -> the control it is heading for. but: a province to leave out.
	for province in country.provinces:
		if province.manor > 0 and province.id != but:
			targets[province.id] = clampf(targets[province.id] + control(state, country, province), state.public_works.control.lowest, 1.0)


static func improves(state: GameState, province: Province) -> float:
	## Added to how keenly land is improved: the gentry with a manor see to their own part of it.
	if province.manor <= 0:
		return 0.0
	return province.owners.get("gentry", 0.0) * state.land_rules.clearing.landlord_improves * about_level(state, province.manor).improves


static func park(state: GameState, province: Province) -> float:
	## Share of the fields kept for game.
	return about_level(state, province.manor).get("park", 0.0) if province.manor > 0 else 0.0


static func militancy(state: GameState, province: Province, pop: Pop) -> Dictionary:
	if pop.pop_class != "farmers" or park(state, province) <= 0.0:
		return {}
	return {"Fields turned into a game park": rules(state, MANOR).park_militancy}


static func burn(state: GameState, province: Province, rebels: Array[Pop]) -> String:
	## Rebels have taken the province. If they are mostly farmers or enslaved, the manor burns. Returns what to tell.
	if province.manor <= 0:
		return ""
	var people := 0.0
	var haters := 0.0
	for pop in rebels:
		people += pop.size
		if pop.pop_class == "farmers" or SlaveryMechanic.is_owned(state, pop):
			haters += pop.size
	if haters <= people * 0.5:
		return ""
	province.manor -= 1
	var name := name_of(state, state.countries[province.owner], MANOR).to_lower()
	if province.manor == 0:
		return " They have burned down the %s." % name
	return " They have burned part of the %s. Level %d → %d." % [name, province.manor + 1, province.manor]


# --- Grain mills ---

static func largest_owner(province: Province) -> String:
	var best := ""
	for owner: String in province.owners:
		if best == "" or province.owners[owner] > province.owners[best]:
			best = owner
	return best


static func toll_rate(state: GameState, country: Country, owner: String) -> float:
	## Share of the worth of the grain people eat that goes to the owner of the mill.
	var tolls: Dictionary = rules(state, MILL).tolls
	return rules(state, MILL).toll_with_rights if owner == "gentry" and has_rights(state, country) else tolls.get(owner, 0.0)


static func has_rights(state: GameState, country: Country) -> bool:
	return OwnersMechanic.has(state, country, "gentry", "milling")


static func problem_with_mill(state: GameState, country: Country, province: Province, builder: String) -> String:
	## Why this estate would not build one here, or "".
	var numbers := rules(state, MILL)
	if province.mill != "":
		return "A mill stands here."
	if has_rights(state, country) and builder != "gentry":
		return "Only the gentry may build grain mills. That is their privilege."
	if not numbers.tolls.has(builder) or not country.estates.has(builder) or largest_owner(province) != builder:
		return "The estate with the most land builds the mill."
	if builder == "farmers":
		return "" if province.population() >= numbers.farmers_from else "Farmers build a common mill where %d people live." % int(numbers.farmers_from)
	var months: float = numbers.pays_back_years * 12.0
	if toll(state, country, province, toll_rate(state, country, builder)) * months >= price(state, country, province, MILL):
		return ""
	return "Too few people live here for the toll to repay the price in %d years." % int(numbers.pays_back_years)


static func toll(state: GameState, country: Country, province: Province, rate: float) -> float:
	## Coins a month. Enslaved people are fed by their owners and pay nothing.
	if province.occupier != "" or RebellionMechanic.is_held(state, province.id):
		return 0.0
	var each := rate * MarketMechanic.cost_at(state, province, {"grain": 1.0})
	var total := 0.0
	for pop in province.pops:
		if not SlaveryMechanic.is_owned(state, pop) and pop.revolt == 0:
			total += each * pop.food * pop.size
	return total


static func collect_tolls(state: GameState, country: Country) -> void:
	## Out of this month's income, for the owners who live there, or else for their class elsewhere.
	for province in country.provinces:
		province.mill_toll = 0.0
		if province.mill == "" or not country.estates.has(province.mill) or toll(state, country, province, 1.0) <= 0.0:
			continue
		var each := toll_rate(state, country, province.mill) * MarketMechanic.cost_at(state, province, {"grain": 1.0})
		for pop in province.pops:
			if not SlaveryMechanic.is_owned(state, pop) and pop.revolt == 0:
				var paid := clampf(each * pop.food, 0.0, maxf(pop.income, 0.0))
				pop.income -= paid
				province.mill_toll += paid * pop.size
		if not OwnersMechanic.pay_class(country, province, province.mill, province.mill_toll):
			country.note_money("Rent from state land", province.mill_toll)   ## Nobody of that class is left.


static func milled(state: GameState, province: Province) -> float:
	## Grain each farmer grows, next to a province where families grind by hand.
	return 1.0 + rules(state, MILL).grain if province.mill != "" else 1.0


# --- Building ---

static func price(state: GameState, country: Country, province: Province, kind: String) -> float:
	var coins: float
	if kind == MANOR:
		coins = about_level(state, mini(province.manor + 1, top_level(state))).price
	else:
		coins = rules(state, MILL).price if state.river_at.has(province.id) else rules(state, MILL).windmill_price
	return coins * country.effect("building")


static func problem(state: GameState, country: Country, province: Province, kind: String, builder: String) -> String:
	return problem_with_manor(state, country, province) if kind == MANOR else problem_with_mill(state, country, province, builder)


static func is_building(province: Province, kind: String) -> bool:
	return province.construction.any(func(project: Dictionary) -> bool: return project.job == kind)


static func best(state: GameState, country: Country, builder: String, kind: String) -> Dictionary:
	## Where this estate would build next: a manor where the gentry own most, low ones first, and a mill where most people
	## eat. Only what its purse can reach before it gives up.
	var estate: Dictionary = country.estates[builder]
	var reach: float = estate.purse + estate.get("dues", 0.0) * state.estate_rules.rules.gives_up_after_months * 0.6
	var found := {}
	var most := 0.0
	for province in country.provinces:
		if province.occupier != "" or state.revolts.has(province.id) or is_building(province, kind) or price(state, country, province, kind) > reach:
			continue
		var score: float = province.owners.get("gentry", 0.0) / (province.manor + 1.0) if kind == MANOR else province.population()
		if score > most and problem(state, country, province, kind, builder) == "":
			most = score
			found = {"province": province.id, "job": kind, "people": province.population()}
	return found


static func days(state: GameState, kind: String) -> int:
	return int(rules(state, kind).days)


static func start(state: GameState, province: Province, kind: String, builder: String) -> void:
	## Whoever calls this has already paid.
	province.construction.append({"job": kind, "days_left": days(state, kind), "estate": builder})


static func finish(state: GameState, province: Province, project: Dictionary) -> void:
	var country: Country = state.countries[province.owner]
	var first := not country.provinces.any(func(other: Province) -> bool: return other.manor > 0 if project.job == MANOR else other.mill != "")
	var text := ""
	if project.job == MILL:
		province.mill = project.estate
		text = "A grain mill of the %s now grinds in %s. Grain from each farmer there +%d%%. Its owners take a toll of %d%%." % [EstateMechanic.name_of(state, project.estate), province.name,
			roundi(rules(state, MILL).grain * 100.0), roundi(toll_rate(state, country, project.estate) * 100.0)]
	else:
		province.manor = mini(province.manor + 1, top_level(state))
		var moved := 0.0
		if province.people_in("gentry") <= 0.0:
			moved = _bring_gentry(state, country, province)
		var points := control(state, country, province) * 100.0
		text = "The gentry have finished a building in %s: %s. Control there %+d points.%s" % [province.name, title_of(state, country, MANOR, province.manor).to_lower(), roundi(points),
			" %d of them have moved there." % roundi(moved) if moved > 0.0 else ""]
	state.log_event(country.id, text, "estate_building" if first else "project", province.id)


static func _bring_gentry(state: GameState, country: Country, province: Province) -> float:
	var pop := newcomers(state, country, province)
	if pop == null:
		return 0.0
	var part := Portions.take(state, pop, rules(state, MANOR).settlers, true)
	MigrationMechanic.move(state, part, state.provinces[part.province], province)
	return part.size
