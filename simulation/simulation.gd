class_name Simulation
extends RefCounted
## Moves the world forward. Knows the order of the rules but not the rules themselves.
## Knows nothing about the interface.

const PROVINCES_AT_ONCE := 40   ## In one part of a heavy monthly rule.

var state: GameState
var _waiting: Array[Callable] = []   ## Monthly rules still to run.


func _init(game_state: GameState) -> void:
	state = game_state


func advance_day() -> void:
	## Moves on one day and finishes everything that falls on it.
	begin_day()
	while is_busy():
		run_step()


func advance_months(count: int) -> void:
	for i in count:
		advance_day()
		while state.calendar.day != 1:
			advance_day()


func begin_day() -> void:
	## Moves on one day. On the first of a month the monthly rules are left waiting, so that
	## the interface can spread them over several frames with run_step. Independent rules are
	## spread across days 2..28 so every month (including February) runs each once without stalling Day 1.
	var new_month := state.calendar.next_day()
	BuildingMechanic.run_day(state)
	ArmyMechanic.run_day(state)
	BattleMechanic.run_day(state)
	RevoltMechanic.run_day(state)
	if new_month:
		MarketAreaMechanic.start_month(state)   ## First, because it can open and close markets.
		_waiting = _monthly_rules()
	elif state.calendar.day <= 28:
		_daily_offload(state.calendar.day)


func _daily_offload(day: int) -> void:
	## Spreads independent and slow-moving monthly work across days 2..28.
	if day <= 25:
		var slot := day - 2   ## 0..23
		var total_provs := state.provinces.size()
		var first := floori(slot * total_provs / 24.0)
		var last := floori((slot + 1) * total_provs / 24.0)
		SettlingMechanic.run(state, first, last)
		BlendingMechanic.run(state, first, last)
		AssimilationMechanic.run(state, first, last)
		FaithMechanic.run(state, first, last)
		var start: Dictionary = state.rules.start
		var past_start := state.calendar.year > int(start.year) or state.calendar.month > int(start.month)
		var country_ids := state.countries.keys()
		for i in country_ids.size():
			if i % 24 != slot:
				continue
			var id: String = country_ids[i]
			if not state.countries.has(id):
				continue
			SettlingMechanic.run_country(state, id)
			ControlMechanic.run_country(state, id)
			LandMechanic.run_country(state, id)
			LiteracyMechanic.run_country(state, id)
			HouseholdMechanic.run_country(state, id)
			ResearchMechanic.run_country(state, id)
			LawEffectMechanic.run_country(state, id)
			EstateMechanic.run_country(state, id)
			AssemblyMechanic.run_country(state, id)
			if past_start:
				RulerMechanic.run_country(state, id)
	match day:
		2:
			PresenceMechanic.run(state)
		3:
			WaysMechanic.run(state)
		4:
			BodyMechanic.run(state)
		5:
			BeautyMechanic.run(state)
		7:
			ClaimMechanic.run(state)
		8:
			StandingMechanic.run(state)
		9:
			CharterMechanic.run(state)
		10:
			PoliticsMechanic.run(state)
		11:
			MethodMechanic.run(state)
		12:
			NationMechanic.run(state)
		13:
			DecisionMechanic.run(state)
		14:
			MarketAreaMechanic.measure_due(state)
		15:
			MarketAreaMechanic.check_provinces(state)
		17:
			state._inst_lands.clear()
			InstitutionMechanic.look_around(state, state._inst_lands)
		18, 19, 20, 21, 22:
			if state._inst_lands.is_empty():
				InstitutionMechanic.look_around(state, state._inst_lands)
			var total_areas := state.area_provinces.size()
			var part := day - 18
			InstitutionMechanic.learn(state, state._inst_lands, floori(part * total_areas / 5.0), floori((part + 1) * total_areas / 5.0))
		23:
			if state._inst_lands.is_empty():
				InstitutionMechanic.look_around(state, state._inst_lands)
			InstitutionMechanic.run(state, state._inst_lands)
			state._inst_lands.clear()
		26:
			EstateDeals.run(state)
		27:
			EstateProjects.run(state)
		28:
			EventMechanic.run(state)


func is_busy() -> bool:
	## True while the monthly turn is unfinished.
	return not _waiting.is_empty()


func run_step() -> void:
	## Runs the next monthly rule.
	(_waiting.pop_front() as Callable).call(state)


