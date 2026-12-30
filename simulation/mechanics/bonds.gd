class_name BondsMechanic
extends RefCounted
## What keeps two peoples apart, or brings them together, where they live side by side: faith, their own customs of
## marriage, bad blood, and the laws of the state. Few laws are about marriage, but most of them change who meets whom,
## and on what terms. Marriages and joining another people both ask here. The numbers are in data/mixing.json, under apart
## and peoples, and with each law: marries in standing.json, across_faiths and mixed_marriages in laws.json.


const EFFECT := "mixed_marriages"   ## What laws, institutions and techs call it. See Country.effect.


# --- Peoples ---

static func custom_of(state: GameState, culture: String) -> Dictionary:
	## Its custom of marriage. A people born during the game has the usual one.
	var rules: Dictionary = state.mixing_rules.apart
	return rules.customs[state.mixing_rules.peoples.get(culture, "usual")]


static func openness(state: GameState, province: Province, culture: String, people: Dictionary) -> float:
	## How readily they marry others here, next to usual. Towns loosen a closed custom, and so does having few of their own.
	## people: culture -> class -> people, as AssimilationMechanic counts them.
	var usual: float = custom_of(state, culture).marries
	if usual >= 1.0:
		return usual
	var rules: Dictionary = state.mixing_rules.apart
	var own := 0.0
	var town := 0.0
	for pop_class: String in people.get(culture, {}):
		own += people[culture][pop_class]
		if pop_class in state.mixing_rules.marriages.town:
			town += people[culture][pop_class]
	var in_town: float = town / maxf(own, 1.0) * rules.town_loosens
	for neighbour in province.neighbours:
		if own >= rules.few_below:
			break
		for pop in state.provinces[neighbour].pops:
			if pop.culture == culture:
				own += pop.size
	var forced: float = state.marriage_law_in(province.owner).get("breaks_customs", 0.0)
	return lerpf(usual, 1.0, maxf(forced, maxf(in_town, clampf(1.0 - own / rules.few_below, 0.0, 1.0))))


static func faiths_of(pops: Array[Pop]) -> Dictionary:
	## culture -> faith -> share of that people here.
	var result := {}
	var sizes := {}
	for pop in pops:
		var faiths: Dictionary = result.get_or_add(pop.culture, {})
		faiths[pop.faith] = faiths.get(pop.faith, 0.0) + pop.size
		sizes[pop.culture] = sizes.get(pop.culture, 0.0) + pop.size
	for culture: String in result:
		for faith: String in result[culture]:
			result[culture][faith] /= maxf(sizes[culture], 0.001)
	return result


static func over_faith(state: GameState, a: Dictionary, b: Dictionary, law := 1.0) -> float:
	## 1 where both sides hold the same faith, down to other_faith where they share nothing. a and b: faith -> share.
	## law: what the law of faith makes of such marriages, next to normal.
	var least := minf(state.mixing_rules.apart.other_faith * law, 1.0)
	var result := 0.0
	for faith: String in a:
		for other: String in b:
			result += a[faith] * b[other] * lerpf(least, 1.0, FaithMechanic.closeness(state, faith, other))
	return result


# --- Marriages ---

