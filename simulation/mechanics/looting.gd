class_name LootingMechanic
extends RefCounted
## What armies do to the people of enemy land. Each nation gives one order for a whole war, in war.conduct:
## "spare", "loot" or "captives". Numbers are under "looting" in data/war.json.
## Soldiers strip a province a little every day (Province.looting), and once a month the loot, the dead, the captives
## and the Infamy are settled. Province.looted is how much of it is already gone.

const ORDERS := ["spare", "loot", "captives"]


# --- The order ---

static func order_of(war: Dictionary, country: String) -> String:
	return war.get("conduct", {}).get(country, "spare")


static func problem(state: GameState, country: String, conduct: String) -> String:
	## Why a nation cannot give this order, or "".
	if conduct == "captives" and not SlaveryMechanic.is_allowed(state, country):
		return "Your laws forbid slavery."
	return ""


# --- Each day ---

static func run_day(state: GameState) -> void:
	for war: Dictionary in state.wars.values():
		if war.get("conduct", {}).values().all(func(conduct: String) -> bool: return conduct == "spare"):
			continue
		for unit: ArmyUnit in state.units.values():
			if order_of(war, unit.country) == "spare" or unit.at_sea or unit.retreating or unit.mustering > 0 or unit.garrison or ArmyMechanic.kind(state, unit).category != "soldiers":
				continue
			var province: Province = state.provinces[unit.province()]
			if can_loot(state, war, unit.country, province):
				province.looting[unit.country] = province.looting.get(unit.country, 0.0) + unit.pop.size / maxf(province.population() * rules(state).soldiers_per_inhabitant, 1.0) / 30.0


static func rules(state: GameState) -> Dictionary:
	return state.war_rules.looting


static func can_loot(state: GameState, war: Dictionary, country: String, province: Province) -> bool:
	## A fort with soldiers inside shelters the people until it falls, and nobody loots in the middle of a battle.
	return province.owner in WarMechanic.foes(war, country) and province.looted < 0.99 and not state.battles.has(province.id) \
		and (WarMechanic.holder(province) != province.owner or FortMechanic.garrison_of(state, province).is_empty())


# --- Each month ---

static func run(state: GameState) -> void:
	for province: Province in state.provinces.values():
		if province.looted > 0.0:
			province.looted = maxf(0.0, province.looted - 1.0 / (rules(state).recovers_years * 12.0))
	for war: Dictionary in state.wars.values():
		settle(state, war)


static func settle(state: GameState, war: Dictionary) -> void:
	## Also called when peace is made, so that the last days count.
	for enemy: String in war.attackers + war.defenders:
		for province in state.countries[enemy].provinces:
			for country: String in province.looting.keys():
				if country in WarMechanic.foes(war, enemy):
					var share := minf(province.looting[country], 1.0 - province.looted)
					province.looting.erase(country)
					if share > 0.001:
						_strip(state, war, country, province, share)


static func _strip(state: GameState, war: Dictionary, country: String, province: Province, share: float) -> void:
	## share: how much of the province is stripped, from 0 to 1.
	var captor: Country = state.countries[country]
	var conduct := done(state, captor, province, order_of(war, country))
	var costs := infamy(state, country, province, conduct)   ## While the people are still there.
	var place := WarRecordMechanic.reach(state, war, province)
	var first: bool = not place.has("looted")
	place.looted = place.get("looted", 0.0) + share
	province.looted += share
	var coins := 0.0
	var dead := 0.0
	for pop in province.pops:
		var taken: float = pop.savings * rules(state).savings * share
		pop.savings -= taken
		coins += taken * pop.size
		var killed: float = pop.size * rules(state).dead * share
		pop.size -= killed
		dead += killed
		UnrestMechanic.stir(pop, rules(state)[conduct].militancy * share)
	RecordsMechanic.count(province, "died", dead)
	RecordsMechanic.note_change(state, province.owner, "Killed by looters", -dead)
	WarRecordMechanic.note_dead(state, war, province, "looters", dead)
	var slaves := 0.0
	if conduct == "captives":
		var sold := _take_captives(state, captor, province, province.population() * rules(state).captives_taken * share)
		slaves = sold.people
		captor.note_money("Captives sold", sold.coins)
		WarRecordMechanic.lose(state, province.owner, "slaves", slaves, war)
	captor.note_money("Loot", coins)
	place.coins += coins
	place.slaves += slaves
	var total: Dictionary = WarRecordMechanic.of(state, war).looting.get_or_add(country, {"places": 0.0, "coins": 0.0, "dead": 0.0, "slaves": 0.0, "infamy": {}})
	total.places += share
	total.coins += coins
	total.dead += dead
	total.slaves += slaves
	for id: String in costs:
		DiplomacyMechanic.remember(state, id, country, "Infamy", -costs[id] * share, rules(state).infamy_most)
		total.infamy[id] = total.infamy.get(id, 0.0) + costs[id] * share
	if first:
		WarMechanic.tell(state, war, "Soldiers of %s are looting %s%s." % [captor.name, province.name, " and taking people away as slaves" if slaves >= 1.0 else ""], "battle", province.id)


# --- Captives ---

static func done(state: GameState, captor: Country, province: Province, conduct: String) -> String:
	## What the order comes to in this province. Without anyone to take, or anywhere to send them, it is only looting.
	if conduct != "captives" or not SlaveryMechanic.is_allowed(state, captor.id) or not province.pops.any(func(pop: Pop) -> bool: return _can_take(state, captor, pop)):
		return "loot"
	return "captives" if _buyer(state, captor) != null or _state_land(state, captor) != null else "loot"


