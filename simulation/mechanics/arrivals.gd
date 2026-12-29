class_name ArrivalsMechanic
extends RefCounted
## Ships from the Old World bring whole pops. Who comes, where and when is in data/arrivals.json.


static func run(state: GameState) -> void:
	if state.calendar.month == 1:
		for country: Country in state.countries.values():
			country.movement_last_year = country.movement
			country.movement = Country.no_movement()
	for i in state.arrivals.size():
		var wave: Dictionary = state.arrivals[i]
		if state.calendar.year < wave.get("from", 0) or state.calendar.year > wave.get("until", 9999):
			continue
		var hosts := _hosts(state, wave)
		if hosts.is_empty():
			continue
		var keen := 0.0
		for host in hosts:
			keen += appeal(state, host) * DocksMechanic.arrivals(state, host) * HealthMechanic.draws(state, landing_place(state, host)) * host.effect("arrivals") * EffectMechanic.ships(state, host, wave.culture) * FaithMechanic.welcome(state, host, FaithMechanic.usual_of(state, wave.culture, host.id)) / hosts.size()
		if wave.get("vowed", false):
			keen *= HospitalMechanic.vows_kept(state)
		else:
			keen *= DocksMechanic.growth(state)
		state.waiting_to_sail[i] = state.waiting_to_sail.get(i, 0.0) + wave.yearly / 12.0 * keen
		if wave.has("clan"):
			_land_clan(state, i, wave, hosts)
		elif state.waiting_to_sail[i] >= state.rules.pops.normal_size:
			state.waiting_to_sail[i] -= state.rules.pops.normal_size
			_land(state, wave, _pick_host(state, hosts))


static func _land_clan(state: GameState, i: int, wave: Dictionary, hosts: Array[Country]) -> void:
	## A clan sails together, and only to a nation with enough wild land for all of it.
	var clan := float(wave.clan)
	if state.waiting_to_sail[i] < clan:
		return
	state.waiting_to_sail[i] = clan
	var open := hosts.filter(func(host: Country) -> bool: return TribeMechanic.home_for_clan(state, host, clan) != null)
	if open.is_empty():
		return
	TribeMechanic.land_clan(state, _pick_host(state, open), wave.culture, clan)
	state.waiting_to_sail[i] = 0.0


static func _hosts(state: GameState, wave: Dictionary) -> Array[Country]:
	## Countries on the wave's list that have a coast and let these people in.
	var hosts: Array[Country] = []
	for id: String in wave.to if wave.has("to") else state.countries.keys():
		var country: Country = state.countries.get(id)
		if country == null or landing_place(state, country) == null or wave.get("never", []).has(id):
			continue
		if lets_in(state, country, wave.culture, wave.get("sponsored", false)) \
				and (not wave.get("open_countries_only", false) or state.laws.immigration[country.immigration_law].welcomes == "anyone"):
			hosts.append(country)
	return hosts


static func lets_in(state: GameState, country: Country, culture: String, sponsored: bool) -> bool:
	## Whether the laws let a people land here. Those a homeland sends may, unless the country is closed.
	if EffectMechanic.ships(state, country, culture) == 0.0 or not StandingMechanic.entry(state, country.id, culture).enters \
			or FaithMechanic.welcome(state, country, FaithMechanic.usual_of(state, culture, country.id)) == 0.0:
		return false
	return state.laws.immigration[country.immigration_law].welcomes != "nobody" if sponsored \
		else MigrationMechanic.may_settle(state, country, culture, MigrationMechanic.peoples_in(country))


static func appeal(state: GameState, country: Country) -> float:
	## More come when working people live well and eat, and word of misery keeps them away.
	var total := 0.0
	var people := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if state.class_works(pop.pop_class):
				total += pop.living_standard * pop.food * pop.size
				people += pop.size
	var limits: Array = state.rules.migration.appeal_range
	return clampf(pow(total / maxf(people, 1.0), state.rules.migration.appeal_power), limits[0], limits[1])


static func _pick_host(state: GameState, hosts: Array[Country]) -> Country:
	## Larger countries draw more of them.
	var weights: Array = hosts.map(func(host: Country) -> float: return sqrt(state.population_of(host.id)))
	return hosts[state.rng.rand_weighted(PackedFloat32Array(weights))]


static func landing_place(state: GameState, country: Country) -> Province:
	## Its busiest harbour, or its most settled coast if it has none.
	var best: Province = null
	var most := -1.0
	for province in country.provinces:
		if Routes.is_coast(state, province.id):
			var weight := province.population() + (1000000.0 if Routes.is_harbour(state, province.id) else 0.0)
			if weight > most:
				most = weight
				best = province
	return best


static func _land(state: GameState, wave: Dictionary, country: Country) -> void:
	var place := landing_place(state, country)
	var classes: Dictionary = wave.classes
	var pop_class: String = classes.keys()[state.rng.rand_weighted(PackedFloat32Array(classes.values()))]
	var genes := Genes.vary(state, state.cultures[wave.culture].genes)
	var pop := state.add_pop(wave.culture, genes, pop_class, place.id, state.rules.pops.normal_size)
	var needs := MarketMechanic.needs_at(state, place, pop_class)
	pop.usual_income = needs
	pop.savings = needs * state.rules.market.savings_months / 2.0
	InstitutionMechanic.bring(state, pop.size, place, InstitutionMechanic.from_ships(state))
	RecordsMechanic.count_landing(state, place, pop.size)
	MigrationMechanic.note_movement(state, country.id, "by_ship", wave.culture, pop.size)