static func marriage(state: GameState, province: Province, a: String, b: String, people: Dictionary, faiths: Dictionary) -> Dictionary:
	## Reason -> how much it multiplies marriages between two peoples here. Reasons that change nothing are left out.
	var parts := {}
	var country: Country = state.countries.get(province.owner)
	var faith_law: Dictionary = {} if country == null else FaithMechanic.law_of(state, country)
	parts["Different faiths" + (", under the law \"%s\"" % faith_law.name if faith_law.get("across_faiths", 1.0) != 1.0 else "")] = \
		over_faith(state, faiths.get(a, {}), faiths.get(b, {}), faith_law.get("across_faiths", 1.0))
	for culture: String in [a, b]:
		parts["%s: %s" % [state.cultures[culture].name, custom_of(state, culture).name]] = openness(state, province, culture, people)
		if country == null:
			continue
		var standing := StandingMechanic.entry(state, country.id, culture)
		parts["%s: %s by law" % [state.cultures[culture].name, standing.name]] = standing.get("marries", 1.0)
		if country.wards.has(culture):
			parts["%s: %s" % [state.cultures[culture].name, String(WardshipMechanic.law_of(state, country).name).to_lower()]] = WardshipMechanic.law_of(state, country).marries
		for right: String in CharterMechanic.of(country, culture).get("rights", []):
			parts["%s: %s" % [state.cultures[culture].name, state.standing.rights[right].name]] = state.standing.rights[right].get("marries", 1.0)
	if country != null:
		var laws := PackedStringArray()
		for kind: String in state.laws.menu:
			var law: Dictionary = state.laws[kind][PoliticsMechanic.current(state, country, kind)]
			if law.get("effects", {}).has(EFFECT):
				laws.append("%s law: %s" % [state.laws.menu[kind].name, law.name])
		parts[" and ".join(laws) if not laws.is_empty() else "Other laws"] = country.effect(EFFECT)
		if not country.charters.has(a) and not country.charters.has(b):   ## Peoples with a charter teach their own children.
			parts["School"] = StateWorksMechanic.served(state, province, "school").get("marries", 1.0)
		for ally in DiplomacyMechanic.allies(state, country.id):
			var theirs: String = state.countries[ally].first_people
			if country.first_people in [a, b] and theirs in [a, b] and theirs != country.first_people:
				parts["Alliance with %s" % state.countries[ally].name] = state.mixing_rules.apart.alliance
	for reason: String in parts.keys():
		if absf(parts[reason] - 1.0) < 0.005:
			parts.erase(reason)
	return parts


static func times(parts: Dictionary) -> float:
	return parts.values().reduce(func(product: float, part: float) -> float: return product * part, 1.0)


static func foes(state: GameState) -> Dictionary:
	## "nation|nation" -> true for all who fought each other within quarrel_years.
	var result := {}
	var since: float = WarRecordMechanic.today(state) - state.mixing_rules.apart.quarrel_years * 365.25
	var fights: Array = state.wars.values()
	for record: Dictionary in state.war_history:
		if record.since + record.days >= since:   ## Counted from the peace.
			fights.append(record)
	for war: Dictionary in fights:
		for a: String in war.attackers:
			for b: String in war.defenders:
				result[a + "|" + b] = true
				result[b + "|" + a] = true
	return result


static func bad_blood(state: GameState, province: Province, a: String, b: String, fought: Dictionary) -> String:
	## Why two peoples here grow apart instead of familiar, or "". fought: from foes.
	var rules: Dictionary = state.mixing_rules.apart
	var first: String = state.countries[province.owner].first_people if province.owner != "" else ""
	var taken: Dictionary = province.lost_land
	if not taken.is_empty() and PoliticsMechanic.months(state) - taken.since < rules.quarrel_years * 12:
		for people: String in taken.people:
			if people in [a, b] and first in [a, b] and people != first:
				return "The %s lost their land here" % state.cultures[people].name
	for pair: String in fought:
		var one: Country = state.countries.get(pair.get_slice("|", 0))
		var other: Country = state.countries.get(pair.get_slice("|", 1))
		if one != null and other != null and one.first_people == a and other.first_people == b:
			return "%s and %s fought a war" % [one.name, other.name]
	for culture: String in [a, b]:   ## Anger is at the state, and so at the people it belongs to.
		if first in [a, b] and culture != first and anger_of(province, culture) >= rules.angry_above:
			return "The %s here are angry" % state.cultures[culture].name
	return ""


static func anger_of(province: Province, culture: String) -> float:
	## Average militancy of the free. The enslaved have their own reasons, and do not choose whom they live among.
	var anger := 0.0
	var people := 0.0
	for pop in province.pops:
		if pop.culture == culture and pop.pop_class != "enslaved":
			anger += pop.militancy * pop.size
			people += pop.size
	return anger / maxf(people, 1.0)


# --- Joining another people ---

static func joins(state: GameState, province: Province, pop: Pop, culture: String, people: Dictionary, faiths: Dictionary) -> float:
	## How easily a pop is taken in by another people, next to usual. Closed peoples hold on to their own and take in few.
	var result := minf(openness(state, province, pop.culture, people), openness(state, province, culture, people))
	result = minf(result, 1.0) * over_faith(state, {pop.faith: 1.0}, faiths.get(culture, {}))
	return result


# --- The law of marriage at its far end ---

