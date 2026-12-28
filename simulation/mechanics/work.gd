class_name WorkMechanic
extends RefCounted
## Step 1: pops take jobs, make goods and earn an income.
## Pops who earn too little scrape by on odd jobs.

const FIELDS := "fields"   ## Stands beside the sites in free_here: room in the fields for any crop.


static func run(state: GameState) -> void:
	assign_jobs(state)
	for market: String in state.markets:
		work_market(state, market)
	for country: String in state.countries:
		pay_country(state, country)


static func work_market(state: GameState, id: String) -> void:
	## Everyone who sells in one market makes goods, whoever rules them, because they share its supplies.
	var market: Market = state.markets.get(id)
	if market == null:
		return
	var shares := {}   ## Pop -> its output_share this month.
	NearbyMechanic.note(state, market)
	_produce(state, market, shares)
	_make_home_goods(state, market)
	_pay_grain_farmers(state, market, shares)
	FarmAnimalsMechanic.feed(state, market)


static func pay_country(state: GameState, id: String) -> void:
	## After all markets: rents, estates, merchants and learned people, and odd jobs for whoever has too little.
	var country: Country = state.countries[id]
	MineMechanic.pay_royalties(state, country)
	var rents := {}
	for province in country.provinces:
		rents[province] = province.rent_due
		province.rent_due = 0.0
	OwnersMechanic.pay_rents(state, country, rents)
	WorksOwnerMechanic.pay(state, country)
	StateFarmMechanic.pay(state, country)
	SlaveryMechanic.settle_estates(state, country)
	StateSlaveryMechanic.settle(state, country)
	_pay_merchants(state, country)
	EstateBuildingMechanic.collect_tolls(state, country)
	ClerisyMechanic.pay(state, country)
	PaidWorkMechanic.pay(state, country)
	_add_odd_jobs(state, country)


static func offer_at(state: GameState, known: Dictionary, province: Province) -> Dictionary:
	## What offers() says for the owner and the market of a province. known keeps the answers while prices stand still.
	var key := province.owner + "+" + province.market
	if not known.has(key):
		known[key] = offers(state, state.countries[province.owner], state.market_at(province))
	return known[key]


static func offers(state: GameState, country: Country, market: Market) -> Dictionary:
	## What is the same for all provinces of a country in one market while prices stand still, worked out once for many
	## of them. At the center: job -> pay before rent, job -> worth of its home goods, job -> site, class -> cost of its needs.
	## Then the bulk that has to be carried: by job, and by class without its grain.
	## Also the jobs a whole new pop could find inputs for.
	var goods := state.goods
	var prices := market.prices
	var fuel_entry: Dictionary = goods[HeatingMechanic.GOOD]
	var result := {
		"pay": {}, "bulk": {}, "running": {}, "home": {}, "site": {},
		"needs": {}, "needs_bulk": {}, "bread_bulk": {}, "supplied": {}, "fields": fields(state),
		"dearness": {}, "gathers": {}, "open_job": {}, "first_method": {},
		"fuel_price": float(prices[HeatingMechanic.GOOD]),
		"fuel_carry": float(fuel_entry.bulk) / float(fuel_entry.base_price),
		"home_fuel": country.effect("home_fuel"),
		"works_output": country.effect("works_output"),
	}
	var normal_size: float = state.rules.pops.normal_size
	var classes_data := state.classes
	var class_home := {}
	for pop_class: String in classes_data:
		class_home[pop_class] = market.cost_of(classes_data[pop_class].get("home_goods", {}))
	var grain_entry: Dictionary = goods["grain"]
	result["grain_price"] = float(prices["grain"])
	result["grain_carry"] = float(grain_entry.bulk) / float(grain_entry.base_price)
	result["grain_kept"] = kept_by_makers(state, market, "grain")
	var method_trades: Dictionary = state.method_rules.trades
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		var makes: String = entry.makes
		var made_amt := made_by(country, entry)
		var job_open := is_open(state, country, entry)
		result.open_job[job] = job_open
		if not job_open:
			result.pay[job] = 0.0
		else:
			result.pay[job] = made_amt * prices[makes] * kept_by_makers(state, market, makes) - market.cost_of(entry.uses)
		var m_good: Dictionary = goods[makes]
		var makes_bulk: float = made_amt * m_good.bulk * prices[makes] / m_good.base_price
		result.bulk[job] = makes_bulk + (bulk_of(state, market, entry.uses) if not entry.uses.is_empty() else 0.0)
		result.running[job] = market.input_supply.get(job, 1.0)
		result.home[job] = class_home[entry["class"]]
		var s := site(state, job)
		result.site[job] = s
		if entry.building == "works":
			result.first_method[s] = method_trades.get(s, {}).get("starts", MethodMechanic.HAND)
		if market.has_inputs(entry.uses, normal_size):
			result.supplied[job] = entry["class"]
	var grain_bulk_factor: float = float(grain_entry.bulk) * float(prices["grain"]) / float(grain_entry.base_price)
	for pop_class: String in classes_data:
		var n_cost := 0.0
		var n_bulk := 0.0
		var b_bulk := 0.0
		for tier: String in MarketMechanic.TIERS:
			var basket: Dictionary = MarketMechanic.basket_of(state, market, pop_class, tier)
			for g: String in basket:
				var qty: float = basket[g]
				var p: float = prices[g]
				n_cost += qty * p
				if g == "grain":
					b_bulk += qty * grain_bulk_factor
				else:
					var ge: Dictionary = goods[g]
					n_bulk += qty * ge.bulk * p / ge.base_price
		result.needs[pop_class] = n_cost
		result.needs_bulk[pop_class] = n_bulk
		result.bread_bulk[pop_class] = b_bulk
		result.dearness[pop_class] = MarketMechanic.dearness_of_comforts(state, market, pop_class)
		result.gathers[pop_class] = HeatingMechanic.gathers(state, pop_class)
	return result


