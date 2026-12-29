class_name GovernmentMechanic
extends RefCounted
## Taxes, administration and settlement. Each estate has its own tax rate. Only the share of a tax that control allows is collected.
## Officials who go unpaid keep part of it for themselves, and their hold on the country weakens: see ControlMechanic.


static func collect_taxes(state: GameState) -> void:
	for country: Country in state.countries.values():
		var honest := lerpf(state.rules.government.tax_kept_honest_when_unpaid, 1.0, country.officials_paid)
		var total := 0.0
		var from_factors := 0.0
		country.untaxed = 0.0
		for province in state.provinces_of(country.id):
			province.taxable = 0.0
			var tax_free := TreatyMechanic.tax_free_months(state, province) > 0
			for pop in province.pops:
				if SlaveryMechanic.is_owned(state, pop):
					continue   ## Its owner is taxed on what it earned.
				if tax_free and TreatyMechanic.protects(province, pop):
					continue
				var owed := country.tax_on(pop.pop_class) * StandingMechanic.tax_share(state, country, pop) * CharterMechanic.tax_share(state, country, pop) + FaithMechanic.extra_tax(state, country, pop)
				owed *= RebellionMechanic.tax_share(state, province)
				if pop.revolt != 0 or not state.class_works(pop.pop_class):
					owed *= UnrestMechanic.effort(state, pop)   ## Rebels pay nothing, and angry gentry and merchants hold some back.
				province.taxable += pop.income * pop.size * owed
				pop.income *= 1.0 - owed * province.control
			if province.factor != "":
				from_factors += province.taxable * province.control * FactorMechanic.passes_on(state, province)
			else:
				total += province.taxable * province.control * honest
			country.untaxed += province.taxable * (1.0 - province.control)
		country.pocketed = total / honest - total
		country.note_money("Taxes", total + from_factors)


static func spend(state: GameState) -> void:
	for country: Country in state.countries.values():
		var rules: Dictionary = state.rules.government
		_pay_officials(state, country)
		FactorMechanic.pay_upkeep(state, country)
		if country.settlement_province != "":
			_pay(country, "Settlement", rules.settlement_monthly_cost)
		_buy_tech_supplies(state, country)


static func _buy_tech_supplies(state: GameState, country: Country) -> void:
	## Goods a tech uses up each month, such as copper for telegraph wire. The tech works without them too.
	for tech: String in country.techs:
		var supplies: Dictionary = state.research_rules.techs.get(tech, {}).get("supplies", {})
		if supplies.is_empty():
			continue
		var count := country.provinces.size() if supplies.for_each == "province" else state.units_of(country.id).filter(func(unit: ArmyUnit) -> bool: return NavyMechanic.is_ship(state, unit)).size()
		for good: String in supplies.goods:
			SupplyMechanic.buy(country, state.home_market(country), good, supplies.goods[good] * count)


static func _pay_officials(state: GameState, country: Country) -> void:
	var rules: Dictionary = state.rules.government
	var cost := administration(state, country)
	DebtMechanic.cover(state, country, cost)
	var paid := 1.0 if cost <= 0.0 else clampf(country.treasury / cost, 0.0, 1.0)
	_pay(country, "Administration", cost)
	var before := country.officials_paid
	country.officials_paid = move_toward(before, paid, 1.0 / rules.officials_patience_months)
	if before >= 0.7 and country.officials_paid < 0.7:
		state.log_event(country.id, "Officials have gone unpaid. They pocket taxes, and the state is losing its grip on the provinces.", "trouble", country.capital)
	elif before < 0.95 and country.officials_paid >= 0.95:
		state.log_event(country.id, "Officials are being paid in full again.")


static func administration(state: GameState, country: Country) -> float:
	## What all officials cost this month.
	var people := 0.0
	for province in country.provinces:
		people += (province.population() - TribeMechanic.people(province) * (1.0 - state.tribe_rules.officials)) * officials_reach(state, province)
	return people * cost_of_one(state, country) * country.spends.officials


static func cost_of_one(state: GameState, country: Country) -> float:
	## What the officials for one person cost in a month, at the usual number of officials.
	return state.rules.government.administration_per_person * cost_of_living(state, country) * country.effect("officials")


static func officials_reach(state: GameState, province: Province) -> float:
	## Share of the full number of officials that a province has. Fewer serve where the state has little control, and none under a factor.
	return 0.0 if province.factor != "" else reach_at(state, province.control)


static func reach_at(state: GameState, control: float) -> float:
	return minf(1.0, state.rules.government.officials_without_control + control)


static func cost_of_living(state: GameState, country: Country) -> float:
	## What a farmer's needs cost now, next to their normal price. Officials are paid by it.
	var normal := 0.0
	for tier: String in MarketMechanic.TIERS:
		normal += IntoxicantMechanic.usual_cost(state, state.classes.farmers.needs[tier])
	return MarketMechanic.needs_cost(state, state.home_market(country), "farmers") / normal


static func settlement_is_funded(state: GameState, country: Country) -> bool:
	return country.settlement_province != "" and country.treasury >= state.rules.government.settlement_monthly_cost


static func _pay(country: Country, label: String, cost: float) -> void:
	country.note_money(label, -min(cost, max(0.0, country.treasury)))
