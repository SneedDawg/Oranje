class_name Ancestry
extends RefCounted
## Where a pop's forebears came from, in eighths, such as {"tamrin": 4, "veshari": 4}.
## The peoples in it are always ones from data/cultures.json.

const PARTS := 8


static func of_culture(state: GameState, culture: String) -> Dictionary:
	return state.cultures[culture].get("ancestry", {culture: PARTS})


static func average(shares: Array) -> Dictionary:
	## Mixes any number of ancestries evenly and rounds to eighths that add up to eight.
	var exact := {}
	for ancestry: Dictionary in shares:
		for origin: String in ancestry:
			exact[origin] = exact.get(origin, 0.0) + float(ancestry[origin]) / shares.size()
	var result := {}
	var left := PARTS
	for origin: String in exact:
		result[origin] = int(floor(exact[origin]))
		left -= result[origin]
	var order := exact.keys()
	order.sort_custom(func(a: String, b: String) -> bool:
		var rest_a: float = exact[a] - floor(exact[a])
		var rest_b: float = exact[b] - floor(exact[b])
		return rest_a > rest_b if rest_a != rest_b else a < b)
	for i in left:
		result[order[i % order.size()]] += 1
	for origin: String in result.keys():
		if result[origin] == 0:
			result.erase(origin)
	return result


static func distance(state: GameState, a: Dictionary, b: Dictionary) -> float:
	## 0 for the same ancestry, up to 1 for strangers. What two ancestries share counts as no distance.
	var only_a := {}
	var only_b := {}
	var apart := 0.0
	for origin: String in a:
		only_a[origin] = maxf(0.0, a[origin] - b.get(origin, 0))
		apart += only_a[origin]
	for origin: String in b:
		only_b[origin] = maxf(0.0, b[origin] - a.get(origin, 0))
	if apart <= 0.0:
		return 0.0
	var total := 0.0
	for x: String in only_a:
		for y: String in only_b:
			total += only_a[x] * only_b[y] * between(state, x, y)
	return total / apart / PARTS


static func between(state: GameState, a: String, b: String) -> float:
	## Set by the smallest family two peoples share, unless data/cultures.json lists the pair.
	if a == b:
		return 0.0
	for pair: String in [a + "+" + b, b + "+" + a]:
		if state.distances.has(pair):
			return state.distances[pair]
	var others := families_of(state, b)
	for family in families_of(state, a):
		if family in others:
			return state.families[family].distance
	return 1.0


static func families_of(state: GameState, culture: String) -> Array[String]:
	## From close kin out to the broadest group. A people born in the game has its parents' shared families.
	var entry: Dictionary = state.cultures[culture]
	if not entry.has("family") and entry.has("parents"):
		var shared := families_of(state, entry.parents[0])
		for parent: String in entry.parents:
			var theirs := families_of(state, parent)
			shared = shared.filter(func(family: String) -> bool: return family in theirs)
		return shared
	var result: Array[String] = []
	var family: String = entry.get("family", "")
	while family != "" and not family in result:
		result.append(family)
		family = state.families[family].get("within", "")
	return result


static func are_distant(state: GameState, a: String, b: String) -> bool:
	return distance(state, of_culture(state, a), of_culture(state, b)) > state.rules.blending.blends_directly_within


static func lean(state: GameState, ancestry: Dictionary, first: String, second: String) -> float:
	## How far an ancestry leans to the first of two peoples, in eighths. 4 is halfway.
	var to_first := distance(state, ancestry, of_culture(state, first))
	var to_second := distance(state, ancestry, of_culture(state, second))
	return PARTS * to_second / maxf(to_first + to_second, 0.001)


static func words(state: GameState, ancestry: Dictionary) -> String:
	## "6/8 Tamrin and 2/8 Veshari"
	if ancestry.size() == 1:
		return "all " + state.cultures[ancestry.keys()[0]].name
	var parts: Array[String] = []
	for origin: String in ancestry:
		parts.append("%d/%d %s" % [ancestry[origin], PARTS, state.cultures[origin].name])
	return Chronicle.join_words(parts)
