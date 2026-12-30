class_name RevoltMechanic
extends RefCounted
## Very angry people rise. First they gather, which gives the state some weeks of warning. Then part of them take up
## arms as units of their own and the rest stop work. Soldiers fight them day by day in BattleMechanic. Where there are
## no soldiers, the rebels are weighed each month against the gentry and calm people. See "revolts" in rules.json.
## Rebels who win hold their province. What that is worth to them is in RebellionMechanic.
##
## A rebel unit belongs to no country. Its country is "rising_" and the id of the rising.

const SIDE := "rising_"


static func run(state: GameState) -> void:
	for id: String in state.revolts.keys():
		var revolt: Revolt = state.revolts[id]
		var province: Province = state.provinces[id]
		if revolt.country == "" and province.owner != "":   ## From a save made before rebels had armies.
			revolt.country = province.owner
			_arm(state, province, revolt, rebels_in(state, province))
		if revolt.country != province.owner or revolt.held and province.occupier != "":
			drop(state, province)
		elif revolt.gathering > 0:
			_look_again(state, province, revolt)
		elif not revolt.beaten:
			_fight(state, province)
	RebellionMechanic.run(state)
	RebelMarchMechanic.run(state)
	for country: Country in state.countries.values():
		if country.provinces.is_empty():
			continue
		_estates_rise(state, country)
		var context := {}   ## Worked out once for a country, and only if somebody there is angry enough.
		for province: Province in country.provinces.duplicate():
			if may_rise(state, province):
				_maybe_rise(state, country, province, context)


static func run_day(state: GameState) -> void:
	RebelMarchMechanic.run_day(state)
	for id: String in state.revolts.keys():
		var revolt: Revolt = state.revolts[id]
		if revolt.gathering > 0:
			revolt.gathering -= 1
			if revolt.gathering == 0:
				_break_out(state, state.provinces[id], revolt)


static func kind_name(state: GameState, revolt: Revolt) -> String:
	return state.revolt_rules.kinds[revolt.kind].name


static func rebels_in(state: GameState, province: Province) -> Array[Pop]:
	## Those who stay at home but support the rising. While it is only gathering, those who would join it now.
	if not state.revolts.has(province.id):
		return []
	var revolt: Revolt = state.revolts[province.id]
	if revolt.gathering > 0:
		return _would_join(state, province, revolt)
	return province.pops.filter(func(pop: Pop) -> bool: return pop.revolt == revolt.id)


static func bands(state: GameState, revolt: Revolt) -> Array[ArmyUnit]:
	return state.units_of(SIDE + str(revolt.id))


static func bands_at_home(state: GameState, revolt: Revolt) -> Array[ArmyUnit]:
	## Without those who are fighting for another province. See RebelMarchMechanic.
	return bands(state, revolt).filter(func(unit: ArmyUnit) -> bool: return unit.province() == revolt.province)


static func is_enough(units: Array) -> bool:
	## A handful of men is no army.
	return FortMechanic.men_in(units) >= 10.0


static func men_in_arms(state: GameState, revolt: Revolt) -> float:
	var men := 0.0
	for unit in bands(state, revolt):
		men += unit.pop.size
	return men


static func people_behind(state: GameState, province: Province) -> float:
	## Everyone who takes part, armed or not.
	return people_in(rebels_in(state, province)) + men_in_arms(state, state.revolts[province.id])


static func people_in(pops: Array[Pop]) -> float:
	var people := 0.0
	for pop in pops:
		people += pop.size
	return people


# --- Rebels as a side in battle ---

static func is_rising(country: String) -> bool:
	return country.begins_with(SIDE)


static func rising_of(state: GameState, country: String) -> Revolt:
	for revolt: Revolt in state.revolts.values():
		if SIDE + str(revolt.id) == country:
			return revolt
	return null


static func opposes(state: GameState, a: String, b: String) -> bool:
	## Rebels fight only the state they rose against.
	var revolt := rising_of(state, a if is_rising(a) else b)
	return revolt != null and revolt.country == (b if is_rising(a) else a)


static func in_arms(state: GameState, country: String) -> Array[Province]:
	## Provinces of a country where rebels are fighting now.
	var result: Array[Province] = []
	for id: String in state.revolts:
		var revolt: Revolt = state.revolts[id]
		if revolt.country == country and revolt.gathering == 0 and not revolt.beaten:
			result.append(state.provinces[id])
	return result


static func holds_ground(state: GameState, unit: ArmyUnit, province: Province) -> bool:
	## Who gets the good of hills and woods. Rebels were there first.
	if state.revolts.has(province.id) and state.revolts[province.id].gathering == 0:
		return is_rising(unit.country)
	return WarMechanic.holder(province) == unit.country


# --- Beginning ---

static func may_rise(state: GameState, province: Province) -> bool:
	return province.owner != "" and province.occupier == "" and not state.revolts.has(province.id) and PoliticsMechanic.months(state) >= province.quiet_until


static func _maybe_rise(state: GameState, country: Country, province: Province, context: Dictionary) -> void:
	## The enslaved and the free rise apart. Free people of every cause rise together, for the cause that weighs most.
	var rules: Dictionary = state.rules.revolts
	var angry := {false: 0.0, true: 0.0}   ## Owned or not -> people.
	var aware := {false: 0.0, true: 0.0}
	for pop in province.pops:
		if pop.militancy >= rules.militancy and not WaysMechanic.refuses_weapons(state, pop):
			var owned := SlaveryMechanic.is_owned(state, pop)
			angry[owned] += pop.size
			aware[owned] += pop.size * pop.consciousness
	var free := 0.0
	for pop in province.pops:
		free += 0.0 if SlaveryMechanic.is_owned(state, pop) else pop.size
	for owned: bool in angry:
		if angry[owned] < rules.min_people or not owned and angry[owned] < free * rules.min_share:
			continue
		if context.is_empty():
			context.merge(PoliticsMechanic.context(state, country.id))
		var kind := "slave" if owned else main_cause(state, context, province)
		var planning: float = 0.5 + aware[owned] / angry[owned] / 5.0
		var call := {} if owned else SympathyMechanic.calling(state, context, province)
		var like: Revolt = call.get("revolt")
		var spreads := 1.0
		if like != null:   ## They take up the cause of the rebels next door, whatever else angers them.
			kind = like.kind
			spreads += state.revolt_rules.sympathy.spreads * call.share
		if state.rng.randf() < monthly_chance(state, country, province, kind) * spreads * planning * country.effect("risings") * UnrestMechanic.restraint(state, province, angry[owned]):
			gather(state, province, kind, {}, like.classes if like != null else [], like)
			return