static func _can_take(state: GameState, captor: Country, pop: Pop) -> bool:
	## Nobody enslaves their own people or kin.
	return pop.pop_class != "gentry" and not pop.governs and pop.revolt == 0 and not CasteMechanic.is_first_or_kin(state, captor.id, pop.culture)


static func _take_captives(state: GameState, captor: Country, from: Province, people: float) -> Dictionary:
	## {people, coins}: how many were carried off, and what gentry paid for them.
	var result := {"people": 0.0, "coins": 0.0}
	var pops := from.pops.filter(func(pop: Pop) -> bool: return _can_take(state, captor, pop))
	pops.sort_custom(func(a: Pop, b: Pop) -> bool: return a.size > b.size)
	for pop: Pop in pops:
		var group := minf(people - result.people, pop.size * 0.25)   ## Families from several villages, not one emptied.
		if group < 1.0:
			break
		var buyer := _buyer(state, captor)
		var home: Province = state.provinces[buyer.province] if buyer != null else _state_land(state, captor)
		if home == null:
			break
		var part := Portions.take(state, pop, group, true)
		part.owner = buyer.id if buyer != null else SlaveryMechanic.STATE
		part.pop_class = "enslaved"
		part.savings = 0.0
		part.debt = 0.0
		part.debt_payment = 0.0
		MigrationMechanic.move(state, part, from, home)
		part.usual_income = MarketMechanic.needs_at(state, home, "enslaved")
		part.job = SlaveTradeMechanic.opening(state, home, group).get("job", "")
		part.consciousness = maxf(part.consciousness, state.classes.enslaved.awareness)
		UnrestMechanic.stir(part, rules(state).captives.militancy)
		result.people += group
		if buyer != null:
			var price := minf(SlaveTradeMechanic.overseas_price(state) * group, buyer.savings * buyer.size * 0.5)
			buyer.savings -= price / buyer.size
			result.coins += price
	if result.people >= 1.0:
		MigrationMechanic.note_movement(state, captor.id, "by_force", pops[0].culture, result.people)
	return result


static func _state_land(state: GameState, captor: Country) -> Province:
	return StateSlaveryMechanic.place_for(state, captor) if SlaveryMechanic.may_own(state, captor, "state") else null


static func _buyer(state: GameState, captor: Country) -> Pop:
	## The richest gentry who may hold people. Null if the law keeps that to the state or there are none.
	if not SlaveryMechanic.may_own(state, captor, "gentry"):
		return null
	var best: Pop = null
	for pop in SlaveTradeMechanic.gentry_in(captor):
		if pop.revolt == 0 and SlaveryMechanic.is_allowed_in(state, state.provinces[pop.province]) and state.provinces[pop.province].occupier == "" and (best == null or pop.savings * pop.size > best.savings * best.size):
			best = pop
	return best


# --- Infamy ---

static func infamy(state: GameState, looter: String, province: Province, conduct: String) -> Dictionary:
	## Nation -> standing the looter loses with it for stripping this whole province. The interface shows the same.
	conduct = done(state, state.countries[looter], province, conduct)
	var cost: Dictionary = rules(state)[conduct]
	var people := {}   ## culture and faith -> share of the people here
	var total := maxf(province.population(), 1.0)
	for pop in province.pops:
		var key := pop.culture + "/" + pop.faith
		people[key] = people.get(key, 0.0) + pop.size / total
	var costs := {}
	for id: String in state.countries:
		if id == looter or state.countries[id].provinces.is_empty():
			continue
		var points: float = (cost.near if DiplomacyMechanic.can_reach(state, looter, id) else cost.far) * care(state, id, province.owner, people, conduct)
		if points >= 0.05:
			costs[id] = points
	return costs


static func care(state: GameState, who: String, victim: String, people: Dictionary, conduct: String) -> float:
	## How much a nation minds what is done to these people: by how close they are to its own people in ancestry and faith,
	## and how it regards the nation they belong to. Those who have given up slavery, or hold everyone equal, mind for anyone.
	if who == victim:
		return 1.0
	var country: Country = state.countries[who]
	var numbers: Dictionary = rules(state).care
	var close := 0.0
	for key: String in people:
		var kin := 0.0
		if country.first_people != "":
			var apart := Ancestry.distance(state, Ancestry.of_culture(state, country.first_people), Ancestry.of_culture(state, key.get_slice("/", 0)))
			kin = clampf((1.0 - apart) * numbers.kin_full, 0.0, 1.0)
		var faith := FaithMechanic.closeness(state, country.faith, key.get_slice("/", 1)) if country.faith != "" else kin
		close += people[key] * (numbers.kin * kin + (1.0 - numbers.kin) * faith)
	var regard := clampf(1.0 + DiplomacyMechanic.standing(state, who, victim) / 100.0, numbers.regard[0], numbers.regard[1])
	return maxf(close * regard, 1.0 if minds_for_all(state, country, conduct) else 0.0)


static func minds_for_all(state: GameState, country: Country, conduct: String) -> bool:
	if conduct == "captives" and not SlaveryMechanic.is_allowed(state, country.id):
		return true
	return country.embraced.has("citizenship") or country.peoples_law == "equal"


# --- Computer nations ---

static func choose(state: GameState, country: Country, war: Dictionary) -> String:
	## Raiders always loot, others only when they cannot pay their way.
	var raider: bool = state.rulers.get(country.ruler, {}).get("war", {}).get("loots", false)
	if not raider and RulerMechanic.months_saved(country) >= rules(state).poor_months:
		return "spare"
	return "captives" if raider and problem(state, country.id, "captives") == "" else "loot"