static func needs_here(state: GameState, province: Province, offer: Dictionary, pop_class: String) -> float:
	## The same as MarketMechanic.needs_at, but quick.
	var haul := province.haul
	var fuel_buy: float = (1.0 - province.gathered) if offer.gathers[pop_class] else 1.0
	var fuel_cost: float = province.heating * offer.home_fuel * fuel_buy * offer.fuel_price * (1.0 + haul * offer.fuel_carry)
	return offer.needs[pop_class] + haul * (offer.needs_bulk[pop_class] + offer.bread_bulk[pop_class] * (1.0 - province.bread_grown)) + fuel_cost


static func bulk_of(state: GameState, market: Market, basket: Dictionary) -> float:
	## What there is to carry, counting each good for more or less as its price stands above or below normal.
	var total := 0.0
	var goods := state.goods
	var prices := market.prices
	for good: String in basket:
		var ge: Dictionary = goods[good]
		total += basket[good] * ge.bulk * prices[good] / ge.base_price
	return total


static func made_by(country: Country, entry: Dictionary) -> float:
	## What one worker makes in a month, before soil and before what MethodMechanic.output adds.
	return entry.amount * (country.effect(entry.makes) if entry.makes == "grain" or entry.makes == "bar_iron" else 1.0)


static func pay_here(state: GameState, province: Province, offer: Dictionary) -> Dictionary:
	## Job -> the same as pay_for, for every job at once.
	var result := {}
	var rent := OwnersMechanic.rent_share(state, province)
	var haul := province.haul
	var has_near := not province.near.is_empty() and haul > 0.0
	var has_water := province.watered > 0.0
	var water_crops := WaterMechanic.crops(state, province) if has_water else 1.0
	var mill_mult := 1.0 + province.mill_gain
	var has_orders := not province.orders.is_empty()
	var trades := province.trades
	var slots := province.slots
	var by_hand_keep: float = 1.0 - state.method_rules.owners.by_hand
	var lvl_gain: float = state.method_rules.levels.gain
	var lvl_most: float = state.method_rules.levels.most
	var works_eff: float = offer.works_output
	var country: Country = state.countries[province.owner]
	var offer_pay: Dictionary = offer.pay
	var offer_bulk: Dictionary = offer.bulk
	var offer_running: Dictionary = offer.running
	var offer_home: Dictionary = offer.home
	var offer_site: Dictionary = offer.site
	var offer_open: Dictionary = offer.open_job
	var first_method: Dictionary = offer.first_method
	var prov_ground := province.ground
	var jobs := state.jobs
	for job: String in jobs:
		var entry: Dictionary = jobs[job]
		var bldg: String = entry.building
		if bldg == "state":
			result[job] = StateFarmMechanic.wage(state, province, needs_here(state, province, offer, entry["class"])) if slots.has(job) else 0.0
		elif entry.makes == "grain":
			if not offer_open[job] or (entry.has("grounds") and not (prov_ground in entry.grounds)):
				result[job] = 0.0
			else:
				var amt: float = made_by(country, entry) * province.fertility * WaysMechanic.soil(state, province) * EstateBuildingMechanic.milled(state, province)
				var g_price: float = offer.grain_price * maxf(0.0, 1.0 - haul * offer.grain_carry * province.grain_sent)
				var uses: Dictionary = entry.uses
				var u_cost := MarketMechanic.cost_at(state, province, uses) if not uses.is_empty() else 0.0
				var near_save := NearbyMechanic.saving(state, province, uses) if has_near and not uses.is_empty() else 0.0
				var g_pay: float = maxf(0.0, amt * g_price * offer.grain_kept - u_cost + near_save) * offer_running[job]
				result[job] = g_pay * (1.0 - rent) + offer_home[job]
		elif entry.has("grounds") and not (prov_ground in entry.grounds):
			result[job] = 0.0
		else:
			var uses: Dictionary = entry.uses
			var near_save := NearbyMechanic.saving(state, province, uses) if has_near and not uses.is_empty() else 0.0
			var pay: float = maxf(0.0, offer_pay[job] - haul * offer_bulk[job] + near_save) * offer_running[job]
			if bldg == "shore":
				result[job] = FishingMechanic.shore_pay(state, province) * WaterMechanic.output(state, province, job) + offer_home[job]
			elif bldg == "works":
				if has_orders and MethodMechanic.is_barred(state, province, job):
					result[job] = 0.0
				else:
					var s: String = offer_site[job]
					if not trades.has(s) and first_method.get(s, "") == MethodMechanic.HAND:
						var w_out: float = (mill_mult if entry.makes != "fish" else 1.0) * works_eff * (1.0 + clampf((slots.get(s, 0) - 1) * lvl_gain, 0.0, lvl_most))
						result[job] = pay * w_out * by_hand_keep + offer_home[job]
					else:
						result[job] = MethodMechanic.worker_gets(state, province, job, pay) + offer_home[job]
			else:
				var keep := (1.0 - rent) if bldg == "land" else (MineMechanic.workers_keep(state, province, job) if bldg == "mine" else 1.0)
				var w_out := water_crops if entry.get("field", false) else 1.0
				result[job] = pay * keep * w_out + offer_home[job]
	return result