static func main_cause(state: GameState, context: Dictionary, province: Province) -> String:
	## What weighs most with the angriest free people here. A cause that was sparked lately counts for more.
	var sums := {}
	for pop in province.pops:
		if pop.militancy < state.rules.revolts.joins_above or SlaveryMechanic.is_owned(state, pop):
			continue
		var parts := UnrestMechanic.by_kind(state, context, UnrestMechanic.causes(state, context, pop))
		for kind: String in parts:
			sums[kind] = sums.get(kind, 0.0) + parts[kind] * pop.size
	var best := "hunger"
	var most := 0.0
	for kind: String in sums:
		var weight: float = sums[kind] * (state.revolt_rules.rules.spark_weighs if is_sparked(state, context.country, province, kind) else 1.0)
		if weight > most:
			most = weight
			best = kind
	return best


static func _estates_rise(state: GameState, country: Country) -> void:
	## Rich people are seldom militant. A strong estate rises when it is unsatisfied, for its own place or for the old order.
	var rules: Dictionary = state.revolt_rules.rules
	var old: Dictionary = country.old_order
	if not old.is_empty() and PoliticsMechanic.months(state) - old.since > rules.restoration_years * 12:
		country.old_order = {}
		old = {}
	for id: String in country.estates:
		var estate: Dictionary = country.estates[id]
		if estate.power < rules.estate_power:
			continue
		var kind := ""
		if not old.is_empty() and id in old.lost_by and estate.satisfaction < rules.restoration_below:
			kind = "restoration"
		elif estate.satisfaction < rules.estate_below:
			kind = "estate"
		if kind == "" or state.rng.randf() >= monthly_chance(state, country, null, kind) * country.effect("risings"):
			continue
		var best: Province = null
		for province in country.provinces:
			if may_rise(state, province) and province.people_in(id) >= state.rules.revolts.min_people and (best == null or province.people_in(id) > best.people_in(id)):
				best = province
		if best != null:
			gather(state, best, kind, {}, [id])
			return


# --- Sparks ---

static func spark(state: GameState, country: Country, kind: String, culture := "") -> void:
	## Something has happened that makes this kind of revolt much likelier for a year.
	## culture: only where that people lives, for national revolts.
	if kind == "national" and (culture == "" or culture == country.first_people):
		return
	country.sparks[kind] = PoliticsMechanic.months(state) + int(state.revolt_rules.rules.spark_months)


static func spark_all(state: GameState, country: Country) -> void:
	## A lost war encourages everyone who was angry already.
	for kind: String in state.revolt_rules.kinds:
		country.sparks[kind] = PoliticsMechanic.months(state) + int(state.revolt_rules.rules.spark_months)


static func is_sparked(state: GameState, country: Country, province: Province, kind: String) -> bool:
	var now := PoliticsMechanic.months(state)
	return country.sparks.get(kind, 0) > now or kind == "hunger" and province != null and province.sparked_until > now


static func monthly_chance(state: GameState, country: Country, province: Province, kind: String) -> float:
	var rules: Dictionary = state.revolt_rules.slave if kind == "slave" else state.revolt_rules.rules
	return 1.0 - pow(1.0 - (rules.spark_yearly if is_sparked(state, country, province, kind) else rules.quiet_yearly), 1.0 / 12.0)


# --- Who joins, and what they want ---

static func _would_join(state: GameState, province: Province, revolt: Revolt) -> Array[Pop]:
	return province.pops.filter(func(pop: Pop) -> bool: return _joins(state, revolt, pop) and not WaysMechanic.refuses_weapons(state, pop))


static func _joins(state: GameState, revolt: Revolt, pop: Pop) -> bool:
	## Classes are those behind a revolt of the estates. They join however calm they are.
	if pop.pop_class in revolt.classes:
		return true
	if SlaveryMechanic.is_owned(state, pop) != (revolt.kind == "slave") or pop.militancy < state.rules.revolts.joins_above:
		return false
	match revolt.kind:
		"religious":
			return pop.faith != state.countries[revolt.country].faith
		"zealot":
			return pop.faith == state.countries[revolt.country].faith
		"national":
			return pop.culture == revolt.culture
		"land":
			return pop.pop_class in ["farmers", "labourers", "tribesmen"]
		"estate", "restoration":
			return false
	return true


static func fellows(revolt: Revolt, pop: Pop) -> bool:
	## People elsewhere who share its faith or its nation.
	return revolt.kind == "religious" and pop.faith == revolt.faith or revolt.kind == "national" and pop.culture == revolt.culture


static func gather(state: GameState, province: Province, kind: String, demand := {}, classes := [], like: Revolt = null) -> Revolt:
	## The warning. like: a revolt next door whose cause they take up. The people still work, and the state has some weeks to send soldiers or give way.
	var revolt := _new_revolt(state, province, kind, demand, classes, like)
	revolt.gathering = int(state.rules.revolts.warning_days)
	state.log_event(province.owner, "%s in %s is being prepared. About %d people are behind it. They want %s. In %d days about %d of them will take up arms. %d soldiers standing there by then will prevent it." % [
		kind_name(state, revolt), province.name, roundi(people_behind(state, province)), demand_text(state, revolt.demand), revolt.gathering,
		roundi(would_arm(state, province)), men_to_prevent(state, province)], "rising_warning", province.id)
	return revolt


