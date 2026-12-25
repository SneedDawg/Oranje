class_name GovernmentMechanic
extends RefCounted
## Taxes, administration, the granary and settlement. Each estate has its own tax rate. Only the share of a tax that control allows is collected.
## Officials who go unpaid keep part of it for themselves, and their hold on the country weakens: see ControlMechanic.


static func collect_taxes(state: GameState) -> void:
	for country: Country in state.countries.values():
		var honest := lerpf(state.rules.government.tax_kept_honest_when_unpaid, 1.0, country.officials_paid)
		var total := 0.0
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
			total += province.taxable * province.control * honest
			country.untaxed += province.taxable * (1.0 - province.control)
		country.pocketed = total / honest - total
		country.note_money("Taxes", total)


static func spend(state: GameState) -> void:
	for country: Country in state.countries.values():
		var rules: Dictionary = state.rules.government
		_pay_officials(state, country)
		if country.settlement_province != "":
			_pay(country, "Settlement", rules.settlement_monthly_cost)
		if country.granary_open:
			_fill_granary(state, country)
		_feed_the_hungry(state, country)
		country.granary *= 1.0 - state.goods.grain.spoilage


static func _pay_officials(state: GameState, country: Country) -> void:
	var rules: Dictionary = state.rules.government
	var cost: float = state.population_of(country.id) * rules.administration_per_person * cost_of_living(state, country) * country.effect("officials")
	var paid := 1.0 if cost <= 0.0 else clampf(country.treasury / cost, 0.0, 1.0)
	_pay(country, "Administration", cost)
	var before := country.officials_paid
	country.officials_paid = move_toward(before, paid, 1.0 / rules.officials_patience_months)
	if before >= 0.7 and country.officials_paid < 0.7:
		state.log_event(country.id, "Officials have gone unpaid. They pocket taxes, and the state is losing its grip on the provinces.", "trouble", country.capital)
	elif before < 0.95 and country.officials_paid >= 0.95:
		state.log_event(country.id, "Officials are being paid in full again.")


static func cost_of_living(state: GameState, country: Country) -> float:
	## What a farmer's needs cost now, next to their normal price. Officials are paid by it.
	var normal := 0.0
	for tier: String in MarketMechanic.TIERS:
		var basket: Dictionary = state.classes.farmers.needs[tier]
		for good: String in basket:
			normal += basket[good] * state.goods[good].base_price
	return MarketMechanic.needs_cost(state, state.home_market(country), "farmers") / normal


static func settlement_is_funded(state: GameState, country: Country) -> bool:
	return country.settlement_province != "" and country.treasury >= state.rules.government.settlement_monthly_cost


static func _pay(country: Country, label: String, cost: float) -> void:
	country.note_money(label, -min(cost, max(0.0, country.treasury)))


static func _fill_granary(state: GameState, country: Country) -> void:
	## Buys only grain the market can spare.
	var market := state.home_market(country)
	var target: float = state.population_of(country.id) * state.rules.government.granary_months
	var spare: float = market.stock.grain - MarketMechanic.grain_needed_until_harvest(state, market)
	var amount: float = min(target - country.granary, spare, target / 4.0, country.treasury / market.prices.grain)
	if amount <= 0.0:
		return
	market.stock.grain -= amount
	market.grain_revenue += amount * market.prices.grain
	market.note_buyer(country.id, amount * market.prices.grain)
	country.granary += amount
	_pay(country, "Granary", amount * market.prices.grain)


static func _feed_the_hungry(state: GameState, country: Country) -> void:
	if not country.granary_open or country.granary <= 0.0:
		return
	var hungry: Array[Pop] = []
	var missing := 0.0
	for province in state.provinces_of(country.id):
		for pop in province.pops:
			if pop.food < 1.0:
				hungry.append(pop)
				missing += (1.0 - pop.food) * pop.size
	if missing <= 0.0:
		return
	var share: float = min(1.0, country.granary / missing)
	country.granary -= missing * share
	for pop in hungry:
		pop.food += (1.0 - pop.food) * share
