class_name Simulation
extends RefCounted
## Moves the world forward. Knows the order of the rules but not the rules themselves.
## Knows nothing about the interface.

const PROVINCES_AT_ONCE := 40   ## In one part of a heavy monthly rule.
const PEOPLES_AT_ONCE := 8
const DAYS_AT_WORK := 26        ## Days of a month over which its rules are spread. The shortest month has 28.
## How much work a part of a rule is, very roughly. It decides only how many parts fall on one day.
const FOR_A_COUNTRY := 1
const FOR_A_COUNTRY_HARD := 7
const FOR_PROVINCES := 2
const FOR_PROVINCES_HARD := 9
const FOR_A_MARKET := 8
const FOR_EVERYONE := 8

var state: GameState
var _waiting: Array[Callable] = []   ## Parts of the monthly rules still to run.
var _due := PackedInt32Array()       ## The day of the month for each of them.


func _init(game_state: GameState) -> void:
	state = game_state


func advance_day() -> void:
	## Moves on one day and finishes everything that falls on it.
	begin_day()
	while is_busy():
		run_step()


func advance_months(count: int) -> void:
	## Ends on the first of a month with all monthly rules done, so that its figures are complete.
	for i in count:
		advance_day()
		while state.calendar.day != 1:
			advance_day()
	finish_month()


func begin_day() -> void:
	## Moves on one day. The monthly rules begin on the first and are spread over the days of the month, a share each
	## day, always the same ones. The interface can spread the share of a day over several frames with run_step.
	if state.calendar.day == state.calendar.days_in_month():
		finish_month()
	var new_month := state.calendar.next_day()
	BuildingMechanic.run_day(state)
	ArmyMechanic.run_day(state)
	BattleMechanic.run_day(state)
	RevoltMechanic.run_day(state)
	if new_month:
		_open_books()
		MarketAreaMechanic.start_month(state)   ## First, because it can open and close markets.
		_plan_month()


func is_busy() -> bool:
	## True while something that falls on today is left to do.
	return not _waiting.is_empty() and _due[0] <= state.calendar.day


func is_month_done() -> bool:
	## True once all monthly rules have run.
	return _waiting.is_empty()


func finish_month() -> void:
	## Runs all that is left of the month at once, for a save or a figure that must be complete.
	while not is_month_done():
		run_step()


func run_step() -> void:
	## Runs the next part of the monthly rules.
	_due.remove_at(0)
	(_waiting.pop_front() as Callable).call(state)


func _plan_month() -> void:
	## Gives every part of the monthly rules its day, in order. Days get about the same amount of work.
	var all := 0
	var parts := _monthly_rules()
	for part: Array in parts:
		all += part[1]
	var before := 0
	_waiting.clear()
	_due.clear()
	for part: Array in parts:
		_waiting.append(part[0])
		_due.append(1 + before * DAYS_AT_WORK / all)
		before += part[1]


func _open_books() -> void:
	## Until _close_books the player still sees the figures of last month, not half of the new ones.
	for country: Country in state.countries.values():
		country.closed_budget = country.budget
	for market: Market in state.markets.values():
		market.close_books()


static func _close_books(world: GameState) -> void:
	for country: Country in world.countries.values():
		country.closed_budget = {}


static func _close_market_books(world: GameState) -> void:
	for market: Market in world.markets.values():
		market.closed = {}