static func begin(state: GameState, province: Province, kind: String, demand := {}, classes := []) -> Revolt:
	## A rising at once, without a warning.
	var revolt := _new_revolt(state, province, kind, demand, classes)
	_rise(state, province, revolt)
	return revolt


static func _new_revolt(state: GameState, province: Province, kind: String, demand: Dictionary, classes: Array, like: Revolt = null) -> Revolt:
	var revolt := Revolt.new()
	revolt.id = state.new_revolt_id()
	revolt.province = province.id
	revolt.country = province.owner
	revolt.kind = kind
	revolt.classes = classes.duplicate()
	var angry := province.pops.filter(func(pop: Pop) -> bool:
		return pop.militancy >= state.rules.revolts.joins_above and not SlaveryMechanic.is_owned(state, pop))
	if like != null:
		revolt.culture = like.culture
		revolt.faith = like.faith
	elif kind == "national":
		var people := {}
		for pop: Pop in angry:
			if UnrestMechanic.gap_to_first(state, state.countries[province.owner], pop):
				people[pop.culture] = people.get(pop.culture, 0.0) + pop.size
		revolt.culture = FaithMechanic.largest(people)
		if revolt.culture == "":   ## Its own first people cannot leave it.
			revolt.kind = "rights"
	elif kind == "religious":
		var others: Array[Pop] = []
		others.assign(angry.filter(func(pop: Pop) -> bool: return pop.faith != state.countries[province.owner].faith))
		revolt.faith = FaithMechanic.largest(FaithMechanic.followers(others))
	if demand.is_empty() and like != null and like.demand.asks == "leave" and like.kind != "national":
		demand = like.demand.duplicate()
	revolt.demand = _demand_of(state, province, revolt, _would_join(state, province, revolt)) if demand.is_empty() else demand
	state.revolts[province.id] = revolt
	return revolt


static func would_arm(state: GameState, province: Province) -> float:
	return people_in(rebels_in(state, province)) * state.rules.revolts.arms_share


static func men_to_prevent(state: GameState, province: Province) -> int:
	## Soldiers who must stand in the province when a rising is due, rounded up to 50.
	var rules: Dictionary = state.rules.revolts
	return maxi(int(rules.prevented_by_least), ceili(would_arm(state, province) * rules.prevented_by / 50.0) * 50)


static func soldiers_in(state: GameState, province: Province) -> float:
	## The state's own soldiers who are ready to fight there.
	var men := 0.0
	for unit in state.units_in(province.id):
		if unit.country == province.owner and not unit.at_sea and unit.mustering == 0 and not unit.retreating and ArmyMechanic.kind(state, unit).category == "soldiers":
			men += unit.pop.size
	return men


static func _look_again(state: GameState, province: Province, revolt: Revolt) -> bool:
	## Whether a rising that is being prepared still has a cause and enough people.
	var people := rebels_in(state, province)
	if people_in(people) >= state.rules.revolts.min_people and not _is_met(state, province, revolt, people):
		return true
	_tell(state, province, "The people of %s have given up their plans for a rising." % province.name)
	_end(state, province, state.rules.revolts.quiet_months_if_prevented)
	return false


static func _break_out(state: GameState, province: Province, revolt: Revolt) -> void:
	revolt.gathering = 1   ## So that rebels_in still asks who would join.
	if revolt.country != province.owner:
		drop(state, province)
		return
	if not _look_again(state, province, revolt):
		return
	if soldiers_in(state, province) >= men_to_prevent(state, province):
		_tell(state, province, "The soldiers in %s have prevented a rising. The people there are still angry." % province.name)
		_end(state, province, state.rules.revolts.quiet_months_if_prevented)
		return
	_rise(state, province, revolt)


static func _rise(state: GameState, province: Province, revolt: Revolt) -> void:
	revolt.gathering = 0
	var joined := _would_join(state, province, revolt)
	for pop in joined:
		pop.revolt = revolt.id
	var people := people_in(joined)
	_arm(state, province, revolt, joined)
	if revolt.kind == "slave":
		_lay_waste(state, province, revolt)
	UnrestMechanic.spread_news(state, province, revolt.kind == "slave")
	var context := PoliticsMechanic.context(state, revolt.country)
	for other: Province in state.provinces_of(revolt.country):   ## A faith and a people hear of it everywhere, others next door.
		for pop in other.pops:
			if pop.revolt == 0 and not SlaveryMechanic.is_owned(state, pop) and (fellows(revolt, pop) or other.id in province.neighbours and SympathyMechanic.backs(state, context, revolt, pop)):
				UnrestMechanic.stir(pop, state.revolt_rules.rules.fellows_anger)
	var great: bool = revolt.kind == "slave" and (in_arms(state, revolt.country).size() > 1 or province.id == state.countries[revolt.country].capital)
	_tell(state, province, "%s in %s. %d people have risen, and %d of them have taken up arms. They want %s." % [kind_name(state, revolt), province.name, roundi(people),
		roundi(men_in_arms(state, revolt)), demand_text(state, revolt.demand)] + (" " + damage_text(revolt.damage) if revolt.kind == "slave" else ""), "rising_spreads" if great else "rising")
	if revolt.kind == "slave":
		for id in province.neighbours:   ## They have planned it together.
			var next: Province = state.provinces[id]
			if next.owner == revolt.country and next.occupier == "" and not state.revolts.has(id) and _angry_enslaved(state, next) >= state.revolt_rules.slave.spreads_from:
				begin(state, next, "slave")


