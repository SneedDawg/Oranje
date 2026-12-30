class_name ResearchMechanic
extends RefCounted
## Techs: single inventions, learned one at a time. The clergy in posts make research points. Being early is expensive. Techs
## also pass on by themselves from neighbours and trade partners, very slowly, and foreign masters can be hired to teach one.
## Every number is in data/research.json. Country.research keeps how much of each tech is learned, as a share, so that a
## change in its cost never takes anything away.


static func rules(state: GameState) -> Dictionary:
	return state.research_rules


static func about(state: GameState, tech: String) -> Dictionary:
	return state.research_rules.techs[tech]


static func begin(state: GameState) -> void:
	for tech: String in rules(state).techs:
		start(state, tech)
	for country: Country in state.countries.values():
		find_contacts(state, country)
		country.researched = {"points": total(points(state, country)), "tech": ""}


static func start(state: GameState, tech: String) -> void:
	## Gives a tech to the nations that know it from the start.
	for id: String in about(state, tech).get("starts_in", []):
		if state.countries.has(id):
			state.countries[id].techs[tech] = PoliticsMechanic.months(state)
			state.countries[id].research.erase(tech)


# --- Points ---

static func has_print(state: GameState, country: Country) -> bool:
	return country.embraced.has(rules(state).points.print)


static func universities(country: Country) -> int:
	return country.provinces.filter(func(province: Province) -> bool: return TradeWorksMechanic.level(province, "university") > 0).size()


static func points(state: GameState, country: Country) -> Dictionary:
	## Where last month's points came from: {posts: [{name, people, points}], leaning, readers, print}. The last three multiply.
	var worth: Dictionary = rules(state).points
	var posts := ClergyMechanic.posts(country)
	posts.state = HealthMechanic.scholars(state, country) * rules(state).work[country.scholars].inquire
	var seats: float = universities(country) * worth.seats
	var in_university := 0.0
	var result := {"posts": [] as Array[Dictionary], "leaning": 1.0 + worth.leaning * ClergyMechanic.pull(country),
		"readers": 1.0 + maxf(country.literacy, 0.0), "print": 1.0 if has_print(state, country) else worth.no_print}
	for source: String in ["state", "gentry", "merchants", "fees", "church"]:
		var people: float = posts[source]
		if source != "church":
			var seated := minf(people, seats - in_university)
			in_university += seated
			people -= seated
		if people >= 0.5:
			var name := "The state's scholars" if source == "state" else ClergyMechanic.source_name(source)
			result.posts.append({"name": name, "people": people, "points": people / 100.0 * worth[source]})
	if in_university >= 0.5:
		var each: float = worth.laboratory if country.embraced.has(worth.laboratories) else worth.university
		result.posts.push_front({"name": "Universities", "people": in_university, "points": in_university / 100.0 * each})
	return result


static func total(parts: Dictionary) -> float:
	var sum := 0.0
	for post: Dictionary in parts.posts:
		sum += post.points
	return sum * parts.leaning * parts.readers * parts.print


# --- What a tech costs ---

static func age_now(state: GameState) -> int:
	## 1 to 4.
	var ages: Array = rules(state).ages
	var age := 1
	for i in ages.size():
		if state.calendar.year >= ages[i].from:
			age = i + 1
	return age


static func cost_parts(state: GameState, country: Country, tech: String) -> Dictionary:
	## Reason -> what it multiplies the cost by.
	var costs: Dictionary = rules(state).costs
	var entry := about(state, tech)
	var result := {}
	var early: float = entry.year - state.calendar.year
	if early > 0.0:
		result["%d years before its date" % int(early)] = 1.0 + early * costs.early_yearly
	var known := teachers(state, country, tech).size()
	if known > 0:
		result["1 neighbour or trade partner knows it" if known == 1 else "%d neighbours or trade partners know it" % known] = 1.0 - minf(costs.partners_most, known * costs.partner)
	if entry.has("need") and needed(state, country, entry.need.what):
		result[entry.need.text] = 1.0 - costs.need
	if entry.age < age_now(state):
		result["It belongs to an earlier age"] = 1.0 - costs.old
	return result


static func cost(state: GameState, country: Country, tech: String) -> float:
	var result: float = rules(state).ages[int(about(state, tech).age) - 1].cost * sqrt(maxf(state.population_of(country.id), 1.0) / rules(state).costs.usual_people)
	result *= about(state, tech).get("cost", 1.0)
	var parts := cost_parts(state, country, tech)
	for part: String in parts:
		result *= parts[part]
	return result


