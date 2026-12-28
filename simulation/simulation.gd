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
	## the interface can spread them over several frames with run_step.
	var new_month := state.calendar.next_day()
	BuildingMechanic.run_day(state)
	ArmyMechanic.run_day(state)
	BattleMechanic.run_day(state)
	RevoltMechanic.run_day(state)
	if new_month:
		MarketAreaMechanic.start_month(state)   ## First, because it can open and close markets.
		_waiting = _monthly_rules()


func is_busy() -> bool:
	## True while the monthly turn is unfinished.
	return not _waiting.is_empty()


func run_step() -> void:
	## Runs the next monthly rule.
	(_waiting.pop_front() as Callable).call(state)


func _monthly_rules() -> Array[Callable]:
	## To add a mechanic, write it as its own file in simulation/mechanics and add it here. Heavy rules are cut
	## into parts, by country or by runs of provinces, because the interface can only draw between two parts.
	var plan := {}    ## Shared by the steps of migration.
	var offered := {}       ## Shared by the steps that give people work.
	var better_life := {}   ## Shared by the steps in which people change class.
	var openings := {}      ## The same.
	var drift := {}   ## Shared by the steps of drift.
	var lands := {}   ## Shared by the steps of institutions.
	var rules: Array[Callable] = []
	rules.assign([
		_start_month,
		SpendingMechanic.run,
		NavyMechanic.run,
		PresenceMechanic.run,
		SubsistenceMechanic.run,
		SteelMechanic.relay,
		PublicWorksMechanic.call_up,
		WaterMechanic.send_labour,
		_by_province(func(world: GameState, first: int, last: int) -> void: WorkMechanic.assign_jobs(world, first, last, offered)),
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
		MarketMechanic.shop,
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
		_by_province(SettlingMechanic.run),
		_by_country(SettlingMechanic.run_country),
		ResettleMechanic.run,
		DocksMechanic.run,
		ArrivalsMechanic.run,
		_by_province(func(world: GameState, first: int, last: int) -> void: ClassMechanic.run(world, first, last, better_life)),
		CasteMechanic.run,
		_by_province(BlendingMechanic.run),
		_by_province(AssimilationMechanic.run),
		_by_province(FaithMechanic.run),
		WaysMechanic.run,
		func(world: GameState) -> void: DriftMechanic.look_around(world, drift),
		_by_province(func(world: GameState, first: int, last: int) -> void: DriftMechanic.spread(world, drift, first, last)),
		DriftMechanic.judge,
		BodyMechanic.run,
		BeautyMechanic.run,
		Chronicle.run,
		PopulationMechanic.tidy_pops,
		SlaveryMechanic.run,
		SlaveTradeMechanic.run,
		ClaimMechanic.run,
		LootingMechanic.run,
		WarMechanic.run,
		DiplomacyMechanic.run,
		MarketAreaMechanic.run,
		ControlMechanic.run,
		UnrestMechanic.calm_stateless,
		_by_country(UnrestMechanic.run_country),
		RevoltMechanic.run,
		NationMechanic.run,
		MethodMechanic.run,
		_by_country(LandMechanic.run_country),
		_by_country(ClerisyMechanic.run_country),
		func(world: GameState) -> void: InstitutionMechanic.look_around(world, lands),
		_by_area(func(world: GameState, first: int, last: int) -> void: InstitutionMechanic.learn(world, lands, first, last)),
		func(world: GameState) -> void: InstitutionMechanic.run(world, lands),
		_by_country(LiteracyMechanic.run_country),
		_by_country(HouseholdMechanic.run_country),
		_by_country(ResearchMechanic.run_country),
		_by_country(LawEffectMechanic.run_country),
		_by_country(EstateMechanic.run_country),
		EstateDeals.run,
		EstateProjects.run,
		_by_country(AssemblyMechanic.run_country),
		PoliticsMechanic.run,
		StandingMechanic.run,
		CharterMechanic.run,
		EventMechanic.run,
		DecisionMechanic.run,
		MintMechanic.charge_dear_money,
		DebtMechanic.count_income,
		_by_country(RulerMechanic.run_country),
		RecordsMechanic.open_page,
		_by_province(RecordsMechanic.note_provinces),
		_by_country(RecordsMechanic.note_country),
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