static func _angry_enslaved(state: GameState, province: Province) -> float:
	var people := 0.0
	for pop in province.pops:
		if SlaveryMechanic.is_owned(state, pop) and pop.militancy >= state.rules.revolts.joins_above and not WaysMechanic.refuses_weapons(state, pop):
			people += pop.size
	return people


static func _lay_waste(state: GameState, province: Province, revolt: Revolt) -> void:
	## Whatever becomes of a slave revolt, workshops, cane and stores have burned.
	var rules: Dictionary = state.revolt_rules.slave
	var country: Country = state.countries[province.owner]
	var damage := {"works": 0, "fields": 0, "coins": 0.0}
	for job: String in province.slots:
		if state.jobs[job].building == "works" and province.slots[job] > 0:
			var burned := ceili(province.slots[job] * rules.works)
			WorksOwnerMechanic.lose_levels(province, job, burned)
			damage.works += burned
			damage.coins += burned * BuildingMechanic.cost(state, job, country, province)
	var room := LandMechanic.room(state, province)
	var lost: float = province.land.fields * rules.fields
	province.land.fields -= lost
	province.land.scrub += lost
	province.land.improved = minf(province.land.improved * (1.0 - rules.improved), province.land.fields)
	damage.fields = roundi(room - LandMechanic.room(state, province))
	damage.coins += damage.fields * state.land_rules.works.coins_per_place
	var market := state.market_at(province)
	var share: float = province.population() / maxf(MarketAreaMechanic.people_of(market), 1.0) * rules.stores
	for good: String in market.stock:
		var gone: float = market.stock[good] * share
		market.stock[good] -= gone
		damage.coins += gone * market.prices[good]
	for pop in province.pops:
		if pop.pop_class == "gentry":
			damage.coins += pop.savings * rules.savings * pop.size
			pop.savings *= 1.0 - rules.savings
	revolt.damage = damage


static func damage_text(damage: Dictionary) -> String:
	var works := "%d workshops" % damage.works if damage.works != 1 else "1 workshop"
	return "They burned %sfields for %d farmers. With stores and money, about %d coins are lost." % [works + " and " if damage.works > 0 else "", damage.fields, roundi(damage.coins)]


static func _arm(state: GameState, province: Province, revolt: Revolt, joined: Array[Pop]) -> void:
	## Takes part of the rebels out of their pops and forms units. People of one kind stand together.
	var rules: Dictionary = state.rules.revolts
	var groups := {}   ## kind of people -> the pop that holds their fighters
	for pop: Pop in joined.duplicate():
		var men: float = pop.size * rules.arms_share
		if men <= 0.0:
			continue
		var fighters := state.add_pop(pop.culture, pop.genes, pop.pop_class, province.id, 0.0)
		province.pops.erase(fighters)
		pop.split_off(men, fighters)
		fighters.job = ""
		var key := "%s %s %s %s %s %s" % [pop.faith, pop.culture, pop.pop_class, pop.owner != 0, pop.way, pop.came_from]   ## People of several owners fight side by side.
		if groups.has(key):
			Looks.join(state, groups[key], fighters, men)
			groups[key].absorb(fighters, men)
		else:
			groups[key] = fighters
	var fighters: Array[Pop] = []
	fighters.assign(groups.values())
	var in_a_band := maxf(state.rules.armies.men, people_in(fighters) / rules.most_bands)
	fighters.sort_custom(func(a: Pop, b: Pop) -> bool: return a.size > b.size if a.size != b.size else a.id < b.id)
	var number := 0
	for group in fighters:
		if group.size < rules.least_in_band and number > 0:
			province.pops.append(group)   ## Too few for a band of their own. They stay at home.
			continue
		var count := ceili(group.size / in_a_band)
		var each := group.size / count
		for i in count:
			var men := group
			if i < count - 1:
				men = state.add_pop(group.culture, group.genes, group.pop_class, province.id, 0.0)
				province.pops.erase(men)
				group.split_off(each, men)
			number += 1
			var unit := ArmyUnit.new()
			unit.id = state.new_unit_id()
			unit.type = "rebels"
			unit.name = "Rebels of %s %d" % [province.name, number]
			unit.country = SIDE + str(revolt.id)
			unit.home = province.id
			unit.pop = men
			men.unit = unit.id
			state.units[unit.id] = unit
			RecordsMechanic.note_change(state, province.owner, "People who took up arms as rebels", -men.size)
			_equip(state, unit)


static func _equip(state: GameState, unit: ArmyUnit) -> void:
	## They live off their own province and carry what weapons they could find.
	unit.pop.food = 1.0
	unit.paid = 1.0
	unit.weapons = state.rules.revolts.rebel_weapons
	unit.gunpowder = unit.weapons
	unit.supply = unit.weapons


static func _send_home(state: GameState, province: Province, revolt: Revolt) -> void:
	## Those who took up arms in another province go back there, and to the revolt there if it still lasts.
	for unit in bands(state, revolt):
		var place := province
		if unit.home != "" and unit.home != province.id and state.provinces[unit.home].owner == province.owner:
			place = state.provinces[unit.home]
			unit.pop.militancy = minf(unit.pop.militancy, state.rules.revolts.militancy_after_defeat)
			unit.pop.revolt = state.revolts[place.id].id if RebelMarchMechanic.has_home(state, revolt, unit) else 0
		unit.pop.unit = 0
		unit.pop.job = ""
		unit.pop.province = place.id
		place.pops.append(unit.pop)
		RecordsMechanic.note_change(state, place.owner, "Rebels who went home", unit.pop.size)
		state.units.erase(unit.id)


