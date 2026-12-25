class_name ClerisyMechanic
extends RefCounted
## The clerisy: clergy, teachers, printers, lawyers and physicians. They make no goods. Each month they are paid from
## church land and offerings, by patrons, by the state and by fees. Who pays them decides whether they lean towards
## the church or the world. Every number is in data/clerisy.json.
## Province.learned keeps last month's posts and pay. ResearchMechanic and LiteracyMechanic ask posts().

const CLASS := "clerisy"
const SOURCES: Array[String] = ["church", "gentry", "merchants", "fees", "state"]


static func can_exist(state: GameState, country: Country) -> bool:
	return not country.society in state.clerisy_rules.joining.never_in


# --- Pay ---

static func pay(state: GameState, country: Country) -> void:
	## Runs once everyone else has earned, and before odd jobs and taxes.
	if not can_exist(state, country):
		return
	var wage := wage_in(state, country)
	var serving := {}   ## Province -> clerisy there.
	var all := 0.0
	var homeless_rent := 0.0
	for province in country.provinces:
		serving[province] = _serving(province)
		all += serving[province]
	for province in country.provinces:
		if serving[province] <= 0.0:   ## Rents from there feed the clerisy elsewhere.
			homeless_rent += province.church_rent
			province.church_rent = 0.0
	if all <= 0.0 and homeless_rent > 0.0:
		country.note_money("Rent from state land", homeless_rent)
	for province in country.provinces:
		var people: float = serving[province]
		var rent: float = province.church_rent + (homeless_rent * people / all if all > 0.0 else 0.0)
		province.church_rent = 0.0
		_pay_province(state, country, province, people, rent, wage)


static func wage_in(state: GameState, country: Country) -> float:
	return MarketMechanic.needs_cost(state, state.home_market(country), CLASS) * state.clerisy_rules.pay.post_pay


static func _serving(province: Province) -> float:
	var people := 0.0
	for pop in province.pops:
		if pop.pop_class == CLASS and pop.revolt == 0:
			people += pop.size
	return people


static func _pay_province(state: GameState, country: Country, province: Province, people: float, rent: float, wage: float) -> void:
	var rules: Dictionary = state.clerisy_rules.pay
	var bread := MarketMechanic.cost_at(state, province, state.classes[CLASS].needs.food)
	var tithe := tithe_in(state, country)
	var offered := {"church": 0.0, "gentry": 0.0, "merchants": 0.0, "fees": 0.0, "state": 0.0}
	var gifts := {}   ## Pop -> what each of its people would give.
	for pop in province.pops:
		var spare := pop.income - bread
		if spare <= 0.0 or pop.pop_class == CLASS or pop.revolt != 0 or SlaveryMechanic.is_owned(state, pop):
			continue
		var to_church: float = spare * (rules.offerings + (tithe if pop.faith == country.faith else 0.0))
		var fees: float = spare * rules.fees.get(pop.pop_class, 0.0) * country.effect("fees_" + pop.pop_class)
		var patronage: float = spare * rules.patrons.get(pop.pop_class, 0.0) * country.effect("patrons")
		gifts[pop] = to_church + fees + patronage
		offered.church += to_church * pop.size
		offered.fees += fees * pop.size
		if patronage > 0.0:
			offered[pop.pop_class] += patronage * pop.size
	if province.id == country.capital:
		offered.state = minf(state_posts(state, country) * wage, maxf(0.0, country.treasury))
	var total := 0.0
	for source: String in offered:
		total += offered[source]
	# With few of them, nobody pays for more than they can do.
	var taken := clampf((people * wage * rules.most_pay - rent) / maxf(total, 0.001), 0.0, 1.0)
	province.learned = {"people": people, "wage": wage, "offered": total + rent, "filled": minf(1.0, (total * taken + rent) / maxf(people * wage, 0.001)), "paid": {}}
	if people <= 0.0:
		return
	for source: String in offered:
		province.learned.paid[source] = offered[source] * taken
	province.learned.paid.church += rent
	for pop: Pop in gifts:
		pop.income -= gifts[pop] * taken
	if offered.state > 0.0:
		country.note_money("Teachers and scholars", -offered.state * taken)
	for pop in province.pops:
		if pop.pop_class == CLASS and pop.revolt == 0:
			pop.income += (total * taken + rent) / people


static func state_posts(state: GameState, country: Country, level := "") -> float:
	## People the state would pay for at a level of funding, or at its own.
	var share: float = state.clerisy_rules.learning[level if level != "" else country.learning].posts / 1000.0
	return share * state.population_of(country.id)


static func tithe_in(state: GameState, country: Country) -> float:
	var share := 0.0
	for privilege: String in _privileges(country):
		share += state.estate_rules.estates[CLASS].privileges[privilege].get("tithe", 0.0)
	return share


static func _privileges(country: Country) -> Dictionary:
	return country.estates[CLASS].privileges if country.estates.has(CLASS) else {}


# --- Posts ---

static func filled(province: Province) -> float:
	## Share of the clerisy here that has a post, going by what they are paid.
	return province.learned.get("filled", 1.0)


static func posts(country: Country) -> Dictionary:
	## Source of pay -> people in posts that it pays for.
	var result := {}
	for source in SOURCES:
		result[source] = 0.0
	for province in country.provinces:
		var paid: Dictionary = province.learned.get("paid", {})
		var all := 0.0
		for source: String in paid:
			all += paid[source]
		if all > 0.0:
			for source: String in paid:
				result[source] += province.learned.people * province.learned.filled * paid[source] / all
	return result