static func free_here(state: GameState, province: Province, offer: Dictionary) -> Dictionary:
	## Site -> people who can still be hired. Every crop also needs room under FIELDS: ask room_at().
	var free := {FIELDS: LandMechanic.room(state, province)}
	var workers := workers_by_site(state, province)
	var jobs := state.jobs
	var market := state.market_at(province)
	var works_hire: float = state.rules.openings.works_hire
	for job: String in offer.site:
		var entry: Dictionary = jobs[job]
		if entry.has("shares"):
			continue   ## The job it shares with has the places.
		var where: String = offer.site[job]
		var room := INF
		var worked: float = workers.get(where, 0.0)
		if entry.building != "none":
			room = places(state, province, job)
			if not entry.get("field", false) and entry["class"] == "labourers" and OrdersMechanic.busy(market, entry.makes) < works_hire:
				room = minf(room, worked)
		free[where] = room - worked
	for where: String in offer.fields:
		free[FIELDS] -= workers.get(where, 0.0)
	return free


static func fields(state: GameState) -> Dictionary:
	## The crops, which all share the cleared land of a province.
	var result := {}
	for job: String in state.jobs:
		if state.jobs[job].get("field", false):
			result[job] = true
	return result


static func room_at(free: Dictionary, crops: Dictionary, where: String) -> float:
	## free is from free_here.
	return minf(free[where], free[FIELDS]) if crops.has(where) else free[where]


static func _fill(free: Dictionary, crops: Dictionary, where: String, people: float) -> void:
	## Takes up places, or gives them back if people is below 0.
	free[where] -= people
	if crops.has(where):
		free[FIELDS] -= people


static func pay_one(state: GameState, province: Province, offer: Dictionary, job: String, rent: float) -> float:
	## Expected monthly pay for a single job here, using a precomputed offer and rent_share.
	var entry: Dictionary = state.jobs[job]
	var bldg: String = entry.building
	if bldg == "state":
		return StateFarmMechanic.wage(state, province, needs_here(state, province, offer, entry["class"])) if province.slots.has(job) else 0.0
	if entry.makes == "grain":
		if not offer.open_job[job] or (entry.has("grounds") and not (province.ground in entry.grounds)):
			return 0.0
		var country: Country = state.countries[province.owner]
		var amt: float = made_by(country, entry) * province.fertility * WaysMechanic.soil(state, province) * EstateBuildingMechanic.milled(state, province)
		var g_price: float = offer.grain_price * maxf(0.0, 1.0 - province.haul * offer.grain_carry * province.grain_sent)
		var uses: Dictionary = entry.uses
		var u_cost := MarketMechanic.cost_at(state, province, uses) if not uses.is_empty() else 0.0
		var near_save := NearbyMechanic.saving(state, province, uses) if not province.near.is_empty() and province.haul > 0.0 and not uses.is_empty() else 0.0
		var g_pay: float = maxf(0.0, amt * g_price * offer.grain_kept - u_cost + near_save) * offer.running[job]
		return g_pay * (1.0 - rent) + offer.home[job]
	if entry.has("grounds") and not (province.ground in entry.grounds):
		return 0.0
	var uses: Dictionary = entry.uses
	var near_save := NearbyMechanic.saving(state, province, uses) if not province.near.is_empty() and province.haul > 0.0 and not uses.is_empty() else 0.0
	var pay: float = maxf(0.0, offer.pay[job] - province.haul * offer.bulk[job] + near_save) * offer.running[job]
	if bldg == "shore":
		return FishingMechanic.shore_pay(state, province) * WaterMechanic.output(state, province, job) + offer.home[job]
	if bldg == "works":
		if not province.orders.is_empty() and MethodMechanic.is_barred(state, province, job):
			return 0.0
		var s: String = offer.site[job]
		if not province.trades.has(s) and offer.first_method.get(s, "") == MethodMechanic.HAND:
			var lvl: Dictionary = state.method_rules.levels
			var w_out: float = ((1.0 + province.mill_gain) if entry.makes != "fish" else 1.0) * offer.works_output * (1.0 + clampf((province.slots.get(s, 0) - 1) * lvl.gain, 0.0, lvl.most))
			return pay * w_out * (1.0 - state.method_rules.owners.by_hand) + offer.home[job]
		return MethodMechanic.worker_gets(state, province, job, pay) + offer.home[job]
	var keep := (1.0 - rent) if bldg == "land" else (MineMechanic.workers_keep(state, province, job) if bldg == "mine" else 1.0)
	var w_out := WaterMechanic.crops(state, province) if province.watered > 0.0 and entry.get("field", false) else 1.0
	return pay * keep * w_out + offer.home[job]


static func pay_for(state: GameState, province: Province, job: String, price_factor := 1.0) -> float:
	## Expected monthly pay for one worker at today's prices, before tax. price_factor: see before_method.
	var entry: Dictionary = state.jobs[job]
	if entry.building == "state":
		return StateFarmMechanic.wage(state, province, MarketMechanic.needs_at(state, province, entry["class"])) if province.slots.has(job) else 0.0
	var market := state.market_at(province)
	if not is_open(state, state.countries[province.owner], entry) or not suits(entry, province):
		return 0.0
	if entry.building == "shore":
		return FishingMechanic.shore_pay(state, province, price_factor) * WaterMechanic.output(state, province, job) + market.cost_of(state.classes[entry["class"]].get("home_goods", {}))
	var pay: float = before_method(state, province, job, price_factor) * market.input_supply.get(job, 1.0)
	if entry.building == "land":
		pay *= 1.0 - OwnersMechanic.rent_share(state, province)
	elif entry.building == "mine":
		pay *= MineMechanic.workers_keep(state, province, job)
	elif entry.building == "works":
		pay = MethodMechanic.worker_gets(state, province, job, pay)
	return pay + market.cost_of(state.classes[entry["class"]].get("home_goods", {}))


static func kept_by_makers(state: GameState, market: Market, good: String) -> float:
	## Share of the price that reaches whoever makes a good: not all of it sells, and the shops keep a part.
	return minf(1.0, OrdersMechanic.paid(market, good)) * (1.0 - shops_keep(state, good))