func _monthly_rules() -> Array[Array]:
	## To add a mechanic, write it as its own file in simulation/mechanics and add it here. Heavy rules are cut
	## into parts, by country or by runs of provinces, because the interface can only draw between two parts.
	## Returns [part, how much work it is]. Days pass between the parts, so a part cannot expect that provinces still have
	## the same owner, or that nations and pops are the same, as in the part before.
	var plan := {}    ## Shared by the steps of migration.
	var offered := {}       ## Shared by the steps that give people work.
	var better_life := {}   ## Shared by the steps in which people change class.
	var openings := {}      ## The same.
	var drift := {}   ## Shared by the steps of drift.
	var lands := {}   ## Shared by the steps of institutions.
	var rules: Array[Array] = []
	rules.assign([
		_start_month,
		SpendingMechanic.run,
		NavyMechanic.run,
		PresenceMechanic.run,
		TribeMechanic.feed,
		SubsistenceMechanic.run,
		SteelMechanic.relay,
		PublicWorksMechanic.call_up,
		WaterMechanic.send_labour,
		_by_province(func(world: GameState, first: int, last: int) -> void: WorkMechanic.assign_jobs(world, first, last, offered), FOR_PROVINCES_HARD),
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
		_by_market(MarketMechanic.shop_at),
		FoodMechanic.pay_aid,
		SupplyMechanic.feed,
		_by_province(HeatingMechanic.run),
		TradeMechanic.run,
		BarterMechanic.run,
		DebtMechanic.hand_over_tariffs,
		MarketMechanic.move_prices,
		_close_market_books,
		GovernmentMechanic.spend,
		DebtMechanic.pay,
		FoodMechanic.run,
		HealthMechanic.run,
		DocksMechanic.count_weddings,
		_by_province(PopulationMechanic.live_and_die),
		WarRecordMechanic.count_hunger,
		HospitalMechanic.visit_the_sick,
		ArmyMechanic.apply_losses,
		_by_province(func(world: GameState, first: int, last: int) -> void: MigrationMechanic.look_around(world, plan, first, last), FOR_PROVINCES_HARD),
		func(world: GameState) -> void: MigrationMechanic.weigh_coasts(world, plan),
		_by_province(func(world: GameState, first: int, last: int) -> void: MigrationMechanic.set_out(world, plan, first, last), FOR_PROVINCES_HARD),
		_by_province(SettlingMechanic.run),
		_by_country(SettlingMechanic.run_country),
		ResettleMechanic.run,
		DocksMechanic.run,
		ArrivalsMechanic.run,
		_by_province(func(world: GameState, first: int, last: int) -> void: ClassMechanic.run(world, first, last, better_life, openings), FOR_PROVINCES_HARD),
		_by_province(TribeMechanic.run),
		CasteMechanic.run,
		_by_province(BlendingMechanic.run),
		_by_province(AssimilationMechanic.run),
		_by_province(FaithMechanic.run),
		WaysMechanic.run,
		func(world: GameState) -> void: DriftMechanic.look_around(world, drift),
		_by_province(func(world: GameState, first: int, last: int) -> void: DriftMechanic.spread(world, drift, first, last)),
		_by_province(func(world: GameState, first: int, last: int) -> void: DriftMechanic.count_traits(world, drift, first, last)),
		_by_people(func(world: GameState, first: int, last: int) -> void: DriftMechanic.judge(world, drift, first, last)),
		_by_province(DriftMechanic.part_ways),
		BodyMechanic.run,
		BeautyMechanic.run,
		Chronicle.run,
		_by_province(PopulationMechanic.tidy_pops),
		SlaveryMechanic.run,
		SlaveTradeMechanic.run,
		ClaimMechanic.run,
		LootingMechanic.run,
		WarMechanic.run,
		DiplomacyMechanic.run,
		_by_market(MarketAreaMechanic.measure_in_turn),
		MarketAreaMechanic.move_provinces,
		_by_country(ControlMechanic.run_country),
		UnrestMechanic.calm_stateless,
		_by_country(UnrestMechanic.run_country),
		RevoltMechanic.run,
		NationMechanic.run,
		MethodMechanic.run,
		_by_country(LandMechanic.run_country),
		_by_country(ClergyMechanic.run_country),
		func(world: GameState) -> void: InstitutionMechanic.look_around(world, lands),
		_by_area(func(world: GameState, first: int, last: int) -> void: InstitutionMechanic.learn(world, lands, first, last)),
		func(world: GameState) -> void: InstitutionMechanic.run(world, lands),
		_by_country(LiteracyMechanic.run_country),
		_by_country(HouseholdMechanic.run_country),
		_by_country(ResearchMechanic.run_country),
		_by_country(LawEffectMechanic.run_country),
		_by_country(TradePolicyMechanic.run_country),
		_by_country(EstateMechanic.run_country),
		EstateDeals.run,
		_by_country(EstateProjects.run_country),
		_by_country(AssemblyMechanic.run_country),
		PoliticsMechanic.run,
		StandingMechanic.run,
		CharterMechanic.run,
		_by_country(WardshipMechanic.run_country),
		EventMechanic.run,
		DecisionMechanic.run,
		MintMechanic.charge_dear_money,
		DebtMechanic.count_income,
		_close_books,
		_by_country(RulerMechanic.run_country, FOR_A_COUNTRY_HARD),
		RecordsMechanic.open_page,
		_by_province(RecordsMechanic.note_provinces),
		_by_country(RecordsMechanic.note_country),
	].reduce(func(all: Array, rule: Variant) -> Array:
		if rule is Array:
			all.append_array(rule)
		else:
			all.append([rule, FOR_EVERYONE])
		return all, []))
	return rules


func _by_country(rule: Callable, work := FOR_A_COUNTRY) -> Array:
	return state.countries.keys().map(func(id: String) -> Array: return [rule.bind(id), work])


func _by_market(rule: Callable) -> Array:
	return state.markets.keys().map(func(id: String) -> Array: return [rule.bind(id), FOR_A_MARKET])


func _by_province(rule: Callable, work := FOR_PROVINCES) -> Array:
	return range(0, state.provinces.size(), PROVINCES_AT_ONCE).map(func(first: int) -> Array: return [rule.bind(first, first + PROVINCES_AT_ONCE), work])


func _by_people(rule: Callable) -> Array:
	return range(0, state.cultures.size() + PEOPLES_AT_ONCE, PEOPLES_AT_ONCE).map(func(first: int) -> Array: return [rule.bind(first, first + PEOPLES_AT_ONCE), 1])   ## One run more, for those born this month.


func _by_area(rule: Callable) -> Array:
	## Twelve times as many areas in one part, because each month only one in twelve has work to do.
	var count := InstitutionMechanic.AREAS_AT_ONCE * 12
	return range(0, state.area_provinces.size(), count).map(func(first: int) -> Array: return [rule.bind(first, first + count), FOR_EVERYONE])


static func _start_month(world: GameState) -> void:
	for country: Country in world.countries.values():
		country.budget = {}
		RecordsMechanic.begin_changes(world, country)
