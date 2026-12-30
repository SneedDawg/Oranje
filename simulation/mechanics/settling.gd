class_name SettlingMechanic
extends RefCounted
## Free people settle new land by themselves: families short of land, whole groups from a town, younger sons of the
## gentry with their workers, traders where nobody trades yet, and squatters who like the edge best. One rule covers
## them all: they go when life there looks better than life at home. MigrationMechanic moves people for wages instead.
## Beyond the border the border law (laws.json) applies, and settlers can quarrel with the peoples who were there first.
## The numbers are in data/settling.json.


# --- Setting out ---

static func run(state: GameState, first := 0, last := 1 << 30) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	var rules: Dictionary = state.settling_rules
	for province: Province in state.provinces.values().slice(first, last):
		province.newcomers *= 11.0 / 12.0
		if province.owner == "":
			_live_side_by_side(state, province)
			continue
		if state.revolts.has(province.id) or province.occupier != "":
			continue
		var country: Country = state.countries[province.owner]
		var law: Dictionary = state.laws.land[country.land_law]
		for pop: Pop in province.pops.duplicate():
			var kind := kind_of(state, pop)
			if kind == "" or pop.province != province.id or ResettleMechanic.is_held(state, pop):   ## Some have just left with others.
				continue
			var yearly: float = rules.kinds[kind].get("yearly", rules.looking.yearly) * eagerness(state, pop) * law.get("settling", {}).get(kind, 1.0)
			if state.rng.randf() >= yearly / 12.0 * pop.size / state.rules.pops.normal_size:   ## Each hundred people may look for land.
				continue
			match kind:
				"families":
					_families_look(state, country, province, pop, law.get("together", false))
				"sons":
					_sons_look(state, country, province, pop)
				"traders":
					_traders_look(state, country, province, pop)


static func kind_of(state: GameState, pop: Pop) -> String:
	## What kind of settler this pop could be, or "".
	if pop.owner != 0 or pop.governs or pop.revolt != 0 or pop.settles != "" or pop.unit != 0 or WardshipMechanic.is_ward(state, pop):
		return ""
	for kind: String in state.settling_rules.kinds:
		if pop.pop_class in state.settling_rules.kinds[kind].classes:
			return kind
	return ""


static func eagerness(state: GameState, pop: Pop) -> float:
	return _way(state, pop).get("eager", 1.0) * HouseholdMechanic.change(state, pop, "settling")


static func _way(state: GameState, pop: Pop) -> Dictionary:
	return state.settling_rules.ways.get(pop.way, {}) if WaysMechanic.lives_by_it(state, pop) else {}


static func _families_look(state: GameState, country: Country, province: Province, pop: Pop, together: bool) -> void:
	var rules: Dictionary = state.settling_rules
	var to := _best_place(state, country, province, pop, life_at_home(state, province, pop))
	if to == null:
		return
	var hundred: float = state.rules.pops.normal_size
	var group: Array[Pop] = []
	var parts := {pop: minf(pop.size, hundred)}   ## Pop -> how many of it go.
	var all: float = parts[pop]
	if together and to.owner != "":   ## A town is founded by neighbours who leave together, so they leave more seldom.
		if state.rng.randf() >= 1.0 / rules.arriving.together:
			return
		for other in province.pops:
			if other.culture != pop.culture or kind_of(state, other) != "families":
				continue
			var more := minf(other.size - parts.get(other, 0.0), minf(rules.arriving.together * hundred, province.population() * 0.25) - all)
			if more >= state.rules.pops.fewest_move:
				parts[other] = parts.get(other, 0.0) + more
				all += more
	for one: Pop in parts:   ## Nobody leaves a handful of people behind.
		group.append(one if one.size - parts[one] < state.rules.pops.fewest_move else _part_of(state, one, parts[one]))
	var people := _size_of(group)
	for one in group:
		go(state, country, one, province, to)
	if together and people >= hundred * 1.5:
		state.log_event(country.id, "%d %s left %s together and founded a new town in %s." % [roundi(people), state.cultures[pop.culture].name, province.name, to.name],
			"settling", to.id, pop.culture)


