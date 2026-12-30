class_name OriginMechanic
extends RefCounted
## How the first families of a mixed people met, and what follows from it: how soon they become a people,
## whose customs they keep and which way of life. BlendingMechanic asks here. Every number is in data/mixing.json.

const USUAL := "neighbours"


# --- Marriages ---

static func traders_among(state: GameState, pops: Array[Pop]) -> Dictionary:
	## culture -> class -> people who came to trade or to serve.
	var result := {}
	for pop in pops:
		if pop.unit != 0 or pop.pop_class in state.mixing_rules.marriages.traders:
			var classes: Dictionary = result.get_or_add(pop.culture, {})
			classes[pop.pop_class] = classes.get(pop.pop_class, 0.0) + pop.size
	return result


static func has_enough_traders(state: GameState, traders: Dictionary, culture: String, everyone: float) -> bool:
	var people := 0.0
	for pop_class: String in traders.get(culture, {}):
		people += traders[culture][pop_class]
	return people >= maxf(1.0, everyone * state.mixing_rules.marriages.least_traders)


static func far_from_home(state: GameState, traders: Dictionary, people: Dictionary, culture: String, pop_class: String) -> float:
	## Share of a class that are traders or soldiers with few of their own people here.
	if not traders.get(culture, {}).has(pop_class):
		return 0.0
	var own := 0.0
	var everyone := 0.0
	for other: String in people:
		for each: String in people[other]:
			everyone += people[other][each]
			if other == culture:
				own += people[other][each]
	if own >= everyone * state.mixing_rules.marriages.trader_share_below:
		return 0.0
	return clampf(traders[culture][pop_class] / maxf(people[culture][pop_class], 0.001), 0.0, 1.0)


static func kind_of(state: GameState, class_a: String, class_b: String) -> String:
	## Leaves out trade, which depends on more than class.
	var rules: Dictionary = state.mixing_rules.marriages
	if in_bondage(state, class_a) or in_bondage(state, class_b):
		return "bondage"
	if (class_a in rules.town or class_b in rules.town) and not class_a in rules.country and not class_b in rules.country:
		return "town"
	return USUAL


static func in_bondage(state: GameState, pop_class: String) -> bool:
	return state.classes[pop_class].get("owned", false)


static func note(state: GameState, province: Province, pair: Array, class_a: String, class_b: String, givers: float, far_a: float, far_b: float) -> void:
	## Remembers a month of marriages between two full peoples: givers from each side, and which part of each came to trade.
	var meeting: Dictionary = province.meetings.get_or_add("+".join(pair), {"kinds": {}, "sides": {}})
	var kind := kind_of(state, class_a, class_b)
	var trade := maxf(far_a, far_b)
	meeting.kinds[kind] = meeting.kinds.get(kind, 0.0) + givers * (1.0 - trade)
	meeting.kinds.trade = meeting.kinds.get("trade", 0.0) + givers * trade
	for side: Array in [[pair[0], class_a, far_a], [pair[1], class_b, far_b]]:
		var entry: Dictionary = meeting.sides.get_or_add(side[0], {"people": 0.0, "rank": 0.0, "traders": 0.0, "enslaved": 0.0})
		entry.people += givers
		entry.rank += givers * state.classes[side[1]].rank
		entry.traders += givers * side[2]
		entry.enslaved += givers * float(in_bondage(state, side[1]))


static func of(province: Province, parents: Array) -> String:
	## How most of the first families here met.
	var kinds: Dictionary = province.meetings.get("+".join(parents), {}).get("kinds", {})
	var best := USUAL
	for kind: String in kinds:
		if kinds[kind] > kinds.get(best, 0.0):
			best = kind
	return best


static func entry(state: GameState, origin: String) -> Dictionary:
	return state.mixing_rules.origins[origin]


# --- Customs ---

static func settle_customs(state: GameState, province: Province, parents: Array, genes: String, origin: String) -> Dictionary:
	## The customs of a new people: {genes, dressed_by}. Cloth colour and body stay as they were in "genes".
	var rules: Dictionary = state.mixing_rules.customs
	var winners := {}
	for custom: String in rules.decided_by:
		var by: String = entry(state, origin).get("customs", {}).get(custom, rules.decided_by[custom])
		var side := favoured(state, province, parents, custom, by)
		if not custom in entry(state, origin).get("always", []) and state.rng.randf() >= rules.wins:
			side = parents[1] if side == parents[0] else parents[0]
		winners[custom] = side
	for custom: String in rules.goes_with:
		winners[custom] = winners[rules.goes_with[custom]]
	for custom: String in winners:
		var slot := Genes.slot_index(state, custom)
		genes = Genes.with_letter(genes, slot, state.cultures[winners[custom]].genes[slot])
	return {"genes": genes, "dressed_by": winners.garment}


