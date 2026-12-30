class_name PublicWorksMechanic
extends RefCounted
## Roads, harbours, granaries, defences and governor's seats under construction. The state buys materials from the market of the province and hires
## crews from the pops of the province, who are away from their usual work for that part of the month.
## A road joins two neighbouring provinces. The province it is built from supplies the crews.
## A province works on one project at a time: {kind, to, level, goods, labour, labour_total, months}. relay: true on a
## railway that is laid again in steel. See SteelMechanic.


static func plan(state: GameState, province: Province, kind: String, to := "") -> Dictionary:
	## What a governor's seat here, or the next level of the road to a neighbour, would take. Empty at the highest road level.
	var rules: Dictionary = state.public_works.governor
	var labour: float = rules.labour
	var level := 0
	var relay := false
	if kind == "road":
		var standing := Travel.road_level(state, province.id, to)
		level = standing + 1
		if level > state.public_works.roads.size():
			return {}
		if level < state.public_works.roads.size() and state.public_works.roads[level].has("relay") and province.owner != "" and SteelMechanic.relays(state, state.countries[province.owner]):
			level += 1   ## New railways are laid in steel from the start.
		rules = state.public_works.roads[level - 1]
		relay = rules.has("relay") and standing == level - 1
		if relay:
			rules = rules.relay
		labour = rules.labour * Travel.days_without_road(state, province.id, to) / state.public_works.travel.ordinary_step_days
	elif kind == "land":   ## Here `to` names the kind of work: clear, drain, terrace or intensive.
		var work := LandMechanic.plan(state, province, to)
		return {} if work.is_empty() else {"kind": "land", "to": to, "level": 0, "goods": {}, "title": work.title, "places": work.places,
			"labour": work.labour, "labour_total": work.labour, "months": 0}
	elif kind == "harbour":
		level = province.harbour + 1
		if level >= state.public_works.harbours.size():
			return {}
		rules = state.public_works.harbours[level]
		labour = rules.labour
	elif kind == "defences":
		level = province.defences + 1
		if level >= state.public_works.defences.size():
			return {}
		rules = state.public_works.defences[level]
		labour = rules.labour
	elif kind == "granary":
		level = province.granary + 1
		if level >= state.public_works.granaries.size():
			return {}
		rules = state.public_works.granaries[level]
		labour = rules.labour
	elif state.market_rules.works.has(kind):
		level = TradeWorksMechanic.level(province, kind) + 1 if kind != "center" else 1
		if level >= state.market_rules.works[kind].size():
			return {}
		rules = state.market_rules.works[kind][level]
		labour = rules.labour
	var project := {"kind": kind, "to": to, "level": level, "goods": rules.goods.duplicate(),
		"labour": labour, "labour_total": labour, "months": 0}
	if relay:
		project.relay = true
	return project


static func price(state: GameState, province: Province, project: Dictionary) -> float:
	## What the rest of a project should cost at today's prices.
	var fee: float = rules_of(state, project).get("fee", 0.0) if project.months == 0 else 0.0
	return fee + MarketMechanic.cost_at(state, province, project.goods) + project.labour * state.public_works.crews.wage


static func rules_of(state: GameState, project: Dictionary) -> Dictionary:
	match project.kind:
		"governor":
			return state.public_works.governor
		"harbour":
			return state.public_works.harbours[project.level]
		"defences":
			return state.public_works.defences[project.level]
		"granary":
			return state.public_works.granaries[project.level]
		"land":   ## Paid for in full when it begins, so it needs no goods and no wages later.
			return {"name": project.title, "goods": {}, "most_workers": project.labour_total / state.land_rules.works.months}
	if state.market_rules.works.has(project.kind):
		return state.market_rules.works[project.kind][project.level]
	var road: Dictionary = state.public_works.roads[project.level - 1]
	return road.merged(road.relay, true) if project.get("relay", false) else road


static func call_up(state: GameState) -> void:
	## Before the month's work: buys materials and takes crews out of the workforce.
	for country: Country in state.countries.values():
		var sites: Array[Province] = []
		for province in country.provinces:
			for pop in province.pops:
				pop.crew_share = 0.0
			if not province.public_work.is_empty():
				_buy_goods(state, country, province, province.public_work)
				sites.append(province)
		StateSlaveryMechanic.send_gangs(state, country, sites)
		WardshipMechanic.send_crews(state, country, sites)
		for province in sites:
			_hire(state, country, province)


static func pay_crews(state: GameState) -> void:
	## After the month's work, when every pop's other income is known.
	var wage: float = state.public_works.crews.wage
	for country: Country in state.countries.values():
		for province in country.provinces:
			if province.public_work.is_empty():
				continue
			var workers := 0.0
			for pop in province.pops:
				if pop.crew_share > 0.0 and not SlaveryMechanic.is_owned(state, pop) and not WardshipMechanic.serves_state(state, pop):
					workers += pop.size * pop.crew_share
					if pop.job == "":
						pop.income *= 1.0 - pop.crew_share
					pop.income += wage * pop.crew_share
			if province.public_work.kind != "land":
				country.note_money("Public works", -workers * wage)
			province.public_work.months += 1
			province.public_work.crew = workers + province.public_work.get("gangs", 0.0)
			province.public_work.labour -= (workers + province.public_work.get("gang_labour", 0.0)) * country.effect("crews")
			if province.public_work.labour <= 0.5:
				_finish(state, country, province)


