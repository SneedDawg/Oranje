class_name WarRecordMechanic
extends RefCounted
## Keeps the record of every war: battles, sieges, losses and what happened to the people it reached.
## While a war lasts its record is war.record. At the peace it moves to GameState.war_history, oldest first.
##
## A record: {id, name, attacker, defender, attackers, defenders, names, aim, place, start, since, end, result, partial,
##   fights, smaller, losses, places, looting, sieges, hungry}.
## fights: {kind, place, where, start, days, men, lost, captured, winner}. men, lost and captured are by country.
##   kind is battle, assault, siege or ship. winner is attackers, defenders or "".
## smaller: the fights left out of a finished record, {fights, lost}.
## losses: country -> {people, battle, hardship, sea, captured, hunger, looters, fighting, slaves}.
## places: province -> {name, owner, people, after, dead, slaves, coins}.
## looting: country -> {places, coins, dead, slaves}. places is how many it has stripped, as a sum of shares.
## sieges and hungry are only kept while the war lasts: sieges under way, and where people already went short before it.
## Names are kept as they were at the time, because provinces and nations change theirs.

const FIGHTS_KEPT := 12     ## In a finished record. The rest are only counted.
const PLACES_KEPT := 5
const LOST_AS_SOLDIERS := ["battle", "hardship", "sea", "captured"]
const LOST_AS_CIVILIANS := ["hunger", "looters", "fighting"]
const ORDINALS := ["", "", "Second ", "Third ", "Fourth ", "Fifth ", "Sixth ", "Seventh ", "Eighth ", "Ninth ", "Tenth "]


# --- Opening and closing ---

static func open(state: GameState, war: Dictionary, partial := false) -> void:
	war.record = {"id": war.id, "name": _name_for(state, war), "attacker": war.attacker, "defender": war.defender, "attackers": [], "defenders": [], "names": {},
		"aim": WarMechanic.aim_text(state, war), "place": war.province, "start": state.calendar.text(), "since": today(state), "end": "", "result": "", "partial": partial,
		"fights": [], "smaller": {}, "losses": {}, "places": {}, "looting": {}, "sieges": {}, "hungry": {}}
	for side: String in ["attackers", "defenders"]:
		for country: String in war[side]:
			add(state, war, country, side)


static func add(state: GameState, war: Dictionary, country: String, side: String) -> void:
	## A nation enters the war.
	var record := of(state, war)
	if record.losses.has(country):
		return
	record[side].append(country)
	record.names[country] = state.countries[country].name
	record.losses[country] = {"people": state.population_of(country)}
	for province in state.countries[country].provinces:
		var short := _short_of_food(province)
		if short > 0.01:
			record.hungry[province.id] = short


static func of(state: GameState, war: Dictionary) -> Dictionary:
	## The record of a war under way. A war from an older save is recorded from now on.
	if not war.has("record"):
		open(state, war, true)
	return war.record


static func find(state: GameState, id: int) -> Dictionary:
	if state.wars.has(id):
		return of(state, state.wars[id])
	for record: Dictionary in state.war_history:
		if record.id == id:
			return record
	return {}


static func all(state: GameState) -> Array[Dictionary]:
	## Newest first, with the wars still under way on top.
	var result: Array[Dictionary] = []
	for war: Dictionary in state.wars.values():
		result.append(of(state, war))
	result.append_array(state.war_history)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.since > b.since if (a.end == "") == (b.end == "") else a.end == "")
	return result


static func close(state: GameState, war: Dictionary, result: String) -> void:
	## The war is over. Call it before anything changes hands.
	var record := of(state, war)
	for province: String in record.sieges.keys():
		_end_siege(state, war, province, "")
	for id: String in record.places:
		record.places[id].after = state.provinces[id].population()
	record.end = state.calendar.text()
	record.result = result
	record.days = today(state) - record.since
	record.erase("sieges")
	record.erase("hungry")
	record.fights.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return cost_of(a) > cost_of(b))
	for fight: Dictionary in record.fights.slice(FIGHTS_KEPT):
		record.smaller.fights = record.smaller.get("fights", 0) + 1
		for country: String in fight.lost:
			var lost: Dictionary = record.smaller.get_or_add("lost", {})
			lost[country] = lost.get(country, 0.0) + fight.lost[country]
	record.fights = record.fights.slice(0, FIGHTS_KEPT)
	record.fights.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.day < b.day)
	var places := places_by_harm(record)
	for id: String in places.slice(PLACES_KEPT):
		record.places.erase(id)
	state.war_history.append(record)