func _monthly_rules() -> Array[Callable]:
	## To add a mechanic, write it as its own file in simulation/mechanics and add it here. Heavy rules are cut
	## into parts, by country or by runs of provinces, because the interface can only draw between two parts.
	var offered := {}      ## Shared by migration and class_change (same post-market offers).
	var plan := {"offered": offered}    ## Shared by the steps of migration.
	var drift := {}        ## Shared by the steps of drift.
	var work_cache := {}   ## Shared by the steps of assign_jobs.
	var class_cache := {"offered": offered}  ## Shared by the steps of class_change.
	var rec_cache := {}    ## Shared by the steps of records.
	var rules: Array[Callable] = []
	rules.assign([
		_start_month,
		SpendingMechanic.run,
		NavyMechanic.run,
		SubsistenceMechanic.run,
		SteelMechanic.relay,
		PublicWorksMechanic.call_up,
		WaterMechanic.send_labour,
		_by_province(func(world: GameState, first: int, last: int) -> void: WorkMechanic.assign_jobs(world, first, last, work_cache)),
		_by_market(WorkMechanic.work_market),
		SteelMechanic.note_demand,
		MethodMechanic.deliver,
		_by_country(WorkMechanic.pay_country),
		MintMechanic.run,
		PublicWorksMechanic.pay_crews,
		WaterMechanic.collect_tolls,
		WaysMechanic.pool_purses,
		HarvestMechanic.run,
		GovernmentMechanic.collect_taxes,
		LandMechanic.pay_upkeep,
		EstateMechanic.collect_dues,
		SlaveTradeMechanic.collect_debts,
		GovernorMechanic.run,
		PublicWorksMechanic.pay_upkeep,
		WaterMechanic.run,
		ArmyMechanic.pay,
		HospitalMechanic.pay_staff,
		SupplyMechanic.run,
		ClaimGiftMechanic.run,
		FoodMechanic.begin_aid,
		_by_market(MarketMechanic.shop_market),
		FoodMechanic.pay_aid,
		SupplyMechanic.feed,
		_by_province(HeatingMechanic.run),
		TradeMechanic.run,
		BarterMechanic.run,
		DebtMechanic.hand_over_tariffs,
		MarketMechanic.move_prices,
		GovernmentMechanic.spend,
		DebtMechanic.pay,
		FoodMechanic.run,
		HealthMechanic.run,
		DocksMechanic.count_weddings,
		_by_province(PopulationMechanic.live_and_die),
		WarRecordMechanic.count_hunger,
		HospitalMechanic.visit_the_sick,
		ArmyMechanic.apply_losses,
		_by_province(func(world: GameState, first: int, last: int) -> void: MigrationMechanic.look_around(world, plan, first, last)),
		func(world: GameState) -> void: MigrationMechanic.weigh_coasts(world, plan),
		_by_province(func(world: GameState, first: int, last: int) -> void: MigrationMechanic.set_out(world, plan, first, last)),
		ResettleMechanic.run,
		DocksMechanic.run,
		ArrivalsMechanic.run,
		_by_province(func(world: GameState, first: int, last: int) -> void: ClassMechanic.run(world, first, last, class_cache)),
		CasteMechanic.run,
		func(world: GameState) -> void: DriftMechanic.look_around(world, drift),
		_by_province(func(world: GameState, first: int, last: int) -> void: DriftMechanic.spread(world, drift, first, last)),
		DriftMechanic.judge,
		Chronicle.run,
		PopulationMechanic.tidy_pops,
		SlaveryMechanic.run,
		SlaveTradeMechanic.run,
		LootingMechanic.run,
		WarMechanic.run,
		DiplomacyMechanic.run,
		UnrestMechanic.calm_stateless,
		_by_country(UnrestMechanic.run_country),
		RevoltMechanic.run,
		_by_country(ClerisyMechanic.run_country),
		MintMechanic.charge_dear_money,
		DebtMechanic.count_income,
		func(world: GameState) -> void: RecordsMechanic.open_page(world, rec_cache),
		_by_province(func(world: GameState, first: int, last: int) -> void: RecordsMechanic.note_provinces(world, first, last, rec_cache)),
		_by_country(func(world: GameState, id: String) -> void: RecordsMechanic.note_country(world, id, rec_cache)),
	].reduce(func(all: Array, rule: Variant) -> Array:
		if rule is Array:
			all.append_array(rule)
		else:
			all.append(rule)
		return all, []))
	return rules


func _by_country(rule: Callable) -> Array:
	return state.countries.keys().map(func(id: String) -> Callable: return rule.bind(id))


func _by_market(rule: Callable) -> Array:
	return state.markets.keys().map(func(id: String) -> Callable: return rule.bind(id))


func _by_province(rule: Callable) -> Array:
	return range(0, state.provinces.size(), PROVINCES_AT_ONCE).map(func(first: int) -> Callable: return rule.bind(first, first + PROVINCES_AT_ONCE))


func _by_area(rule: Callable) -> Array:
	## Twelve times as many areas in one part, because each month only one in twelve has work to do.
	var count := InstitutionMechanic.AREAS_AT_ONCE * 12
	return range(0, state.area_provinces.size(), count).map(func(first: int) -> Callable: return rule.bind(first, first + count))


static func _start_month(world: GameState) -> void:
	for country: Country in world.countries.values():
		country.budget = {}
