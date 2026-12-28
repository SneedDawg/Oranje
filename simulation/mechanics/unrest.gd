class_name UnrestMechanic
extends RefCounted
## Militancy is how angry a pop is and consciousness is how clearly it sees a cause and a remedy, both 0 to 10.
## Each month a pop moves a little towards the level its life would give it. See "unrest" in rules.json.

const MOST := 10.0

## Which part of militancy a cause belongs to. Causes that are not listed are sorted in causes(). What is in neither
## place, such as everyday complaints, belongs to no part.
const KINDS := {
	"Life is worse than they expect": "hunger", "Hunger": "hunger", "Food subsidy was cut": "hunger", "Food subsidy is not paid": "hunger", "Taxes": "hunger", "War": "hunger", "An unjust war": "rights",
	"Held as property": "slave", "Deadly work": "slave", "Lost land": "national", "Ranked lower by law": "national",
	"Faith law": "religious", "Other faiths have equal rights": "zealot", "No say in government": "rights",
	"Learned, but without a post": "rights",
}


static func begin(state: GameState) -> void:
	## Everyone starts at the level their life gives them.
	for country: Country in state.countries.values():
		var context := PoliticsMechanic.context(state, country.id)
		for province in country.provinces:
			var town := town_share(state, province)
			var news := _free_land_nearby(state, province)
			for pop in province.pops:
				pop.expected = ExpectationMechanic.from_living(state, pop.living_standard)
				pop.militancy = total(causes(state, context, pop))
				pop.consciousness = awareness(state, pop, town, news)


static func run(state: GameState) -> void:
	calm_stateless(state)
	for country: String in state.countries:
		run_country(state, country)


static func calm_stateless(state: GameState) -> void:
	var rules: Dictionary = state.rules.unrest
	for province: Province in state.provinces.values():
		if province.owner == "":
			for pop in province.pops:
				pop.militancy = lerpf(pop.militancy, 0.0, rules.calms_monthly)
				pop.consciousness = lerpf(pop.consciousness, 0.0, rules.forgets_monthly)


static func run_country(state: GameState, id: String) -> void:
	var rules: Dictionary = state.rules.unrest
	var settling: bool = _months_played(state) < rules.settling_months
	var country: Country = state.countries[id]
	if country.provinces.is_empty():
		return
	var context := PoliticsMechanic.context(state, id)
	var fast := _prepare_fast(state, context, country)
	var wakes: Dictionary = country.wakes
	var wakes_everyone: float = wakes.get("everyone", 0.0)
	var lit_consciousness: float = LiteracyMechanic.rules(state).consciousness
	var state_awareness: float = state.rules.slavery.state_awareness
	var clerisy_effects: Dictionary = state.clerisy_rules.effects
	var has_answers := not country.answers.is_empty()
	for province in country.provinces:
		var town_and_pop := _town_and_pop(state, province)
		var town: float = town_and_pop[0]
		var prov_pop: float = town_and_pop[1]
		var news := _free_land_nearby(state, province)
		var prov_fast := _prepare_province(state, country, province, prov_pop, fast)
		var clerisy_aware_self: float = prov_fast.clerisy_idle * clerisy_effects.no_post_awareness
		var clerisy_aware_other: float = fast.clerisy_aware_base * prov_fast.clerisy_strength
		var town_aw: float = town * rules.town_awareness
		var has_liberties := not province.liberties.is_empty()
		for pop in province.pops:
			if settling:
				pop.expected = ExpectationMechanic.from_living(state, pop.living_standard)
			var is_owned: bool = fast.owned_classes.get(pop.pop_class, false)
			var level := total(causes(state, context, pop)) if has_liberties else _causes_total(state, context, country, province, pop, is_owned, fast, prov_fast)
			var angers: float = rules.enslaved_angers_monthly if is_owned else rules.angers_monthly
			pop.militancy = lerpf(pop.militancy, level, angers if level > pop.militancy else rules.calms_monthly)
			var aware: float = fast.class_awareness.get(pop.pop_class, 1.0) + town_aw
			aware += clerisy_aware_self if pop.pop_class == ClerisyMechanic.CLASS else clerisy_aware_other
			if pop.owner == 0:
				aware += wakes.get(pop.pop_class, 0.0) + wakes_everyone
			aware += pop.literacy * lit_consciousness
			if pop.veteran:
				aware += rules.veteran_awareness
			if pop.owner == SlaveryMechanic.STATE:
				aware += state_awareness
			if news and is_owned:
				aware += rules.free_land_awareness
			aware = clampf(aware, 0.0, MOST)
			if has_answers:   ## A people that was refused wakes a little more each month.
				var waking := EffectMechanic.consciousness(state, context, pop)
				if waking.monthly > 0.0:
					aware = minf(aware + waking.level, MOST)
					stir(pop, 0.0, waking.monthly)
			pop.consciousness = lerpf(pop.consciousness, aware, rules.learns_monthly if aware > pop.consciousness else rules.forgets_monthly)
			ExpectationMechanic.run_pop(state, country, pop)
		_food_riot(state, country, province)
		_flight(state, province)