static func _name_for(state: GameState, war: Dictionary) -> String:
	var name := "War"
	match war.aim:
		"province":
			name = "%s War" % String(state.provinces[war.province].name).trim_prefix("The ")
		"freedom":
			name = "War of Freedom of %s" % String(state.countries[war.attacker].map_name).trim_prefix("The ").capitalize()
		_:
			name = "%s Payment War" % String(state.countries[war.defender].map_name).trim_prefix("The ").capitalize()
	var before := 1
	for other: Dictionary in state.war_history + state.wars.values().filter(func(one: Dictionary) -> bool: return one.has("record")).map(func(one: Dictionary) -> Dictionary: return one.record):
		before += int(other.name.ends_with(" " + name))
	var ordinal: String = ORDINALS[before] if before < ORDINALS.size() else "%d%s " % [before, "th" if before % 100 in [11, 12, 13] else {1: "st", 2: "nd", 3: "rd"}.get(before % 10, "th")]
	return "The %s%s" % [ordinal, name]


static func today(state: GameState) -> int:
	## Days since the year 0, near enough to tell how long something took.
	return roundi(state.calendar.year * 365.25 + (state.calendar.month - 1) * 30.44) + state.calendar.day


# --- Fights ---

static func note_battle(state: GameState, province: Province, battle: Dictionary) -> void:
	## A battle on land is over. battle is its entry in GameState.battles.
	for war: Dictionary in state.wars.values():
		var fighting: Array = battle.keys().filter(func(country: String) -> bool: return WarMechanic.side_of(war, country) != "")
		if not fighting.any(func(country: String) -> bool: return country in war.attackers) or not fighting.any(func(country: String) -> bool: return country in war.defenders):
			continue
		var fight := _fight_at(state, province, "battle")
		var fled := {"attackers": false, "defenders": false}
		for country: String in fighting:
			var side: Dictionary = battle[country]
			fight.men[country] = side.men
			fight.lost[country] = side.lost
			if side.get("captured", 0.0) > 0.0:
				fight.captured[country] = side.captured
			if side.has("assault"):
				fight.kind = "assault"
			fight.days = maxi(fight.days, side.get("days", 1))
			fight.start = side.get("start", fight.start)
			fight.day = side.get("day", fight.day)
			if side.fled:
				fled[WarMechanic.side_of(war, country)] = true
		if fled.attackers != fled.defenders:
			fight.winner = "defenders" if fled.attackers else "attackers"
		of(state, war).fights.append(fight)
		reach(state, war, province)


static func _fight_at(state: GameState, province: Province, kind: String) -> Dictionary:
	return {"kind": kind, "place": province.id, "where": province.name, "start": state.calendar.text(), "day": today(state), "days": 1, "men": {}, "lost": {}, "captured": {}, "winner": ""}


static func note_siege(state: GameState, war: Dictionary, province: Province, by: String, men: float, holder: String, garrison: float) -> void:
	## A fort is surrounded.
	var sieges: Dictionary = of(state, war).sieges
	if not sieges.has(province.id):
		sieges[province.id] = _fight_at(state, province, "siege")
		sieges[province.id].men = {by: men, holder: garrison}
		sieges[province.id].lost = {by: 0.0, holder: 0.0}
	reach(state, war, province)


static func note_fall(state: GameState, war: Dictionary, province: Province, holder: String, men: float, stormed: bool) -> void:
	## A fort has given up. After a storm the assault tells the story, and the siege is left out.
	var record := of(state, war)
	state.countries[holder].fallen += men
	lose(state, holder, "captured", men, war)
	if stormed:
		record.sieges.erase(province.id)
		var battle: Dictionary = state.battles.get(province.id, {}).get(holder, {})
		if not battle.is_empty():
			battle.captured = battle.get("captured", 0.0) + men
	elif record.sieges.has(province.id):
		record.sieges[province.id].captured[holder] = men
		_end_siege(state, war, province.id, WarMechanic.side_of(war, WarMechanic.foe(war, holder)))


static func _end_siege(state: GameState, war: Dictionary, province: String, winner: String) -> void:
	var record := of(state, war)
	var siege: Dictionary = record.sieges[province]
	siege.days = maxi(1, today(state) - siege.day)
	siege.winner = winner
	record.sieges.erase(province)
	record.fights.append(siege)


static func note_ship(state: GameState, war: Dictionary, unit: ArmyUnit, where: String, men: float, by: Array) -> void:
	## A ship has gone down, or a troopship with everyone aboard.
	var fight := {"kind": "ship", "place": "", "where": where, "what": unit.name, "start": state.calendar.text(), "day": today(state), "days": 1,
		"men": {unit.country: men}, "lost": {unit.country: men}, "captured": {}, "winner": WarMechanic.side_of(war, by[0])}
	of(state, war).fights.append(fight)


# --- People ---

static func lose(state: GameState, country: String, cause: String, people: float, war := {}) -> void:
	## Adds to the losses of a nation. Without a war it is the oldest one it is in.
	if people <= 0.0:
		return
	if war.is_empty():
		var wars := WarMechanic.wars_of(state, country)
		if wars.is_empty():
			return
		war = wars[0]
	var losses: Dictionary = of(state, war).losses
	if losses.has(country):
		losses[country][cause] = losses[country].get(cause, 0.0) + people