static func shops_keep(state: GameState, good: String) -> float:
	## Grain has its own way to market, and fishers of the shore sell at the quay.
	return 0.0 if good == "grain" or good in MintMechanic.METALS else state.rules.merchants.share_of_sales


static func before_method(state: GameState, province: Province, job: String, price_factor := 1.0) -> float:
	## What one worker earns by hand if no material runs short, before rent, running costs and an owner's share.
	## price_factor: what the goods made will fetch, next to today's price.
	var entry: Dictionary = state.jobs[job]
	var amount: float = made_by(state.countries[province.owner], entry) * (province.fertility * WaysMechanic.soil(state, province) * EstateBuildingMechanic.milled(state, province) if entry.makes == "grain" else 1.0)
	return maxf(0.0, amount * MarketMechanic.price_for_makers(state, province, entry.makes) * price_factor * kept_by_makers(state, state.market_at(province), entry.makes) - MarketMechanic.cost_at(state, province, entry.uses) + NearbyMechanic.saving(state, province, entry.uses))


static func places(state: GameState, province: Province, job: String) -> float:
	## People this job has room for. Jobs that need no building have no limit.
	var entry: Dictionary = state.jobs[job]
	var bldg: String = entry.building
	if bldg == "none":
		return INF
	if entry.has("grounds") and not (province.ground in entry.grounds):
		return 0.0
	if bldg == "shore":
		return FishingMechanic.shore_room(state, province)
	var where: String = entry.get("shares", job)
	var slot_count: int = province.slots.get(where, 0)
	var is_field: bool = entry.get("field", false)
	if slot_count <= 0:
		if is_field and province.land.get("planted", {}).get(where, 0.0) >= 1.0:
			return _ground_for(state, province, where, 0.0)
		return 0.0
	var normal: float = float(state.rules.pops.normal_size)
	var built: float = slot_count * normal
	if where == "forest":
		built *= LandMechanic.timber_left(province)
	elif where == "peat_bog":
		built *= HeatingMechanic.bog_left(state, province)
	elif is_field:
		return _ground_for(state, province, where, built)
	elif state.jobs[where].get("harbour", false):
		return minf(built, FishingMechanic.harbour_room(state, province) * normal)
	return minf(built, WaysMechanic.room_for(state, province, job))


static func is_open(state: GameState, country: Country, entry: Dictionary) -> bool:
	## Whether a nation knows the tech, and lives with the institution, that a job needs, and allows it.
	if IntoxicantMechanic.is_shut(state, country, entry):
		return false
	if entry.has("institution") and not country.embraced.has(entry.institution):
		return false
	if entry.has("closed_by") and ResearchMechanic.opened(state, country, entry.closed_by):
		return false
	return not entry.has("opened_by") or ResearchMechanic.opened(state, country, entry.opened_by)


static func suits(entry: Dictionary, province: Province) -> bool:
	## Whether a job can be done on this kind of ground. Horses need open grazing.
	return not entry.has("grounds") or province.ground in entry.grounds


static func _ground_for(state: GameState, province: Province, job: String, usual: float) -> float:
	## How many people a crop could take if nobody grew anything else. Grain grows on any field. The other crops need
	## ground that suits them, which grows with the fields. Farms that somebody paid for come on top, for their crop alone.
	var room := LandMechanic.room(state, province)
	if job == "grain_farm":
		return room
	var planted: Dictionary = province.land.get("planted", {})
	var others := room
	for crop: String in planted:
		others -= planted[crop]
	var all := 0.0
	for other: String in province.slots:
		if state.jobs[other].get("field", false):
			all += province.slots[other]
	var usually := maxf(usual, maxf(0.0, others) * province.slots[job] / all) if usual > 0.0 else 0.0
	return minf(room, usually + planted.get(job, 0.0))


static func site(state: GameState, job: String) -> String:
	## The job whose places this one uses. Wool, linen and cotton are all woven in the cloth works.
	return state.jobs[job].get("shares", job)


static func work_done(state: GameState, province: Province) -> Dictionary:
	## Job -> people at work, counting angry and enslaved people by what they produce next to calm, free workers.
	var work := {}
	for pop in province.pops:
		if pop.job != "":
			work[pop.job] = work.get(pop.job, 0.0) + pop.size * output_share(state, pop)
	return work


static func output_share(state: GameState, pop: Pop) -> float:
	var share := UnrestMechanic.effort(state, pop) * WaysMechanic.farm_work(state, pop)
	if SlaveryMechanic.is_owned(state, pop):
		share *= state.jobs[pop.job].get("gang_work", 0.0) * SlaveryMechanic.law_at(state, pop).get("output", 1.0)
		return share * StateSlaveryMechanic.output(state, pop) if pop.owner == SlaveryMechanic.STATE else share
	return share * HouseholdMechanic.hands(state, pop) * CharterMechanic.output(state, pop) * (1.0 - pop.crew_share)   ## Time spent on public works is lost to the job.


static func workers_by_site(state: GameState, province: Province) -> Dictionary:
	## Site -> people working there, whatever they make.
	var workers := {}
	var jobs := state.jobs
	for pop in province.pops:
		if pop.job != "":
			var where: String = jobs[pop.job].get("shares", pop.job)
			workers[where] = workers.get(where, 0.0) + pop.size
	return workers


static func free_places(state: GameState, province: Province, job: String) -> float:
	## People who can still be hired.
	var workers := workers_by_site(state, province)
	var free: float = places(state, province, job) - workers.get(site(state, job), 0.0)
	if state.jobs[job].get("field", false):
		free = minf(free, LandMechanic.room(state, province) - _in_fields(state, workers))
	return free