static func _town_and_pop(state: GameState, province: Province) -> Array[float]:
	var town := 0.0
	var people := 0.0
	for pop in province.pops:
		people += pop.size
		if pop.pop_class == "artisans" or pop.pop_class == "merchants" or (pop.job != "" and state.jobs[pop.job].building == "works"):
			town += pop.size
	return [town / maxf(people, 1.0), people]


static func _prepare_fast(state: GameState, context: Dictionary, country: Country) -> Dictionary:
	var id := country.id
	var now := PoliticsMechanic.months(state)
	if not context.has("war"):
		context.war = {} if state.wars.is_empty() else WarMechanic.anger(state, id)
	var war_sum := 0.0
	for cause: String in context.war:
		war_sum += context.war[cause]
	var taxes := {}
	var has_seat := {}
	var owned_classes := {}
	var class_awareness := {}
	for pop_class: String in state.classes:
		taxes[pop_class] = tax_points(state, country.tax_on(pop_class))
		has_seat[pop_class] = AssemblyMechanic.has_seat(state, country, pop_class)
		owned_classes[pop_class] = state.classes[pop_class].get("owned", false)
		class_awareness[pop_class] = float(state.classes[pop_class].get("awareness", 1.0))
	if not context.has("law_feelings"):
		context.law_feelings = LawEffectMechanic.feelings(state, country)
	var law_feelings_by_class := {}
	var law_feelings_everyone := 0.0
	for cause: String in context.law_feelings.militancy:
		var points: Dictionary = context.law_feelings.militancy[cause]
		law_feelings_everyone += points.get("everyone", 0.0)
		for k: String in points:
			if k != "everyone":
				law_feelings_by_class[k] = law_feelings_by_class.get(k, 0.0) + points[k]
	var inst_by_class := {}
	if not country.embraced.is_empty():
		var with_vote := 0.0
		var without_vote := 0.0
		for institution: String in country.embraced:
			var points: Dictionary = InstitutionMechanic.about(state, institution).get("militancy", {})
			if not points.is_empty():
				with_vote += points.with_vote
				without_vote += points.without_vote
		for pop_class: String in state.classes:
			inst_by_class[pop_class] = with_vote if has_seat[pop_class] else without_vote
	var faith_law := FaithMechanic.law_of(state, country) if country.faith != "" else {}
	var faith_devout := 0.0
	if country.faith != "" and faith_law.has("devout_anger"):
		if not context.has("other_faiths"):
			var people := FaithMechanic.in_country(country)
			var all := 0.0
			var others := 0.0
			for faith: String in people:
				all += people[faith]
				others += people[faith] * FaithMechanic.strangeness(state, country, faith)
			context.other_faiths = others / maxf(all, 1.0)
		var pts: float = faith_law.devout_anger * minf(1.0, context.other_faiths / state.faith_rules.rules.rare_below)
		if pts > 0.05:
			faith_devout = pts
	var clerisy_pull := ClerisyMechanic.pull(country)
	var clerisy_effects: Dictionary = state.clerisy_rules.effects
	if not context.has("land"):
		context.land = OwnersMechanic.too_much(state, country)
	var owners_rules: Dictionary = state.land_rules.owners
	var owners_over_sum := 0.0
	for owner: String in context.land:
		owners_over_sum += context.land[owner] * owners_rules.too_much_militancy
	var owners_no_land: float = owners_rules.no_land_no_work * (owners_rules.crisis_times if country.landless_months >= owners_rules.crisis_months else 1.0)
	if not context.has("client_type"):
		context.client_type = ClientMechanic.type_of(state, id)
		context.shut_out = {}
		for pact in ClientMechanic.clients_of(state, id):
			if state.client_rules.types[pact.kind].has("shuts_out"):
				for province in ClientTypeMechanic.next_door(state, pact):
					context.shut_out[province.id] = pact
	var raised_pts := 0.0
	if country.raised >= 0:
		var srules: Dictionary = state.standing.rules
		var left: float = 1.0 - (now - country.raised) / (srules.raised_years * 12.0)
		if left > 0.0:
			raised_pts = srules.raised * left
	var aid_cut_left := 0.0
	if country.aid_cut.has("losses"):
		aid_cut_left = 1.0 - float(now - int(country.aid_cut.month)) / state.food_rules.cut.months
	var factor_rules := FactorMechanic.rules(state)
	return {
		"now": now,
		"war_sum": war_sum,
		"taxes": taxes,
		"has_seat": has_seat,
		"owned_classes": owned_classes,
		"class_awareness": class_awareness,
		"law_feelings_by_class": law_feelings_by_class,
		"law_feelings_everyone": law_feelings_everyone,
		"inst_by_class": inst_by_class,
		"stills_stopped": IntoxicantMechanic.stills_stopped(state, country),
		"stills_anger": IntoxicantMechanic.rules(state).stills_anger,
		"faith_law_anger": float(faith_law.get("anger", 0.0)),
		"faith_devout": faith_devout,
		"clerisy_calm_base": -minf(clerisy_pull, 0.0) * clerisy_effects.comfort,
		"clerisy_aware_base": clerisy_pull * (clerisy_effects.wakes if clerisy_pull > 0.0 else clerisy_effects.quiets),
		"owners_over_sum": owners_over_sum,
		"owners_no_land": owners_no_land,
		"raised_pts": raised_pts,
		"aid_cut_left": aid_cut_left,
		"factor_classes": factor_rules.classes,
		"factor_militancy": float(factor_rules.militancy),
		"standing_pts": {},
		"law_sums": {},
		"mixed": {},
		"has_charters": not country.charters.is_empty() or not country.broken_charters.is_empty(),
		"has_removed": not country.removed.is_empty(),
		"has_answers": not country.answers.is_empty(),
	}