static func left(state: GameState, country: Country, tech: String) -> float:
	## Points still to go.
	return cost(state, country, tech) * (1.0 - country.research.get(tech, 0.0))


static func months_left(state: GameState, country: Country, tech: String, points_monthly: float) -> float:
	## How long it takes alone at so many points a month. A tech gets cheaper each year until its date.
	var early: int = maxi(0, int(about(state, tech).year) - state.calendar.year)
	var yearly: float = rules(state).costs.early_yearly
	var usual := cost(state, country, tech) / (1.0 + early * yearly)
	var share: float = 1.0 - country.research.get(tech, 0.0)
	var months := 0.0
	while early > 0:
		var in_a_year := 12.0 * points_monthly / (usual * (1.0 + early * yearly))
		if share <= in_a_year:
			return months + 12.0 * share / in_a_year
		share -= in_a_year
		months += 12.0
		early -= 1
	return months + share * usual / points_monthly


static func needed(state: GameState, country: Country, what: String) -> bool:
	## The conditions a tech can name under "need".
	match what:
		"war":
			return country.armed_since >= 0 or not WarMechanic.wars_of(state, country.id).is_empty()
		"dear_grain":
			return state.home_market(country).prices.grain > state.goods.grain.base_price * 1.3
		"dear_fuel":
			return state.home_market(country).prices.fuel > state.goods.fuel.base_price * 1.3
		"dear_iron":
			return state.home_market(country).prices.bar_iron > state.goods.bar_iron.base_price * 1.3
		"miners":
			var miners := 0.0
			for province in country.provinces:
				for job: String in ["iron_mine", "coal_mine", "silver_mine", "gold_mine", "copper_mine", "minor_mine"]:
					miners += province.workers_in(job)
			return miners >= 300.0
		"clothmakers":
			var weavers := 0.0
			for province in country.provinces:
				weavers += WorkMechanic.workers_by_site(state, province).get("cloth_works", 0.0)
			return weavers >= 500.0
		"landless":
			return country.landless > 0.1
		"free_press":
			return country.press_law == "free"
		"debt":
			return not country.debts.is_empty()
		"sickness":
			return country.provinces.any(func(province: Province) -> bool: return province.sick_months > 0)
		"unpaid_officials":
			return country.officials_paid < 0.95
		"merchants":
			var merchants := 0.0
			for province in country.provinces:
				merchants += province.people_in("merchants")
			return merchants > state.population_of(country.id) * 0.05
		"weak_control":
			return country.provinces.filter(func(province: Province) -> bool: return province.control < 0.5).size() * 3 > country.provinces.size()
	return false


# --- What can be learned ---

static func problem(state: GameState, country: Country, tech: String, as_if_known: Array = []) -> String:
	## Why a nation cannot learn it now, or "". as_if_known: techs that will come first.
	var entry := about(state, tech)
	if country.techs.has(tech):
		return "You know this already."
	if not is_for(state, country, tech):
		return "Only peoples who raise Warriors have a use for this."
	if entry.has("waits_for"):
		return "This needs %s, which will come to the game later." % entry.waits_for
	if entry.has("institution") and not country.embraced.has(entry.institution):
		return "You must first embrace %s." % String(state.institution_rules.institutions[entry.institution].name).to_lower()
	for before: String in entry.get("after", []):
		if not country.techs.has(before) and not before in as_if_known:
			return "You must first learn %s." % String(about(state, before).name).to_lower()
	return ""


static func is_for(state: GameState, country: Country, tech: String) -> bool:
	## Whether nations of its kind can learn it at all.
	return about(state, tech).get("society", country.society) == country.society


static func is_useful(state: GameState, country: Country, tech: String) -> bool:
	## Whether the nation has what a tech is about. The Clergy skip the others when nobody tells them what to learn.
	if EquipmentMechanic.is_outdated(state, country, tech):
		return false
	match about(state, tech).get("useful_with", ""):
		"coast":
			return country.provinces.any(func(province: Province) -> bool: return Routes.is_coast(state, province.id))
		"fort":
			return country.provinces.any(func(province: Province) -> bool: return province.defences >= FortMechanic.fort_level(state))
		"foot":
			return ArmyMechanic.foot_of(state, country.id) == "company"
	return true


static func open_to(state: GameState, country: Country) -> Array[String]:
	## Every tech it could learn now.
	var result: Array[String] = []
	for tech: String in rules(state).techs:
		if problem(state, country, tech) == "":
			result.append(tech)
	return result