static func lose_to(state: GameState, country: String, enemy: String, cause: String, people: float) -> void:
	## Losses in a fight. Those against rebels belong to no war.
	if state.countries.has(country):
		state.countries[country].fallen += people
	var war := WarMechanic.between(state, country, enemy)
	if not war.is_empty():
		lose(state, country, cause, people, war)


static func reach(state: GameState, war: Dictionary, province: Province) -> Dictionary:
	## The war has come to a province. Returns what is known of it.
	var places: Dictionary = of(state, war).places
	if not places.has(province.id):
		places[province.id] = {"name": province.name, "owner": province.owner, "people": province.population(), "after": 0.0, "dead": 0.0, "slaves": 0.0, "coins": 0.0}
	return places[province.id]


static func note_dead(state: GameState, war: Dictionary, province: Province, cause: String, people: float) -> void:
	## Civilians killed by the war in one of its places.
	if people > 0.0 and province.owner != "":
		reach(state, war, province).dead += people
		lose(state, province.owner, cause, people, war)


static func fighting_nearby(state: GameState, province: Province, soldiers: float, countries: Array) -> void:
	## A few civilians die for every ten soldiers killed around their homes.
	if soldiers <= 0.0 or province.owner == "":
		return
	var people := province.population()
	var killed: float = minf(soldiers * state.war_rules.civilians.per_soldier, people * state.war_rules.civilians.most_daily)
	if killed <= 0.0:
		return
	for pop in province.pops:
		pop.size *= 1.0 - killed / people
	RecordsMechanic.count(province, "died", killed)
	RecordsMechanic.note_change(state, province.owner, "Civilians killed in fighting", -killed)
	for war: Dictionary in state.wars.values():
		if WarMechanic.side_of(war, province.owner) != "" and countries.any(func(country: String) -> bool: return WarMechanic.side_of(war, country) != ""):
			note_dead(state, war, province, "fighting", killed)
			return


static func count_hunger(state: GameState) -> void:
	## Each month, right after the hungry have died: how many of them the war has killed. It counts where the enemy or a
	## blockade shuts food out and where an army ate from the stores, less what people went short of before the war.
	if state.wars.is_empty():
		return
	var counted := {}
	for war: Dictionary in state.wars.values():
		var record := of(state, war)
		for id: String in record.sieges.keys():   ## The besiegers have gone.
			if state.provinces[id].siege_by == "":
				_end_siege(state, war, id, WarMechanic.side_of(war, state.provinces[id].owner))
		for country: String in war.attackers + war.defenders:
			if counted.has(country):
				continue
			counted[country] = true
			for province in state.countries[country].provinces:
				if province.taken_by_army <= 0.0 and not FoodMechanic.is_cut_off(state, province):
					continue
				var extra: float = _short_of_food(province) - record.hungry.get(province.id, 0.0)
				if extra > 0.01:
					note_dead(state, war, province, "hunger", extra * province.population() * state.rules.births_and_deaths.hunger_deaths_yearly / 12.0)


static func _short_of_food(province: Province) -> float:
	## The share of their food that people here go without.
	var short := 0.0
	var people := 0.0
	for pop in province.pops:
		short += pop.size * (1.0 - pop.food)
		people += pop.size
	return short / maxf(people, 1.0)


# --- Reading a record ---

static func sum(entry: Dictionary, causes: Array) -> float:
	var total := 0.0
	for cause: String in causes:
		total += entry.get(cause, 0.0)
	return total


static func soldiers_lost(record: Dictionary) -> float:
	var total := 0.0
	for country: String in record.losses:
		total += sum(record.losses[country], LOST_AS_SOLDIERS)
	return total


static func civilians_lost(record: Dictionary) -> float:
	var total := 0.0
	for country: String in record.losses:
		total += sum(record.losses[country], LOST_AS_CIVILIANS)
	return total


static func is_quiet(record: Dictionary) -> bool:
	## A war without a fight and without civilian deaths. Its peace is told in one sentence.
	return record.fights.is_empty() and civilians_lost(record) < 1.0 and record.looting.is_empty()


static func cost_of(fight: Dictionary) -> float:
	var total := 0.0
	for who: Dictionary in [fight.lost, fight.captured]:
		for country: String in who:
			total += who[country]
	return total


static func places_by_harm(record: Dictionary) -> Array:
	var ids: Array = record.places.keys().filter(func(id: String) -> bool: return record.places[id].dead + record.places[id].slaves + record.places[id].coins >= 1.0)
	ids.sort_custom(func(a: String, b: String) -> bool: return record.places[a].dead + record.places[a].slaves > record.places[b].dead + record.places[b].slaves)
	return ids + record.places.keys().filter(func(id: String) -> bool: return not id in ids)