static func pay_upkeep(state: GameState) -> void:
	## A road or harbour that goes unpaid for too long loses a level.
	_pay_harbours(state)
	_pay_granaries(state)
	TradeWorksMechanic.pay_upkeep(state)
	FortMechanic.pay_upkeep(state)
	for key: String in state.roads.keys():
		var road: Dictionary = state.roads[key]
		var payer := keeper(state, road)
		if payer == "":
			continue
		var country: Country = state.countries[payer]
		var rules: Dictionary = state.public_works.roads[road.level - 1]
		var upkeep: float = rules.upkeep * country.effect("road_upkeep")
		var fires := _buy_fuel(state, country, road, rules.get("fuel", 0.0)) if country.treasury >= upkeep else 0.0
		if country.treasury >= upkeep and fires >= 0.5:
			country.note_money("Road upkeep", -upkeep)
			road.neglect = maxi(0, road.neglect - 1)
			continue
		road.neglect += 1
		if road.neglect >= state.public_works.neglect_months:
			set_road(state, road.from, road.to, road.level - 1)
			state.log_event(payer, ("Without fuel, the %s from %s to %s has fallen apart." if fires < 0.5 and country.treasury >= upkeep else "Without upkeep, the %s from %s to %s has fallen apart.") % [
				rules.name.to_lower(), state.provinces[road.from].name, state.provinces[road.to].name])


static func _buy_fuel(state: GameState, country: Country, road: Dictionary, wanted: float) -> float:
	## Engines burn fuel from the market where the line begins. Returns the share they got.
	if wanted <= 0.0:
		return 1.0
	var place: Province = state.provinces[road.from if state.provinces[road.from].owner == country.id else road.to]
	var got := state.market_at(place).take(HeatingMechanic.GOOD, wanted, country.id)
	country.note_money("Fuel for railways", -got * HeatingMechanic.price(state, place))
	return got / wanted


static func _pay_harbours(state: GameState) -> void:
	for country: Country in state.countries.values():
		for province in country.provinces:
			var rules: Dictionary = state.public_works.harbours[province.harbour]
			if province.harbour == 0:
				continue
			if country.treasury >= rules.upkeep:
				country.note_money("Harbour upkeep", -rules.upkeep)
				province.harbour_neglect = maxi(0, province.harbour_neglect - 1)
				continue
			province.harbour_neglect += 1
			if province.harbour_neglect >= state.public_works.neglect_months:
				province.harbour -= 1
				province.harbour_neglect = 0
				state.log_event(country.id, "Without upkeep, the harbour of %s has silted up. It is now only: %s." % [province.name, state.public_works.harbours[province.harbour].name])


static func _pay_granaries(state: GameState) -> void:
	for country: Country in state.countries.values():
		for province in country.provinces:
			if province.granary == 0:
				continue
			var rules: Dictionary = state.public_works.granaries[province.granary]
			if country.treasury >= rules.upkeep:
				country.note_money("Granary upkeep", -rules.upkeep)
				province.granary_neglect = maxi(0, province.granary_neglect - 1)
				continue
			province.granary_neglect += 1
			if province.granary_neglect >= state.public_works.neglect_months:
				province.granary -= 1
				province.granary_neglect = 0
				state.log_event(country.id, "Without upkeep, the %s of %s has fallen into ruin." % [rules.name.to_lower(), province.name])


static func problem_with_harbour(state: GameState, province: Province) -> String:
	if not Routes.is_coast(state, province.id):
		return "%s has no coast." % province.name
	if province.harbour + 1 >= state.public_works.harbours.size():
		return "The harbour of %s cannot get any better." % province.name
	return ""


static func keeper(state: GameState, road: Dictionary) -> String:
	## The country that pays for a road: the one it starts in, or else the one it leads to. May be empty.
	var first: String = state.provinces[road.from].owner
	return first if first != "" else state.provinces[road.to].owner


static func set_road(state: GameState, from: String, to: String, level: int) -> void:
	## Level 0 removes the road.
	var key := Travel.road_key(from, to)
	if level <= 0:
		state.roads.erase(key)
	else:
		state.roads[key] = {"from": from, "to": to, "level": level, "neglect": 0}
	Travel.road_changed(state, from, to)


static func roads_of(state: GameState, province: Province) -> Array[Dictionary]:
	## Every road that starts or ends here.
	var found: Array[Dictionary] = []
	for id in province.neighbours:
		var key := Travel.road_key(province.id, id)
		if state.roads.has(key):
			found.append(state.roads[key])
	return found