static func path(state: GameState, country: Country, tech: String, found: Array[String] = []) -> Array[String]:
	## The tech with everything unknown that comes before it, in the order to learn them.
	if not country.techs.has(tech) and not found.has(tech):
		for before: String in about(state, tech).get("after", []):
			path(state, country, before, found)
		found.append(tech)
	return found


static func reachable(state: GameState, country: Country, way: Array[String]) -> Array[String]:
	## The part of a path that can be learned without another institution.
	var result: Array[String] = []
	for tech in way:
		if problem(state, country, tech, result) == "":
			result.append(tech)
	return result


static func missing_institutions(state: GameState, country: Country, way: Array[String]) -> Array[String]:
	## Names of what must be embraced before a whole path can be learned.
	var result: Array[String] = []
	for tech in way:
		var institution: String = about(state, tech).get("institution", "")
		if institution != "" and not country.embraced.has(institution):
			var name: String = state.institution_rules.institutions[institution].name
			if not result.has(name):
				result.append(name)
	return result


static func tidy_queue(state: GameState, country: Country) -> void:
	## Takes out what can no longer be learned in this order.
	var kept: Array[String] = []
	for tech in country.queue:
		if rules(state).techs.has(tech) and problem(state, country, tech, kept) == "":
			kept.append(tech)
	country.queue = kept


static func next_tech(state: GameState, country: Country) -> String:
	## The first in the queue, or else the one that takes the fewest points. Small techs do not go first because they are small.
	if not country.queue.is_empty():
		return country.queue[0]
	var best := ""
	var least := INF
	var asked := for_works(state, country)
	for tech in open_to(state, country):
		if not is_useful(state, country, tech):
			continue
		var points_left: float = left(state, country, tech) / float(about(state, tech).get("cost", 1.0))
		if asked.has(tech):
			points_left /= rules(state).works_ask
		if points_left < least:
			least = points_left
			best = tech
	return best


static func for_works(state: GameState, country: Country) -> Dictionary:
	## The techs that would bring machines, or power for them, to large works the nation has, and what comes before them.
	var things := {}
	if country.embraced.has(MethodMechanic.about(state, "machines").needs):
		for province in country.provinces:
			for site: String in state.method_rules.trades:
				var machines: String = state.method_rules.trades[site].get("machines", "")
				if machines == "" or province.slots.get(site, 0) * state.rules.pops.normal_size < MethodMechanic.about(state, "machines").places:
					continue
				if not opened(state, country, machines):
					things[machines] = true
				elif MethodMechanic.power(state, province, site) == "":
					things[MethodMechanic.rules(state).power] = true
	var result := {}
	var open: Array = []
	for tech: String in rules(state).techs if not things.is_empty() else {}:
		if about(state, tech).get("opens", []).any(func(thing: String) -> bool: return things.has(thing)):
			open.append(tech)
	while not open.is_empty():
		var tech: String = open.pop_back()
		if not country.techs.has(tech) and not result.has(tech):
			result[tech] = true
			open.append_array(about(state, tech).get("after", []))
	return result


# --- Each month ---

static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	if country.provinces.is_empty():
		return
	if country.contacts.is_empty() or (state.calendar.month + state.countries.keys().find(id)) % 12 == 0:
		find_contacts(state, country)
	tidy_queue(state, country)
	_learn_from_others(state, country)
	_learn_from_masters(state, country)
	var made := total(points(state, country))
	country.researched = {"points": made, "tech": ""}
	while made > 0.001:
		var tech := next_tech(state, country)
		if tech == "":
			return
		country.researched.tech = tech
		var whole := cost(state, country, tech)
		var spent := minf(made, whole * (1.0 - country.research.get(tech, 0.0)))
		made -= spent
		if add(state, country, tech, spent / whole + 0.000001):
			continue
		return


static func add(state: GameState, country: Country, tech: String, share: float) -> bool:
	## Learns a share of a tech. True if that completes it.
	country.research[tech] = country.research.get(tech, 0.0) + share
	if country.research[tech] < 1.0:
		return false
	learn(state, country, tech)
	return true


static func learn(state: GameState, country: Country, tech: String) -> void:
	var entry := about(state, tech)
	var changes := effect_text(state, country, tech)
	country.techs[tech] = PoliticsMechanic.months(state)
	country.research.erase(tech)
	country.queue.erase(tech)
	if country.masters.get("tech", "") == tech:
		country.masters = {}
	country.effects = EstateDeals.effects_of(state, country)
	state.log_event(country.id, "You have learned a tech: %s. %s" % [entry.name, changes.replace("\n", " ")], "tech")
	if country.id != state.player:
		state.log_event(state.player, "%s has learned a tech: %s." % [country.name, entry.name], "tech_abroad")