static func _sons_look(state: GameState, country: Country, province: Province, pop: Pop) -> void:
	## They inherit nothing, so they need money and workers to start. They want an estate, and only a state can grant one.
	var kind: Dictionary = state.settling_rules.kinds.sons
	if state.laws.land[country.land_law].has("held_by") or pop.size < kind.people + kind.least_left or pop.savings < kind.savings:
		return
	var to: Province = null
	for id in _within_reach(country, province):
		var place: Province = state.provinces[id]
		if place.owner == country.id and _open_to_settlers(state, place) and (to == null or free_land(state, place) > free_land(state, to)):
			to = place
	if to == null:
		return
	var hands: Pop = null
	for other in province.pops:
		if other.pop_class in ["farmers", "labourers"] and other.job == "" and kind_of(state, other) == "families":
			hands = other
			break
	var owned := SlaveryMechanic.people_of(state, pop)
	if hands == null and (owned.is_empty() or to.no_slavery):
		return
	var son := _part_of(state, pop, kind.people)
	son.savings = maxf(0.0, son.savings - kind.savings)
	if hands != null:
		if hands.size > kind.workers * 1.25:
			hands = _part_of(state, hands, kind.workers)
		_start_fields(state, country, to, hands.size, "gentry")
		go(state, country, hands, province, to, false)
	else:
		var held := owned[0] if owned[0].size <= kind.workers * 1.25 else _part_of(state, owned[0], kind.workers)
		held.owner = son.id
		_start_fields(state, country, to, held.size, "gentry")
	var first := not to.pops.any(func(other: Pop) -> bool: return other.pop_class == "gentry" and other.culture == son.culture)
	go(state, country, son, province, to, false)
	if first:   ## Told once for each people, not for every family.
		state.log_event(country.id, "Younger sons of the gentry of %s have started estates in %s." % [province.name, to.name], "settling", to.id, son.culture)


static func _traders_look(state: GameState, country: Country, province: Province, pop: Pop) -> void:
	## They look for a place where people live and nobody trades yet.
	var kind: Dictionary = state.settling_rules.kinds.traders
	if pop.size < kind.people + kind.least_left:
		return
	var to: Province = null
	var most := 0.0
	for id in _within_reach(country, province):
		var place: Province = state.provinces[id]
		if place.has_class("merchants") or state.revolts.has(id):
			continue
		var people := place.population()
		if place.owner == "":
			if settlers_from(place, country.id) < kind.settlers_from or turned_back(state, country):
				continue
		elif place.owner != country.id or people < kind.town_from:
			continue
		if _has_way_in(state, place):
			people *= 1.5
		if people > most:
			most = people
			to = place
	if to == null:
		return
	var trader := _part_of(state, pop, kind.people)
	go(state, country, trader, province, to)
	state.log_event(country.id, "Merchants from %s have opened a trading post in %s." % [province.name, to.name], "settling", to.id, trader.culture)


static func _part_of(state: GameState, pop: Pop, people: float) -> Pop:
	var twin := state.add_pop(pop.culture, pop.genes, pop.pop_class, pop.province, 0.0)
	pop.split_off(people, twin)
	Looks.sample(state, twin)
	return twin


static func _size_of(pops: Array[Pop]) -> float:
	return pops.reduce(func(sum: float, pop: Pop) -> float: return sum + pop.size, 0.0)


static func go(state: GameState, country: Country, pop: Pop, from: Province, to: Province, start_fields := true) -> void:
	## Moves settlers and gives them their start.
	var people := pop.size
	if to.owner == "":
		var first := settlers_from(to, country.id) <= 0.0
		MigrationMechanic.note_movement(state, country.id, "left", pop.culture, people)
		MigrationMechanic.move(state, pop, from, to)
		settle_beyond(pop, country.id)
		country.settled.beyond = country.settled.get("beyond", 0.0) + people
		if first:
			state.log_event(country.id, "%s families from %s have settled in %s, where no state rules." % [state.cultures[pop.culture].name, from.name, to.name], "squatters", to.id, pop.culture)
	else:
		if start_fields and pop.pop_class == "farmers":
			_start_fields(state, country, to, people)
		MigrationMechanic.move(state, pop, from, to)
		country.settled.home = country.settled.get("home", 0.0) + people
	to.newcomers += people


