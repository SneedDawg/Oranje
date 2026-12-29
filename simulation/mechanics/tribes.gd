class_name TribeMechanic
extends RefCounted
## Tribesmen live from wild land and not from fields. Fields and towns spoil the hunting ground, so settling squeezes them until
## they move on, take up farming or rise. They feed themselves, sell furs and the like, and pay tax on that.
## The numbers are in data/tribes.json. Province.wild_fed is how many of them the land fed this month. In Province.land,
## hunted is the hunting ground they are used to, hunting the wild land set aside for them, and taught the month in which
## the teaching of farming ends.

const CLASS := "tribesmen"


static func begin(state: GameState) -> void:
	## Turns some of the Farmers of tribal peoples into Tribesmen. Runs before the fields are cut out of the woods.
	var rules: Dictionary = state.tribe_rules
	for province: Province in state.provinces.values():
		if province.owner != "" and state.countries[province.owner].society != "tribal":
			continue
		var pops: Array = province.pops.filter(func(pop: Pop) -> bool:
			return pop.pop_class == "farmers" and pop.owner == 0 and not pop.governs and pop.culture in rules.peoples)
		var farmers := province.people_in("farmers")
		var most: float = farmers
		if province.owner != "":
			most -= province.population() - farmers
		var all: float = state.land_rules.fields.people_per_province * state.land_rules.provinces[province.id].size / state.land_rules.fields.typical_size
		var changed := 0.0
		for pop: Pop in pops:
			var fields: float = (farmers - changed - pop.size) / all
			if changed + pop.size > minf(most, rules.start.share * _feeds_with(state, province, fields)):
				break
			pop.pop_class = CLASS
			pop.usual_income = 0.0
			pop.living_standard = rules.living.base
			changed += pop.size


static func people(province: Province) -> float:
	return province.people_in(CLASS)


# --- The hunting ground ---

static func feeds(state: GameState, province: Province) -> float:
	## Tribesmen its wild land can feed.
	return _feeds_with(state, province, _worked(state, province))


static func _feeds_with(state: GameState, province: Province, worked: float) -> float:
	return state.tribe_rules.ground.feeds * province.km2 / 1000.0 * province.fertility * _wild(state, worked)


static func _wild(state: GameState, worked: float) -> float:
	return clampf(1.0 - state.tribe_rules.ground.spoils * worked, 0.0, 1.0)


static func _worked(state: GameState, province: Province) -> float:
	## Share of the province under fields and towns. Nobody measures the fields of land without a state, so its Farmers count.
	var fields: float = province.land.fields
	if province.owner == "":
		fields = maxf(fields, province.people_in("farmers") / LandMechanic.per_share(state, province))
	return fields + province.land.built


static func room(state: GameState, province: Province) -> float:
	## How many more Tribesmen would find a living here.
	return maxf(0.0, feeds(state, province) * state.tribe_rules.moves.full - people(province))


static func feed(state: GameState) -> void:
	## Every month, before anyone goes to market.
	for province: Province in state.provinces.values():
		var here := people(province)
		if here <= 0.0:
			province.wild_fed = 0.0
			province.land.hunted = 0.0
			if province.treaty.is_empty():
				province.land.hunting = 0.0
			continue
		var wild := _wild(state, _worked(state, province))
		province.wild_fed = minf(here, feeds(state, province))
		if wild >= province.land.hunted:
			province.land.hunted = wild
		else:   ## Slowly the young forget how much there was.
			province.land.hunted = lerpf(province.land.hunted, wild, 1.0 / (12.0 * state.tribe_rules.ground.used_to_years))


static func own_share(province: Province) -> float:
	## Share of their food that Tribesmen find for themselves.
	return clampf(province.wild_fed / maxf(people(province), 1.0), 0.0, 1.0)


static func lost(state: GameState, province: Province) -> float:
	## Share of the hunting ground they were used to that is gone.
	return 0.0 if province.land.hunted <= 0.0 else clampf(1.0 - _wild(state, _worked(state, province)) / province.land.hunted, 0.0, 1.0)


