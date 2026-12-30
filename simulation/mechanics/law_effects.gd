class_name LawEffectMechanic
extends RefCounted
## What laws do through keys that any law in data/laws.json may use: effects, militancy, consciousness and spread.
## Also the few things only the law of rank does. Institutions use the same words: see effect_lines.


static func now(state: GameState, country: Country) -> Array[Dictionary]:
	## Every setting that is law here today. A law that does not matter here does nothing.
	var result: Array[Dictionary] = []
	for kind: String in state.laws.menu:
		if PoliticsMechanic.matters(state, country, kind):
			result.append(state.laws[kind][PoliticsMechanic.current(state, country, kind)])
	return result


static func add_effects(state: GameState, country: Country, sum: Dictionary) -> void:
	## See EstateDeals.effects_of.
	for law in now(state, country):
		var effects: Dictionary = law.get("effects", {})
		for effect: String in effects:
			sum[effect] = sum.get(effect, 0.0) + effects[effect]
	var society: Dictionary = state.laws.societies.get(country.society, {}).get("effects", {})
	for effect: String in society:
		sum[effect] = sum.get(effect, 0.0) + society[effect]


static func spread(state: GameState, country: Country) -> float:
	## How fast institutions pass on under these laws. 1 is the usual pace.
	var pace := 1.0
	for law in now(state, country):
		pace *= 1.0 + law.get("spread", 0.0)
	return pace


# --- Militancy and consciousness ---

static func feelings(state: GameState, country: Country) -> Dictionary:
	## {militancy: cause -> class -> points, consciousness: class -> points}, worked out once for all pops of a country.
	var result := {"militancy": {}, "consciousness": {}}
	for kind: String in state.laws.menu:
		if not PoliticsMechanic.matters(state, country, kind):
			continue
		var law: Dictionary = state.laws[kind][PoliticsMechanic.current(state, country, kind)]
		var angers: Dictionary = law.get("militancy", {}).duplicate()
		var peace: Dictionary = law.get("long_peace", {})
		if not peace.is_empty() and years_of_peace(state, country) >= peace.years:
			result.militancy["No war to win rank in"] = {peace["class"]: peace.militancy}
		if not angers.is_empty():
			result.militancy["%s law: %s" % [state.laws.menu[kind].name, law.name]] = angers
		for pop_class: String in law.get("consciousness", {}):
			result.consciousness[pop_class] = result.consciousness.get(pop_class, 0.0) + law.consciousness[pop_class]
	return result


