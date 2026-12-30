class_name WaysMechanic
extends RefCounted
## Habits of living that a pop carries with it, such as squatting or a common purse. A people starts with its own way,
## neighbours pick it up, and it is lost where few still live by it. Ways belong to pops, not to ancestry.
## The numbers are in data/ways.json.


static func rules(state: GameState, way: String) -> Dictionary:
	return state.ways.ways[way]


static func practises(state: GameState, pop: Pop, way: String) -> bool:
	return pop.way == way and lives_by_it(state, pop)


static func lives_by_it(state: GameState, pop: Pop) -> bool:
	## A people's gentry may keep its name for a way, but only some classes live by it, and only where the land allows it.
	return pop.way != "" and pop.owner == 0 and pop.pop_class in rules(state, pop.way).classes and fits(state, pop.province, pop.way)


static func fits(state: GameState, province: String, way: String) -> bool:
	var entry := rules(state, way)
	if entry.has("grounds") and not state.provinces[province].ground in entry.grounds:
		return false
	return not entry.get("coast_only", false) or Routes.is_coast(state, province)


static func entry_of(state: GameState, pop: Pop) -> Dictionary:
	## The numbers of the way a pop lives by, or nothing.
	return rules(state, pop.way) if lives_by_it(state, pop) else {}


static func people_with(state: GameState, province: Province, way: String) -> float:
	var people := 0.0
	for pop in province.pops:
		if practises(state, pop, way):
			people += pop.size
	return people


static func shares_in(state: GameState, province: Province) -> Dictionary:
	## Way -> share of the province that lives by it.
	var shares := {}
	for pop in province.pops:
		if lives_by_it(state, pop):
			shares[pop.way] = shares.get(pop.way, 0.0) + pop.size
	for way: String in shares:
		shares[way] /= maxf(province.population(), 1.0)
	return shares


# --- Learning and forgetting ---

static func run(state: GameState) -> void:
	_teach_at_home(state)
	for province: Province in state.provinces.values():
		_regrow(state, province)
		_forget_what_does_not_fit(state, province)
		var shares := shares_in(state, province)
		if shares.is_empty():
			continue
		if province.owner != "":   ## People without a state live their own way, whoever settles among them.
			_pass_on(state, province, shares)
		if state.calendar.month == int(rules(state, "ash_farming").burns_in) and shares.has("ash_farming"):
			_burn(state, province)


static func _teach_at_home(state: GameState) -> void:
	## Those who join a class that lives by their people's own way take it up at once.
	var own := {}
	for culture: String in state.cultures:
		var way: String = state.cultures[culture].get("way", "")
		if way != "" and rules(state, way).get("kept_at_home", false):
			own[culture] = way
	if own.is_empty():
		return
	for province: Province in state.provinces.values():
		for pop in province.pops:
			if own.has(pop.culture) and pop.owner == 0 and pop.pop_class in rules(state, own[pop.culture]).classes:
				pop.way = own[pop.culture]


static func _pass_on(state: GameState, province: Province, shares: Dictionary) -> void:
	var learning: Dictionary = state.ways.learning
	for pop: Pop in province.pops.duplicate():
		if pop.owner != 0 or pop.revolt != 0:
			continue
		if pop.way == "" or not pop.pop_class in rules(state, pop.way).classes:   ## Nobody misses a habit their class has no use for.
			for way: String in shares:
				var entry := rules(state, way)
				if not pop.pop_class in entry.classes or not fits(state, province.id, way):
					continue
				var going := Portions.how_many(state, pop, learning.learn_yearly * entry.catches * shares[way] / 12.0)
				if going > 0.0:
					var part := Portions.take(state, pop, going)
					part.way = way
					_tell_learned(state, province, part)
					break
		elif shares.get(pop.way, 0.0) < learning.rare_below and not CharterMechanic.keeps_ways(state, province.owner, pop.culture) \
				and not BondsMechanic.keeps_ways(state, province.owner, pop.culture):
			var own: bool = state.cultures[pop.culture].get("way", "") == pop.way
			var going := Portions.how_many(state, pop, (learning.own_forget_yearly if own else learning.forget_yearly) / 12.0)
			if going > 0.0:
				Portions.take(state, pop, going).way = ""