static func favoured(state: GameState, province: Province, parents: Array, custom: String, by: String) -> String:
	## The parent that a custom probably comes from.
	var a: String = parents[0]
	var b: String = parents[1]
	var sides: Dictionary = province.meetings.get("+".join(parents), {}).get("sides", {})
	var lead := 0.0   ## Above 0 for the first parent, below 0 for the second.
	match by:
		"land":
			lead = float(suits(state, province, custom, a)) - float(suits(state, province, custom, b))
		"rank":
			lead = _rank(state, province, sides, a) - _rank(state, province, sides, b)
			if absf(lead) < state.mixing_rules.customs.rank_gap:
				lead = 0.0
		"traders", "enslaved":
			lead = _part(sides, a, by) - _part(sides, b, by)
		"locals":
			lead = _part(sides, b, "traders") - _part(sides, a, "traders")
			if is_zero_approx(lead):
				lead = _months_here(province, a) - _months_here(province, b)
				if absf(lead) < state.mixing_rules.customs.rooted_months:
					lead = 0.0
	if is_zero_approx(lead):
		var people := province.people_by("culture")
		lead = people.get(a, 0.0) - people.get(b, 0.0)
	if is_zero_approx(lead):
		lead = state.rng.randf() - 0.5
	return a if lead > 0.0 else b


static func suits(state: GameState, province: Province, custom: String, culture: String) -> bool:
	var letter: String = state.cultures[culture].genes[Genes.slot_index(state, custom)]
	var places: Array = state.mixing_rules.suits[custom][letter]
	return province.ground in places or "coast" in places and Routes.is_coast(state, province.id)


static func _part(sides: Dictionary, culture: String, what: String) -> float:
	return sides[culture][what] / maxf(sides[culture].people, 0.001) if sides.has(culture) else 0.0


static func _rank(state: GameState, province: Province, sides: Dictionary, culture: String) -> float:
	return _part(sides, culture, "rank") + StandingMechanic.scale(state).find(StandingMechanic.of(state, province.owner, culture))


static func _months_here(province: Province, culture: String) -> float:
	var months := 0.0
	var people := 0.0
	for pop in province.pops:
		if pop.culture == culture:
			months += pop.months_here * pop.size
			people += pop.size
	return months / maxf(people, 1.0)


# --- Ways of life ---

static func way_of_families(state: GameState, province: Province, sources: Array[Pop]) -> String:
	## New mixed families live like one of the homes they came from.
	if sources.is_empty():
		return ""
	var home: Pop = sources[state.rng.rand_weighted(PackedFloat32Array(sources.map(func(pop: Pop) -> float: return pop.size)))]
	return home.way if home.way != "" and WaysMechanic.fits(state, province.id, home.way) else ""


static func give_ways(state: GameState, province: Province, culture: String, members: Array[Pop], origin: String) -> void:
	## The new people's own way, and others that some of its families still live by.
	var counts := {}
	for pop in members:
		if pop.way != "" and WaysMechanic.fits(state, province.id, pop.way):
			counts[pop.way] = counts.get(pop.way, 0.0) + pop.size
	var least: float = DriftMechanic.people_in(members) * state.mixing_rules.ways.keeps_above
	var kept := counts.keys().filter(func(way: String) -> bool: return counts[way] >= least)
	kept.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	if entry(state, origin).has("way"):
		kept.erase(entry(state, origin).way)
		kept.push_front(entry(state, origin).way)
	if not kept.is_empty():
		state.cultures[culture].way = kept[0]
		state.cultures[culture].learned_ways = kept.slice(1)


# --- For the player ---

static func progress(state: GameState, province: Province) -> String:
	## One line for each group of mixed families here that is not a people yet.
	var rules: Dictionary = state.rules.blending
	var people := province.people_by("culture")
	var lines: Array[String] = []
	for mixed: String in province.mixed_since:
		if not people.has(mixed) or not AssimilationMechanic.is_mixed(state, mixed):
			continue
		var origin := entry(state, of(province, state.cultures[mixed].parents))
		lines.append("%s families met %s. They become a people with %d people, %d%% of the province and %d years here. Now: %d people, %d%%, %d years." % [
			state.cultures[mixed].name, origin.met, int(rules.culture_people), roundi(rules.culture_share * 100.0), int(origin.years),
			roundi(people[mixed]), roundi(100.0 * people[mixed] / province.population()), floori((BlendingMechanic._month_number(state) - province.mixed_since[mixed]) / 12.0)])
	return "\n".join(lines)
