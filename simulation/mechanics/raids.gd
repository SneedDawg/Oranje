class_name RaidMechanic
extends RefCounted
## Riders who cross a border in peace to take captives. Only nations with a custom that allows it (allows: "raids" in
## data/customs.json) can do this. The people taken are sold to the gentry, as captives in a war are.
## Raids anger the nation that is raided and give it a just cause for war. Numbers are under "raids" in data/war.json.

const MEMORY := "Raids on their people"   ## What the raided nation holds against the raider. Its month is that of the last raid.


static func rules(state: GameState) -> Dictionary:
	return state.war_rules.raids


static func may(state: GameState, country: Country) -> bool:
	return country.customs.any(func(custom: String) -> bool: return CustomMechanic.about(state, custom).get("allows", "") == "raids")


static func targets(state: GameState, country: String, other: String) -> Array[Province]:
	## Provinces of another nation that riders can reach: those that touch its own land.
	var result: Array[Province] = []
	for province in state.countries[other].provinces:
		if province.occupier == "" and province.neighbours.any(func(id: String) -> bool: return state.provinces[id].owner == country and state.provinces[id].occupier == ""):
			result.append(province)
	return result


static func problem(state: GameState, country: String, province: Province) -> String:
	## Why a nation cannot raid a province now, or "".
	var raider: Country = state.countries[country]
	if not may(state, raider):
		return "Your nation does not send out raiders."
	if province.owner in ["", country] or not province in targets(state, country, province.owner):
		return "Raiders can only reach foreign provinces next to your own."
	var stopped := WarMechanic.problem(state, country, province.owner)
	if stopped != "":
		return stopped
	if LootingMechanic.done(state, raider, province, "captives") != "captives":
		return "There is nobody there your gentry may hold, or nobody to hold them."
	var rest := months_of_rest(state, country, province.owner)
	if rest > 0:
		return "They are on their guard. You can raid them again in %d months." % rest
	return "" if raider.treasury >= rules(state).coins else "You need %d coins." % int(rules(state).coins)


static func months_of_rest(state: GameState, country: String, other: String) -> int:
	return maxi(0, _last(state, country, other) + int(rules(state).rest_years) * 12 - PoliticsMechanic.months(state))


static func gave_cause(state: GameState, raider: String, victim: String) -> bool:
	return PoliticsMechanic.months(state) - _last(state, raider, victim) < int(rules(state).cause_years) * 12


static func _last(state: GameState, raider: String, victim: String) -> int:
	return int(state.memories.get(victim + ">" + raider, {}).get(MEMORY, {}).get("month", -100000))


static func chance(state: GameState, province: Province) -> float:
	## Soldiers and walls in the province make success less likely.
	var soldiers := 0.0
	for unit: ArmyUnit in state.units_in(province.id):
		if unit.country == province.owner and ArmyMechanic.kind(state, unit).category == "soldiers":
			soldiers += unit.pop.size
	return clampf(rules(state).chance - soldiers / 100.0 * rules(state).per_100_soldiers - province.defences * rules(state).per_defence, rules(state).least_chance, 1.0)


static func captives(state: GameState, country: String, province: Province) -> float:
	## How many people a raid that succeeds carries off.
	var there := 0.0
	for pop in province.pops:
		if LootingMechanic.can_take(state, state.countries[country], pop):
			there += pop.size
	return minf(rules(state).captives, there * rules(state).most_share)


static func start(state: GameState, country: String, province: Province) -> Dictionary:
	## {won, people, coins}. The caller has checked problem().
	var raider: Country = state.countries[country]
	var victim: String = province.owner
	var won := state.rng.randf() < chance(state, province)
	var result := {"won": won, "people": 0.0, "coins": 0.0}
	raider.note_money("Raids", -rules(state).coins)
	var costs := LootingMechanic.infamy(state, country, province, "captives")
	for id: String in costs:
		if id != victim:
			DiplomacyMechanic.remember(state, id, country, "Infamy", -costs[id] * rules(state).infamy, state.war_rules.looting.infamy_most)
	DiplomacyMechanic.remember(state, victim, country, MEMORY, -rules(state).standing)
	for pop in province.pops:
		UnrestMechanic.stir(pop, rules(state).militancy)
	if won:
		var taken := LootingMechanic.take_captives(state, raider, province, captives(state, country, province))
		result.people = taken.people
		result.coins = taken.coins
		raider.note_money("Captives sold", taken.coins)
	var text := "Raiders from %s attacked %s and %s." % [raider.name, province.name,
		"carried off %d people" % roundi(result.people) if won else "were driven off"]
	state.log_event(victim, text, "raid", province.id)
	if victim != state.player:
		state.log_event(state.player, text, "raid" if country == state.player else "war_abroad", province.id)
	return result


# --- Computer nations ---

static func rule(state: GameState, country: Country) -> void:
	## Once a year: raids the place where it can expect the most captives, unless it already holds more than it can guard.
	if not may(state, country) or not WarMechanic.wars_of(state, country.id).is_empty() or country.provinces.any(func(place: Province) -> bool: return state.revolts.has(place.id)):
		return
	if country.treasury < rules(state).coins * 2.0 or held_share(country) >= rules(state).rulers_most_held:
		return
	var best: Province = null
	var most := 0.0
	for id: String in state.countries:
		for province in targets(state, country.id, id) if id != country.id else []:
			var hope := chance(state, province) * captives(state, country.id, province)
			if hope > most and chance(state, province) >= 0.5 and problem(state, country.id, province) == "":
				most = hope
				best = province
	if best != null:
		Commands.raid(state, country.id, best.id)


static func held_share(country: Country) -> float:
	## The share of its people who are enslaved.
	var held := 0.0
	var all := 0.0
	for province in country.provinces:
		for pop in province.pops:
			all += pop.size
			held += pop.size if pop.owner != 0 else 0.0
	return held / maxf(all, 1.0)
