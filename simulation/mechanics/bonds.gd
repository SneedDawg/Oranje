class_name BondsMechanic
extends RefCounted
## What keeps two peoples apart, or brings them together, where they live side by side: faith, their own customs of
## marriage, bad blood, and what the state wants. Marriages and joining another people both ask here.
## Every number is in data/mixing.json, under apart, peoples and policies.


static func run(state: GameState) -> void:
	## The state pays for its policies. It gives up what it cannot pay for.
	for country: Country in state.countries.values():
		for culture: String in country.marriage_policies.keys():
			var price := coins_yearly(state, country, culture, country.marriage_policies[culture]) / 12.0
			if price <= 0.0:
				country.marriage_policies.erase(culture)   ## None of them are left.
			elif country.treasury < price:
				country.marriage_policies.erase(culture)
				state.log_event(country.id, "The treasury could not pay for the marriage policy for the %s, so it ended." % state.cultures[culture].name, "culture", "", culture)
			else:
				country.note_money("Marriage policies", -price)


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
	return lerpf(usual, 1.0, maxf(in_town, clampf(1.0 - own / rules.few_below, 0.0, 1.0)))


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


static func over_faith(state: GameState, a: Dictionary, b: Dictionary) -> float:
	## 1 where both sides hold the same faith, down to other_faith where they share nothing. a and b: faith -> share.
	var result := 0.0
	for faith: String in a:
		for other: String in b:
			result += a[faith] * b[other] * lerpf(state.mixing_rules.apart.other_faith, 1.0, FaithMechanic.closeness(state, faith, other))
	return result


# --- Marriages ---

static func marriage(state: GameState, province: Province, a: String, b: String, people: Dictionary, faiths: Dictionary) -> Dictionary:
	## Reason -> how much it multiplies marriages between two peoples here. Reasons that change nothing are left out.
	var parts := {}
	parts["Different faiths"] = over_faith(state, faiths.get(a, {}), faiths.get(b, {}))
	for culture: String in [a, b]:
		parts["%s: %s" % [state.cultures[culture].name, custom_of(state, culture).name]] = openness(state, province, culture, people)
		var policy := policy_of(state, province.owner, culture)
		if policy != "":
			parts["Your policy: %s the %s" % [state.mixing_rules.policies[policy].verb, state.cultures[culture].name]] = state.mixing_rules.policies[policy].marries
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
	var policy := policy_of(state, province.owner, pop.culture)
	return result * (state.mixing_rules.policies[policy].joins if policy != "" else 1.0)


# --- What the state wants ---

static func policy_of(state: GameState, country: String, culture: String) -> String:
	return state.countries[country].marriage_policies.get(culture, "") if country != "" else ""


static func keeps_ways(state: GameState, country: String, culture: String) -> bool:
	var policy := policy_of(state, country, culture)
	return policy != "" and state.mixing_rules.policies[policy].get("keeps_ways", false)


static func coins_yearly(state: GameState, country: Country, culture: String, policy: String) -> float:
	var people := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if pop.culture == culture:
				people += pop.size
	return people * state.mixing_rules.policies[policy].coins_yearly


static func anger_at(state: GameState, culture: String, policy: String) -> float:
	## Militancy the policy gives that people. Those who marry among themselves resent being pushed.
	var entry: Dictionary = state.mixing_rules.policies[policy]
	return entry.militancy + entry.get("closed_militancy", 0.0) * maxf(0.0, 1.0 - custom_of(state, culture).marries)


static func militancy(state: GameState, country: Country, culture: String) -> Dictionary:
	var policy := policy_of(state, country.id, culture)
	if policy == "" or is_zero_approx(anger_at(state, culture, policy)):
		return {}
	return {state.mixing_rules.policies[policy].felt: anger_at(state, culture, policy)}


static func problem_with(state: GameState, country: Country, culture: String, policy: String) -> String:
	if policy == "":
		return ""
	if not state.mixing_rules.policies.has(policy):
		return "There is no such policy."
	if AssimilationMechanic.is_mixed(state, culture):
		return "Mixed families are not a people yet."
	if policy == "mix" and state.marriage_law_in(country.id).mixing <= 0.0:
		return "The marriage law forbids mixed marriages. Change it on the Laws page first."
	var price := coins_yearly(state, country, culture, policy)
	if price <= 0.0:
		return "None of them live in %s." % country.name
	return "You need at least %d coins, the cost of one year." % ceili(price) if country.treasury < price else ""


static func policy_lines(state: GameState, country: Country, culture: String, policy: String) -> PackedStringArray:
	var entry: Dictionary = state.mixing_rules.policies[policy]
	var lines := PackedStringArray(["Marriages between the %s and other peoples: %+d%%." % [state.cultures[culture].name, roundi((entry.marries - 1.0) * 100.0)]])
	if entry.joins != 1.0:
		lines.append("How fast they turn into another people: %+d%%." % roundi((entry.joins - 1.0) * 100.0))
	if entry.get("keeps_ways", false):
		lines.append("They do not forget their way of life.")
	var anger := anger_at(state, culture, policy)
	if absf(anger) >= 0.05:
		lines.append("Their militancy: %+.1f." % anger)
	lines.append("Cost: %d coins a year. It ends if the treasury cannot pay." % ceili(coins_yearly(state, country, culture, policy)))
	return lines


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