static func income(country: Country) -> Dictionary:
	## Source of pay -> coins last month.
	var result := {}
	for source in SOURCES:
		result[source] = 0.0
	for province in country.provinces:
		var paid: Dictionary = province.learned.get("paid", {})
		for source: String in paid:
			result[source] += paid[source]
	return result


static func prospect(state: GameState, province: Province) -> float:
	## The living standard someone new to the clerisy could expect here.
	var country: Country = state.countries[province.owner]
	if province.learned.is_empty() or not can_exist(state, country):
		return 0.0
	var rules: Dictionary = state.clerisy_rules
	var needs: float = province.learned.wage / rules.pay.post_pay
	var each: float = province.learned.offered / (province.learned.people + rules.joining.group)
	return minf(each / maxf(needs, 0.001), rules.pay.most_pay) * (1.0 - country.tax_on(CLASS))


static func join(state: GameState, pop: Pop) -> void:
	## A few of a pop take up learned work. The rest go on as before.
	var group: float = state.clerisy_rules.joining.group
	var newcomers := pop
	if pop.size >= group * 1.5:
		newcomers = state.add_pop(pop.culture, pop.genes, pop.pop_class, pop.province, 0.0)
		pop.split_off(group, newcomers)
	ExpectationMechanic.change_class(state, newcomers, CLASS)
	newcomers.job = ""
	newcomers.literacy = 1.0


# --- Clerical or secular ---

static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	if not country.estates.has(CLASS):
		country.leaning = -1.0
		return
	var target := heading_for(state, country)
	country.leaning = target if country.leaning < 0.0 else lerpf(country.leaning, target, state.clerisy_rules.leaning.drift)


static func heading_for(state: GameState, country: Country) -> float:
	var sum := 50.0
	var why := leaning_causes(state, country)
	for cause: String in why:
		sum += why[cause]
	return clampf(sum, 0.0, 100.0)


static func leaning_causes(state: GameState, country: Country) -> Dictionary:
	## Cause -> points on top of 50. Below 0 is towards the church, above 0 towards the world.
	var rules: Dictionary = state.clerisy_rules.leaning
	var result := {}
	var paid := income(country)
	var all := 0.0
	for source: String in paid:
		all += paid[source]
	if all > 0.0:
		for source: String in paid:
			var points: float = rules.state_paid[country.faith_law] if source == "state" else rules.paid_by[source]
			result["%s: %d%% of their income" % [source_name(source), roundi(paid[source] / all * 100.0)]] = points * paid[source] / all
	result["Faith law: %s" % FaithMechanic.law_of(state, country).name] = rules.faith_law[country.faith_law]
	if rules.faith.has(country.faith):
		result["The state follows the %s" % FaithMechanic.name_of(state, country.faith)] = rules.faith[country.faith]
	for privilege: String in _privileges(country):
		var about: Dictionary = state.estate_rules.estates[CLASS].privileges[privilege]
		result["Privilege: %s" % about.name] = about.get("leaning", 0.0)
	for cause: String in result.keys():
		if absf(result[cause]) < 0.5:
			result.erase(cause)
	return result


static func source_name(source: String) -> String:
	return {"church": "Church land and offerings", "gentry": "Gentry patrons", "merchants": "Merchant patrons", "fees": "Fees", "state": "The state"}[source]


static func side(state: GameState, country: Country) -> String:
	## The group in the views of laws.json that they belong to besides their class, or empty.
	if country.leaning < 0.0:
		return ""
	if country.leaning < state.clerisy_rules.leaning.clerical_below:
		return "clerisy_clerical"
	return "clerisy_secular" if country.leaning > state.clerisy_rules.leaning.secular_above else ""


static func pull(country: Country) -> float:
	## From -1, fully clerical, to 1, fully secular.
	return 0.0 if country.leaning < 0.0 else (country.leaning - 50.0) / 50.0


# --- What they do to everyone else ---

static func strength(state: GameState, province: Province) -> float:
	## 0 to 1: how much of a province the clerisy in posts can serve.
	if province.learned.is_empty():
		return 0.0
	return clampf(province.learned.people * province.learned.filled / maxf(province.population() * state.clerisy_rules.effects.full_share, 1.0), 0.0, 1.0)


static func militancy(state: GameState, country: Country, pop: Pop) -> Dictionary:
	## Cause -> points.
	var rules: Dictionary = state.clerisy_rules.effects
	var province: Province = state.provinces[pop.province]
	if pop.pop_class == CLASS:
		var idle := 1.0 - filled(province)
		return {"Learned, but without a post": idle * rules.no_post} if idle > 0.05 else {}
	var calm: float = -minf(pull(country), 0.0) * rules.comfort
	if calm <= 0.0 or pop.faith != country.faith:
		return {}
	calm *= strength(state, province)
	return {"Comforted by the clergy": -calm} if calm >= 0.05 else {}


static func awareness(state: GameState, pop: Pop) -> float:
	## Consciousness they add to the level a pop would settle at.
	var province: Province = state.provinces[pop.province]
	if province.owner == "":
		return 0.0
	var rules: Dictionary = state.clerisy_rules.effects
	if pop.pop_class == CLASS:
		return (1.0 - filled(province)) * rules.no_post_awareness
	var way := pull(state.countries[province.owner])
	return way * strength(state, province) * (rules.wakes if way > 0.0 else rules.quiets)
