class_name SpendingMechanic
extends RefCounted
## What the state chooses to spend on officials, on the pay of soldiers and on learned people.
## Country.spending is what it asked for. Country.spends is what it spends now, which follows month by month.
## Cost and effect both go by spends, so a short dip gains nothing. Every number is in data/spending.json.
## An empty treasury is another matter: then officials and soldiers miss part of whatever pay was set here.

const KINDS: Array[String] = ["officials", "soldiers", "learned"]


static func usual() -> Dictionary:
	return {"officials": 1.0, "soldiers": 1.0, "learned": 2.0}


static func start(state: GameState, country: Country, learning: String) -> void:
	## Everything at its usual amount, and learned people at one of the levels of clerisy.json.
	country.spending = usual()
	country.spending.learned = float(state.clerisy_rules.learning[learning].posts)
	country.spends = country.spending.duplicate()
	country.learning = learning


static func least(state: GameState, kind: String) -> float:
	return state.spending_rules[kind].get("least", 0.0)


static func most(state: GameState, kind: String) -> float:
	return state.spending_rules[kind].most


# --- Each month ---

static func run(state: GameState) -> void:
	for country: Country in state.countries.values():
		for kind in KINDS:
			var step: float = state.spending_rules[kind].get("monthly_step", state.spending_rules.monthly_step)
			country.spends[kind] = snappedf(move_toward(country.spends[kind], goal(state, country, kind), step), 0.001)
		country.learning = level_of(state, country.spends.learned)


static func goal(state: GameState, country: Country, kind: String) -> float:
	## Where spending is heading. In a war soldiers get at least their usual pay, unless the ruler said otherwise.
	if kind == "soldiers" and country.war_pay and not WarMechanic.wars_of(state, country.id).is_empty():
		return maxf(1.0, country.spending.soldiers)
	return country.spending[kind]


static func level_of(state: GameState, learned: float) -> String:
	## The word in clerisy.json for this many learned people. Estates and institutions go by it.
	var result := ""
	for level: String in state.clerisy_rules.learning:
		if result == "" or learned >= state.clerisy_rules.learning[level].posts:
			result = level
	return result


# --- What it changes ---

static func hold(state: GameState, officials: float) -> float:
	## What the state's hold on its provinces is multiplied by.
	var rules: Dictionary = state.spending_rules.officials
	return 1.0 + (officials - 1.0) * (rules.hold_lost if officials < 1.0 else rules.hold_won)


static func fights(state: GameState, soldiers: float) -> float:
	## What fighting strength is multiplied by.
	return 1.0 + (soldiers - 1.0) * state.spending_rules.soldiers.strength


static func strength(state: GameState, country: String) -> float:
	return fights(state, state.countries[country].spends.soldiers) if state.countries.has(country) else 1.0


static func gets_replacements(state: GameState, country: Country) -> bool:
	return country.spends.soldiers >= state.spending_rules.soldiers.replacements_from - 0.001


# --- Forecasts ---

static func with_officials(state: GameState, country: Country, officials: float) -> Dictionary:
	## Once control has settled with this many officials: {cost, tax, control}, control as an average over its people.
	var now: float = country.spends.officials
	country.spends.officials = officials
	var control := ControlMechanic.targets_of(state, country)
	country.spends.officials = now
	var held := 0.0
	var people := 0.0
	var paid := 0.0
	for province in country.provinces:
		var here := province.population()
		people += here
		held += here * control[province.id]
		paid += here * GovernmentMechanic.reach_at(state, control[province.id])
	return {"cost": paid * GovernmentMechanic.cost_of_one(state, country) * officials,
		"tax": RulerMechanic.tax_with(country, control), "control": held / maxf(people, 1.0)}


static func cost(state: GameState, country: Country, kind: String, amount: float) -> float:
	## Coins a month at this setting. For learned people it is the most it can cost.
	match kind:
		"officials":
			return with_officials(state, country, amount).cost
		"soldiers":
			return ArmyMechanic.wages(state, country) * amount
	return ClerisyMechanic.state_posts(state, country, amount) * ClerisyMechanic.wage_in(state, country)


static func gain(state: GameState, country: Country, kind: String, amount: float) -> float:
	## Coins a month the treasury gains by moving from the present setting to this one. Below 0 it loses.
	if kind == "officials":
		var before := with_officials(state, country, country.spending.officials)
		var after := with_officials(state, country, amount)
		return after.tax - after.cost - before.tax + before.cost
	return cost(state, country, kind, country.spending[kind]) - cost(state, country, kind, amount)


# --- Computer rulers ---

static func usual_for(state: GameState, country: Country, ruler: Dictionary, kind: String) -> float:
	var amount: float = ruler.get("spends", {}).get(kind, usual()[kind])
	return clampf(amount, least(state, kind), most(state, kind))


static func review(state: GameState, country: Country, ruler: Dictionary) -> bool:
	## Once a year, before taxes. True if it found something to cut, so that taxes can wait.
	var rules: Dictionary = state.spending_rules.rulers
	var saved := RulerMechanic.months_saved(country)
	if saved < rules.cut_below:
		return _cut(state, country)
	if saved < ruler.saves:
		for kind in KINDS:   ## Extras go first.
			_choose(state, country, kind, minf(country.spending[kind], usual_for(state, country, ruler, kind)))
		return false
	for kind in KINDS:
		_choose(state, country, kind, maxf(country.spending[kind], usual_for(state, country, ruler, kind)))
	if saved < ruler.saves * rules.rich_from:
		return false
	var spare: float = (country.treasury - RulerMechanic.monthly_costs(country) * ruler.saves - country.center_fund) / rules.for_months
	if ClerisyMechanic.can_exist(state, country):
		var more := minf(country.spending.learned + rules.learned_more, most(state, "learned"))
		var price := -gain(state, country, "learned", more)
		if price <= spare:
			_choose(state, country, "learned", more)
			spare -= price
	if country.spending.officials < rules.officials and NationMechanic.average_control(country) < rules.control_below \
			and -gain(state, country, "officials", rules.officials) <= spare:
		_choose(state, country, "officials", rules.officials)
	return false


static func _cut(state: GameState, country: Country) -> bool:
	## Soldiers' pay first, then learned people, then officials, and only as much as it takes.
	var rules: Dictionary = state.spending_rules.rulers
	var short := RulerMechanic.monthly_costs(country) - maxf(0.0, country.credit.income)
	var found := false
	for kind: String in ["soldiers", "learned", "officials"]:
		var to: float = rules.cut[kind]
		if kind == "learned" and not ClerisyMechanic.can_exist(state, country):
			continue
		if short <= 0.0 or country.spending[kind] <= to or kind == "soldiers" and not WarMechanic.wars_of(state, country.id).is_empty():
			continue
		var saving := gain(state, country, kind, to)
		if saving < 1.0:
			continue
		_choose(state, country, kind, to)
		short -= saving
		found = true
	return found


static func _choose(state: GameState, country: Country, kind: String, amount: float) -> void:
	if absf(country.spending[kind] - amount) > 0.001:
		Commands.set_spending(state, country.id, kind, amount)