# --- From others ---

static func find_contacts(state: GameState, country: Country) -> void:
	country.contacts.clear()
	var traded := 0.0
	for flow: Array in country.partners.values():
		traded += flow[0] + flow[1]
	for other: Country in state.countries.values():
		if other == country or other.provinces.is_empty():
			continue
		var trade: Array = country.partners.get(other.id, [0.0, 0.0])
		var partner: bool = traded > 0.0 and trade[0] + trade[1] >= traded * rules(state).spread.partner_trade
		if partner or DiplomacyMechanic.share_border(state, country.id, other.id):
			country.contacts.append(other.id)


static func teachers(state: GameState, country: Country, tech: String) -> Array[String]:
	## Names of those who know a tech and can teach it.
	var result: Array[String] = []
	if country.homeland and state.calendar.year >= about(state, tech).year:
		result.append("the Old World")
	for id in country.contacts:
		var other: Country = state.countries.get(id)
		if other != null and other.techs.has(tech) and not other.provinces.is_empty() and TradeMechanic.may_trade(state, country, other) and not WarMechanic.at_war(state, country.id, id):
			result.append(other.name)
	return result


static func yearly_lesson(state: GameState, country: Country, tech: String) -> float:
	## The share of a tech it picks up in a year without any effort.
	## The longer ago its date, the better it is known everywhere.
	var spread: Dictionary = rules(state).spread
	return minf(spread.most_yearly, teachers(state, country, tech).size() * spread.yearly) * (1.0 + maxf(0.0, state.calendar.year - about(state, tech).year) * spread.older_yearly)


static func _learn_from_others(state: GameState, country: Country) -> void:
	for tech in open_to(state, country):
		var share := yearly_lesson(state, country, tech) / 12.0
		if share > 0.0:
			add(state, country, tech, share)


static func masters_price(state: GameState, tech: String) -> float:
	return rules(state).ages[int(about(state, tech).age) - 1].masters * about(state, tech).get("cost", 1.0)


static func masters_name(state: GameState, tech: String) -> String:
	return about(state, tech).get("masters", {}).get("name", "foreign masters")


static func is_foreign_to(state: GameState, country: Country, tech: String) -> bool:
	## Whether its masters would come before the nation has embraced the institution, and teach that as well.
	var entry := about(state, tech)
	return entry.has("masters") and entry.has("institution") and not country.techs.has(tech) and not country.embraced.has(entry.institution)


static func problem_with_masters(state: GameState, country: Country, tech: String, with_money := true) -> String:
	var special: Dictionary = about(state, tech).get("masters", {})
	if not is_foreign_to(state, country, tech):
		var reason := problem(state, country, tech)
		if reason != "":
			return reason
	elif country.research.get(tech, 0.0) >= rules(state).masters.share - 0.001:
		return "They have taught you what they can until you embrace %s." % state.institution_rules.institutions[about(state, tech).institution].name
	if not country.masters.is_empty():
		return "You already host %s, who teach %s." % [masters_name(state, country.masters.tech), String(about(state, country.masters.tech).name).to_lower()]
	if special.has("harbour") and not country.provinces.any(func(province: Province) -> bool: return Routes.is_coast(state, province.id) and province.harbour >= special.harbour):
		return "They need a coast with at least a %s." % String(state.public_works.harbours[int(special.harbour)].name).to_lower()
	var from: int = special.get("from", about(state, tech).year + rules(state).masters.years_after)
	if state.calendar.year < from:
		return "Masters travel for this from %d." % from
	if teachers(state, country, tech).is_empty():
		return "No neighbour or trade partner knows it."
	if with_money and country.treasury < masters_price(state, tech):
		return "You need %d coins." % ceili(masters_price(state, tech))
	return ""


static func hire(state: GameState, country: Country, tech: String) -> void:
	country.note_money("Foreign masters", -masters_price(state, tech))
	country.masters = {"tech": tech, "months": int(rules(state).masters.years * 12)}


static func _learn_from_masters(state: GameState, country: Country) -> void:
	if country.masters.is_empty():
		return
	var tech: String = country.masters.tech
	if not rules(state).techs.has(tech) or country.techs.has(tech):
		country.masters = {}
		return
	_teach_institution(state, country, tech)
	country.masters.months -= 1
	var done: bool = country.masters.months <= 0
	if add(state, country, tech, rules(state).masters.share / (rules(state).masters.years * 12.0)):
		return
	if done:
		country.masters = {}
		state.log_event(country.id, "The %s who taught %s have gone home. You know %d%% of it." % [masters_name(state, tech), String(about(state, tech).name).to_lower(), roundi(country.research[tech] * 100.0)], "tech")