static func _prepare_province(state: GameState, country: Country, province: Province, prov_pop: float, fast: Dictionary) -> Dictionary:
	var clerisy_idle := 1.0 - ClerisyMechanic.filled(province)
	var clerisy_strength := 0.0
	if not province.learned.is_empty():
		clerisy_strength = clampf(province.learned.people * province.learned.filled / maxf(prov_pop * state.clerisy_rules.effects.full_share, 1.0), 0.0, 1.0)
	var clerisy_calm: float = fast.clerisy_calm_base * clerisy_strength
	if clerisy_calm < 0.05:
		clerisy_calm = 0.0
	var manor_park := 0.0
	if province.manor > 0 and EstateBuildingMechanic.park(state, province) > 0.0:
		manor_park = EstateBuildingMechanic.rules(state, EstateBuildingMechanic.MANOR).park_militancy
	var conquered_pts := 0.0
	if province.taken > 0:
		var years: float = (fast.now - province.taken) / 12.0
		var left: float = 1.0 - years / state.revolt_rules.rules.conquered_years
		if left > 0.0:
			conquered_pts = state.revolt_rules.rules.conquered * left
	var work := country.water_work
	return {
		"clerisy_idle": clerisy_idle,
		"clerisy_strength": clerisy_strength,
		"clerisy_calm": clerisy_calm,
		"manor_park": manor_park,
		"conquered_pts": conquered_pts,
		"mission_anger": StateWorksMechanic.mission_anger(state, province) if country.faith != "" else 0.0,
		"water_forced": work.get("payer", "") == "forced" and province.id in work.provinces,
		"closed_pts": float(state.rules.disease.closed.militancy) if province.closed else 0.0,
		"ban_anger": -1.0,
	}


