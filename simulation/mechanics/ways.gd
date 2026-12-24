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
	## A people's gentry may keep its name for a way, but only some classes live by it.
	return pop.way != "" and pop.owner == 0 and pop.pop_class in rules(state, pop.way).classes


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
	for province: Province in state.provinces.values():
		_regrow(state, province)
		var shares := shares_in(state, province)
		if shares.is_empty():
			continue
		if province.owner != "":   ## People without a state live their own way, whoever settles among them.
			_pass_on(state, province, shares)
		if state.calendar.month == int(rules(state, "ash_farming").burns_in) and shares.has("ash_farming"):
			_burn(state, province)


static func _pass_on(state: GameState, province: Province, shares: Dictionary) -> void:
	var learning: Dictionary = state.ways.learning
	for pop in province.pops:
		if pop.owner != 0 or pop.revolt != 0:
			continue
		if pop.way == "":
			for way: String in shares:
				var entry := rules(state, way)
				if pop.pop_class in entry.classes and state.rng.randf() < learning.learn_yearly * entry.catches * shares[way] / 12.0:
					pop.way = way
					_tell_learned(state, province, pop)
					break
		elif shares.get(pop.way, 0.0) < learning.rare_below:
			var own: bool = state.cultures[pop.culture].get("way", "") == pop.way
			if state.rng.randf() < (learning.own_forget_yearly if own else learning.forget_yearly) / 12.0:
				pop.way = ""


static func _tell_learned(state: GameState, province: Province, pop: Pop) -> void:
	## Told once for each people and way.
	var culture: Dictionary = state.cultures[pop.culture]
	if AssimilationMechanic.is_mixed(state, pop.culture) or culture.get("way", "") == pop.way or pop.way in culture.get("learned_ways", []):
		return
	culture.get_or_add("learned_ways", []).append(pop.way)
	var text: String = rules(state, pop.way).learned.format({"people": "%s %s" % [culture.name, state.classes[pop.pop_class].name.to_lower()], "province": province.name})
	Chronicle.note(state, pop.culture, text)
	state.log_event(province.owner, text, "culture", province.id, pop.culture)


# --- Squatting ---

static func place_to_squat(state: GameState, pop: Pop, province: Province, outlook: Dictionary) -> Province:
	## Squatters do not wait for hard times. Now and then one moves to the emptiest land next door that no state rules.
	if not practises(state, pop, "squatting") or state.rng.randf() >= rules(state, "squatting").moves_yearly / 12.0:
		return null
	var best := ""
	for neighbour in province.neighbours:
		if state.provinces[neighbour].owner == "" and outlook[neighbour].has(pop.pop_class) \
				and (best == "" or outlook[neighbour][pop.pop_class] > outlook[best][pop.pop_class]):
			best = neighbour
	return state.provinces[best] if best != "" else null


static func note_squatters(state: GameState, pop: Pop, from: String, province: Province) -> void:
	## Remembers which nation they walked out of. Its later claim is judged by them.
	var first := not province.pops.any(func(other: Pop) -> bool: return other.came_from == from)
	pop.came_from = from
	if first:
		state.log_event(from, "%s families have built cabins in %s without asking anyone. It is not our land." % [state.cultures[pop.culture].name, province.name], "squatters", province.id, pop.culture)


static func squatter_share(country: String, people: Array[Pop]) -> float:
	var squatters := 0.0
	var total := 0.0
	for pop in people:
		total += pop.size
		if pop.came_from == country:
			squatters += pop.size
	return squatters / maxf(total, 1.0)


# --- The common purse ---

static func pool_purses(state: GameState) -> void:
	## Everyone in a province who shares the purse ends the month with the same income.
	for country: Country in state.countries.values():
		for province in country.provinces:
			var people := 0.0
			var money := 0.0
			for pop in province.pops:
				if practises(state, pop, "common_purse"):
					people += pop.size
					money += pop.income * pop.size
			if people <= 0.0:
				continue
			for pop in province.pops:
				if practises(state, pop, "common_purse"):
					pop.income = money / people


static func farm_work(state: GameState, pop: Pop) -> float:
	return rules(state, "common_purse").farm_work if pop.pop_class == "farmers" and practises(state, pop, "common_purse") else 1.0


static func village_land(state: GameState, province: Province) -> float:
	## Share of the farmers' land here that villages own as one. No family can sell its part.
	var sharing := 0.0
	for pop in province.pops:
		if pop.pop_class == "farmers" and practises(state, pop, "common_purse"):
			sharing += pop.size
	return sharing / maxf(province.people_in("farmers"), 1.0)


static func may_enter(state: GameState, pop: Pop, pop_class: String) -> bool:
	return not practises(state, pop, "common_purse") or state.classes[pop_class].rank <= rules(state, "common_purse").highest_rank


static func refuses_weapons(state: GameState, pop: Pop) -> bool:
	return practises(state, pop, "common_purse") and not MomentMechanic.must_serve(state, pop)


# --- Ash farming ---

static func soil(state: GameState, province: Province) -> float:
	## Grain grown here next to what normal soil would give.
	var usual := LandMechanic.soil(province)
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
	if not MomentMechanic.may_burn(state, ruler, false):
		return
	var land := province.land
	var share: float = entry.places * state.rules.pops.normal_size / LandMechanic.per_share(state, province)
	if land.trees < share + entry.keeps_trees:
		return
	## Where timber workers are, every fire takes some of their trees.
	var timber: bool = province.slots.get("forest", 0) > 0
	if timber and not MomentMechanic.may_burn(state, ruler, true):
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
	## A station can be built on a coast while there are more hands than places, counting those being built.
	var places: int = province.slots.get(job, 0)
	for project in province.construction:
		if project.job == job:
			places += 1
	return Routes.is_coast(state, province.id) and room_for(state, province, job) >= (places + 0.5) * state.rules.pops.normal_size
