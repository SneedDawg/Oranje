class_name ConditionMechanic
extends RefCounted
## The conditions that events.json and decisions.json can name. To add one, write it in holds() and words().
## A scope is a plain Dictionary: {id, source, who, culture, province, people}. who is {"culture": id}, {"way": id} or {"custom": id}.


static func all_hold(state: GameState, country: Country, scope: Dictionary, conditions: Dictionary, shares: Dictionary) -> bool:
	## for_years is counted by EventMechanic.
	for what: String in conditions:
		if what != "for_years" and not holds(state, country, scope, what, conditions[what], shares):
			return false
	return true


static func holds(state: GameState, country: Country, scope: Dictionary, what: String, wanted: Variant, shares: Dictionary) -> bool:
	## shares is from StandingMechanic.shares.
	var culture: String = scope.who.get("culture", "")
	var about: Dictionary = shares.get(culture, {})
	match what:
		"people_over":
			return scope.people >= wanted
		"share_of_country_over":
			return about.get("share", 0.0) > wanted
		"aware_over":
			return EffectMechanic.average_consciousness(EffectMechanic.theirs(state, country, scope)) > wanted
		"rules_of_people":
			return culture != "" and NationMechanic.share_ruled(state, country, culture) >= wanted
		"won_of_people":
			return culture != "" and NationMechanic.share_won(state, country, culture) >= wanted
		"proclaimed":
			return (country.proclaimed == culture) == wanted
		"has_primary":
			return (country.first_people != "") == wanted
		"is_primary":
			return (country.first_people == culture) == wanted
		"mostly_enslaved":
			return (_enslaved_share(country, culture) > 0.5) == wanted
		"standing_in":
			return StandingMechanic.of(state, country.id, culture) in wanted
		"can_be_named":
			return (not about.is_empty() and StandingMechanic.can_be_named(state, about, culture)) == wanted
		"leads_faith_over":
			var rival := FaithMechanic.rival(country)
			return not rival.is_empty() and rival.culture == culture and rival.share > wanted
		"has_charter":
			return country.charters.has(culture) == wanted
		"primary_settled":
			return (country.primary_since < 0 or PoliticsMechanic.months(state) - country.primary_since >= state.standing.rules.primary_again_years * 12) == wanted
		"angry_over":
			return EffectMechanic.average_militancy(EffectMechanic.theirs(state, country, scope)) > wanted
		"years_since_custom":
			return country.custom_ended < 0 or CustomMechanic.years_since_last(state, country) >= wanted
		"stills_stopped":
			return IntoxicantMechanic.stills_stopped(state, country) == wanted
		"grain_stills_over":
			return IntoxicantMechanic.grain_distillers(state, country) > wanted
		"hungry_area_over":
			return IntoxicantMechanic.worst_hunger(state, country) > wanted
		"burned_timber":
			return country.provinces.any(func(province: Province) -> bool: return _lost_timber(state, province)) == wanted
	return false


static func words(state: GameState, country: Country, scope: Dictionary, what: String, wanted: Variant, shares: Dictionary) -> String:
	## A condition with the figure needed and the figure now.
	var culture: String = scope.who.get("culture", "")
	var name: String = state.cultures[culture].name if culture != "" else "they"
	match what:
		"share_of_country_over":
			return "%s over %d%% of the population. Now %d%%." % [name, roundi(wanted * 100.0), floori(shares.get(culture, {}).get("share", 0.0) * 100.0)]
		"rules_of_people":
			return "You rule %d%% of all %s. Now %d%%." % [roundi(wanted * 100.0), name, floori(NationMechanic.share_ruled(state, country, culture) * 100.0)]
		"won_of_people":
			return "You did not rule %d%% of them at first. Now %d%%." % [roundi(wanted * 100.0), floori(NationMechanic.share_won(state, country, culture) * 100.0)]
		"people_over":
			return "%d %s. Now %d." % [int(wanted), name, roundi(scope.people)]
		"leads_faith_over":
			var rival := FaithMechanic.rival(country)
			return "%s over %d%% of the population. Now %d%%." % [FaithMechanic.name_of(state, rival.get("faith", "")), roundi(wanted * 100.0), floori(rival.get("share", 0.0) * 100.0)]
		"mostly_enslaved":
			return "Most %s are free. Now %d%%." % [name, roundi(100.0 - _enslaved_share(country, culture) * 100.0)]
		"primary_settled":
			return "%d years since the primary people last changed." % int(state.standing.rules.primary_again_years)
		"aware_over":
			return "Consciousness of the %s over %.1f. Now %.1f." % [name, wanted, EffectMechanic.average_consciousness(EffectMechanic.theirs(state, country, scope))]
		"angry_over":
			return "Militancy of the %s over %.1f. Now %.1f." % [name, wanted, EffectMechanic.average_militancy(EffectMechanic.theirs(state, country, scope))]
		"years_since_custom":
			if country.custom_ended < 0:
				return "%d years since the last custom ended. None has ended yet." % int(wanted)
			return "%d years since the last custom ended. Now %d." % [int(wanted), CustomMechanic.years_since_last(state, country)]
	return what.replace("_", " ").capitalize()


static func _lost_timber(state: GameState, province: Province) -> bool:
	return province.burns.any(func(burn: Dictionary) -> bool: return burn.timber and PoliticsMechanic.months(state) - burn.month < 12)


static func _enslaved_share(country: Country, culture: String) -> float:
	var held := 0.0
	var all := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if pop.culture == culture:
				all += pop.size
				held += pop.size if pop.owner != 0 else 0.0
	return held / maxf(all, 1.0)