static func militancy(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## Cause -> points.
	if not context.has("law_feelings"):
		context.law_feelings = feelings(state, context.country)
	var result := {}
	for cause: String in context.law_feelings.militancy:
		var points: Dictionary = context.law_feelings.militancy[cause]
		var sum: float = points.get(pop.pop_class, 0.0) + points.get("everyone", 0.0)
		if sum != 0.0:
			result[cause] = sum
	return result


static func years_of_peace(state: GameState, country: Country) -> float:
	return 0.0 if not WarMechanic.wars_of(state, country.id).is_empty() else (PoliticsMechanic.months(state) - country.last_war) / 12.0


# --- The law of rank ---

static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	if country.provinces.is_empty():
		return
	if not WarMechanic.wars_of(state, id).is_empty():
		country.last_war = PoliticsMechanic.months(state)
	country.wakes = feelings(state, country).consciousness
	country.wakes.everyone = country.wakes.get("everyone", 0.0) + InstitutionMechanic.consciousness(state, country) + ResearchMechanic.consciousness(state, country)
	var share: float = state.laws.rank[country.rank_law].get("heirs_pay", 0.0)
	if share > 0.0:
		country.note_money("Heirs renewing their rank", heirs_pay(country, share, true))


static func heirs_pay(country: Country, share: float, take := false) -> float:
	## A month of what heirs pay the state, out of their savings.
	var total := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if pop.pop_class == "gentry" and pop.revolt == 0:
				var paid := minf(pop.usual_income * share, maxf(pop.savings, 0.0)) * province.control
				total += paid * pop.size
				if take:
					pop.savings -= paid
	return total


static func awareness(state: GameState, pop: Pop) -> float:
	## Consciousness that laws and institutions add to the level a pop would settle at.
	var owner: String = state.provinces[pop.province].owner
	if owner == "" or pop.owner != 0:
		return 0.0
	var wakes: Dictionary = state.countries[owner].wakes
	return wakes.get(pop.pop_class, 0.0) + wakes.get("everyone", 0.0)


static func come_home(state: GameState, pop: Pop, province: Province) -> void:
	## Under martial rank, men who have served may rise a class.
	if province.owner == "":
		return
	var chance: float = state.laws.rank[state.countries[province.owner].rank_law].get("soldiers_rise", 0.0)
	if chance <= 0.0 or state.rng.randf() >= chance:
		return
	for other: String in state.classes[pop.pop_class].can_become:
		if other != ClergyMechanic.CLASS and state.classes[other].rank > state.classes[pop.pop_class].rank and CasteMechanic.may_enter(state, province.owner, pop.culture, pop.pop_class, other):
			ExpectationMechanic.change_class(state, pop, other)
			return


# --- Words ---

static func effect_lines(state: GameState, country: Country, effects: Dictionary, instead_of := {}) -> PackedStringArray:
	## What effects change, with the numbers before and after. instead_of: effects that would end at the same time.
	var result := PackedStringArray()
	var all := effects.duplicate()
	for effect: String in instead_of:
		all[effect] = all.get(effect, 0.0) - instead_of[effect]
	for effect: String in all:
		if absf(all[effect]) < 0.001:
			continue
		var before := country.effect(effect)
		var after := maxf(0.1, before + all[effect])
		var base := _base(state, effect)
		var digits := 3 if base[0] < 1.0 else 2 if base[0] < 3.0 else 1 if base[0] < 50.0 else 0
		result.append("%s %+d%%. %s → %s%s." % [state.estate_rules.effect_words[effect], roundi((after / before - 1.0) * 100.0),
			String.num(before * base[0], digits), String.num(after * base[0], digits), base[1]])
	return result


static func _base(state: GameState, effect: String) -> Array:
	## [the figure the effect multiplies, its unit]. Without one figure for everyone it counts from 100.
	match effect:
		"fort_walls":
			return [FortMechanic.rules(state).storm, " times the garrison's strength"]
		"siege_guns":
			return [FortMechanic.rules(state).storm_per_battery, " off the walls for each Battery"]
		"trade_muskets":
			return [state.pattern_rules.patterns.trade_musket.needs.weapons, " for each man"]
		"landing":
			return [state.war_rules.landing.morale * 100.0, "%"]
		"supply_lost":
			return [state.rules.armies.supply_lost_per_province * 100.0, "% for each province"]
		"pursuit":
			return [state.war_rules.land.pursuit * 100.0, "% of the army"]
		"morale":
			return [state.war_rules.land.morale_recovers_daily * 100.0, "% a day"]
		"liner_guns":
			return [NavyMechanic.full_guns(state, "ship_of_the_line"), ""]
		"ship_wear":
			return [state.war_rules.sea.wear_monthly * 100.0, "% a month"]
		"frigate_catches":
			return [state.unit_types.frigate.catches_daily * 100.0, "% a day"]
		"sea_deaths":
			return [state.rules.armies.lost_a_day_at_sea * 100.0, "% a day"]
		"trade":
			return [state.rules.merchants.trade_value_per_person, " coins of goods for each merchant"]
		"muster":
			return [state.rules.armies.muster_days, " days"]
		"grain":
			return [state.jobs.grain_farm.amount, " a month on ordinary soil"]
		"outbreaks":
			return [state.rules.disease.kills_max * 100.0, "% in the worst outbreaks"]
		"deaths":
			return [state.rules.births_and_deaths.deaths_yearly * 100.0, "% a year"]
		"ship_speed":
			return [state.rules.travel.sea_units_a_day, " map units a day"]
		"home_fuel":
			return [state.fuel_rules.cold.usual_need, " a month for each person in a mild land"]
		"loan_interest":
			return [state.debt_rules.bands.values()[0].interest * 100.0, "%"]
		"officials":
			return [state.rules.government.administration_per_person, " coins for each person"]
		"soldier_pay":
			return [state.unit_types.company.pay_per_man, " coins a month for each soldier"]
		"control_reach":
			return [state.public_works.control.fades_over_days, " days of travel"]
		"mixed_marriages":
			return [100.0, "% of the usual rate"]
		"change_class":
			return [state.rules.class_change.chance_yearly * 100.0, "% a year if they could live twice as well"]
		"move":
			return [state.rules.migration.chance_yearly * 100.0, "% a year if they could live twice as well"]
		"fees_artisans":
			return [state.clergy_rules.pay.fees.artisans * 100.0, "% of what they earn beyond bread"]
	if effect.begins_with("make_"):
		for job: String in state.jobs:
			if state.jobs[job].makes == effect.trim_prefix("make_"):
				return [state.jobs[job].amount, " a month"]
	return [100.0, ""]


static func law_text(state: GameState, country: Country, kind: String, setting: String) -> String:
	## Everything the shared keys of a setting do, for the Laws tab. A setting that is not law yet is compared with the one that is.
	var law: Dictionary = state.laws[kind][setting]
	var current := PoliticsMechanic.current(state, country, kind)
	var lines := PackedStringArray()
	if setting == current:
		for effect: String in law.get("effects", {}):
			lines.append("%s %+d%%." % [state.estate_rules.effect_words[effect], roundi(law.effects[effect] * 100.0)])
	else:
		lines = effect_lines(state, country, law.get("effects", {}), state.laws[kind][current].get("effects", {}))
	for what: String in ["militancy", "consciousness"]:
		for pop_class: String in law.get(what, {}):
			lines.append("%s of %s %+.1f." % [what.capitalize(), _who(state, pop_class), law[what][pop_class]])
	if law.has("long_peace"):
		lines.append("After %d years without war, militancy of %s %+.1f. You have had %d." % [int(law.long_peace.years), _who(state, law.long_peace["class"]), law.long_peace.militancy, int(years_of_peace(state, country))])
	if law.has("soldiers_rise"):
		lines.append("%d%% of companies that come home rise a class." % roundi(law.soldiers_rise * 100.0))
	if law.has("heirs_pay"):
		lines.append("The state collects %s coins a month from the heirs of the gentry." % String.num(heirs_pay(country, law.heirs_pay), 0))
	if law.has("pushes_away"):
		if law.pushes_away > 0.0:
			lines.append("Foreign market centers count as %d days further away when your provinces choose a market." % roundi(law.pushes_away))
		if law.advantage != 0.0:
			lines.append("Trade advantage of your merchants %+d%%." % roundi(law.advantage * 100.0))
	if law.has("spread"):
		lines.append("Speed at which institutions spread %+d%%." % roundi(law.spread * 100.0))
	return "" if lines.is_empty() else "\n" + "\n".join(lines)


static func _who(state: GameState, pop_class: String) -> String:
	return "everyone" if pop_class == "everyone" else EstateMechanic.name_of(state, pop_class)