static func settle_beyond(pop: Pop, country: String) -> void:
	## What becomes of people who arrive on land without a state. Traders keep their trade.
	if country != "":
		pop.came_from = country
	if pop.pop_class not in ["merchants", "tribesmen"]:
		pop.pop_class = "farmers"


static func _start_fields(state: GameState, country: Country, province: Province, people: float, owner := "") -> void:
	LandMechanic.add_fields(state, country, province, people * state.settling_rules.arriving.fields, owner)


# --- Is it better there? ---

static func life_at_home(state: GameState, province: Province, pop: Pop) -> float:
	## Living standard and what the place offers, less the want of land or work and what a faith law makes of it.
	var life := pop.living_standard + MigrationMechanic._bonus(state, state.countries[province.owner], province.id) + _draws(state, province, pop) \
		- FaithMechanic.push(state, state.countries[province.owner], pop)
	return life - state.settling_rules.home.no_land if PopulationMechanic.is_jobless(state, pop) else life


static func _draws(state: GameState, place: Province, pop: Pop) -> float:
	## What a place offers besides wages: room, good soil, a way in, kin and land of one's own. The same for home and away,
	## so nobody leaves for a place just like the one they are in.
	var rules: Dictionary = state.settling_rules.place
	var free := free_land(state, place)
	var empty: float = clampf(free / maxf(free + place.people_in("farmers"), 1.0), 0.0, 1.0)
	var draw: float = (rules.empty + _way(state, pop).get("likes_edge", 0.0)) * empty + rules.rich_soil * (place.fertility * LandMechanic.soil(place) - 1.0)
	if _has_way_in(state, place):
		draw += rules.way_in
	if place.pops.any(func(other: Pop) -> bool: return other != pop and other.culture == pop.culture):
		draw += rules.kin
	return draw - (rules.tenants * OwnersMechanic.landlords(place) if place.owner != "" else 0.0)


static func free_land(state: GameState, province: Province) -> float:
	## Farmers a province could still take: fields without hands, and land left to clear.
	if province.owner == "":
		return maxf(0.0, SubsistenceMechanic.feeds(state, province) - province.population())
	var hands := LandMechanic.farm_hands(state, province)
	return maxf(0.0, LandMechanic.room(state, province) + LandMechanic.left_to_clear(state, province) * LandMechanic.per_share(state, province) - hands.working - hands.idle)


static func _open_to_settlers(state: GameState, province: Province) -> bool:
	return not state.revolts.has(province.id) and province.occupier == "" and free_land(state, province) >= state.settling_rules.place.least_room


static func _has_way_in(state: GameState, province: Province) -> bool:
	return province.harbour > 0 or not PublicWorksMechanic.roads_of(state, province).is_empty()


static func _within_reach(country: Country, province: Province) -> Array[String]:
	## Next door, and the province the state pays to settle.
	var places: Array[String] = province.neighbours.duplicate()
	if country.settlement_province != "" and country.settlement_province != province.id and not places.has(country.settlement_province):
		places.append(country.settlement_province)
	return places


static func _best_place(state: GameState, country: Country, province: Province, pop: Pop, home: float) -> Province:
	## Where this pop goes, or null if it stays.
	var rules: Dictionary = state.settling_rules
	var best: Province = null
	var most := 0.0
	var stopped := -1   ## Asked once, and only if somebody wants to cross the border.
	for id in _within_reach(country, province):
		var place: Province = state.provinces[id]
		if place.owner not in ["", country.id] or not _open_to_settlers(state, place):
			continue   ## The land of other nations is a matter of their immigration law. See MigrationMechanic.
		var gap: float = life_there(state, country, place, pop) - home - rules.looking.journey
		if province.neighbours.has(id):
			gap -= rules.looking.rough_way * maxf(0.0, Travel.step_days(state, province.id, id) - 1.0)
		if gap <= most:
			continue
		if place.owner == "":
			if stopped < 0:
				stopped = int(turned_back(state, country))
			if stopped == 1:
				continue
		most = gap
		best = place
	if best == null:
		return null
	var keen: float = clampf(most / rules.looking.full_gap, 0.0, 1.0)
	if best.owner == "":
		keen *= state.laws.border[country.border_law].leaves
	return best if state.rng.randf() < keen else null