static func _demand_of(state: GameState, province: Province, revolt: Revolt, rebels: Array[Pop]) -> Dictionary:
	## What would remove the cause they rise for, if the state could do it.
	var country: Country = state.countries[province.owner]
	var by_class := {}
	for pop in rebels:
		by_class[pop.pop_class] = by_class.get(pop.pop_class, 0.0) + pop.size
	var most := FaithMechanic.largest(by_class)   ## The class with the most people among them.
	var bread := {"asks": "bread"}
	if revolt.kind in ["rights", "land", "hunger"] and NationMechanic.is_neglected(state, province):
		return {"asks": "leave", "to": "", "culture": ""}
	match revolt.kind:
		"slave":
			return {"asks": "freedom"}
		"religious":
			return {"asks": "law", "kind": "faith", "law": "free"} if country.faith_law != "free" else bread
		"zealot":
			return {"asks": "law", "kind": "faith", "law": "one"} if country.faith_law != "one" else bread
		"national":
			var majority := _majority_among(state, country, province, rebels)
			if not majority.is_empty():
				return majority
			var theirs := 0.0
			for pop in province.pops:
				theirs += pop.size if pop.culture == revolt.culture else 0.0
			if theirs < province.population() * state.revolt_rules.rules.leave_share:   ## Too few to take the province with them.
				var law := _better_standing(state, country, revolt.culture)
				if law.is_empty():
					law = _best_law(state, country, rebels, ["national"])
				return bread if law.is_empty() else law
			return {"asks": "leave", "to": nation_of(state, revolt.culture, province), "culture": revolt.culture}
		"estate":
			return _estate_demand(state, country, revolt.classes[0])
		"restoration":
			return country.old_order.demand.duplicate(true)
		"land":
			if large_owners(province) >= state.revolt_rules.rules.divide_from:
				return {"asks": "divide"}
			var law := _best_law(state, country, rebels, ["land"])
			return bread if law.is_empty() else law
		"rights":
			var majority := _majority_among(state, country, province, rebels)
			if not majority.is_empty():
				return majority
			var law := _best_law(state, country, rebels, ["rights", "national"])
			var seats := AssemblyMechanic.seats_for(state, country, most) if most != "" else ""
			if seats != "" and law.get("gain", 0.0) < _no_say(state, rebels):
				return {"asks": "seats", "seats": seats}
			return bread if law.is_empty() else law
	var cut := PoliticsMechanic.tax_cut(state, country, most) if most != "" else {}
	if not cut.is_empty() and UnrestMechanic.tax_points(state, country.tax_on(most)) > _want(state, rebels):
		return cut
	return bread


static func _no_say(state: GameState, rebels: Array[Pop]) -> float:
	var sum := 0.0
	for pop in rebels:
		sum += maxf(0.0, pop.consciousness - state.revolt_rules.rules.no_say_above) * state.revolt_rules.rules.no_say * pop.size
	return sum / maxf(people_in(rebels), 1.0)


static func _want(state: GameState, rebels: Array[Pop]) -> float:
	## Average militancy from hunger and from living worse than they expect.
	var rules: Dictionary = state.rules.unrest
	var sum := 0.0
	for pop in rebels:
		sum += (maxf(0.0, ExpectationMechanic.militancy(state, pop)) + (1.0 - pop.food) * rules.hunger) * pop.size
	return sum / maxf(people_in(rebels), 1.0)


static func _best_law(state: GameState, country: Country, rebels: Array[Pop], causes: Array) -> Dictionary:
	## The change of law that would calm them most, or empty.
	var facts := PoliticsMechanic.context(state, country.id)
	var best := {}
	var most := 0.0
	for kind: String in state.laws.menu:
		if not state.laws.menu[kind].get("cause", "rights") in causes or state.laws.menu[kind].get("calm", false) or not PoliticsMechanic.matters(state, country, kind) or PoliticsMechanic.is_by_order(state, kind):
			continue
		var now := PoliticsMechanic.current(state, country, kind)
		for law: String in PoliticsMechanic.choices(state, country, kind):
			var gain := 0.0
			for pop in rebels:
				gain += pop.size * (PoliticsMechanic.view(state, facts, kind, pop, law) - PoliticsMechanic.view(state, facts, kind, pop, now))
			gain *= state.rules.unrest.law / maxf(people_in(rebels), 1.0)
			if gain > most and gain >= state.revolt_rules.rules.law_gain:
				most = gain
				best = {"asks": "law", "kind": kind, "law": law, "gain": gain}
	return best


static func _estate_demand(state: GameState, country: Country, id: String) -> Dictionary:
	## A privilege it does not have, and a lower tax.
	var demand := {"asks": "estate", "estate": id, "privilege": "", "rate": country.tax_on(id)}
	var cut := PoliticsMechanic.tax_cut(state, country, id)
	if not cut.is_empty():
		demand.rate = cut.rate
	for privilege: String in state.estate_rules.estates[id].privileges:
		if not country.estates[id].privileges.has(privilege) and not state.estate_rules.estates[id].privileges[privilege].has("law"):
			demand.privilege = privilege
			break
	return demand


static func nation_of(state: GameState, culture: String, province: Province) -> String:
	## The nation nearby that a people would join: one that puts it first, or else one that puts its close kin first. Empty if there is none.
	var kin := ""
	for country: Country in state.countries.values():
		if country.id == province.owner or country.first_people == "" or country.provinces.is_empty():
			continue
		if country.first_people != culture and (kin != "" or not MigrationMechanic.is_kindred(state, country, culture, state.rules.castes.close_distance)):
			continue
		if not NationMechanic.accepts(state, country.id, province.owner, [province]):
			continue
		if country.first_people == culture:
			return country.id
		kin = country.id
	return kin


static func large_owners(province: Province) -> float:
	## Share of the land there that gentry and merchants hold.
	return province.owners.get("gentry", 0.0) + province.owners.get("merchants", 0.0)


static func _better_standing(state: GameState, country: Country, culture: String) -> Dictionary:
	## The next law of peoples under which they would be less angry, or empty.
	var now := StandingMechanic.points(state, country, StandingMechanic.of(state, country.id, culture))
	var settings := PoliticsMechanic.choices(state, country, "peoples")
	for law: String in settings.slice(settings.find(country.peoples_law) + 1):
		var then := StandingMechanic.under(state, country, culture, country.first_people, law, country.exceptions)
		if StandingMechanic.points(state, country, then, law) < now:
			return {"asks": "law", "kind": "peoples", "law": law}
	return {}