static func _forget_what_does_not_fit(state: GameState, province: Province) -> void:
	## Those who moved inland lose a coastal way, and those on the plain lose their terraces. A charter does not keep them alive.
	for pop: Pop in province.pops.duplicate():
		if pop.way == "" or pop.owner != 0 or pop.revolt != 0 or fits(state, province.id, pop.way):
			continue
		var going := Portions.how_many(state, pop, state.ways.learning.inland_forget_yearly / 12.0)
		if going > 0.0:
			Portions.take(state, pop, going).way = ""


static func _tell_learned(state: GameState, province: Province, pop: Pop) -> void:
	## Told once for each people and way.
	var culture: Dictionary = state.cultures[pop.culture]
	if AssimilationMechanic.is_mixed(state, pop.culture) or culture.get("way", "") == pop.way or pop.way in culture.get("learned_ways", []):
		return
	culture.get_or_add("learned_ways", []).append(pop.way)
	var text: String = rules(state, pop.way).learned.format({"people": "%s %s" % [culture.name, state.classes[pop.pop_class].name.to_lower()], "province": province.name})
	Chronicle.note(state, pop.culture, text)
	state.log_event(province.owner, text, "culture", province.id, pop.culture)


# --- What ways change ---

static func pool_purses(state: GameState) -> void:
	## Everyone in a province who shares a purse ends the month with the same income. Each way has a purse of its own.
	for country: Country in state.countries.values():
		for province in country.provinces:
			var people := {}
			var money := {}
			for pop in province.pops:
				if pop.pop_class != TribeMechanic.CLASS and entry_of(state, pop).get("pools", false):
					people[pop.way] = people.get(pop.way, 0.0) + pop.size
					money[pop.way] = money.get(pop.way, 0.0) + pop.income * pop.size
			if people.is_empty():
				continue
			for pop in province.pops:
				if people.get(pop.way, 0.0) > 0.0 and pop.pop_class != TribeMechanic.CLASS and lives_by_it(state, pop):
					pop.income = money[pop.way] / people[pop.way]


static func work(state: GameState, pop: Pop) -> float:
	## What they make at their job next to others.
	var entry := entry_of(state, pop)
	return entry.get("work", {}).get(pop.job, entry.get("farm_work", 1.0) if pop.pop_class == "farmers" else 1.0)


static func village_land(state: GameState, province: Province) -> float:
	## Share of the farmers' land here that villages own as one. No family can sell its part.
	var sharing := 0.0
	for pop in province.pops:
		if pop.pop_class == "farmers" and entry_of(state, pop).get("village_land", false):
			sharing += pop.size
	return sharing / maxf(province.people_in("farmers"), 1.0)


static func may_enter(state: GameState, pop: Pop, pop_class: String) -> bool:
	return state.classes[pop_class].rank <= entry_of(state, pop).get("highest_rank", INF)


static func refuses_weapons(state: GameState, pop: Pop) -> bool:
	var owner: String = state.provinces[pop.province].owner
	return practises(state, pop, "common_purse") and not (owner != "" and EffectMechanic.must_serve(state, state.countries[owner], pop))


# --- Ash farming ---

static func soil(state: GameState, province: Province) -> float:
	## Grain grown here next to what normal soil would give.
	var usual := LandMechanic.soil(province) * WaterMechanic.crops(state, province)
	if province.burns.is_empty():
		return usual
	var entry := rules(state, "ash_farming")
	var extra := 0.0
	var burned := 0.0
	for burn in province.burns:
		extra += burn.share * (_yield_after(entry, _age(state, burn)) - 1.0)
		burned += burn.share
	return usual * (1.0 + extra / maxf(maxf(province.land.fields, burned), 0.01))   ## Burned land may have gone wild since.


static func _age(state: GameState, burn: Dictionary) -> float:
	return (PoliticsMechanic.months(state) - burn.month) / 12.0