static func _in_fields(state: GameState, workers: Dictionary) -> float:
	var people := 0.0
	for where: String in workers:
		if state.jobs[where].get("field", false):
			people += workers[where]
	return people


static func jobless(state: GameState, province: Province, pop_class: String) -> float:
	## People of this class with no job of their own.
	var people := 0.0
	for pop in province.pops:
		if pop.pop_class == pop_class and PopulationMechanic.is_jobless(state, pop):
			people += pop.size
	return people


static func spare_hands(state: GameState, province: Province) -> Dictionary:
	## Free people who could take up new work, by class: {unemployed, odd_jobs, farmers}.
	## odd_jobs have no job but found casual work last month, unemployed found none, and farmers have no field to work.
	var result := {"unemployed": {}, "odd_jobs": {}, "farmers": {}}
	if province.owner == "" or province.pops.is_empty():
		return result
	var pop_total := 0.0
	var farming := 0.0
	var in_fields := 0.0
	var jobs := state.jobs
	var idle_by_class := {}
	for pop in province.pops:
		var ps := pop.size
		pop_total += ps
		if pop.job == "":
			if pop.unit == 0 and state.class_works(pop.pop_class):
				if pop.pop_class == "farmers":
					result.farmers.farmers = result.farmers.get("farmers", 0.0) + ps
				else:
					idle_by_class[pop.pop_class] = idle_by_class.get(pop.pop_class, 0.0) + ps
		else:
			if pop.pop_class == "farmers":
				farming += ps
			var where: String = jobs[pop.job].get("shares", pop.job)
			if jobs[where].get("field", false):
				in_fields += ps
	if not idle_by_class.is_empty():
		var needed := province.odd_jobs_share * pop_total
		var casual_cap: float = pop_total * state.rules.work.odd_jobs_for_share * state.countries[province.owner].effect("odd_jobs")
		var casual := minf(1.0, casual_cap / maxf(needed, 1.0))   ## Share of those who need it that find it.
		for pc: String in idle_by_class:
			var amt: float = idle_by_class[pc]
			result.odd_jobs[pc] = amt * casual
			result.unemployed[pc] = amt * (1.0 - casual)
	var crowded := clampf(in_fields - LandMechanic.room(state, province), 0.0, farming)
	if crowded >= 1.0:
		result.farmers.farmers = result.farmers.get("farmers", 0.0) + crowded
	return result


static func available(state: GameState, province: Province) -> float:
	## Everyone in spare_hands together.
	var people := 0.0
	for by_class: Dictionary in spare_hands(state, province).values():
		for pop_class: String in by_class:
			people += by_class[pop_class]
	return people


static func open_places(state: GameState, province: Province) -> float:
	## People that the works, mines and forests here could still hire. Fields are not counted.
	var open := 0.0
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		if not entry.building in ["none", "shore"] and not entry.get("field", false) and not entry.has("shares"):
			open += maxf(0.0, free_places(state, province, job))
	return open


static func casual_work(state: GameState, province: Province) -> float:
	## People who can live on odd jobs here at full pay.
	return province.population() * state.rules.work.odd_jobs_for_share * state.countries[province.owner].effect("odd_jobs")


