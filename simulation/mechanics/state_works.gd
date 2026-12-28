class_name StateWorksMechanic
extends RefCounted
## State buildings that serve a whole area, one of each kind for a nation in each area: the school, the courthouse, the
## mission and the barracks. Granaries follow the same rule, see FoodMechanic. The first three are run by learned people
## whom the state pays. They are built like harbours (PublicWorksMechanic), and what they do and cost is under "works"
## in data/markets.json.

const KINDS: Array[String] = ["school", "courthouse", "mission", "barracks"]


# --- Where they stand ---

static func in_area(state: GameState, country: Country, area: String, kind: String) -> Province:
	## The province of the nation in this area where the building stands, or null. After a conquest there can be two, and the larger counts.
	var best: Province = null
	for id: String in state.area_provinces.get(area, []):
		var place: Province = state.provinces[id]
		if place.owner == country.id and level(place, kind) > 0 and (best == null or level(place, kind) > level(best, kind)):
			best = place
	return best


static func level(province: Province, kind: String) -> int:
	return province.granary if kind == "granary" else TradeWorksMechanic.level(province, kind)


static func problem_with_area(state: GameState, country: Country, province: Province, kind: String) -> String:
	## Why the area cannot have it here, or "". What stands here already can always grow.
	if level(province, kind) > 0:
		return ""
	var name: String = (state.public_works.granaries if kind == "granary" else state.market_rules.works[kind])[1].name
	var there := in_area(state, country, province.area, kind)
	if there != null:
		return "One %s serves the whole area. It stands in %s." % [name.to_lower(), there.name]
	for id: String in state.area_provinces.get(province.area, []):
		var place: Province = state.provinces[id]
		if place != province and place.owner == country.id and place.public_work.get("kind", "") == kind:
			return "One %s serves the whole area. It is being built in %s." % [name.to_lower(), place.name]
	return ""


static func problem(state: GameState, country: Country, province: Province, kind: String) -> String:
	var wanted := TradeWorksMechanic.next(state, province, kind)
	if wanted.get("staff", 0) > 0 and not ClerisyMechanic.can_exist(state, country):
		return "Your people have no Clerisy who could work in it."
	if wanted.has("institution") and not country.embraced.has(wanted.institution):
		return "Your nation must first embrace %s." % String(state.institution_rules.institutions[wanted.institution].name).to_lower()
	if kind == "mission":
		if country.faith == "":
			return "Your state follows no faith."
		if state.faith_rules.faiths[country.faith].converts <= 0.0:
			var called := FaithMechanic.phrase(state, country.faith)
			return "%s%s does not seek converts." % [called.left(1).to_upper(), called.substr(1)]
	return problem_with_area(state, country, province, kind)


static func served(state: GameState, province: Province, kind: String) -> Dictionary:
	## What the building of this kind does for the province, or empty. An enemy's soldiers put an end to it.
	if province.owner == "" or province.occupier != "":
		return {}
	var place := in_area(state, state.countries[province.owner], province.area, kind)
	return {} if place == null or place.occupier != "" else TradeWorksMechanic.rules(state, place, kind)


static func land_of(state: GameState, country: Country, area: String) -> Array[Province]:
	## The provinces of the nation in an area.
	var result: Array[Province] = []
	for id: String in state.area_provinces.get(area, []):
		if state.provinces[id].owner == country.id:
			result.append(state.provinces[id])
	return result


static func people_in(state: GameState, country: Country, area: String) -> float:
	var total := 0.0
	for place in land_of(state, country, area):
		total += place.population()
	return total


# --- The learned people who work in them ---

static func staff_wanted(state: GameState, country: Country) -> float:
	var total := 0.0
	for province in country.provinces:
		for kind in KINDS:
			if province.trade_works.has(kind):
				total += TradeWorksMechanic.rules(state, province, kind).get("staff", 0)
	return total


static func staff(state: GameState, country: Country) -> float:
	## Learned people the state pays who work in these buildings. Hospitals come first.
	var wanted := staff_wanted(state, country)
	return 0.0 if wanted <= 0.0 else minf(wanted, maxf(0.0, ClerisyMechanic.posts(country).state - HealthMechanic.nurses(state, country)))


static func staffed(state: GameState, country: Country) -> float:
	## The share of their places that is filled. All of them share alike.
	var wanted := staff_wanted(state, country)
	return 1.0 if wanted <= 0.0 else staff(state, country) / wanted


# --- What they do ---

static func school_teaches(state: GameState, country: Country, area: String, filled: float) -> float:
	## The share of the people of an area who learn to read because of a school there. filled: share of its teachers it has.
	var rules: Dictionary = state.market_rules.works.school[1]
	var reach: float = rules.staff * filled * LiteracyMechanic.readers_per_teacher(state, country) * rules.reach
	return minf(rules.most, reach / maxf(people_in(state, country, area), 1.0))