static func _majority_among(state: GameState, country: Country, province: Province, rebels: Array[Pop]) -> Dictionary:
	## Most of a nation wants the state for itself once it has asked for it and been refused.
	var people := {}
	for pop in rebels:
		people[pop.culture] = people.get(pop.culture, 0.0) + pop.size
	for culture: String in people:
		if people[culture] <= people_in(rebels) * 0.5 or country.first_people in ["", culture] or AssimilationMechanic.is_mixed(state, culture):
			continue
		var refused := EffectMechanic.active(state, country, "consciousness").any(func(entry: Dictionary) -> bool: return entry.record.who.get("culture", "") == culture)
		if refused and StandingMechanic.shares(state, country)[culture].share > 0.5:
			return {"asks": "primary", "culture": culture, "province": province.id}
	return {}


static func demand_text(state: GameState, demand: Dictionary) -> String:
	match demand.asks:
		"freedom":
			return "their freedom"
		"bread":
			return "money and food"
		"leave":
			return "to join %s" % state.countries[demand.to].name if demand.to != "" else "to leave and govern themselves"
		"divide":
			return "the land of the large owners there divided among farmers"
		"seats":
			return "an assembly with seats for %s" % String(state.assembly_rules.seats[demand.seats].name).to_lower()
		"estate":
			var name := EstateMechanic.name_of(state, demand.estate)
			var text := "the tax on %s at %d%%" % [name, roundi(demand.rate * 100.0)]
			return text if demand.privilege == "" else "%s, and %s for them" % [text, String(state.estate_rules.estates[demand.estate].privileges[demand.privilege].name).to_lower()]
		"taxes", "tariff", "granary", "subsidy", "privilege", "end_privilege":
			return EstateDeals.demand_text(state, demand)
		"primary":
			return "the state to be that of the %s" % state.cultures[demand.culture].name
		"law":
			return "the %s law to be %s" % [state.laws.menu[demand.kind].name.to_lower(), state.laws[demand.kind][demand.law].name]
	return "change"


# --- Fighting ---

static func strength(state: GameState, province: Province) -> Dictionary:
	## {rebels, defenders}. Shown to the player, so that sending soldiers is an informed choice.
	## The defenders are the gentry, the calm people and any soldiers of the state.
	var rebels := BattleMechanic.power_of(state, bands_at_home(state, state.revolts[province.id]), province) if state.revolts.has(province.id) else 0.0
	var defenders := _locals(state, province)
	for unit in state.units_in(province.id):
		if unit.country == province.owner and not unit.at_sea:
			defenders += BattleMechanic.strength(state, unit, province)
	return {"rebels": rebels, "defenders": defenders}


static func _locals(state: GameState, province: Province, but: Revolt = null) -> float:
	## The gentry and the calm people. but: a revolt from elsewhere. Those who back it do not fight it, however calm.
	var rules: Dictionary = state.rules.revolts
	var context := {} if but == null else PoliticsMechanic.context(state, but.country)
	var sum := 0.0
	for pop in province.pops:
		if pop.revolt != 0 or but != null and (_joins(state, but, pop) or SympathyMechanic.backs(state, context, but, pop)):
			continue
		if pop.pop_class == "gentry":
			sum += pop.size * rules.gentry_fight
		elif not SlaveryMechanic.is_owned(state, pop) and pop.militancy < rules.calm_below:
			sum += pop.size * rules.militia
	return sum


static func _fight(state: GameState, province: Province) -> void:
	## One month. Against soldiers the battle decides instead.
	var rules: Dictionary = state.rules.revolts
	var revolt: Revolt = state.revolts[province.id]
	if _is_met(state, province, revolt, _everyone(state, province, revolt)):
		_tell(state, province, "The revolt in %s has ended, because its demand is met." % province.name)
		_end(state, province)
		return
	var army := bands(state, revolt)
	if revolt.held:
		for unit in army:
			_equip(state, unit)
		if not is_enough(bands_at_home(state, revolt)) and soldiers_in(state, province) >= rules.prevented_by_least and not state.battles.has(province.id):
			_crush(state, province, " Soldiers have taken the province back.")
		return
	if not is_enough(army):
		_crush(state, province)
		return
	for unit in army:
		_equip(state, unit)
	revolt.months += 1
	var both := strength(state, province)
	revolt.rebels = both.rebels
	revolt.defenders = both.defenders
	if state.battles.has(province.id):
		return
	var share: float = both.rebels / maxf(both.rebels + both.defenders, 0.001)
	revolt.progress += (share - 0.5) * rules.pace * (1.0 + revolt.months / 12.0) + state.rng.randf_range(-rules.luck, rules.luck)
	for unit in army:
		unit.pop.size *= 1.0 - rules.deaths_monthly * (1.0 - share)
	for pop in province.pops:
		if pop.revolt == 0 and pop.pop_class == "gentry":
			RecordsMechanic.note_change(state, province.owner, "Killed in revolts", -pop.size * rules.deaths_monthly * share)
			pop.size *= 1.0 - rules.deaths_monthly * share
	if revolt.progress <= -rules.ends_at:
		_crush(state, province)
	elif revolt.progress >= rules.ends_at:
		_win(state, province)


static func _everyone(state: GameState, province: Province, revolt: Revolt) -> Array[Pop]:
	var result := rebels_in(state, province)
	for unit in bands(state, revolt):
		result.append(unit.pop)
	return result


static func break_army(state: GameState, province: Province, country: String) -> void:
	## Beaten in battle. At home the rising ends when the battle does. Elsewhere the survivors go home.
	var revolt := rising_of(state, country)
	if revolt.province != province.id:
		RebelMarchMechanic.beaten_away(state, revolt)
		return
	revolt.beaten = true
	for unit in bands_at_home(state, revolt):
		unit.retreating = true