static func assign_jobs(state: GameState, first := 0, last := 1 << 30, cache := {}) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	var rules: Dictionary = state.rules.work
	var jobs_of: Dictionary
	if cache.has("jobs_of"):
		jobs_of = cache.jobs_of
	else:
		jobs_of = {}
		for pop_class: String in state.classes:
			jobs_of[pop_class] = state.jobs.keys().filter(func(job: String) -> bool: return state.jobs[job]["class"] == pop_class)
		cache["jobs_of"] = jobs_of
	var offered: Dictionary = cache.get_or_add("offered", {})
	var normal: float = state.rules.pops.normal_size
	var fewest: float = state.rules.pops.fewest_move
	var fewest_new: float = state.rules.pops.fewest_new_work
	var switch_chance: float = rules.monthly_switch_chance
	var switch_better: float = 1.0 + rules.switch_if_pay_better_by
	var jobs_data := state.jobs
	var all_provs := state.province_list()
	for pi in range(first, mini(last, all_provs.size())):
		var province := all_provs[pi]
		if province.owner == "" or province.pops.is_empty():
			continue
		var market := state.market_at(province)
		var offer := offer_at(state, offered, province)
		var site_of: Dictionary = offer.site
		var crops: Dictionary = offer.fields
		var pay := {}   ## Lazily filled via pay_one only for jobs actually considered.
		var rent := -1.0
		var free := free_here(state, province, offer)
		var barred := CharterMechanic.bars(state, province)
		var has_treaty := not province.treaty.is_empty()
		var has_barred := not barred.is_empty()
		var owner_country: Country = state.countries[province.owner]
		var known := {}   ## "culture\tjob" that somebody here already does. Joining them makes no new pop.
		var has_owned := false
		for pop in province.pops:
			known[pop.culture + "\t" + pop.job] = true
			if SlaveryMechanic.is_owned(state, pop):
				has_owned = true
		if has_owned:
			for pop: Pop in province.pops.duplicate():
				if not SlaveryMechanic.is_owned(state, pop):   ## Owners fill their fields first.
					continue
				var left := pop.size if pop.job == "" else Portions.how_many(state, pop, switch_chance, fewest_new)
				if left <= 0.0:
					continue
				var going := {}   ## Job -> how many of the pop start there.
				while left > 0.0:
					var open := TreatyMechanic.open_to_newcomers(state, province, free) if has_treaty else free
					var people := left if left < normal + fewest else normal
					var chosen := SlaveryMechanic.best_job(state, province, pop, people, open)
					if chosen == pop.job:
						break
					if pop.job != "":
						_fill(free, crops, site_of[pop.job], -people)
					_fill(free, crops, site_of[chosen], people)
					going[chosen] = going.get(chosen, 0.0) + people
					left -= people
				_start(state, pop, going)
		for pop: Pop in province.pops.duplicate():
			if SlaveryMechanic.is_owned(state, pop):
				continue
			var class_jobs: Array = jobs_of[pop.pop_class]
			if class_jobs.is_empty() and pop.job == "":
				continue
			var left := pop.size
			if pop.job != "":
				var pop_site: String = site_of[pop.job]
				var too_many := -room_at(free, crops, pop_site)
				if jobs_data[pop.job]["class"] != pop.pop_class:
					_fill(free, crops, pop_site, -pop.size)
					pop.job = ""
				elif IntoxicantMechanic.is_shut(state, owner_country, jobs_data[pop.job]):   ## Sent home at once.
					_fill(free, crops, pop_site, -pop.size)
					pop.job = ""
				elif too_many > minf(0.5 * pop.size, 0.5 * normal):   ## Only those without a place have to go.
					var out := pop.size if pop.size - too_many < fewest else too_many
					_fill(free, crops, pop_site, -out)
					pop = Portions.take(state, pop, out)
					pop.job = ""
					left = pop.size
				else:
					left = Portions.how_many(state, pop, switch_chance, fewest_new)
			if left <= 0.0 or class_jobs.is_empty():
				continue
			if rent < 0.0:
				rent = OwnersMechanic.rent_share(state, province)
			var likes_fishing := FishingMechanic.pull(state, province, pop) if pop.pop_class == "farmers" else 1.0
			var to_beat := 0.0
			if pop.job != "":
				if not pay.has(pop.job):
					pay[pop.job] = pay_one(state, province, offer, pop.job, rent)
				to_beat = pay[pop.job] * (likes_fishing if pop.job == FishingMechanic.SHORE else 1.0) * switch_better
			var going := {}
			var pop_crop := pop.job != "" and crops.has(pop.job)
			var pop_site_now: String = site_of[pop.job] if pop.job != "" else ""
			var culture_prefix := pop.culture + "\t"
			var treat_open_needed := has_treaty and not TreatyMechanic.protects(province, pop)
			while left > 0.0:   ## Each hundred people choose for themselves.
				var open := TreatyMechanic.open_to_newcomers(state, province, free) if treat_open_needed else free
				if has_barred:
					open = CharterMechanic.open_to(state, barred, pop.culture, open)
				var people := left if left < normal + fewest else normal
				var options := {}
				var rooms := {}
				for job: String in class_jobs:
					var j_site: String = site_of[job]
					var room: float = open[j_site]
					if pop_site_now != "" and pop_site_now == j_site:
						room += people   ## It can change what it makes without leaving the building.
					if crops.has(job):   ## Nor does a farmer leave the fields to sow something else.
						room = minf(room, open[FIELDS] + (people if pop_crop else 0.0))
					var least := fewest if known.has(culture_prefix + job) else fewest_new
					if room < minf(least, 0.5 * people):
						continue
					if not pay.has(job):
						pay[job] = pay_one(state, province, offer, job, rent)
					var looks: float = pay[job] * (likes_fishing if job == FishingMechanic.SHORE else 1.0)
					if looks > to_beat and market.has_inputs(jobs_data[job].uses, 0.5 * minf(people, room)):
						options[job] = looks * looks * looks
						rooms[job] = room
				var best := _pick(state, options)
				if best == "":
					break
				if rooms[best] < people - fewest:   ## The rest look elsewhere.
					people = maxf(rooms[best], fewest)
				if pop.job != "":
					_fill(free, crops, pop_site_now, -people)
				_fill(free, crops, site_of[best], people)
				market.claim_inputs(jobs_data[best].uses, people * MethodMechanic.output(state, province, best))
				known[culture_prefix + best] = true
				going[best] = going.get(best, 0.0) + people
				left -= people
			_start(state, pop, going)


static func _start(state: GameState, pop: Pop, going: Dictionary) -> void:
	## Parts of a pop begin new work. going: job -> people.
	for job: String in going:
		if job != pop.job:
			Portions.take(state, pop, going[job]).job = job


static func _pick(state: GameState, options: Dictionary) -> String:
	## Chooses at random, strongly favouring better pay, so that not everyone rushes to one trade.
	if options.is_empty():
		return ""
	var total := 0.0
	for weight: float in options.values():
		total += weight
	var pick := state.rng.randf() * total
	for job: String in options:
		pick -= options[job]
		if pick <= 0.0:
			return job
	return ""