static func life_there(state: GameState, country: Country, place: Province, pop: Pop) -> float:
	## The living standard this pop hopes for there, with what the place offers.
	var rules: Dictionary = state.settling_rules.place
	var life: float
	var angry: float
	if place.owner == "":
		life = rules.hoped_beyond + (rules.protected if state.laws.border[country.border_law].get("protects", false) else 0.0)
		angry = place.quarrel / 100.0
	else:
		life = _farmers_live(place) + MigrationMechanic._bonus(state, country, place.id)
		angry = clampf((_anger(place) - 4.0) / 4.0, 0.0, 1.0)
	return life + _draws(state, place, pop) - rules.hated * angry


static func _farmers_live(province: Province) -> float:
	var living := 0.0
	var people := 0.0
	for pop in province.pops:
		if pop.pop_class == "farmers":
			living += pop.living_standard * pop.size
			people += pop.size
	return living / people if people > 0.0 else 1.0


static func _anger(province: Province) -> float:
	var anger := 0.0
	for pop in province.pops:
		anger += pop.militancy * pop.size
	return anger / maxf(province.population(), 1.0)


# --- The border law ---

static func share_turned_back(state: GameState, country: Country) -> float:
	## Share of those who set out for land without a state that the law and its soldiers stop.
	if not state.laws.border[country.border_law].get("forbids", false):
		return 0.0
	var rules: Dictionary = state.settling_rules.forbidden
	return lerpf(rules.without_soldiers, rules.most, clampf(soldiers(state, country) / maxf(soldiers_needed(state, country), 1.0), 0.0, 1.0))


static func turned_back(state: GameState, country: Country) -> bool:
	var share := share_turned_back(state, country)
	return share > 0.0 and state.rng.randf() < share


static func soldiers(state: GameState, country: Country) -> float:
	var men := 0.0
	for unit in state.units_of(country.id):
		if ArmyMechanic.is_regular(state, unit):
			men += unit.pop.size
	return men


static func soldiers_needed(state: GameState, country: Country) -> float:
	var border := 0
	for province in country.provinces:
		border += int(province.neighbours.any(func(id: String) -> bool: return state.provinces[id].owner == ""))
	return border * state.settling_rules.forbidden.soldiers_per_province


static func run_country(state: GameState, id: String) -> void:
	## Trust beyond the border follows the law slowly, so a law passed yesterday wins no claim today.
	var country: Country = state.countries[id]
	country.trust = move_toward(country.trust, state.laws.border[country.border_law].trust, state.settling_rules.trust.monthly)
	for where: String in country.settled:
		country.settled[where] *= 11.0 / 12.0


static func change_trust(state: GameState, country: Country, points: float) -> void:
	var most: float = state.settling_rules.trust.most
	country.trust = clampf(country.trust + points, -most, most)


static func welcome(state: GameState, country: Country, province: Province) -> Dictionary:
	## Reason -> points, for ClaimMechanic.
	var reasons := {}
	if absf(country.trust) >= 0.5:
		reasons["Native peoples trust you" if country.trust > 0.0 else "Native peoples distrust you"] = float(roundi(country.trust))
	if state.laws.border[country.border_law].get("protects", false) and settlers_from(province, country.id) > 0.0:
		reasons["You protect the settlers there"] = float(state.laws.border[country.border_law].welcome_where_settled)
	if province.own_laws.has(country.id):
		reasons["The settlers there have laws of their own"] = float(state.settling_rules.own_laws.welcome)
	return reasons


static func presses_on(state: GameState, country: String, other: String) -> bool:
	## Whether settlers that another nation protects have reached the land beside this country.
	if not state.laws.border[state.countries[other].border_law].get("protects", false):
		return false
	var seen := {}
	for province in state.countries[country].provinces:
		for id in province.neighbours:
			if not seen.has(id) and state.provinces[id].owner == "":
				seen[id] = true
				if settlers_from(state.provinces[id], other) >= state.settling_rules.war.presses_from:
					return true
	return false


