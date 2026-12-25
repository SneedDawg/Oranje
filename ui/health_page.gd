class_name HealthPage
extends TradePage
## The Health page of the Province tab: how foul the town is, outbreaks, town works and quarantine stations.


func refresh() -> void:
	Style.clear(self)
	var province: Province = state.provinces[province_id]
	if province.sick_months > 0:
		add_child(Style.wrapped("Sickness is here. It kills %.1f%% of the people each month and passes in about %d months.%s" % [province.outbreak_severity * 100.0, province.sick_months,
			" The town is closed: its merchants carry nothing." if province.closed else ""], Style.BAD))
	elif province.immune_months > 0:
		add_child(Style.wrapped("A sickness passed through here lately. No outbreak can come for %d months." % province.immune_months, Style.TEXT))
	add_child(Style.wrapped("Chance that an outbreak begins here: %.1f%% a year. Sick neighbours and ports raise it." % (HealthMechanic.chance_yearly(state, province) * 100.0), Style.TEXT))
	if province.owner == "":
		return
	var country: Country = state.countries[province.owner]
	var mine := province.owner == state.player
	var least: float = state.rules.disease.town_from
	add_child(Style.heading("The town"))
	var people := HealthMechanic.townspeople(province)
	if people < least and TradeWorksMechanic.level(province, "town") == 0:
		add_child(Style.wrapped("Townspeople: %s. A town of %s or more grows foul, and can have town works." % [Style.number(people), Style.number(least)], Style.TEXT))
	else:
		var worse := HealthMechanic.foul(state, province)
		add_child(Style.wrapped("Townspeople: %s. The foul town adds %.2f points to yearly deaths. %.2f%% → %.2f%%." % [Style.number(people), worse * 100.0, _deaths(0.0), _deaths(worse)], Style.TEXT))
		_show(country, province, "town", mine)
	if Routes.is_coast(state, province_id) and province.harbour > 0:
		add_child(Style.heading("The harbour"))
		_show(country, province, "quarantine", mine)
	if mine and not province.public_work.is_empty():
		add_child(Style.wrapped("Being built: %s. %s can begin the next building after that." % [String(PublicWorksMechanic.rules_of(state, province.public_work).name).to_lower(), province.name], Style.ACCENT))


func _deaths(worse: float) -> float:
	return (state.rules.births_and_deaths.deaths_yearly + worse) * 100.0


func _does(province: Province, kind: String, now: Dictionary) -> String:
	if kind == "quarantine":
		return "Outbreaks that come in by sea %d%%. Freight through this harbour %+d%%." % [-roundi(now.stops * 100.0), roundi(now.freight * 100.0)]
	return "Deaths from the foul town and its risk of outbreaks %d%%.%s" % [-roundi(now.cleans * 100.0), " Newcomers %+d%%." % roundi(now.draws * 100.0) if now.draws > 0.0 else ""]


func _change(province: Province, kind: String, now: Dictionary, next: Dictionary) -> String:
	if kind == "quarantine":
		return _does(province, kind, next)
	var level := TradeWorksMechanic.level(province, kind)
	var text := "Yearly deaths here: %.2f%% → %.2f%%.\nChance that an outbreak begins here: %.1f%% → %.1f%% a year." % [_deaths(HealthMechanic.foul(state, province)), _deaths(HealthMechanic.foul(state, province, level + 1)),
		HealthMechanic.chance_yearly(state, province) * 100.0, HealthMechanic.chance_yearly(state, province, level + 1) * 100.0]
	if next.draws > now.draws:
		text += "\nNewcomers %+d%%." % roundi(((1.0 + next.draws) / (1.0 + now.draws) - 1.0) * 100.0)
	return text
