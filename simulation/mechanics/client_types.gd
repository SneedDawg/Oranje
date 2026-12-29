class_name ClientTypeMechanic
extends RefCounted
## What sets one type of client apart from another: the land it needs, how it pays, whose wars it joins and how it
## treats its people. Every key is described under types_help in data/clients.json. ClientMechanic makes and ends clients.


# --- What a type needs ---

static func problem(state: GameState, country: String, ids: Array, type: String) -> String:
	## Why land cannot be of this type, or "". The land may be the country's own, that of its client, or without a state.
	var where: Dictionary = state.client_rules.types[type].where
	var land := ClientMechanic.places(state, ids)
	var owner: Country = state.countries[country]
	var seat := ClientMechanic.seat_of(land)
	if not where.has("freed") and land.any(func(province: Province) -> bool: return province.owner == ""):
		return "It cannot be made on land without a state."
	if land.size() > where.get("most_provinces", land.size()):
		return "It has one province."
	if ClientMechanic.people_in(land) < where.get("people", 0.0):
		return "It needs %d people." % int(where.people)
	if where.has("class") and not land.any(func(province: Province) -> bool: return province.has_class(where["class"])):
		return "No %s live there." % EstateMechanic.name_of(state, where["class"])
	if where.get("border", false) and not land.any(func(province: Province) -> bool: return province.neighbours.any(func(id: String) -> bool:
			return not id in ids and state.provinces[id].owner != country)):
		return "It borders on no other nation and on no land without a state."
	if where.has("far"):
		var days := ClientMechanic.days_from_capital(state, country, seat)
		if days < where.far:
			return "It is %d days from your capital by land. A colony must be %d days away, or across the sea." % [roundi(days), int(where.far)]
	if where.get("coast", false) and not land.any(func(province: Province) -> bool: return Routes.is_coast(state, province.id)):
		return "It has no coast."
	if where.has("institution") and not owner.embraced.has(where.institution):
		return "Your state must first embrace %s. See the Learning tab." % InstitutionMechanic.about(state, where.institution).name.to_lower()
	if where.get("your_faith", false):
		if owner.faith == "":
			return "Your state has no faith of its own."
		if not land.any(func(province: Province) -> bool: return province.pops.any(func(pop: Pop) -> bool: return pop.pop_class == "clerisy" and pop.faith == owner.faith)):
			return "No clerisy of your faith live there."
	if where.has("trade_rank") and trade_rank(state, owner, seat) > where.trade_rank:
		return "%s has too little trade. It must be among the top %d%% of your provinces by merchant income." % [seat.name, roundi(where.trade_rank * 100.0)]
	if where.get("strangers", false):
		var people := ClientMechanic.leading_people(state, seat)
		if people == "" or owner.first_people != "" and CasteMechanic.is_first_or_kin(state, country, people):
			return "The majority in %s must be a people who are no kin of yours." % seat.name
	if where.has("freed"):
		var freed := freed_in(land)
		if freed < where.freed:
			return "It needs %d people who escaped or won their freedom. %d live there." % [int(where.freed), roundi(freed)]
	if where.has("room"):
		var free: float = land.reduce(func(sum: float, province: Province) -> float: return sum + SettlingMechanic.free_land(state, province), 0.0)
		if free < ClientMechanic.people_in(land) * where.room:
			return "Too many people live there. It needs land for %d more, and there is land for %d." % [ceili(ClientMechanic.people_in(land) * where.room), roundi(free)]
	return ""


static func problem_with_step(state: GameState, pact: Dictionary, type: String) -> String:
	## What a type asks of a client that would become it.
	var step: Dictionary = state.client_rules.types[type].get("grows_from", {})
	if state.client_rules.types[pact.kind].get("final", false):
		return "%s stays %s for good." % [state.countries[pact.b].name, state.client_rules.types[pact.kind].words]
	if step.is_empty():
		return ""
	if pact.kind != step.type:
		return "Only %s can become one." % state.client_rules.types[step.type].words
	var years := (PoliticsMechanic.months(state) - int(pact.since)) / 12
	if years < int(step.years):
		return "It has been a client for %d years and needs %d." % [years, int(step.years)]
	if not AssemblyMechanic.exists(state.countries[pact.b]):
		return "It has no assembly."
	return ""