static func _yield_after(entry: Dictionary, years: float) -> float:
	return remap(clampf(years, entry.fresh_years, entry.tired_years), entry.fresh_years, entry.tired_years, entry.fresh_yield, entry.tired_yield)


static func fresh_fields(state: GameState, province: Province) -> int:
	return province.burns.filter(func(burn: Dictionary) -> bool: return _age(state, burn) < rules(state, "ash_farming").tired_years).size()


static func _burn(state: GameState, province: Province) -> void:
	if province.owner == "":
		return
	var entry := rules(state, "ash_farming")
	if people_with(state, province, "ash_farming") < entry.people_per_field * (fresh_fields(state, province) + 0.5):
		return
	var ruler: Country = state.countries[province.owner]
	if not EffectMechanic.may_burn(state, ruler, false):
		return
	var land := province.land
	var share: float = entry.places * state.rules.pops.normal_size / LandMechanic.per_share(state, province)
	if land.trees < share + entry.keeps_trees:
		return
	## Where timber workers are, every fire takes some of their trees.
	var timber: bool = province.slots.get("forest", 0) > 0
	if timber and not EffectMechanic.may_burn(state, ruler, true):
		return
	var before := LandMechanic.room(state, province)
	land.trees -= share
	land.fields += share
	var made := LandMechanic.room(state, province) - before
	land.gained += made
	OwnersMechanic.hand_out(state, ruler, province, made / LandMechanic.room(state, province))
	province.burns.append({"month": PoliticsMechanic.months(state), "timber": timber, "share": share})
	state.log_event(province.owner, "Farmers in %s burned a wood to sow the ashes.%s" % [province.name,
		" Room for %d timber workers is left." % roundi(WorkMechanic.places(state, province, "forest")) if timber else ""], "culture", province.id)


static func _regrow(state: GameState, province: Province) -> void:
	## What went wild after the ash farmers left may already be woods again, so only the trees still missing come back.
	for burn: Dictionary in province.burns.duplicate():
		if _age(state, burn) >= rules(state, "ash_farming").regrows_years:
			province.burns.erase(burn)
			var land := province.land
			var back: float = minf(burn.share, maxf(0.0, land.woods - land.trees))
			var scrub: float = minf(back, land.scrub)
			var fields: float = minf(back - scrub, land.fields)
			land.scrub -= scrub
			land.fields -= fields
			land.improved = minf(land.improved, land.fields)
			land.trees += scrub + fields


# --- Jobs that need a way ---

static func room_for(state: GameState, province: Province, job: String) -> float:
	## People the job can take, as far as those who know the trade can lead them.
	var way: String = state.jobs[job].get("needs_way", "")
	return INF if way == "" else people_with(state, province, way) * rules(state, way).hands


static func can_build(state: GameState, province: Province, job: String) -> bool:
	return problem(state, province, job) == ""


static func problem(state: GameState, province: Province, job: String) -> String:
	## Why a station cannot get more places here, or "". There must be more hands than places, counting those being built.
	if not Routes.is_coast(state, province.id):
		return "%s can only be built on a coast." % state.jobs[job].name
	var places: int = province.slots.get(job, 0)
	for project in province.construction:
		if project.job == job:
			places += 1
	var size: float = state.rules.pops.normal_size
	if room_for(state, province, job) >= (places + 0.5) * size:
		return ""
	var way: String = state.jobs[job].needs_way
	var hands: float = rules(state, way).hands
	var peoples := state.cultures.keys().filter(func(id: String) -> bool: return state.cultures[id].get("way", "") == way)
	return "The next %d places need %d people who live by %s. %s has %d. Each of them keeps %d people at work. %s settlers bring the trade, and neighbours can learn it." % [
		int(size), ceili((places + 0.5) * size / hands), String(rules(state, way).name).to_lower(), province.name, floori(people_with(state, province, way)), int(hands),
		Chronicle.join_words(peoples.map(func(id: String) -> String: return state.cultures[id].name))]