static func after_battle(state: GameState, province: Province, battle: Dictionary) -> bool:
	## What a battle means for a rising. True when there is nothing more to tell about the battle.
	for country: String in battle:
		if not is_rising(country):
			continue
		var revolt := rising_of(state, country)
		if revolt == null:   ## It ended in terms during the battle.
			return true
		var lost := 0.0
		for other: String in battle:
			lost += battle[other].lost if other != country else 0.0
		if revolt.province != province.id:
			if battle[country].fled:
				state.log_event(revolt.country, "The rebels who marched on %s are beaten. They lost %d of %d men, and the soldiers lost %d. The survivors go home." % [
					province.name, roundi(battle[country].lost), roundi(battle[country].men), roundi(lost)], "battle", province.id)
				return true
			return false
		if revolt.beaten:
			_crush(state, province, " The rebels lost %d of %d men in battle, and the soldiers lost %d." % [
				roundi(battle[country].lost), roundi(battle[country].men), roundi(lost)])
			return true
		if battle.has(revolt.country) and battle[revolt.country].fled:
			revolt.progress += state.rules.revolts.battle_won
	return false


static func _is_met(state: GameState, province: Province, revolt: Revolt, rebels: Array[Pop]) -> bool:
	match revolt.demand.asks:
		"freedom":
			return not rebels.any(func(pop: Pop) -> bool: return SlaveryMechanic.is_owned(state, pop))
		"law":
			return PoliticsMechanic.current(state, state.countries[province.owner], revolt.demand.kind) == revolt.demand.law
		"seats":
			var ladder: Array = state.assembly_rules.seats.keys()
			var now := ladder.find(state.countries[province.owner].seats)
			return now == ladder.find(revolt.demand.seats) if revolt.kind == "restoration" else now >= ladder.find(revolt.demand.seats)
		"estate":
			var country: Country = state.countries[province.owner]
			return not country.estates.has(revolt.demand.estate) or country.tax_on(revolt.demand.estate) <= revolt.demand.rate + 0.001 \
				and (revolt.demand.privilege == "" or country.estates[revolt.demand.estate].privileges.has(revolt.demand.privilege))
		"primary":
			return AssemblyMechanic.is_settled(state, state.countries[province.owner], revolt.demand)
		"taxes", "tariff", "granary", "subsidy", "privilege", "end_privilege":
			return revolt.demand.has("by") and AssemblyMechanic.is_settled(state, state.countries[province.owner], revolt.demand)
	return false


static func _crush(state: GameState, province: Province, how := "") -> void:
	var rules: Dictionary = state.rules.revolts
	var revolt: Revolt = state.revolts[province.id]
	RebelMarchMechanic.leave_before_defeat(state, province, revolt)
	_send_home(state, province, revolt)
	var led_by := province.largest_culture()
	if revolt.kind == "slave":
		var peoples := {}
		for pop in rebels_in(state, province):
			peoples[pop.culture] = peoples.get(pop.culture, 0.0) + pop.size
		led_by = FaithMechanic.largest(peoples)
	for pop in rebels_in(state, province):
		var killed: float = pop.size * (state.revolt_rules.slave.deaths_in_defeat if revolt.kind == "slave" else rules.deaths_in_defeat)
		RecordsMechanic.note_change(state, province.owner, "Killed in revolts", -killed)
		pop.size -= killed
		pop.militancy = minf(pop.militancy, rules.militancy_after_defeat)
		UnrestMechanic.stir(pop, 0.0, 1.0)
	_tell(state, province, "The revolt in %s has been crushed.%s" % [province.name, how])
	_end(state, province)
	if revolt.kind == "slave" and led_by != "":
		_slaves_put_down(state, province, revolt, led_by)


static func _slaves_put_down(state: GameState, province: Province, revolt: Revolt, led_by: String) -> void:
	## When the last of them is put down, the event resets the militancy of all enslaved people in the state.
	for other: Revolt in state.revolts.values():
		if other.country == revolt.country and other.kind == "slave" and other.gathering == 0:
			for what: String in revolt.damage:
				other.damage[what] = other.damage.get(what, 0) + revolt.damage[what]
			return
	var country: Country = state.countries[revolt.country]
	var before := 0.0
	var people := 0.0
	for own in country.provinces:
		for pop in own.pops:
			if SlaveryMechanic.is_owned(state, pop):
				before += pop.militancy * pop.size
				people += pop.size
	EventMechanic.fire(state, country, "slave_revolt_over", led_by, province.id, {"before": "%.1f" % (before / maxf(people, 1.0)),
		"after": "%.1f" % state.revolt_rules.slave.calms_to, "damage": damage_text(revolt.damage) if not revolt.damage.is_empty() else ""})


static func _win(state: GameState, province: Province) -> void:
	## Enslaved people who win are free. They leave for land without a state if any is near, and otherwise hold
	## their ground. Anyone else now holds the province and empties part of the state's chest.
	var revolt: Revolt = state.revolts[province.id]
	if revolt.demand.asks == "freedom":
		_send_home(state, province, revolt)
		var rebels := rebels_in(state, province)
		var people := roundi(people_in(rebels))
		_end(state, province)
		var refuge := UnrestMechanic.find_refuge(state, province)
		(refuge if refuge != null else province).freed += people
		for pop in rebels:
			pop.militancy = 3.0
			if refuge != null:
				MigrationMechanic.move(state, pop, province, refuge)
			else:
				SlaveryMechanic.set_free(state, pop)
		_tell(state, province, "The rebels in %s have won. %d people are free%s." % [province.name, people,
			" and have founded a community in %s" % refuge.name if refuge != null else " and keep the land they hold"])
		return
	RebellionMechanic.hold(state, province)


