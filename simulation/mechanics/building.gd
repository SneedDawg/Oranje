class_name BuildingMechanic
extends RefCounted
## Construction advances every day.


static func cost(state: GameState, job: String, country: Country, province: Province = null) -> float:
	## Guilds and lenders can make workshops cheaper or more expensive. In a province whose trade has a better method, the new
	## places get it too, and cost more.
	## The next 100 places of a mine have a price of their own.
	var kind: String = state.jobs[job].building
	if kind == "mine" and province != null:
		return MineMechanic.price(state, country, province, job)
	var usual: float = state.rules.building[kind + "_cost"] * (country.effect("building") if kind == "works" else 1.0)
	return usual if province == null else usual + MethodMechanic.extra_place_cost(state, country, province, WorkMechanic.site(state, job))


static func total(state: GameState, job: String, country: Country, province: Province, levels: int) -> float:
	## The price of several levels at once.
	return MineMechanic.price(state, country, province, job, levels) if MineMechanic.is_mine(state, job) else cost(state, job, country, province) * levels


static func begin(state: GameState, country: Country, province: Province, job: String, payer: String, levels := 1) -> void:
	## Whoever calls this has already paid.
	job = WorkMechanic.site(state, job)
	province.construction.append({"job": job, "days_left": days(state, job), "payer": payer,
		"levels": levels, "coins": total(state, job, country, province, levels),
		"goods": MethodMechanic.goods_for(state, job, MethodMechanic.method_of(state, province, job), levels)})


static func days(state: GameState, job: String) -> int:
	return int(state.rules.building[state.jobs[job].building + "_days"])


static func run_day(state: GameState) -> void:
	for province: Province in state.provinces.values():
		build_one_day(state, province)


static func build_one_day(state: GameState, province: Province) -> void:
	if province.construction.is_empty() or RebellionMechanic.is_held(state, province.id):
		return
	for project: Dictionary in province.construction.duplicate():
		if project.days_left <= 1 and not project.get("goods", {}).is_empty():
			continue   ## It waits for goods. See MethodMechanic.deliver.
		project.days_left -= 1
		if project.days_left <= 0 and project.job == "clearing":   ## An estate cleared new land. See EstateProjects.
			province.construction.erase(project)
			var made := LandMechanic.add_fields(state, state.countries[province.owner], province, project.places, project.estate)
			state.log_event(province.owner, "The %s have cleared land in %s for %d farmers. It is theirs." % [EstateMechanic.name_of(state, project.estate), province.name, roundi(made)], "land", province.id)
		elif project.days_left <= 0 and project.has("farm"):
			province.construction.erase(project)
			FarmMechanic.finish(state, province, project)
		elif project.days_left <= 0 and project.job in EstateBuildingMechanic.KINDS:
			province.construction.erase(project)
			EstateBuildingMechanic.finish(state, province, project)
		elif project.days_left <= 0 and project.has("shafts"):
			province.construction.erase(project)
			MineMechanic.finish(state, province, project)
		elif project.days_left <= 0 and project.has("method"):
			province.construction.erase(project)
			MethodMechanic.finish(state, province, project)
		elif project.days_left <= 0:
			WorksOwnerMechanic.note_payment(state, province, project.job, project.get("payer", WorksOwnerMechanic.STATE), project.get("coins", 0.0))
			province.slots[project.job] = province.slots.get(project.job, 0) + int(project.get("levels", 1))
			if project.job == StateFarmMechanic.JOB:
				StateFarmMechanic.finish(state, province, int(project.get("levels", 1)))
			province.construction.erase(project)
			state.log_event(province.owner, "%s finished in %s." % [MethodMechanic.building_name(state, project.job, province), province.name])