static func _teach_institution(state: GameState, country: Country, tech: String) -> void:
	## Masters such as shipwrights also spread their way of thinking, in the coastal area where most people live.
	var entry := about(state, tech)
	if not entry.has("institution") or not entry.get("masters", {}).has("institution_yearly"):
		return
	var people := {}
	for province in country.provinces:
		if InstitutionMechanic.can_live_in(state, province.area, entry.institution):
			people[province.area] = people.get(province.area, 0.0) + province.population()
	var best := ""
	for area: String in people:
		if best == "" or people[area] > people[best]:
			best = area
	if best != "":
		var held: Dictionary = state.held.get_or_add(best, {})
		held[entry.institution] = minf(1.0, held.get(entry.institution, 0.0) + entry.masters.institution_yearly * country.effect("institutions") / 12.0)


# --- Computer-run nations ---

static func rule(state: GameState, country: Country) -> void:
	## Once a year. They hire masters and found a university in their capital when they can keep a year of costs.
	var spare: float = country.treasury - RulerMechanic.monthly_costs(country) * rules(state).masters.saves_months
	var best := ""
	var most := 0.0
	var asked := for_works(state, country)
	for tech: String in rules(state).techs:
		if problem_with_masters(state, country, tech, false) == "" and masters_price(state, tech) <= spare:
			var worth: float = left(state, country, tech) * (rules(state).works_ask if asked.has(tech) else 1.0)
			if worth > most:
				most = worth
				best = tech
	if best != "" and Commands.hire_masters(state, country.id, best) == "":
		return
	var capital: Province = state.provinces.get(country.capital)
	if capital == null or capital.owner != country.id or universities(country) > 0 or not capital.public_work.is_empty() or TradeWorksMechanic.problem(state, country, capital, "university") != "":
		return
	if PublicWorksMechanic.price(state, capital, PublicWorksMechanic.plan(state, capital, "university")) <= spare:
		Commands.build_trade_work(state, country.id, capital.id, "university")


# --- What techs do ---

static func opened(state: GameState, country: Country, thing: String) -> bool:
	## Whether a tech it knows opens a method or a building, named under "opens" in research.json.
	return country.techs.keys().any(func(tech: String) -> bool: return thing in about(state, tech).get("opens", []))


static func add_effects(state: GameState, country: Country, sum: Dictionary) -> void:
	## See EstateDeals.effects_of.
	for tech: String in country.techs:
		var effects: Dictionary = rules(state).techs.get(tech, {}).get("effects", {})
		for effect: String in effects:
			sum[effect] = sum.get(effect, 0.0) + effects[effect]


static func consciousness(state: GameState, country: Country) -> float:
	var sum := 0.0
	for tech: String in country.techs:
		sum += rules(state).techs.get(tech, {}).get("consciousness", 0.0)
	return sum


static func literacy_pace(state: GameState, country: Country) -> float:
	var pace := 1.0
	for tech: String in country.techs:
		pace += rules(state).techs.get(tech, {}).get("literacy", 0.0)
	return pace


static func effect_text(state: GameState, country: Country, tech: String) -> String:
	## What learning it changes. For a known one, what it adds.
	var entry := about(state, tech)
	var lines := PackedStringArray()
	if country.techs.has(tech):
		for effect: String in entry.get("effects", {}):
			lines.append("%s %+d%%." % [state.estate_rules.effect_words[effect], roundi(entry.effects[effect] * 100.0)])
	else:
		lines = LawEffectMechanic.effect_lines(state, country, entry.get("effects", {}))
	for type: String in state.unit_types:
		if state.unit_types[type].get("tech", "") == tech:
			lines.append(("Opens a warship: %s. It is built where the harbour works are at least: %s." if state.unit_types[type].category == "ships" \
				else "Opens a kind of soldier: %s. They are raised where the harbour works are at least: %s.") % [state.unit_types[type].name.to_lower(), String(state.public_works.harbours[int(state.unit_types[type].harbour)].name).to_lower()])
	lines.append_array(EquipmentMechanic.tech_lines(state, country, tech))
	if entry.has("changes"):
		lines.append(entry.changes)
	if entry.has("literacy"):
		lines.append("Speed at which people learn to read %+d%%." % roundi(entry.literacy * 100.0))
	if entry.has("consciousness"):
		lines.append("Consciousness of everyone %+.1f." % entry.consciousness)
	return "\n".join(lines)