static func _causes_total(state: GameState, context: Dictionary, country: Country, province: Province, pop: Pop, is_owned: bool, fast: Dictionary, prov_fast: Dictionary) -> float:
	var rules: Dictionary = state.rules.unrest
	var sum: float = rules.everyday + ExpectationMechanic.militancy(state, pop)
	if pop.food < 0.99:
		sum += (1.0 - pop.food) * rules.hunger
	if is_owned:
		var law: Dictionary = state.laws.slavery[country.slavery_law]
		sum += law.get("anger", 0.0) + pop.consciousness * rules.aware_of_bondage
		var deadly: float = state.jobs[pop.job].get("wears_out", 0.0) * law.get("deadly_work", 1.0) if pop.job != "" else 0.0
		if deadly > 0.0:
			sum += deadly * rules.deadly_work
		return clampf(sum, 0.0, MOST)
	var cls := pop.pop_class
	sum += fast.war_sum
	var taxes: float = fast.taxes[cls]
	if taxes > 0.0:
		taxes *= province.control
	sum += taxes
	if prov_fast.manor_park > 0.0 and cls == "farmers":
		sum += prov_fast.manor_park
	if not province.lost_land.is_empty():
		sum += TreatyMechanic.grievance(state, province, pop)
	var gap: int = CasteMechanic.TOP_RANK - context.rank[pop.culture]
	if gap > 0:
		var mixed: Variant = fast.mixed.get(pop.culture)
		if mixed == null:
			mixed = AssimilationMechanic.is_mixed(state, pop.culture)
			fast.mixed[pop.culture] = mixed
		if mixed:
			sum += gap * rules.rank_gap
	if prov_fast.conquered_pts > 0.0 and not context.first.get(pop.culture, false):
		sum += prov_fast.conquered_pts
	var own_headmen := province.headmen == pop.culture and StandingMechanic.led_by_own(state, country, pop)
	if country.faith != "":
		if pop.faith != country.faith:
			if not CharterMechanic.keeps_ways(state, country.id, pop.culture):
				var strange := FaithMechanic.strangeness(state, country, pop.faith)
				var fpts: float = (fast.faith_law_anger + prov_fast.mission_anger) * strange
				if fpts > 0.0:
					sum += fpts * (rules.headmen_faith if own_headmen else 1.0)
		elif fast.faith_devout > 0.0:
			sum += fast.faith_devout * (rules.headmen_faith if own_headmen else 1.0)
	if cls == ClerisyMechanic.CLASS:
		if prov_fast.clerisy_idle > 0.05:
			sum += prov_fast.clerisy_idle * state.clerisy_rules.effects.no_post
	elif prov_fast.clerisy_calm > 0.0 and pop.faith == country.faith:
		sum -= prov_fast.clerisy_calm
	if fast.aid_cut_left > 0.0:
		var cut_pts: float = country.aid_cut.losses.get(cls, 0.0) * state.food_rules.cut.anger * fast.aid_cut_left
		if cut_pts > 0.0:
			sum += cut_pts
	if country.aid_paid < 0.99:
		var promised := FoodMechanic.aid(state, country, province, cls)
		if promised > 0.0:
			sum += promised * (1.0 - country.aid_paid) * state.food_rules.cut.anger
	if fast.stills_stopped:
		var still_pts: float = fast.stills_anger.get(cls, 0.0)
		if still_pts > 0.0:
			sum += still_pts
	sum += prov_fast.closed_pts
	sum += fast.law_feelings_by_class.get(cls, 0.0) + fast.law_feelings_everyone
	var ctype: Dictionary = context.client_type
	if not ctype.is_empty():
		if ctype.has("squeezes") and cls in ctype.squeezes.classes:
			sum += ctype.squeezes.points
		if ctype.has("calms_its_faith") and pop.faith == country.faith:
			sum += ctype.calms_its_faith
	if not context.shut_out.is_empty() and context.shut_out.has(province.id) and (cls == "farmers" or cls == "labourers"):
		var pact: Dictionary = context.shut_out[province.id]
		if pop.culture != state.countries[pact.b].first_people:
			sum += state.client_rules.types[pact.kind].shuts_out
	if province.factor != "" and cls in fast.factor_classes:
		sum += fast.factor_militancy
	if context.get("household_left", 1.0) > 0.0:
		var hh := HouseholdMechanic.militancy(state, context, pop)
		for k: String in hh:
			sum += hh[k]
	if not fast.inst_by_class.is_empty():
		sum += fast.inst_by_class[cls]
	var aware: float = pop.consciousness - state.revolt_rules.rules.no_say_above
	if aware > 0.0 and not fast.has_seat[cls]:
		sum += aware * state.revolt_rules.rules.no_say
	var not_first := pop.culture != country.first_people
	var slight := slighted(state, pop.consciousness) if not_first else 1.0
	var key := PoliticsMechanic.kind_of(context, pop)
	var lpair: Variant = fast.law_sums.get(key)
	if lpair == null:
		var lpts := _law_points(state, context, pop)
		var norm := 0.0
		var nat_pos := 0.0
		var kinds: Dictionary = context.get("cause_kinds", {})
		for cause: String in lpts:
			var val: float = lpts[cause]
			if val > 0.0 and cause.ends_with(" law") and kinds.get(cause, "") == "national":
				nat_pos += val
			else:
				norm += val
		lpair = [norm, nat_pos]
		fast.law_sums[key] = lpair
	sum += lpair[0] + lpair[1] * slight
	if cls == "farmers" or cls == "labourers":
		sum += fast.owners_over_sum
		if pop.job == "" and pop.crew_share < 0.5:
			sum += fast.owners_no_land
		if prov_fast.water_forced:
			sum += state.water_rules.payers.forced.militancy
	if cls == "farmers" and province.parched:
		sum += state.water_rules.dry.parched
	var st_pts: Variant = fast.standing_pts.get(pop.culture)
	if st_pts == null:
		st_pts = StandingMechanic.points(state, country, StandingMechanic.of(state, country.id, pop.culture))
		fast.standing_pts[pop.culture] = st_pts
	if st_pts > 0.0:
		sum += st_pts * slight
	elif st_pts < 0.0:
		sum += st_pts
	if fast.raised_pts > 0.0 and not not_first and cls in state.standing.rules.raised_classes:
		sum += fast.raised_pts
	if own_headmen:
		sum += rules.headmen
	if cls == "gentry":
		if prov_fast.ban_anger < 0.0:
			prov_fast.ban_anger = SlaveryMechanic.anger_over_bans(state, province)
		if prov_fast.ban_anger > 0.0:
			sum += prov_fast.ban_anger
	if fast.has_charters:
		var ch := CharterMechanic.militancy(state, context, pop)
		for k: String in ch:
			sum += ch[k]
	if fast.has_removed:
		var rem := ResettleMechanic.militancy(state, context, pop)
		for k: String in rem:
			sum += rem[k]
	if fast.has_answers:
		var eff := EffectMechanic.militancy(state, context, pop)
		for k: String in eff:
			sum += eff[k]
	return clampf(sum, 0.0, MOST)


