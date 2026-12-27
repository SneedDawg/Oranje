class_name TreatyMechanic
extends RefCounted
## What a nation owes the people of a province it claimed: land kept under a treaty, or a grievance over land taken.
## Province.treaty is {people, land, signed} and Province.lost_land is {people, since}. Months are PoliticsMechanic.months.


static func sign_treaty(state: GameState, province: Province, people: Dictionary) -> void:
	var land := {}
	for job: String in province.slots:
		if state.jobs[job].building in ["land", "mine"] and not state.jobs[job].get("field", false):
			land[job] = roundf(WorkMechanic.places(state, province, job) * state.claims_rules.treaty.land_kept)
	land[WorkMechanic.FIELDS] = 0.0   ## Of the fields they keep whatever share they own.
	province.treaty = {"people": people, "land": land, "signed": PoliticsMechanic.months(state)}


static func take_land(state: GameState, province: Province, people: Dictionary) -> void:
	province.lost_land = {"people": people, "since": PoliticsMechanic.months(state)}


static func protects(province: Province, pop: Pop) -> bool:
	return not province.treaty.is_empty() and pop.owner == 0 and province.treaty.people.has(pop.culture)


static func tax_free_months(state: GameState, province: Province) -> int:
	if province.treaty.is_empty():
		return 0
	return maxi(0, int(province.treaty.signed + state.claims_rules.treaty.tax_free_years * 12) - PoliticsMechanic.months(state))


static func open_to_newcomers(state: GameState, province: Province, free: Dictionary) -> Dictionary:
	## Free places, less the kept land that its people are not using now.
	if province.treaty.is_empty():
		return free
	var working := {}
	for pop in province.pops:
		if pop.job != "" and protects(province, pop):
			var where := WorkMechanic.FIELDS if state.jobs[pop.job].get("field", false) else WorkMechanic.site(state, pop.job)
			working[where] = working.get(where, 0.0) + pop.size
	var open := free.duplicate()
	for job: String in province.treaty.land:
		if open.has(job):
			var kept: float = province.owners.get("kept", 0.0) * LandMechanic.room(state, province) if job == WorkMechanic.FIELDS else province.treaty.land[job]
			open[job] -= maxf(0.0, kept - working.get(job, 0.0))
	return open


static func grievance(state: GameState, province: Province, pop: Pop) -> float:
	## Points of militancy over lost land. They fade over decades.
	if province.lost_land.is_empty() or not province.lost_land.people.has(pop.culture):
		return 0.0
	var rules: Dictionary = state.claims_rules.lost_land
	var years: float = (PoliticsMechanic.months(state) - province.lost_land.since) / 12.0
	return rules.militancy * maxf(0.0, 1.0 - years / rules.fades_over_years)