static func fed_before(state: GameState, province: Province) -> float:
	## How many it could feed when it was as large as they are used to.
	return _feeds_with(state, province, 0.0) * province.land.hunted


# --- What they live on ---

static func sell(state: GameState, country: Country) -> void:
	## They bring what they hunt, herd and gather to market.
	for province in country.provinces:
		var goods: Dictionary = state.tribe_rules.trade.get(province.ground, {})
		var here := people(province)
		var market := state.market_at(province)
		if goods.is_empty() or here <= 0.0 or market == null:
			continue
		var each := 0.0
		for good: String in goods:
			var amount: float = goods[good] * here
			market.stock[good] += amount
			market.made[good] += amount
			each += goods[good] * MarketMechanic.price_for_makers(state, province, good) * WorkMechanic.kept_by_makers(state, market, good)
			market.note_seller(country.id, amount * market.prices[good])
		for pop in province.pops:
			if pop.pop_class == CLASS and pop.revolt == 0:
				pop.income += each


static func living(state: GameState, province: Province, pop: Pop, needed: float) -> float:
	## needed: what a whole month of food and goods would cost at market. 0 on land without a state.
	var rules: Dictionary = state.tribe_rules.living
	var plenty: float = clampf((feeds(state, province) / maxf(people(province), 1.0) - 1.0) * rules.plenty, 0.0, rules.plenty_most)
	var trade: float = 0.0 if needed <= 0.0 else minf(pop.usual_income / needed * rules.trade, rules.trade_most)
	return (rules.base + plenty + trade) * pop.food


static func militancy(state: GameState, province: Province, pop: Pop) -> Dictionary:
	## Cause -> points. A people is not angry with the state for fields that its own kin have cleared.
	if pop.pop_class != CLASS or pop.culture == state.countries[province.owner].first_people:
		return {}
	var rules: Dictionary = state.tribe_rules.anger
	var points: float = minf(lost(state, province) * rules.lost, rules.most) * (rules.kept if province.land.hunting > 0.0 else 1.0)
	return {"Hunting ground lost": points} if points >= 0.05 else {}


# --- Moving on, and taking up farming ---

static func run(state: GameState, first := 0, last := 1 << 30) -> void:
	for province: Province in state.provinces.values().slice(first, last):
		if state.revolts.has(province.id):
			continue
		var here := people(province)
		if here > 0.0:
			var fed := feeds(state, province)
			if here > fed:
				_leave_crowded_land(state, province, (here - fed) / here)
			if province.owner != "":
				_take_up_farming(state, province)
				_ask_the_state(state, province)
		if province.owner != "":
			_go_back(state, province)


static func _theirs(province: Province) -> Array:
	return province.pops.filter(func(pop: Pop) -> bool: return pop.pop_class == CLASS and pop.revolt == 0 and not pop.governs)


static func _leave_crowded_land(state: GameState, province: Province, too_many: float) -> void:
	## First to wild land next door, their own or without a state. Failing that they farm, or work for wages.
	var to: Province = null
	var most: float = state.rules.pops.fewest_move
	for id in province.neighbours:
		var place: Province = state.provinces.get(id)
		if place == null or place.owner != "" and place.owner != province.owner or state.revolts.has(id):
			continue
		var free := room(state, place)
		if free > most:
			most = free
			to = place
	for pop: Pop in _theirs(province):
		var going := Portions.how_many(state, pop, too_many * state.tribe_rules.moves.crowded)
		if going <= 0.0:
			continue
		if to != null and most >= going:
			most -= going
			var part := Portions.take(state, pop, going, true)
			if to.owner != province.owner:
				MigrationMechanic.note_movement(state, province.owner, "left", part.culture, going)
			MigrationMechanic.move(state, part, province, to)
			continue
		_change(state, Portions.take(state, pop, going), "farmers" if province.owner == "" or _free_fields(state, province) >= going else "labourers")