# --- Beyond the border ---

static func settlers_from(province: Province, country: String) -> float:
	var people := 0.0
	for pop in province.pops:
		if pop.came_from == country:
			people += pop.size
	return people


static func settlers_in(province: Province) -> Dictionary:
	## Country -> its people who settled here.
	var result := {}
	for pop in province.pops:
		if pop.came_from != "":
			result[pop.came_from] = result.get(pop.came_from, 0.0) + pop.size
	return result


static func leading_settlers(province: Province) -> String:
	## The nation most of the settlers here came from, or "".
	var settlers := settlers_in(province)
	var most := ""
	for country: String in settlers:
		if most == "" or settlers[country] > settlers[most]:
			most = country
	return most


static func _live_side_by_side(state: GameState, province: Province) -> void:
	## A quarrel grows with the share of settlers and as the land fills up. Without natives there is nobody to quarrel with.
	var settlers := settlers_in(province)
	if settlers.is_empty() and province.quarrel <= 0.0:
		return
	var rules: Dictionary = state.settling_rules.quarrel
	_write_own_laws(state, province, settlers)
	settlers = settlers_in(province)   ## Those with laws of their own no longer count.
	var people := province.population()
	var newcomers: float = settlers.values().reduce(func(sum: float, some: float) -> float: return sum + some, 0.0)
	var rise := 0.0
	if newcomers > 0.0 and _natives_who_mind(province) >= 50.0:
		var full := people / maxf(SubsistenceMechanic.feeds(state, province), 1.0)
		var law: Dictionary = state.laws.border[state.countries[leading_settlers(province)].border_law]
		rise = rules.rises * minf(1.0, newcomers / people / rules.full_at) * (0.5 + minf(full, 1.5)) * law.quarrels
	province.quarrel = clampf(province.quarrel + rise - rules.calms, 0.0, float(rules.fight_at))
	if province.quarrel >= rules.fight_at:
		_come_to_blows(state, province)


static func _natives_who_mind(province: Province) -> float:
	## Nobody minds settlers of their own people.
	var coming := {}
	for pop in province.pops:
		if pop.came_from != "":
			coming[pop.culture] = true
	var people := 0.0
	for pop in province.pops:
		if pop.came_from == "" and not coming.has(pop.culture):
			people += pop.size
	return people


static func _write_own_laws(state: GameState, province: Province, settlers: Dictionary) -> void:
	## Left alone for long enough, settlers stop thinking of the old country as theirs.
	var rules: Dictionary = state.settling_rules.own_laws
	var now := PoliticsMechanic.months(state)
	for id: String in province.left_alone.keys():
		if settlers.get(id, 0.0) < rules.people or not state.laws.border[state.countries[id].border_law].get("leaves_alone", false):
			province.left_alone.erase(id)
	for id: String in settlers:
		if settlers[id] < rules.people or not state.laws.border[state.countries[id].border_law].get("leaves_alone", false):
			continue
		if not province.left_alone.has(id):
			province.left_alone[id] = now
		elif now - province.left_alone[id] >= rules.years * 12:
			province.left_alone.erase(id)
			province.own_laws[id] = now
			for pop in province.pops:
				if pop.came_from == id:
					pop.came_from = ""
			state.log_event(id, "The settlers in %s have written laws of their own. They no longer count as people of %s." % [province.name, state.countries[id].name],
				"squatters", province.id)


# --- When it comes to blows ---

static func _come_to_blows(state: GameState, province: Province) -> void:
	## The nation most settlers came from may decide, once in many years. Otherwise its border law does.
	var country: Country = state.countries[leading_settlers(province)]
	if may_ask(state, country):
		return   ## It waits at its worst until the player has answered. See quarrel_place.
	settle_quarrel(state, country, province, state.laws.border[country.border_law].answer, false)


static func may_ask(state: GameState, country: Country) -> bool:
	## Computer-run nations follow their border law.
	return country.id == state.player and PoliticsMechanic.months(state) - country.last_quarrel >= state.settling_rules.quarrel.years_between * 12