static func trade_rank(state: GameState, owner: Country, province: Province) -> float:
	## 0 for the province whose merchants earn most, 1 for the last.
	if province.people_in("merchants") <= 0.0:
		return 1.0
	var each := {}   ## Market center -> coins for one merchant.
	for other in owner.provinces:
		if not each.has(other.market):
			each[other.market] = TradeMechanic.each_earns(state.market_at(other), owner.id)
	var here: float = province.people_in("merchants") * each.get(province.market, 0.0)
	var better := owner.provinces.filter(func(other: Province) -> bool: return other != province and other.people_in("merchants") * each[other.market] > here * 1.001).size()
	return float(better) / maxf(owner.provinces.size(), 1.0)


static func freed_in(land: Array[Province]) -> float:
	var people := 0.0
	for province in land:
		people += minf(province.freed, province.population())
	return people


# --- Paying ---

static func payer(state: GameState, country: String, type: String) -> String:
	## The estate that pays the price instead of the treasury, or "".
	var id: String = state.client_rules.types[type].get("paid_by", "")
	return id if state.countries[country].estates.has(id) else ""


static func problem_with_price(state: GameState, country: String, type: String, coins: float) -> String:
	var owner: Country = state.countries[country]
	var id := payer(state, country, type)
	if id != "":
		if owner.estates[id].purse < coins:
			return "The %s must pay %d coins from their common purse, which holds %d." % [EstateMechanic.name_of(state, id), ceili(coins), floori(owner.estates[id].purse)]
	elif owner.treasury < coins:
		return "You need %d coins." % ceili(coins)
	return ""


static func owed(state: GameState, pact: Dictionary) -> float:
	## Coins a subject owes its overlord for last month, before a restless one keeps half.
	var kind: Dictionary = state.diplomacy_rules.pacts[pact.kind]
	var subject: Country = state.countries[pact.b]
	if kind.has("trade_tribute"):
		return kind.trade_tribute * subject.founding.get("trade", 0.0)
	if kind.has("fixed_tribute"):
		return pact.get("sum", 0.0)
	return kind.tribute * subject.budget.get("Taxes", 0.0)


static func burden(state: GameState, pact: Dictionary) -> float:
	## What it owes as a share of its taxes, for Liberty Desire.
	var kind: Dictionary = state.diplomacy_rules.pacts[pact.kind]
	if not kind.has("trade_tribute") and not kind.has("fixed_tribute"):
		return kind.tribute
	return clampf(owed(state, pact) / maxf(state.countries[pact.b].budget.get("Taxes", 0.0), 1.0), 0.0, 0.5)


static func trade_share(state: GameState, country: Country, earned: float) -> float:
	## What the merchants of a country keep of their trade. A company takes its part first.
	if country.founding.is_empty():
		return earned
	country.founding.trade = earned
	var part: float = earned * ClientMechanic.type_of(state, country.id).get("trade_dues", 0.0)
	if part > 0.0:
		country.note_money("Company trade", part)
	return earned - part


# --- War ---

static func follows(state: GameState, pact: Dictionary, attacks: bool, enemy: String) -> bool:
	## Whether a type of client joins its overlord in this war at all.
	var kind: Dictionary = state.diplomacy_rules.pacts[pact.kind]
	match kind.get("follows", "always"):
		"never":
			return false
		"defence":
			if attacks:
				return false
	var faith: String = state.countries[pact.b].faith
	return not kind.get("spares_its_faith", false) or enemy == "" or faith == "" or state.countries[enemy].faith != faith