static func _free_fields(state: GameState, province: Province) -> float:
	var hands := LandMechanic.farm_hands(state, province)
	return LandMechanic.room(state, province) - hands.working - hands.idle


static func _change(state: GameState, pop: Pop, pop_class: String) -> void:
	ExpectationMechanic.change_class(state, pop, pop_class)
	pop.job = ""


static func _take_up_farming(state: GameState, province: Province) -> void:
	var rules: Dictionary = state.tribe_rules.moves
	var free := _free_fields(state, province)
	if free < state.rules.pops.fewest_move:
		return
	var country: Country = state.countries[province.owner]
	var farmers := SettlingMechanic._farmers_live(province)
	var speed: float = rules.farming_yearly / 12.0 * country.effect("change_class")
	if not StateWorksMechanic.served(state, province, "mission").is_empty() or not StateWorksMechanic.served(state, province, "school").is_empty():
		speed *= rules.mission
	if is_taught(state, province):
		speed *= rules.taught
	if country.society == "tribal":
		speed *= rules.tribal
	for pop: Pop in _theirs(province):
		var better: float = farmers / maxf(pop.living_standard, 0.1) - 1.0
		if better < rules.better_by or not CasteMechanic.may_enter(state, country.id, pop.culture, CLASS, "farmers"):
			continue
		var going := minf(free, Portions.how_many(state, pop, speed * minf(better, 1.0)))
		if going >= 1.0:
			free -= going
			_change(state, Portions.take(state, pop, going), "farmers")


static func _go_back(state: GameState, province: Province) -> void:
	## Farmers of a tribal people who have no fields go back to the wild land while it has room.
	var free := -1.0
	for pop: Pop in province.pops.duplicate():
		if pop.pop_class != "farmers" or pop.job != "" or pop.owner != 0 or pop.revolt != 0 or pop.governs or pop.crew_share > 0.5 \
				or not pop.culture in state.tribe_rules.peoples:
			continue
		if free < 0.0:
			free = room(state, province)
		var going := minf(free, Portions.how_many(state, pop, state.tribe_rules.moves.back_monthly))
		if going >= 1.0:
			free -= going
			_change(state, Portions.take(state, pop, going), CLASS)


static func is_taught(state: GameState, province: Province) -> bool:
	return province.land.taught > PoliticsMechanic.months(state)


# --- The card ---

static func _ask_the_state(state: GameState, province: Province) -> void:
	var rules: Dictionary = state.tribe_rules.card
	if people(province) < rules.people or province.land.hunting > 0.0 or is_taught(state, province) or lost(state, province) < rules.lost \
			or feeds(state, province) > people(province) * 1.1:
		return
	var country: Country = state.countries[province.owner]
	for key: String in country.last_events:
		if key.begins_with("hunting_ground") and PoliticsMechanic.months(state) - country.last_events[key] < rules.again_years * 12:
			return
	if not country.event.is_empty() or not country.urgent.is_empty():
		return
	ask(state, province)


static func ask(state: GameState, province: Province) -> void:
	var most: Pop = null
	for pop: Pop in _theirs(province):
		if most == null or pop.size > most.size:
			most = pop
	if most != null:
		EventMechanic.fire(state, state.countries[province.owner], "hunting_ground", most.culture, province.id,
			{"before": roundi(fed_before(state, province)), "after": roundi(feeds(state, province))})


static func problem_with(state: GameState, country: Country, province: Province, choice: String) -> String:
	if province.owner != country.id:
		return "%s is no longer yours." % province.name
	if choice == "teach" and country.treasury < teaching_cost(state, province):
		return "You need %d coins." % roundi(teaching_cost(state, province))
	return ""


static func teaching_cost(state: GameState, province: Province) -> float:
	return people(province) * state.tribe_rules.card.coins