static func terms_cost(state: GameState, province: Province) -> float:
	## Coins the state pays when it gives in. Only people who ask for money and food are paid.
	if state.revolts[province.id].demand.asks != "bread":
		return 0.0
	return people_behind(state, province) * state.rules.revolts.coins_per_rebel


static func settle(state: GameState, province: Province, by_force := false, scale := "") -> void:
	## Ends the rising in terms. Enslaved people go free. Others get what their scale is worth, which is the scale they have reached.
	var revolt: Revolt = state.revolts[province.id]
	if revolt.demand.asks != "freedom":
		var party := RebellionMechanic.party_of(state, province)
		RebellionMechanic.settle(state, state.countries[province.owner], party, scale if scale != "" else party.scale, by_force)
		return
	_send_home(state, province, revolt)
	var rebels := rebels_in(state, province)
	_end(state, province)
	for pop in province.pops:
		if pop.pop_class == "gentry":
			UnrestMechanic.stir(pop, state.rules.revolts.owners_anger_at_terms)
	for pop in rebels:
		SlaveryMechanic.set_free(state, pop)
		UnrestMechanic.stir(pop, -state.rules.revolts.terms_calm)


static func _concede(state: GameState, province: Province, revolt: Revolt, by_force: bool) -> void:
	## Does what they rose for. Whoever loses by it may later rise to undo it.
	var country: Country = state.countries[province.owner]
	var rules: Dictionary = state.revolt_rules.rules
	var demand := revolt.demand
	var undo := {}
	var losers := []
	match demand.asks:
		"law":
			undo = {"asks": "law", "kind": demand.kind, "law": PoliticsMechanic.current(state, country, demand.kind)}
			var opinions := AssemblyMechanic.opinions(state, country, demand)
			losers = opinions.keys().filter(func(id: String) -> bool: return opinions[id] <= -20.0)
			PoliticsMechanic.grant(state, country, demand, true)
		"seats":
			undo = {"asks": "seats", "seats": country.seats if country.seats != "" else state.assembly_rules.seats.keys()[0]}   ## Once there is an assembly, some of it always stays.
			losers = country.estates.keys().filter(func(id: String) -> bool: return AssemblyMechanic.has_seat(state, country, id) or country.seats == "" and id == "gentry")
			AssemblyMechanic.set_seats(state, country, demand.seats)
			state.log_abroad(country.id, "Rebels have changed who sits in its assembly: %s." % String(state.assembly_rules.seats[demand.seats].name).to_lower())
			if undo.seats == demand.seats:
				undo = {}
			for own in country.provinces:
				for id in own.neighbours:
					var next: String = state.provinces[id].owner
					if next != "" and next != country.id:
						spark(state, state.countries[next], "rights")
		"leave":
			var to: String = demand.to if demand.to != "" and not state.countries[demand.to].provinces.is_empty() else ""
			PeaceMechanic.hand_over(state, province, to, country.id, true)
			_leave_its_land(state, province, country.id)
			if to != "":
				state.log_event(to, "%s has risen against %s and joined you." % [province.name, country.name], "claim", province.id)
			return
		"divide":
			var given := 0.0
			for owner: String in ["gentry", "merchants"]:
				given += province.owners.get(owner, 0.0) * rules.divided
				province.owners[owner] = province.owners.get(owner, 0.0) * (1.0 - rules.divided)
			province.owners.farmers = province.owners.get("farmers", 0.0) + given
			if country.estates.has("gentry"):
				EstateMechanic.remember(state, country.estates.gentry, "Estates divided in %s" % province.name, rules.lost_order * 0.5)
		"estate":
			if not country.estates.has(demand.estate):
				return
			country.taxes[demand.estate] = minf(country.tax_on(demand.estate), demand.rate)
			if demand.privilege != "" and not country.estates[demand.estate].privileges.has(demand.privilege):
				EstateDeals.grant_privilege(state, country, demand.estate, demand.privilege)
			EstateMechanic.shock(state, country.estates[demand.estate], state.estate_rules.rules.granted)
			if by_force:
				for own in country.provinces:
					if own.people_in(demand.estate) > 0.0:
						own.control = maxf(0.0, own.control - rules.estate_control)
		_:
			PoliticsMechanic.grant(state, country, demand, true)
	if revolt.kind == "restoration":
		country.old_order = {}
	elif by_force and not undo.is_empty() and not losers.is_empty():
		_remember_the_losers(state, country, undo, losers)


static func _remember_the_losers(state: GameState, country: Country, undo: Dictionary, losers: Array) -> void:
	country.old_order = {"demand": undo, "lost_by": losers, "since": PoliticsMechanic.months(state)}
	for id: String in losers:
		if country.estates.has(id):
			EstateMechanic.remember(state, country.estates[id], "Rebels changed the old order", state.revolt_rules.rules.lost_order)


static func _leave_its_land(state: GameState, province: Province, country: String) -> void:
	## The state's units go home from a province that has left it.
	if state.countries[country].provinces.is_empty():
		return
	for unit in state.units_in(province.id):
		if unit.country == country:
			PeaceMechanic.bring_home(state, unit)


static func drop(state: GameState, province: Province) -> void:
	## Ends a rising without a word, because the land has changed hands.
	_end(state, province, 0)


static func _end(state: GameState, province: Province, quiet_months := -1) -> void:
	_send_home(state, province, state.revolts[province.id])
	for pop in rebels_in(state, province):
		pop.revolt = 0
	state.revolts.erase(province.id)
	province.quiet_until = PoliticsMechanic.months(state) + (quiet_months if quiet_months >= 0 else int(state.rules.revolts.years_of_quiet * 12))


static func _tell(state: GameState, province: Province, text: String, kind := "rising_over") -> void:
	state.log_event(province.owner, text, kind, province.id)
	state.log_abroad(province.owner, text, province.id)
