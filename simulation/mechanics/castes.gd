class_name CasteMechanic
extends RefCounted
## Decides what the law makes of families whose parents come from distant peoples.
## Open: mixed families, in one group. Castes: three ranked bands. Exclusion: all count as the lower people.
## A pop keeps its true ancestry whatever the law says, so repealing a law sorts everyone again.

const TOP_RANK := 4
const BANDS: Array[String] = ["first", "middle", "second"]


static func run(state: GameState) -> void:
	for province: Province in state.provinces.values():
		for pop: Pop in state.everyone_in(province):
			if not AssimilationMechanic.is_mixed(state, pop.culture):
				continue
			var pair: Array = state.cultures[pop.culture].parents
			if not Ancestry.are_distant(state, pair[0], pair[1]):
				continue
			var group := group_for(state, province, pair, pop.ancestry, pop.culture)
			if group == pop.culture:
				continue
			pop.culture = group
			if not AssimilationMechanic.is_mixed(state, group):
				pop.genes = Genes.with_customs_of(state, pop.genes, state.cultures[group].genes)


static func law_in(state: GameState, country: String) -> Dictionary:
	return state.caste_law_in(country)


# --- Which group a mixed pop belongs to ---

static func group_for(state: GameState, province: Province, pair: Array, ancestry: Dictionary, now := "") -> String:
	var sorting: String = law_in(state, province.owner).sorting
	if sorting == "lower":
		return lower_of(state, province.owner, pair)
	var lean := Ancestry.lean(state, ancestry, pair[0], pair[1])
	if lean >= state.rules.castes.joins_parent_at:
		return pair[0]
	if lean <= Ancestry.PARTS - state.rules.castes.joins_parent_at:
		return pair[1]
	var band := "middle"
	if lean > state.rules.castes.leans_above:
		band = "first"
	elif lean < Ancestry.PARTS - state.rules.castes.leans_above:
		band = "second"
	if sorting == "bands":
		var people := _people_of_band(state, province.owner, pair, band)
		return people if people != "" else _caste(state, pair, band)
	var families := BlendingMechanic.mixed_group(state, pair)
	if now == families:
		return families
	var nearby := BlendingMechanic.people_nearby(state, province, pair) if band == "middle" else ""
	return nearby if nearby != "" else families


static func lower_of(state: GameState, country: String, pair: Array) -> String:
	return pair[0] if _distance_to_first(state, country, pair[0]) > _distance_to_first(state, country, pair[1]) else pair[1]


static func _people_of_band(state: GameState, country: String, pair: Array, band: String) -> String:
	## A caste that has already become a people in this country, or "".
	for province in state.provinces_of(country):
		for pop in province.pops:
			var entry: Dictionary = state.cultures[pop.culture]
			if entry.get("parents", []) == pair and entry.get("band", "") == band and not AssimilationMechanic.is_mixed(state, pop.culture):
				return pop.culture
	return ""


static func from_the_start(state: GameState, culture: String) -> String:
	## A people from provinces.json. A caste such as "castaran+nahuri:middle" is made here, as nobody has been born into it yet.
	if state.cultures.has(culture) or not ":" in culture:
		return culture
	return _caste(state, Array(culture.get_slice(":", 0).split("+")), culture.get_slice(":", 1))


static func _caste(state: GameState, pair: Array, band: String) -> String:
	var id := "%s:%s" % ["+".join(pair), band]
	if not state.cultures.has(id):
		var a: Dictionary = state.cultures[pair[0]]
		var b: Dictionary = state.cultures[pair[1]]
		var genes := Genes.blend(state, a.genes, b.genes, false)
		var shares := [Ancestry.of_culture(state, pair[0]), Ancestry.of_culture(state, pair[1])]
		if band != "middle":
			var side: int = 0 if band == "first" else 1
			genes = Genes.blend(state, state.cultures[pair[side]].genes, genes, false)
			shares = [shares[side], shares[side], shares[side], shares[1 - side]]
		state.cultures[id] = {"name": _caste_name(state, pair, band), "color": Genes.cloth_color(state, genes), "genes": genes,
			"mixed": true, "caste": true, "band": band, "parents": pair, "ancestry": Ancestry.average(shares),
			"ancestors": BlendingMechanic.ancestors(state, pair[0]) + BlendingMechanic.ancestors(state, pair[1])}
	return id