static func _produce(state: GameState, market: Market, shares: Dictionary) -> void:
	var provinces := market.provinces
	MethodMechanic.take_upkeep(state, market)
	var at_work := {}
	var raw_work := {}
	var at_site := {}
	var hands := {}   ## Province -> job -> its pops there.
	var crowded := {}   ## Province -> share of its field workers for whom there is land.
	var jobs_data := state.jobs
	for province in provinces:
		province.rent_due = 0.0
		province.royalty = 0.0
		province.own_fish = 0.0
		var work := {}
		var raw := {}
		var by_site := {}
		var by_job := {}
		for pop in province.pops:
			pop.income = 0.0
			if pop.job != "":
				var s := output_share(state, pop)
				shares[pop] = s
				work[pop.job] = work.get(pop.job, 0.0) + pop.size * s
				raw[pop.job] = raw.get(pop.job, 0.0) + pop.size
				var where := site(state, pop.job)
				by_site[where] = by_site.get(where, 0.0) + pop.size
				by_job.get_or_add(pop.job, []).append(pop)
		at_work[province] = work
		raw_work[province] = raw
		hands[province] = by_job
		at_site[province] = by_site
		crowded[province] = minf(1.0, LandMechanic.room(state, province) / maxf(_in_fields(state, by_site), 1.0))
	var goods_data := state.goods
	var countries := state.countries
	for job: String in jobs_data:
		var entry: Dictionary = jobs_data[job]
		var j_site := site(state, job)
		var is_field: bool = entry.get("field", false)
		var bldg: String = entry.building
		var workers := {}
		var total := 0.0
		var output := 0.0
		var people := 0.0
		for province in provinces:
			var count: float = at_work[province].get(job, 0.0)
			if count > 0.0 and IntoxicantMechanic.is_shut(state, countries[province.owner], entry):
				count = 0.0
			if count > 0.0:
				count *= min(1.0, places(state, province, job) / at_site[province][j_site])
				if is_field:
					count *= crowded[province]
				people += count
				if job != "grain_farm" and bldg != "shore":   ## FishingMechanic counts the water by itself.
					count *= MethodMechanic.output(state, province, job)
				output += count * made_by(countries[province.owner], entry)
			workers[province] = count
			total += count
		if job == "grain_farm":
			for province in provinces:
				province.grain_labour += workers[province]
			continue
		if bldg == "state":   ## Paid by the treasury, and harvested once a year like any other grain.
			for province in provinces:
				province.farm_labour += workers[province]
			continue
		if bldg == "shore":
			for province in provinces:
				if workers[province] > 0.0:
					_share_out(state, province, job, FishingMechanic.bring_in(state, market, province, workers[province]), at_work[province][job], hands[province][job], shares)
			continue
		if total <= 0.0:
			market.input_supply[job] = _running(market, entry, state.rules.pops.normal_size)
			var any_open := false
			for place in provinces:
				if place.slots.get(j_site, 0) > 0 and is_open(state, countries[place.owner], entry):
					any_open = true
					break
			_ask_for_inputs(state, market, entry, any_open)
			continue
		var supplied := _running(market, entry, total)
		var makes: String = entry.makes
		var ordered := OrdersMechanic.busy(market, makes)
		if OrdersMechanic.to_order(state, makes):
			ordered = maxf(ordered, state.rules.orders.least)
			OrdersMechanic.note_cost(state, market, entry, total, people, output)
		var running := minf(supplied, ordered)
		var uses: Dictionary = entry.uses
		for good: String in uses:
			var wanted: float = uses[good] * total
			market.take(good, wanted * running)
			market.demand[good] += wanted * maxf(0.0, ordered - supplied)
		var extras := _take_extras(state, market, entry, job, workers, running)
		running *= extras.output
		market.input_supply[job] = running
		output *= running
		market.made[makes] += output
		market.stock[makes] += output
		var price: float = market.prices[makes]
		var inputs := market.cost_of(uses) if not uses.is_empty() else 0.0
		var inputs_bulk := bulk_of(state, market, uses) if not uses.is_empty() else 0.0
		var m_good: Dictionary = goods_data[makes]
		var made_bulk: float = m_good.bulk * price / m_good.base_price
		var paid_rate := OrdersMechanic.paid(market, makes)
		var shop_keep := shops_keep(state, makes)
		var kept: float = paid_rate * (1.0 - shop_keep)
		var shop_mult: float = price * paid_rate * shop_keep
		var is_wood_fuel := (makes == "timber" or makes == HeatingMechanic.GOOD) and bldg == "land"
		var is_metal := makes in MintMechanic.METALS
		for province in provinces:
			var w: float = workers[province]
			if w <= 0.0:
				continue
			var each := made_by(countries[province.owner], entry)
			var w_run := w * running
			if is_wood_fuel:
				province.cut[makes] = province.cut.get(makes, 0.0) + each * w_run
			if is_metal:
				MintMechanic.dig(state, market, province, job, each * w_run)
			var carried: float = province.haul * (each * made_bulk + inputs_bulk)
			province.carrying += minf(carried, each * price) * w_run
			market.shop_money += each * shop_mult * w_run
			var near_save := NearbyMechanic.saving(state, province, uses) if not uses.is_empty() and not province.near.is_empty() and province.haul > 0.0 else 0.0
			var pay: float = maxf(0.0, each * price * kept - inputs - extras.cost - carried + near_save) * running
			market.note_seller(province.owner, each * price * w_run)
			if inputs > 0.0:
				market.note_buyer(province.owner, inputs * w_run)
			var money: float = pay * w
			if not province.trades.is_empty() and bldg == "works":
				money = MethodMechanic.owners_take(state, province, job, money, raw_work[province].get(job, 0.0) / at_site[province][j_site])
			elif bldg == "mine":
				money = MineMechanic.take_shares(state, province, job, money)
			_share_out(state, province, job, money, at_work[province].get(job, 0.0), hands[province][job], shares)


static func _take_extras(state: GameState, market: Market, entry: Dictionary, job: String, workers: Dictionary, running: float) -> Dictionary:
	## Small amounts of other goods that make the work go better. Returns {output: share still made if they run short, cost: coins for each worker}.
	## Silver near the surface is smelted without quicksilver.
	var result := {"output": 1.0, "cost": 0.0}
	if not entry.has("extras"):
		return result
	var people := 0.0
	var total := 0.0
	for province: Province in workers:
		total += workers[province]
		if entry.building != "mine" or province.slots.get(job, 0) > MineMechanic.deposit(state, province, job).get("surface", 0):
			people += workers[province]
	if people <= 0.0:
		return result
	var had := 1.0
	for good: String in entry.extras:
		var wanted: float = entry.extras[good] * people * running
		var got := market.take(good, wanted)
		had = minf(had, got / maxf(wanted, 0.0001))
		result.cost += got * market.prices[good] / maxf(total * running, 0.001)
	result.output = 1.0 - entry.without * (1.0 - had) * people / total
	return result