static func quarrel_place(state: GameState, country: Country) -> Province:
	## Where its settlers and native peoples are about to fight and it has to decide, or null.
	if not may_ask(state, country):
		return null
	for province: Province in state.provinces.values():
		if province.owner == "" and province.quarrel >= state.settling_rules.quarrel.fight_at and leading_settlers(province) == country.id:
			return province
	return null


static func answer_lines(state: GameState, country: Country, province: Province, answer: String) -> PackedStringArray:
	## What an answer to a quarrel does, with numbers before and after.
	var rules: Dictionary = state.settling_rules.answers[answer]
	var lines := PackedStringArray()
	var settlers := settlers_from(province, country.id)
	var natives := 0.0
	for pop in province.pops:
		if pop.came_from == "":
			natives += pop.size
	var left: float = settlers * (1.0 - rules.settlers_die) * (1.0 - rules.go_home)
	lines.append("Settlers in %s %d%%. %d → %d." % [province.name, roundi((left / maxf(settlers, 1.0) - 1.0) * 100.0), roundi(settlers), roundi(left)] if left < settlers - 0.5 else "The settlers stay in %s." % province.name)
	if rules.natives_die > 0.0:
		lines.append("Native people there -%d%%. %d → %d." % [roundi(rules.natives_die * 100.0), roundi(natives), roundi(natives * (1.0 - rules.natives_die))])
	var most: float = state.settling_rules.trust.most
	lines.append("Trust of native peoples %+d. %d → %d." % [int(rules.trust), roundi(country.trust), roundi(clampf(country.trust + rules.trust, -most, most))])
	if rules.price > 0.0:
		lines.append("Costs %d coins. Treasury %d → %d." % [int(rules.price), roundi(country.treasury), roundi(maxf(country.treasury - rules.price, 0.0))])
	if rules.militancy > 0.0 and rules.go_home > 0.0:
		lines.append("Militancy of settlers who return %+.1f." % rules.militancy)
	return lines


static func settle_quarrel(state: GameState, country: Country, province: Province, answer: String, ordered := true) -> void:
	## Ends a quarrel in one of the ways under "answers" in settling.json. ordered: the government chose it, so it pays.
	var rules: Dictionary = state.settling_rules.answers[answer]
	var home := _way_home(state, country, province)
	var gone := 0.0
	var dead := 0.0
	for pop: Pop in province.pops.duplicate():
		var ours := pop.came_from == country.id
		var lost: float = pop.size * (rules.settlers_die if ours else (rules.natives_die if pop.came_from == "" else 0.0))
		pop.size -= lost
		dead += lost
		RecordsMechanic.note_change(state, province.owner, "Killed in quarrels over land", -lost)
		if not ours or home == null:
			continue
		var leaving: float = pop.size * rules.go_home
		if leaving < 1.0:
			continue
		var going := pop if pop.size - leaving < 1.0 else _part_of(state, pop, leaving)
		gone += going.size
		going.came_from = ""
		UnrestMechanic.stir(going, rules.militancy)
		MigrationMechanic.note_movement(state, country.id, "came", going.culture, going.size)
		MigrationMechanic.move(state, going, province, home)
	province.quarrel = rules.quarrel
	if ordered:
		country.last_quarrel = PoliticsMechanic.months(state)
		if rules.price > 0.0:
			country.note_money("Arms for settlers", -minf(rules.price, maxf(country.treasury, 0.0)))
	change_trust(state, country, rules.trust)
	var news := "Settlers from %s and native peoples have fought in %s." % [country.name, province.name] if dead >= 1.0 \
		else "%s has called its settlers back from %s." % [country.name, province.name]
	if dead >= 1.0:
		news += " %d people died." % roundi(dead)
	if gone >= 1.0:
		news += " %d settlers went home." % roundi(gone)
	state.log_event(country.id, news, "squatters", province.id)


static func _way_home(state: GameState, country: Country, province: Province) -> Province:
	for id in province.neighbours:
		if state.provinces[id].owner == country.id:
			return state.provinces[id]
	return state.provinces.get(country.capital)


static func forget(province: Province) -> void:
	## When a nation takes the land in, everyone there becomes its people.
	province.quarrel = 0.0
	province.left_alone.clear()
	province.own_laws.clear()
	for pop in province.pops:
		pop.came_from = ""