# --- When it is made ---

static func began(state: GameState, overlord: Country, client: Country, land: Array[Province], type: String) -> void:
	## Everything a type does once, just after the land has changed hands.
	var entry: Dictionary = state.client_rules.types[type]
	if entry.has("land"):
		for province in land:
			for owner: String in entry.land.from:
				var part: float = province.owners.get(owner, 0.0) * entry.land.share
				province.owners[owner] = province.owners.get(owner, 0.0) - part
				province.owners[entry.land.to] = province.owners.get(entry.land.to, 0.0) + part
	var grudges: Dictionary = entry.get("grudges", {})
	if entry.get("grudges_of_slaveholders", false) and not SlaveryMechanic.is_allowed(state, overlord.id):
		grudges = {}
	for id: String in grudges:
		if overlord.estates.has(id):
			EstateMechanic.remember(state, overlord.estates[id], "You made %s of %s" % [entry.words, client.map_name], grudges[id])


static func ended(state: GameState, overlord: Country, client: Country, type: String) -> void:
	## The overlord takes the land back.
	var grudges: Dictionary = state.client_rules.types[type].get("taking_back", {})
	for id: String in grudges:
		if overlord.estates.has(id):
			EstateMechanic.remember(state, overlord.estates[id], "You took back the land of %s" % client.name, grudges[id])


static func govern(state: GameState, client: Country, type: String) -> void:
	## Its assembly, tariffs and schools.
	var entry: Dictionary = state.client_rules.types[type]
	client.seats = entry.get("seats", client.founding.get("seats", "")) if entry.get("assembly", true) else ""
	if client.seats != "" and (client.assembly_name == "" or entry.has("assembly_name")):
		client.assembly_name = entry.get("assembly_name", "Assembly")
	if entry.has("tariffs"):
		client.tariff = entry.tariffs
		client.usual_tariff = entry.tariffs
	if entry.has("learning"):
		client.learning = entry.learning
		client.spending.learned = float(state.clerisy_rules.learning[entry.learning].posts)
		client.spends.learned = client.spending.learned


# --- Every month ---

static func run(state: GameState, pact: Dictionary) -> void:
	var type: Dictionary = state.client_rules.types[pact.kind]
	var client: Country = state.countries[pact.b]
	if type.has("tariffs"):
		client.tariff = type.tariffs
	if type.has("consciousness"):
		for province in client.provinces:
			for pop in province.pops:
				UnrestMechanic.stir(pop, 0.0, type.consciousness)
	if type.has("wakes_enslaved"):
		for province in next_door(state, pact):
			for pop in province.pops:
				if SlaveryMechanic.is_owned(state, pop):
					UnrestMechanic.stir(pop, 0.0, type.wakes_enslaved)
	if type.has("settlers_yearly") and state.calendar.month == 3:
		_bring_settlers(state, pact, type.settlers_yearly)
	if type.has("bankrupt_months"):
		_watch_the_books(state, pact, type)


static func next_door(state: GameState, pact: Dictionary) -> Array[Province]:
	## Land of the overlord that borders on the client.
	var result: Array[Province] = []
	for province in state.countries[pact.b].provinces:
		for id in province.neighbours:
			var other: Province = state.provinces[id]
			if other.owner == pact.a and not result.has(other):
				result.append(other)
	return result


static func nursing(state: GameState, country: Country) -> float:
	## The share of deaths in an outbreak that is left where the client itself is a hospital.
	return ClientMechanic.type_of(state, country.id).get("hospital", 1.0)