static func schools(state: GameState, country: Country) -> Dictionary:
	## Area -> the share of its people who learn to read because of its school.
	var result := {}
	var filled := -1.0
	for province in country.provinces:
		if province.trade_works.has("school") and province.occupier == "":
			if filled < 0.0:
				filled = staffed(state, country)
			result[province.area] = school_teaches(state, country, province.area, filled)
	return result


static func hold(state: GameState, country: Country, targets: Dictionary) -> void:
	## Courthouses raise the control that provinces are heading for. targets: province id -> control.
	var filled := -1.0
	var done := {}
	for seat in country.provinces:
		if not seat.trade_works.has("courthouse") or seat.occupier != "" or done.has(seat.area):
			continue
		if filled < 0.0:
			filled = staffed(state, country)
		done[seat.area] = true
		for place in land_of(state, country, seat.area):
			targets[place.id] = with_court(state, targets[place.id], filled)


static func with_court(state: GameState, control: float, filled := 1.0) -> float:
	var rules: Dictionary = state.market_rules.works.courthouse[1]
	return maxf(control, minf(rules.most, control + rules.control * filled))


static func converts(state: GameState, province: Province) -> float:
	## How much faster people here take up the state's faith. 1 is usual.
	var rules := served(state, province, "mission")
	return 1.0 if rules.is_empty() else 1.0 + rules.converts * staffed(state, state.countries[province.owner])


static func mission_anger(state: GameState, province: Province) -> float:
	return served(state, province, "mission").get("militancy", 0.0)


static func musters(state: GameState, province: Province) -> float:
	## Time that a new unit from here needs, next to the usual.
	return 1.0 + served(state, province, "barracks").get("musters", 0.0)


static func refills(state: GameState, province: Province) -> float:
	## How many recruits join a unit that stands here, next to the usual.
	return 1.0 + served(state, province, "barracks").get("recruits", 0.0)


# --- Where one would do most ---

static func best_site(state: GameState, country: Country, area: String) -> Province:
	## The largest province of the nation in an area. One beside a foreign nation counts half, because it is easily lost.
	var best: Province = null
	var most := -1.0
	for place in land_of(state, country, area):
		var worth := place.population()
		if place.neighbours.any(func(id: String) -> bool: return state.provinces[id].owner != "" and state.provinces[id].owner != country.id):
			worth *= 0.5
		if worth > most:
			most = worth
			best = place
	return best


static func rule(state: GameState, country: Country, ruler: Dictionary, spare: float) -> bool:
	## A computer ruler begins at most one: a courthouse where its hold is weak, a mission among many of another faith, barracks
	## in the area of the capital, or a school in the largest area. True once work begins.
	var rules: Dictionary = state.rules.rulers.state_works
	var free := HealthMechanic.scholars(state, country)
	var areas := {}
	for province in country.provinces:
		areas[province.area] = true
	var best := {}
	var most := 0.0
	for area: String in areas:
		var site := best_site(state, country, area)
		var people := people_in(state, country, area)
		if people < rules.least_people or site == null or not site.public_work.is_empty():
			continue
		for kind in KINDS:
			if TradeWorksMechanic.level(site, kind) > 0 or problem(state, country, site, kind) != "":
				continue
			if free < state.market_rules.works[kind][1].get("staff", 0) * rules.scholars:
				continue
			var worth := people * _need_for(state, country, ruler, area, people, kind)
			if worth > most and PublicWorksMechanic.price(state, site, PublicWorksMechanic.plan(state, site, kind)) <= spare:
				most = worth
				best = {"site": site.id, "kind": kind}
	return not best.is_empty() and Commands.build_trade_work(state, country.id, best.site, best.kind) == ""


static func _need_for(state: GameState, country: Country, ruler: Dictionary, area: String, people: float, kind: String) -> float:
	## 0 to 1: how much a ruler wants one in this area.
	var rules: Dictionary = state.rules.rulers.state_works
	var land := land_of(state, country, area)
	match kind:
		"courthouse":
			var held := 0.0
			for place in land:
				held += place.control_target * place.population() / maxf(people, 1.0)
			return clampf(1.0 - held, 0.0, 1.0) if held < rules.court_below else 0.0
		"mission":
			var others := 0.0
			for place in land:
				for pop in place.pops:
					if pop.faith != country.faith:
						others += pop.size / maxf(people, 1.0)
			return others if others > rules.mission_above and FaithMechanic.law_of(state, country).conversion > 1.0 else 0.0
		"barracks":
			if not state.provinces.has(country.capital) or state.provinces[country.capital].area != area:
				return 0.0
			return ruler.get("war", {}).get("eager", 0.0) * 2.0
	return 0.2