static func rate_of_law(state: GameState, country: String) -> float:
	## How common the law makes mixed marriages. A bounty the treasury cannot pay draws nobody.
	var law := state.marriage_law_in(country)
	return law.unpaid if law.has("unpaid") and state.countries[country].treasury <= 0.0 else law.mixing


static func pay_bounty(state: GameState, country: String, people: float) -> void:
	var coins: float = state.marriage_law_in(country).get("bounty", 0.0) * people
	if coins > 0.0 and state.countries[country].treasury > 0.0:
		state.countries[country].note_money("Marriage bounties", -coins)


static func militancy(state: GameState, country: Country, culture: String) -> Dictionary:
	## A law that forbids them to marry among themselves angers the peoples who always have.
	var points: float = state.marriage_law_in(country.id).get("closed_militancy", 0.0) * maxf(0.0, 1.0 - custom_of(state, culture).marries)
	return {"Forced to marry out": points} if points > 0.0 else {}


# --- For the player ---

static func neighbours(state: GameState, country: Country, culture: String, most := 3) -> PackedStringArray:
	## The provinces where most of them live, and how readily they marry the largest other people there.
	var homes := country.provinces.filter(func(place: Province) -> bool: return place.people_by("culture").get(culture, 0.0) >= state.rules.pops.normal_size)
	homes.sort_custom(func(a: Province, b: Province) -> bool: return a.people_by("culture")[culture] > b.people_by("culture")[culture])
	var fought := foes(state)
	var lines := PackedStringArray()
	for province: Province in homes:
		var here := province.people_by("culture")
		var other := ""
		for each: String in here:
			if each != culture and not AssimilationMechanic.is_mixed(state, each) and not BlendingMechanic.are_related(state, culture, each) and here[each] > here.get(other, 0.0):
				other = each
		if other == "":
			continue
		var pops := state.everyone_in(province)
		var parts := marriage(state, province, culture, other, AssimilationMechanic.count_people(pops), faiths_of(pops))
		var pair := [culture, other]
		pair.sort()
		var words: Array = parts.keys().map(func(reason: String) -> String: return "%s %+d%%" % [reason, roundi((parts[reason] - 1.0) * 100.0)])
		var quarrel := bad_blood(state, province, culture, other, fought)
		var familiar: float = province.familiarity.get("|".join(pair), -1.0)
		var trend := "Not growing familiar yet: one side is too few"
		if familiar >= 0.0:
			trend = "Familiarity %d%%%s" % [roundi(familiar * 100.0), ", falling. %s" % quarrel if quarrel != "" else ", rising" if familiar < 1.0 else ""]
		lines.append("%s, with the %s: marriages at %d%% of the usual rate%s. %s." % [province.name, state.cultures[other].name,
			roundi(times(parts) * 100.0), " (%s)" % ", ".join(words) if not words.is_empty() else "", trend])
		if lines.size() >= most:
			break
	return lines


static func levers(state: GameState, country: Country, culture: String) -> PackedStringArray:
	## What the player can change to bring this people closer to the others, or keep it apart. All of it does other things too.
	var said := func(times_as_many: float) -> String: return "no change" if is_equal_approx(times_as_many, 1.0) else "%+d%%" % roundi((times_as_many - 1.0) * 100.0)
	var standings := PackedStringArray()
	for id: String in state.standing.standings:
		if id != "primary":
			standings.append("%s %s" % [state.standing.standings[id].name, said.call(state.standing.standings[id].marries)])
	var rights := PackedStringArray()
	for id: String in state.standing.rights:
		if state.standing.rights[id].has("marries"):
			rights.append("%s %s" % [state.standing.rights[id].name, said.call(state.standing.rights[id].marries)])
	var lines := PackedStringArray()
	if culture != country.first_people:
		lines.append("Standing: %s." % ", ".join(standings))
		lines.append("Rights in a charter: %s. A people with a charter also keeps its faith and its way of life." % ", ".join(rights))
		if state.cultures.has(country.first_people):
			lines.append("Alliance with a nation of theirs: %s with the %s." % [said.call(state.mixing_rules.apart.alliance), state.cultures[country.first_people].name])
	lines.append("A school in their area: %s, unless they have a charter." % said.call(state.market_rules.works.school[1].marries))
	lines.append("Faith: a mission and the faith law win converts, and people of one faith marry freely.")
	lines.append("The laws on marriage, faith, rank and land change the rate for every people.")
	return lines