static func _months_played(state: GameState) -> int:
	var start: Dictionary = state.rules.start
	return (state.calendar.year - int(start.year)) * 12 + state.calendar.month - int(start.month)


# --- Why pops are angry or aware ---

static func causes(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## Cause -> points of militancy. Points below 0 calm people. The interface shows the same list.
	var rules: Dictionary = state.rules.unrest
	var country: Country = context.country
	var result := {"Everyday complaints": rules.everyday}
	var life := ExpectationMechanic.militancy(state, pop)
	if life != 0.0:
		result["Life is worse than they expect" if life > 0.0 else "Life is better than they expect"] = life
	if pop.food < 0.99:
		result["Hunger"] = (1.0 - pop.food) * rules.hunger
	if SlaveryMechanic.is_owned(state, pop):
		var law: Dictionary = state.laws.slavery[country.slavery_law]
		result["Held as property"] = law.get("anger", 0.0) + pop.consciousness * rules.aware_of_bondage
		var deadly: float = state.jobs[pop.job].get("wears_out", 0.0) * law.get("deadly_work", 1.0) if pop.job != "" else 0.0
		if deadly > 0.0:
			result["Deadly work"] = deadly * rules.deadly_work
		return result
	if not context.has("war"):
		context.war = {} if state.wars.is_empty() else WarMechanic.anger(state, country.id)
	result.merge(context.war)
	var taxes: float = tax_points(state, country.tax_on(pop.pop_class))
	if taxes > 0.0:
		taxes *= state.provinces[pop.province].control   ## Where control is weak, less is collected.
	result["Taxes"] = taxes
	if state.provinces[pop.province].manor > 0:
		_sort(context, result, EstateBuildingMechanic.militancy(state, state.provinces[pop.province], pop), "land")
	var lost := TreatyMechanic.grievance(state, state.provinces[pop.province], pop)
	if lost > 0.0:
		result["Lost land"] = lost
	var gap: int = CasteMechanic.TOP_RANK - context.rank[pop.culture]
	if gap > 0 and AssimilationMechanic.is_mixed(state, pop.culture):   ## Whole peoples have a standing instead.
		result["Ranked lower by law"] = gap * rules.rank_gap
	if state.provinces[pop.province].taken > 0 and gap_to_first(state, country, pop):
		var years: float = (PoliticsMechanic.months(state) - state.provinces[pop.province].taken) / 12.0
		var left: float = 1.0 - years / state.revolt_rules.rules.conquered_years
		if left > 0.0:
			_sort(context, result, {"Conquered by %s" % country.name: state.revolt_rules.rules.conquered * left}, "national")
	var own_headmen := StandingMechanic.led_by_own(state, country, pop)
	var faith := FaithMechanic.militancy(state, context, pop)
	for cause: String in faith:   ## Under their own headmen a village keeps its old worship.
		result[cause] = faith[cause] * (rules.headmen_faith if own_headmen else 1.0)
	result.merge(ClerisyMechanic.militancy(state, country, pop))
	result.merge(FoodMechanic.militancy(state, country, pop))
	result.merge(IntoxicantMechanic.militancy(state, country, pop))
	result.merge(HealthMechanic.militancy(state, state.provinces[pop.province]))
	result.merge(LawEffectMechanic.militancy(state, context, pop))
	result.merge(ClientTypeMechanic.militancy(state, context, pop))
	result.merge(FactorMechanic.militancy(state, pop))
	result.merge(HouseholdMechanic.militancy(state, context, pop))
	if not country.embraced.is_empty():
		result.merge(InstitutionMechanic.militancy(state, country, pop))
	var aware: float = pop.consciousness - state.revolt_rules.rules.no_say_above
	if aware > 0.0 and not AssemblyMechanic.has_seat(state, country, pop.pop_class):
		result["No say in government"] = aware * state.revolt_rules.rules.no_say
	result.merge(_law_points(state, context, pop))
	if not context.has("land"):
		context.land = OwnersMechanic.too_much(state, country)
	_sort(context, result, OwnersMechanic.militancy(state, country, pop, context.land), "land")
	result.merge(WaterMechanic.militancy(state, country, pop))
	_sort(context, result, StandingMechanic.militancy(state, context, pop), "national")
	if pop.culture != country.first_people:
		for cause: String in result:   ## Someone who knows only the village minds these little.
			if result[cause] > 0.0 and (cause.begins_with("Standing: ") or cause.ends_with(" law") and context.cause_kinds.get(cause, "") == "national"):
				result[cause] *= slighted(state, pop.consciousness)
	if own_headmen:
		result["Led by their own headmen"] = rules.headmen
	if pop.pop_class == "gentry":
		var bans := SlaveryMechanic.anger_over_bans(state, state.provinces[pop.province])
		if bans > 0.0:
			result["Slavery forbidden here" if state.provinces[pop.province].no_slavery else "Slavery forbidden next door"] = bans
	if not country.charters.is_empty() or not country.broken_charters.is_empty():
		_sort(context, result, CharterMechanic.militancy(state, context, pop), "national")
	if not country.removed.is_empty():
		_sort(context, result, ResettleMechanic.militancy(state, context, pop), "national")
	if not country.answers.is_empty():
		_sort(context, result, EffectMechanic.militancy(state, context, pop), "national")
	if not state.provinces[pop.province].liberties.is_empty():
		RebellionMechanic.calm(state, context, state.provinces[pop.province], result)
	return result


static func slighted(state: GameState, consciousness: float) -> float:
	## How much of their anger over laws on peoples pops feel.
	var rules: Dictionary = state.rules.unrest
	return clampf(lerpf(rules.slight_least, 1.0, consciousness / rules.slight_full), rules.slight_least, 1.0)


static func gap_to_first(state: GameState, country: Country, pop: Pop) -> bool:
	return not CasteMechanic.is_first_or_kin(state, country.id, pop.culture)


static func _sort(context: Dictionary, result: Dictionary, more: Dictionary, kind: String) -> void:
	## Adds causes and notes which part of militancy they belong to.
	var kinds: Dictionary = context.get_or_add("cause_kinds", {})
	for cause: String in more:
		result[cause] = more[cause]
		kinds[cause] = kind


static func by_kind(state: GameState, context: Dictionary, points: Dictionary) -> Dictionary:
	## Kind of revolt -> points, for the causes of one pop. Only what angers counts.
	var kinds: Dictionary = context.get("cause_kinds", {})
	var result := {}
	for cause: String in points:
		var kind: String = kinds.get(cause, KINDS.get(cause, ""))
		if kind != "" and points[cause] > 0.0:
			result[kind] = result.get(kind, 0.0) + points[cause]
	return result


static func parts_of(state: GameState, province: Province) -> Dictionary:
	## Kind of revolt -> average points of militancy it gives the people of a province.
	var context := PoliticsMechanic.context(state, province.owner)
	var result := {}
	var people := maxf(province.population(), 1.0)
	for pop in province.pops:
		var parts := by_kind(state, context, causes(state, context, pop))
		for kind: String in parts:
			result[kind] = result.get(kind, 0.0) + parts[kind] * pop.size / people
	return result


static func tax_points(state: GameState, rate: float) -> float:
	## Militancy from a tax on one's own estate.
	var rules: Dictionary = state.rules.unrest
	var over: float = (rate - state.estate_rules.rules.tax_neutral) * 100.0
	return maxf(-rules.tax_calms_most, rules.tax + over * (rules.tax_above if over > 0.0 else rules.tax_below))


static func _law_points(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## Pops in the same groups see the laws alike, so this is worked out once for each combination.
	var key := PoliticsMechanic.kind_of(context, pop)
	if not context.law_points.has(key):
		var points := {}
		for kind: String in state.laws.menu:
			if state.laws.menu[kind].get("calm", false) or not PoliticsMechanic.matters(state, context.country, kind):
				continue
			var view := PoliticsMechanic.view(state, context, kind, pop, PoliticsMechanic.current(state, context.country, kind))
			if absf(view) > 0.05:
				_sort(context, points, {"%s law" % state.laws.menu[kind].name: -view * state.rules.unrest.law}, state.laws.menu[kind].get("cause", "rights"))
		context.law_points[key] = points
	return context.law_points[key]


static func total(points: Dictionary) -> float:
	var sum := 0.0
	for cause: String in points:
		sum += points[cause]
	return clampf(sum, 0.0, MOST)


static func awareness(state: GameState, pop: Pop, town: float, free_land_nearby: bool) -> float:
	## The consciousness a pop would settle at.
	var rules: Dictionary = state.rules.unrest
	var level: float = state.classes[pop.pop_class].get("awareness", 1.0) + town * rules.town_awareness
	level += ClerisyMechanic.awareness(state, pop) + LawEffectMechanic.awareness(state, pop) + LiteracyMechanic.awareness(state, pop)
	if pop.veteran:
		level += rules.veteran_awareness
	if pop.owner == SlaveryMechanic.STATE:   ## Gangs from many estates work side by side.
		level += state.rules.slavery.state_awareness
	if free_land_nearby and SlaveryMechanic.is_owned(state, pop):
		level += rules.free_land_awareness
	return clampf(level, 0.0, MOST)


static func town_share(state: GameState, province: Province) -> float:
	## Share of a province in trade, crafts and workshops.
	var town := 0.0
	var people := 0.0
	for pop in province.pops:
		people += pop.size
		if pop.pop_class in ["artisans", "merchants"] or (pop.job != "" and state.jobs[pop.job].building == "works"):
			town += pop.size
	return town / maxf(people, 1.0)


static func _free_land_nearby(state: GameState, province: Province) -> bool:
	for neighbour in province.neighbours:
		var owner: String = state.provinces[neighbour].owner
		if owner != "" and owner != province.owner and not SlaveryMechanic.is_allowed(state, owner):
			return true
	return false


static func stir(pop: Pop, militancy: float, consciousness := 0.0) -> void:
	## A single event that angers, calms or wakes a pop.
	pop.militancy = clampf(pop.militancy + militancy, 0.0, MOST)
	pop.consciousness = clampf(pop.consciousness + consciousness, 0.0, MOST)


static func spread_news(state: GameState, province: Province, enslaved: bool) -> void:
	## Word of a rising makes others in the same position think, here and next door.
	var rules: Dictionary = state.rules.unrest
	var places: Array[Province] = [province]
	for neighbour in province.neighbours:
		places.append(state.provinces[neighbour])
	for place in places:
		for pop in place.pops:
			if SlaveryMechanic.is_owned(state, pop) == enslaved:
				stir(pop, 0.0, rules.news_here if place == province else rules.news_next_door)


# --- What angry pops do ---

static func effort(state: GameState, pop: Pop) -> float:
	## Share of its normal work an angry pop still does, and of its taxes that angry gentry and merchants still pay.
	if pop.revolt != 0 and not RebellionMechanic.is_held(state, pop.province):   ## Once they hold their province they go back to work.
		return 0.0
	var rules: Dictionary = state.rules.unrest
	var owner: String = state.provinces[pop.province].owner
	var estate_effect: float = state.countries[owner].effect("work_" + pop.pop_class) if owner != "" else 1.0
	if pop.militancy <= rules.slow_work_above:
		return estate_effect
	return estate_effect * (1.0 - rules.slow_work_most * (pop.militancy - rules.slow_work_above) / (MOST - rules.slow_work_above))


static func restraint(state: GameState, province: Province, people: float) -> float:
	## Soldiers make open action less likely: 1 with none, falling towards 0 as they outnumber the people.
	var soldiers := 0.0
	for unit in state.units_in(province.id):
		if not unit.at_sea and unit.country == province.owner:
			soldiers += unit.pop.size
	return 1.0 / (1.0 + state.rules.unrest.soldiers_deter * soldiers / maxf(people, 1.0))


static func _food_riot(state: GameState, country: Country, province: Province) -> void:
	## Hungry, angry people take food from the stores without paying.
	var rules: Dictionary = state.rules.unrest
	var rioters: Array[Pop] = []
	var people := 0.0
	var missing := 0.0
	for pop in province.pops:
		if pop.food < rules.riot_when_food_below and pop.militancy > rules.riot_above and pop.revolt == 0 and not SlaveryMechanic.is_owned(state, pop):
			rioters.append(pop)
			people += pop.size
			missing += (1.0 - pop.food) * pop.size
	if rioters.is_empty() or state.rng.randf() > rules.riot_chance_monthly * restraint(state, province, people):
		return
	var share := FoodMechanic.take(state, province, missing, false) / missing
	if share <= 0.0:
		return   ## The stores are empty.
	for pop in rioters:
		pop.food += (1.0 - pop.food) * share
		stir(pop, -rules.riot_relief)
	state.log_event(country.id, "Food riot in %s. %d hungry people broke open the grain stores." % [province.name, roundi(people)], "trouble", province.id)


static func _flight(state: GameState, province: Province) -> void:
	## Enslaved people slip away in small groups to land where nobody can own them.
	var rules: Dictionary = state.rules.unrest
	var refuge: Province = null
	var looked := false
	var fled := 0.0
	for pop: Pop in province.pops.duplicate():
		if pop.militancy <= rules.flight_above or pop.revolt != 0 or not SlaveryMechanic.is_owned(state, pop):
			continue
		var yearly: float = rules.flight_yearly * (state.countries[province.owner].effect("flight") if province.owner != "" else 1.0) * (pop.militancy - rules.flight_above) / (MOST - rules.flight_above)
		var group := minf(rules.flight_group, pop.size)
		if state.rng.randf() >= pop.size / group * yearly / 12.0 * restraint(state, province, province.population()):
			continue
		if not looked:
			looked = true
			refuge = find_refuge(state, province)
		if refuge == null:
			return
		escape(state, pop, group, province, refuge)
		fled += group
	if fled > 0.0:
		state.log_event(province.owner, "%d enslaved people escaped from %s to %s." % [roundi(fled), province.name, refuge.name], "trouble", province.id)


static func escape(state: GameState, pop: Pop, people: float, from: Province, to: Province) -> void:
	if people < pop.size:
		var group := state.add_pop(pop.culture, pop.genes, pop.pop_class, from.id, 0.0)
		pop.split_off(people, group)
		pop = group
	to.freed += pop.size
	MigrationMechanic.move(state, pop, from, to)   ## Reaching free ground makes them free.


static func find_refuge(state: GameState, from: Province) -> Province:
	## The nearest land without a state or in a country that forbids slavery, a few provinces away at most.
	var seen := {from.id: true}
	var edge: Array[String] = [from.id]
	for step in int(state.rules.unrest.flight_reach):
		var next: Array[String] = []
		var found: Array[Province] = []
		for here in edge:
			for neighbour in state.provinces[here].neighbours:
				if seen.has(neighbour):
					continue
				seen[neighbour] = true
				next.append(neighbour)
				if not SlaveryMechanic.is_allowed(state, state.provinces[neighbour].owner):
					found.append(state.provinces[neighbour])
		if not found.is_empty():
			return found[state.rng.randi() % found.size()]
		edge = next
	return null