static func _ask_for_inputs(state: GameState, market: Market, entry: Dictionary, has_works: bool) -> void:
	## An idle trade that would pay well still wants its inputs, so that someone starts to supply them.
	if (entry.building == "works" or entry.has("opened_by")) and not has_works:
		return
	if entry.amount * market.prices[entry.makes] - market.cost_of(entry.uses) < state.rules.work.odd_jobs_pay * 1.5:
		return
	for good: String in entry.uses:
		market.demand[good] += entry.uses[good] * state.rules.pops.normal_size


static func _running(market: Market, entry: Dictionary, workers: float) -> float:
	## Share of these workers the market has inputs for.
	var share := 1.0
	for good: String in entry.uses:
		share = min(share, market.stock[good] / (entry.uses[good] * workers))
	return share


static func _pay_grain_farmers(state: GameState, market: Market, shares: Dictionary) -> void:
	## Grain is grown all year, harvested once and sold month by month.
	for province in market.provinces:
		var farmers := province.pops.filter(func(pop: Pop) -> bool: return pop.job == "grain_farm")
		var work := 0.0
		for pop: Pop in farmers:
			work += pop.size * shares[pop]
		var sales := market.last_grain_revenue * province.harvest_share
		var carried: float = province.haul * state.goods.grain.bulk / state.goods.grain.base_price
		province.last_bread_sales = province.bread_sales
		province.bread_sales = 0.0
		market.note_seller(province.owner, sales + province.last_bread_sales)
		province.carrying += sales * minf(1.0, carried)
		var earned := StateFarmMechanic.take_sales(state, province, sales * maxf(0.0, 1.0 - carried) + province.last_bread_sales)
		_share_out(state, province, "grain_farm", earned, work, farmers, shares)


static func _share_out(state: GameState, province: Province, job: String, money: float, workers: float, hands: Array, shares: Dictionary) -> void:
	if money <= 0.0 or workers <= 0.0:
		return
	## Free workers pay rent to whoever owns the land. What enslaved people earn goes whole to their owner later.
	var rent_share := 0.0
	if state.jobs[job].building == "land":
		rent_share = OwnersMechanic.rent_share(state, province)
		province.land.earned += money
	for pop: Pop in hands:
		var earned: float = money / workers * shares[pop]
		if not SlaveryMechanic.is_owned(state, pop):
			province.rent_due += earned * rent_share * pop.size
			earned *= 1.0 - rent_share
		pop.income += earned


static func _make_home_goods(state: GameState, market: Market) -> void:
	## Free farmers also spin, brew and mend at home, and sell or use what they make.
	## The cheaper such goods are in the shops, the less they bother.
	market.made_at_home = {}
	var bother := {}
	for good: String in market.prices:
		bother[good] = clampf(market.prices[good] / state.goods[good].base_price, state.rules.work.home_goods_least, 1.0)
	for province in market.provinces:
		for pop in province.pops:
			var usual: Dictionary = state.classes[pop.pop_class].get("home_goods", {})
			var goods := {}
			for good: String in usual:
				goods[good] = usual[good] * bother[good] * (IntoxicantMechanic.home_beer(state, pop) if good == "beer" else 1.0)
			if pop.job == "" or goods.is_empty():
				continue
			var share := (1.0 - pop.crew_share) * HouseholdMechanic.change(state, pop, "home_goods")
			for good: String in goods:
				market.made[good] += goods[good] * pop.size * share
				market.stock[good] += goods[good] * pop.size * share
				market.made_at_home[good] = market.made_at_home.get(good, 0.0) + goods[good] * pop.size * share
				pop.income += goods[good] * market.prices[good] * OrdersMechanic.paid(market, good) * share
			market.note_seller(province.owner, market.cost_of(goods) * pop.size * share)


static func shops_pay(state: GameState, market: Market) -> float:
	## What each merchant earns in a month from goods made and sold in the market itself.
	var merchants := 0.0
	for province in market.provinces:
		merchants += province.people_in("merchants")
	return market.shop_money / maxf(merchants, 0.5 * state.rules.pops.normal_size)


static func _pay_merchants(state: GameState, country: Country) -> void:
	var each := {}   ## Market center -> coins for one merchant.
	for province in country.provinces:
		if not each.has(province.market):
			each[province.market] = TradeMechanic.each_earns(state.market_at(province), country.id) * country.trade.get("kept", 1.0) + shops_pay(state, state.market_at(province))
		var merchants := province.people_in("merchants") if province.post_income > 0.0 else 0.0
		if province.post_income > 0.0 and merchants <= 0.0:   ## An agent of the state runs the post until merchants come.
			country.note_money("Trading posts", province.post_income)
		for pop in province.pops:
			if pop.pop_class == "merchants":
				pop.income += each[province.market] * HouseholdMechanic.hands(state, pop) + province.post_income / maxf(merchants, 1.0)


static func _add_odd_jobs(state: GameState, country: Country) -> void:
	## Each province has only so much casual work. Once more people need it than that, everyone gets less.
	var best: float = state.rules.work.odd_jobs_pay
	for province in state.provinces_of(country.id):
		var needed := 0.0   ## People who live on odd jobs, counting those who only top up their pay in part.
		for pop in province.pops:
			if pop.income < best and not SlaveryMechanic.is_owned(state, pop):
				needed += pop.size * (1.0 - pop.income / best)
		var room := casual_work(state, province)
		province.odd_jobs_share = needed / maxf(province.population(), 1.0)
		province.odd_jobs_pay = best * pow(minf(1.0, room / maxf(needed, 1.0)), state.rules.work.odd_jobs_crowding)
		for pop in province.pops:
			if pop.income < best and not SlaveryMechanic.is_owned(state, pop):
				pop.income += (1.0 - pop.income / best) * province.odd_jobs_pay