static func _bring_settlers(state: GameState, pact: Dictionary, settlers: Dictionary) -> void:
	## The family pays for poor families from the overlord's land, and gives them its emptiest province.
	var client: Country = state.countries[pact.b]
	var overlord: Country = state.countries[pact.a]
	if not WarMechanic.wars_of(state, pact.b).is_empty():
		return
	var to: Province = null
	for province in client.provinces:
		if not state.revolts.has(province.id) and (to == null or SettlingMechanic.free_land(state, province) > SettlingMechanic.free_land(state, to)):
			to = province
	if to == null:
		return
	var left: float = minf(minf(settlers.people, SettlingMechanic.free_land(state, to)), maxf(0.0, client.treasury - RulerMechanic.monthly_costs(client)) / settlers.coins)
	var came := 0.0
	for pop in ClaimMechanic.willing_settlers(state, overlord):
		if left < 25.0:
			break
		var from: Province = state.provinces[pop.province]
		var people := minf(pop.size, left)
		if people < pop.size - 1.0:
			var staying := pop
			pop = state.add_pop(staying.culture, staying.genes, staying.pop_class, from.id, 0.0)
			staying.split_off(people, pop)
		else:
			people = pop.size
		MigrationMechanic.note_movement(state, overlord.id, "left", pop.culture, people)
		MigrationMechanic.note_movement(state, client.id, "came", pop.culture, people)
		MigrationMechanic.move(state, pop, from, to)
		if pop.pop_class != TribeMechanic.CLASS:
			pop.pop_class = "farmers"
		came += people
		left -= people
	if came > 0.0:
		client.note_money("Bringing settlers", -came * settlers.coins)
		to.newcomers += came
		state.log_event(client.id, "The family that owns %s has brought %d settlers to %s." % [client.name, roundi(came), to.name], "settling", to.id)


static func _watch_the_books(state: GameState, pact: Dictionary, type: Dictionary) -> void:
	## After too long without money it is bankrupt. The overlord inherits its land and its debts.
	var client: Country = state.countries[pact.b]
	var overlord: Country = state.countries[pact.a]
	client.founding.broke = int(client.founding.get("broke", 0)) + 1 if client.treasury < 1.0 else 0
	if client.founding.broke < int(type.bankrupt_months) or not WarMechanic.wars_of(state, pact.b).is_empty() or not WarMechanic.wars_of(state, pact.a).is_empty():
		return
	var debts := minf(RulerMechanic.monthly_costs(client) * type.debt_months, maxf(0.0, overlord.treasury))
	overlord.note_money("Clients", -debts)
	SubjectMechanic.tell(state, pact, "%s is bankrupt. %s pays its debts of %d coins." % [client.name, overlord.name, roundi(debts)])
	ClientMechanic.take_back(state, pact)


# --- What people think of it ---

static func militancy(state: GameState, context: Dictionary, pop: Pop) -> Dictionary:
	## Cause -> points. For people in a client, and for those of the overlord next door.
	if not context.has("client_type"):
		context.client_type = ClientMechanic.type_of(state, context.country.id)
		context.shut_out = {}   ## Province id -> the client next door that lets no settlers in.
		if state.countries[context.country.id].provinces.size() > 0:
			for pact in ClientMechanic.clients_of(state, context.country.id):
				if state.client_rules.types[pact.kind].has("shuts_out"):
					for province in next_door(state, pact):
						context.shut_out[province.id] = pact
	var result := {}
	var type: Dictionary = context.client_type
	if type.has("squeezes") and pop.pop_class in type.squeezes.classes:
		result["Run for profit"] = type.squeezes.points
	if type.has("calms_its_faith") and pop.faith == context.country.faith:
		result["The order looks after us"] = type.calms_its_faith
	if context.shut_out.has(pop.province) and pop.pop_class in ["farmers", "labourers"]:
		var pact: Dictionary = context.shut_out[pop.province]
		if pop.culture != state.countries[pact.b].first_people:
			result["No settling in %s" % state.countries[pact.b].map_name] = state.client_rules.types[pact.kind].shuts_out
	return result


static func lets_in(state: GameState, country: Country, culture: String) -> bool:
	return country.founding.is_empty() or culture == country.first_people or not ClientMechanic.type_of(state, country.id).has("shuts_out")