static func problem_with_road(state: GameState, province: Province, to: String) -> String:
	## Why a country cannot build or improve the road from its province to another, or "".
	if not province.neighbours.has(to):
		return "A road can only lead to a neighbouring province. Build it one province at a time."
	var other: Province = state.provinces[to]
	if other.owner != "" and other.owner != province.owner:
		return "%s belongs to %s." % [other.name, state.countries[other.owner].name]
	if other.public_work.get("to", "") == province.id:
		return "%s is already working on this road." % other.name
	if Travel.road_level(state, province.id, to) >= state.public_works.roads.size():
		return "The road to %s cannot get any better." % other.name
	var next: Dictionary = state.public_works.roads[Travel.road_level(state, province.id, to)]
	if province.owner != "" and not WorkMechanic.is_open(state, state.countries[province.owner], next):
		return "The road to %s cannot get any better until you know the tech for a %s." % [other.name, next.name.to_lower()]
	if next.has("relay"):
		return "The railway to %s is relaid with steel by one order for the whole nation, on the State page." % other.name
	return ""


static func _buy_goods(state: GameState, country: Country, province: Province, project: Dictionary) -> void:
	## Spreads the order over the months a full crew would need, so one project does not empty the market.
	var rules := rules_of(state, project)
	var months := maxf(1.0, project.labour_total / rules.most_workers)
	for good: String in project.goods:
		var price_now: float = MarketMechanic.cost_at(state, province, {good: 1.0})
		var wanted: float = minf(project.goods[good], rules.goods[good] / months)
		wanted = minf(wanted, maxf(0.0, country.treasury) / price_now)
		var got := state.market_at(province).take(good, wanted, country.id)
		country.note_money("Public works", -got * price_now)
		project.goods[good] -= got


static func labour_possible(state: GameState, project: Dictionary) -> float:
	## Work cannot get ahead of the materials. The scarcest one sets the pace.
	var rules := rules_of(state, project)
	var delivered := 1.0
	for good: String in rules.goods:
		delivered = minf(delivered, 1.0 - project.goods[good] / rules.goods[good])
	return maxf(0.0, project.labour - project.labour_total * (1.0 - delivered))


static func places_left(state: GameState, project: Dictionary) -> float:
	## Crews it can still use this month, next to the gangs of the state that are already there.
	return maxf(0.0, minf(labour_possible(state, project) - project.get("gang_labour", 0.0), rules_of(state, project).most_workers - project.get("gangs", 0.0)))


static func _hire(state: GameState, country: Country, province: Province) -> void:
	var crews: Dictionary = state.public_works.crews
	var project := province.public_work
	var wanted := places_left(state, project)
	if project.kind != "land":
		wanted = minf(wanted, maxf(0.0, country.treasury) / crews.wage)
	# Those without a job first, then each class in turn. Each pop sends the same share.
	for jobless: bool in [true, false]:
		for pop_class: String in crews.classes:
			var group := province.pops.filter(func(pop: Pop) -> bool:
				return pop.pop_class == pop_class and (pop.job == "") == jobless and pop.revolt == 0 and not WardshipMechanic.serves_state(state, pop))
			var people := 0.0
			for pop: Pop in group:
				people += pop.size
			if people <= 0.0 or wanted <= 0.0:
				continue
			var share: float = minf(wanted / people, 1.0 if jobless else crews.most_of_a_pop)
			for pop: Pop in group:
				pop.crew_share = share
			wanted -= share * people


static func _finish(state: GameState, country: Country, province: Province) -> void:
	var project := province.public_work
	province.public_work = {}
	if project.kind == "road":
		set_road(state, province.id, project.to, project.level)
		if project.get("relay", false):
			SteelMechanic.finished(state, country, province, project.to)
			return
		state.log_event(country.id, "%s finished from %s to %s." % [
			state.public_works.roads[project.level - 1].name, province.name, state.provinces[project.to].name])
		return
	if project.kind == "land":
		LandMechanic.finish_work(state, country, province, project.places, project.to if project.to != "" else "clear")
		return
	if project.kind == "harbour":
		province.harbour = project.level
		province.harbour_neglect = 0
		state.log_event(country.id, "%s finished in %s." % [state.public_works.harbours[project.level].name, province.name])
		return
	if project.kind == "granary":
		province.granary = project.level
		province.granary_neglect = 0
		state.log_event(country.id, "%s finished in %s." % [state.public_works.granaries[project.level].name, province.name])
		return
	if state.market_rules.works.has(project.kind):
		TradeWorksMechanic.finish(state, country, province, project)
		return
	if project.kind == "defences":
		province.defences = project.level
		province.defences_neglect = 0
		province.fort_food = 1.0
		state.log_event(country.id, "%s finished in %s." % [state.public_works.defences[project.level].name, province.name])
		return
	province.has_seat = true
	province.governor_paid = 1.0
	state.log_event(country.id, "The governor's seat in %s is finished." % province.name)
	if country.id != state.player:
		state.log_event(state.player, "News from %s. A governor now sits in %s." % [country.name, province.name])
	if GovernorMechanic.appoint(state, country, province) == null:
		state.log_event(country.id, "No gentry can be spared to govern %s. The seat stands empty." % province.name)