static func answer(state: GameState, country: Country, province: Province, choice: String) -> void:
	if problem_with(state, country, province, choice) != "":
		return
	if choice == "reserve":
		province.land.hunting = LandMechanic.left_to_clear(state, province)
	elif choice == "teach":
		country.note_money("Teaching Tribesmen to farm", -teaching_cost(state, province))
		province.land.taught = float(PoliticsMechanic.months(state) + int(state.tribe_rules.card.taught_years * 12))


static func answer_lines(state: GameState, country: Country, province: Province, choice: String) -> PackedStringArray:
	var result := PackedStringArray()
	if choice == "reserve":
		var left := LandMechanic.left_to_clear(state, province)
		result.append("No new fields in %s. Land left to clear -100%%. %d%% → 0%% of the province." % [province.name, roundi(left * 100.0)])
		var points: float = minf(lost(state, province) * state.tribe_rules.anger.lost, state.tribe_rules.anger.most)
		result.append("Militancy of the Tribesmen there over lost hunting ground -%d%%. %.1f → %.1f." % [roundi((1.0 - state.tribe_rules.anger.kept) * 100.0), points, points * state.tribe_rules.anger.kept])
	elif choice == "teach":
		var times: float = state.tribe_rules.moves.taught
		result.append("Costs %d coins. Treasury %d → %d." % [roundi(teaching_cost(state, province)), roundi(country.treasury), roundi(country.treasury - teaching_cost(state, province))])
		result.append("Tribesmen in %s take up farming %d%% faster for %d years." % [province.name, roundi((times - 1.0) * 100.0), int(state.tribe_rules.card.taught_years)])
	return result


# --- Clans from over the sea ---

static func home_for_clan(state: GameState, country: Country, clan: float) -> Province:
	## Where the wild land has room for all of them, best of all on ground they like. null if nowhere has.
	var best: Province = null
	var most := 0.0
	for province in country.provinces:
		if province.occupier != "" or state.revolts.has(province.id) or province.factor != "":
			continue
		var free := room(state, province)
		if free < clan:
			continue
		var weight: float = free * state.tribe_rules.clans.likes.get(province.ground, 1.0)
		if weight > most:
			most = weight
			best = province
	return best


static func land_clan(state: GameState, country: Country, culture: String, clan: float) -> Province:
	## A whole clan arrives together and keeps living as it did.
	var home := home_for_clan(state, country, clan)
	if home == null:
		return null
	var names: Array = state.tribe_rules.clans.names
	var pop := state.add_pop(culture, Genes.vary(state, state.cultures[culture].genes), CLASS, home.id, clan)
	pop.usual_income = 0.0
	pop.living_standard = state.tribe_rules.living.base
	pop.expected = ExpectationMechanic.from_living(state, pop.living_standard)
	InstitutionMechanic.bring(state, clan, home, InstitutionMechanic.from_ships(state))
	RecordsMechanic.count_landing(state, home, clan)
	MigrationMechanic.note_movement(state, country.id, "by_ship", culture, clan)
	state.log_event(country.id, "Clan %s has come over the sea: %d %s Tribesmen. They have settled on the wild land of %s." % [names[state.clans_landed % names.size()], roundi(clan),
		state.cultures[culture].name, home.name], "settling", home.id, culture)
	state.clans_landed += 1
	return home


# --- Words ---

static func text(state: GameState, province: Province) -> String:
	## One or two sentences for the province panel, or "".
	var here := people(province)
	if here <= 0.0:
		return ""
	var gone := lost(state, province)
	var now := feeds(state, province)
	var result := "Hunting ground: feeds %d Tribesmen. %d live here." % [roundi(now), roundi(here)]
	if gone >= 0.01:
		result = "Hunting ground -%d%% from fields and towns. It feeds %d → %d Tribesmen. %d live here." % [roundi(gone * 100.0), roundi(fed_before(state, province)), roundi(now), roundi(here)]
	if province.land.hunting > 0.0:
		result += " %d%% of the province is set aside for hunting." % roundi(province.land.hunting * 100.0)
	return result