static func _caste_name(state: GameState, pair: Array, band: String) -> String:
	var side: String = {"first": pair[0], "second": pair[1], "middle": "middle"}[band]
	for key: String in ["+".join(pair), "%s+%s" % [pair[1], pair[0]]]:
		if state.caste_names.has(key):
			return state.caste_names[key][side]
	var a: String = state.cultures[pair[0]].name
	var b: String = state.cultures[pair[1]].name
	if band == "middle":
		return "%s-%s" % [a, b]
	return "Half-" + (a if band == "first" else b)


# --- What rank means ---

static func rank(state: GameState, country: String, culture: String) -> int:
	## 4 for the country's first people and its close kin, down to 0 for strangers.
	var law := law_in(state, country)
	var distance := _distance_to_first(state, country, culture)
	if law.sorting == "families" or is_first_or_kin(state, country, culture):
		return TOP_RANK
	if law.sorting == "lower":
		return 0
	return clampi(roundi((1.0 - distance) * TOP_RANK), 0, TOP_RANK - 1)


static func is_first_or_kin(state: GameState, country: String, culture: String) -> bool:
	## True for the first people and its kin, whatever the law says. Kin means that none of its forebears
	## were strangers to the first people. All settlers are kin, for example.
	var key := "%s %s" % [country, culture]
	if not state.known_kin.has(key):
		state.known_kin[key] = _is_kin(state, country, culture)
	return state.known_kin[key]


static func _is_kin(state: GameState, country: String, culture: String) -> bool:
	var first: String = state.countries[country].first_people if country != "" else ""
	return first == "" or is_kin_of(state, culture, first)


static func is_kin_of(state: GameState, culture: String, first: String) -> bool:
	if Ancestry.distance(state, Ancestry.of_culture(state, culture), Ancestry.of_culture(state, first)) <= state.rules.castes.close_distance:
		return true
	for origin: String in Ancestry.of_culture(state, culture):
		if Ancestry.are_distant(state, origin, first):
			return false
	return true


static func _distance_to_first(state: GameState, country: String, culture: String) -> float:
	var first: String = state.countries[country].first_people if country != "" else ""
	if first == "":
		return 0.0   ## Land without a state, and a country that puts nobody first, rank everyone alike.
	var key := "%s %s" % [country, culture]
	if not state.known_distances.has(key):
		state.known_distances[key] = Ancestry.distance(state, Ancestry.of_culture(state, culture), Ancestry.of_culture(state, first))
	return state.known_distances[key]


static func may_enter(state: GameState, country: String, culture: String, from: String, to: String) -> bool:
	## The law stops people from rising. It never forces anyone out of a class they already have.
	## This law speaks of mixed families only. What whole peoples may do comes from their standing.
	if state.classes[to].rank <= state.classes[from].rank:
		return true
	if WardshipMechanic.holds(state, country, culture) and not to in state.rules.wardship.classes:
		return false
	if not StandingMechanic.may_enter_class(state, country, culture, to):
		return false
	var limits: Array = law_in(state, country).get("highest_class_rank", [])
	if limits.is_empty() or not AssimilationMechanic.is_mixed(state, culture):
		return true
	return state.classes[to].rank <= limits[rank(state, country, culture)]


static func marriage(state: GameState, country: String, a: String, b: String) -> float:
	## How much the law slows marriage between two groups. 1 is not at all.
	var steps: Array = law_in(state, country).get("marriage_by_rank_gap", [])
	if steps.is_empty():
		return 1.0
	return steps[mini(absi(rank(state, country, a) - rank(state, country, b)), steps.size() - 1)]


static func acceptance(state: GameState, country: String, pop: Pop, culture: String) -> float:
	## How easily a people takes this pop in. Distant ancestry makes it slow, and so does rising in rank.
	var ease := maxf(state.rules.castes.strangers_join, 1.0 - Ancestry.distance(state, pop.ancestry, Ancestry.of_culture(state, culture)))
	if country != "":
		ease *= StandingMechanic.entry(state, country, pop.culture).joins * CharterMechanic.joins(state, country, pop.culture)
	if rank(state, country, culture) > rank(state, country, pop.culture):
		ease *= law_in(state, country).get("passing", 1.0)
	return ease
