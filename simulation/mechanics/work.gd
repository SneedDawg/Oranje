class_name WorkMechanic
extends RefCounted
## Step 1: pops take jobs, make goods and earn an income.
## Pops who earn too little scrape by on odd jobs.

const FIELDS := "fields"   ## Stands beside the sites in free_here: room in the fields for any crop.
const RENT := "rent"       ## Stands beside the jobs in what pay_here knows: the share of the owners of the land.
enum {NO_ROOF, GROUND, A_ROOF}   ## What a job needs for its places: nothing, open ground, or something built or dug.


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
	WardshipMechanic.settle(state, country)
	_pay_merchants(state, country)
	EstateBuildingMechanic.collect_tolls(state, country)
	ClergyMechanic.pay(state, country)
	PaidWorkMechanic.pay(state, country)
	TribeMechanic.sell(state, country)
	_add_odd_jobs(state, country)


static func offer_at(state: GameState, known: Dictionary, province: Province) -> Dictionary:
	## What offers() says for the owner and the market of a province. known keeps the answers while prices stand still.
	var key := province.owner + "+" + province.market
	if not known.has(key):
		var market := state.market_at(province)
		if not known.has(province.market):
			known[province.market] = _offers_to_all(state, market)
		known[key] = _offers_to(state, state.countries[province.owner], market, known[province.market])
	return known[key]


static func offers(state: GameState, country: Country, market: Market) -> Dictionary:
	## What is the same for all provinces of a country in one market while prices stand still, worked out once for many
	## of them. At the center: job -> pay before rent, job -> worth of its home goods, job -> site, class -> cost of its needs.
	## Then the bulk that has to be carried: by job, and by class without its grain.
	## Also the jobs a whole new pop could find inputs for.
	return _offers_to(state, country, market, _offers_to_all(state, market))


static func _offers_to(state: GameState, country: Country, market: Market, common: Dictionary) -> Dictionary:
	## Adds what depends on the techs and laws of a country.
	var result := common.duplicate()
	result.pay = {}
	result.bulk = {}
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		var made := made_by(country, entry)
		result.pay[job] = made * market.prices[entry.makes] * common.kept[job] - common.input_cost[job] if is_open(state, country, entry) else 0.0
		result.bulk[job] = made * state.goods[entry.makes].bulk * market.prices[entry.makes] / state.goods[entry.makes].base_price + common.input_bulk[job]
	return result


static func _offers_to_all(state: GameState, market: Market) -> Dictionary:
	var result := {"kept": {}, "input_cost": {}, "input_bulk": {}, "running": {}, "home": {}, "site": {}, "needs": {}, "needs_bulk": {}, "bread_bulk": {}, "supplied": {}, "fields": fields(state), "hirers": _hirers(state)}
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		result.kept[job] = kept_by_makers(state, market, entry.makes)
		result.input_cost[job] = market.cost_of(entry.uses)
		result.input_bulk[job] = bulk_of(state, market, entry.uses)
		result.running[job] = market.input_supply.get(job, 1.0)
		result.home[job] = market.cost_of(state.classes[entry["class"]].get("home_goods", {}))
		result.site[job] = site(state, job)
		if market.has_inputs(entry.uses, state.rules.pops.normal_size):
			result.supplied[job] = entry["class"]
	for pop_class: String in state.classes:
		result.needs[pop_class] = MarketMechanic.needs_cost(state, market, pop_class)
		result.needs_bulk[pop_class] = 0.0
		result.bread_bulk[pop_class] = 0.0
		for tier: String in MarketMechanic.TIERS:
			var basket: Dictionary = MarketMechanic.basket_of(state, market, pop_class, tier)
			var bread: float = bulk_of(state, market, {"grain": basket.get("grain", 0.0)})
			result.bread_bulk[pop_class] += bread
			result.needs_bulk[pop_class] += bulk_of(state, market, basket) - bread
	return result


static func needs_here(state: GameState, province: Province, offer: Dictionary, pop_class: String) -> float:
	## The same as MarketMechanic.needs_at, but quick.
	return offer.needs[pop_class] + province.haul * (offer.needs_bulk[pop_class] + offer.bread_bulk[pop_class] * (1.0 - province.bread_grown)) \
		+ HeatingMechanic.usual_cost(state, province, pop_class)


static func bulk_of(state: GameState, market: Market, basket: Dictionary) -> float:
	## What there is to carry, counting each good for more or less as its price stands above or below normal.
	var total := 0.0
	for good: String in basket:
		total += basket[good] * state.goods[good].bulk * market.prices[good] / state.goods[good].base_price
	return total


static func made_by(country: Country, entry: Dictionary) -> float:
	## What one worker makes in a month, before soil and before what MethodMechanic.output adds.
	## Effects named make_ and the good, such as make_timber, come from techs.
	return entry.amount * (country.effect(entry.makes) if entry.makes in ["grain", "bar_iron"] else country.effect("make_" + entry.makes))


static func pay_here(state: GameState, province: Province, offer: Dictionary, known: Dictionary, job: String) -> float:
	## The same as pay_for, but quick. known keeps the answers for one province: begin with {}.
	if not known.has(job):
		known[job] = _work_out_pay(state, province, offer, known, job)
	return known[job]


static func _work_out_pay(state: GameState, province: Province, offer: Dictionary, known: Dictionary, job: String) -> float:
	var entry: Dictionary = state.jobs[job]
	if entry.building == "state":
		return StateFarmMechanic.wage(state, province, needs_here(state, province, offer, entry["class"])) if province.slots.has(job) else 0.0
	if entry.makes == "grain":
		return pay_for(state, province, job)
	if not suits(entry, province):
		return 0.0
	if entry.building == "shore":
		return FishingMechanic.shore_pay(state, province) * WaterMechanic.output(state, province, job) + offer.home[job]
	var pay: float = maxf(0.0, offer.pay[job] - province.haul * offer.bulk[job] + NearbyMechanic.saving(state, province, entry.uses)) * offer.running[job]
	if entry.building == "works":
		return 0.0 if MethodMechanic.is_barred(state, province, job) else MethodMechanic.worker_gets(state, province, job, pay) + offer.home[job]
	if entry.building == "land":
		if not known.has(RENT):
			known[RENT] = OwnersMechanic.rent_share(state, province)
		pay *= 1.0 - known[RENT]
	elif entry.building == "mine":
		pay *= MineMechanic.workers_keep(state, province, job)
	return pay * WaterMechanic.output(state, province, job) + offer.home[job]


static func free_here(state: GameState, province: Province, offer: Dictionary) -> Dictionary:
	## Site -> people who can still be hired. Every crop also needs room under FIELDS: ask room_at().
	var free := {FIELDS: LandMechanic.room(state, province)}
	var workers := workers_by_site(state, province)
	for job: String in offer.hirers:   ## A job that shares the places of another is not among them.
		var working: float = workers.get(job, 0.0)
		var needs: int = offer.hirers[job]
		if needs == NO_ROOF:
			free[job] = INF
		elif needs == A_ROOF and not province.slots.has(job):
			free[job] = -working   ## Nothing of the kind stands here.
		else:
			var entry: Dictionary = state.jobs[job]
			var room := places(state, province, job)
			if not entry.get("field", false) and not OpeningsMechanic.hires(state, province, entry):
				room = minf(room, working)
			free[job] = room - working
	for where: String in offer.fields:
		free[FIELDS] -= workers.get(where, 0.0)
	return free


static func _hirers(state: GameState) -> Dictionary:
	## Every job with places of its own -> what it needs for them.
	var result := {}
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		if not entry.has("shares"):
			result[job] = NO_ROOF if entry.building == "none" else GROUND if entry.building == "shore" or entry.get("field", false) else A_ROOF
	return result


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
	if state.jobs[job].building == "none":
		return INF
	if not suits(state.jobs[job], province):
		return 0.0
	if state.jobs[job].building == "shore":
		return FishingMechanic.shore_room(state, province)
	var where := site(state, job)
	var built: float = province.slots.get(where, 0) * float(state.rules.pops.normal_size)
	if where == "forest":
		built *= LandMechanic.timber_left(province)
	elif where == "peat_bog":
		built *= HeatingMechanic.bog_left(state, province)
	elif state.jobs[job].get("field", false) and FarmMechanic.grows(province, where):
		return _ground_for(state, province, where, built)
	elif state.jobs[where].get("harbour", false):
		return minf(built, FishingMechanic.harbour_room(state, province) * float(state.rules.pops.normal_size))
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
	var share := UnrestMechanic.effort(state, pop) * WaysMechanic.work(state, pop)
	if SlaveryMechanic.is_owned(state, pop):
		share *= state.jobs[pop.job].get("gang_work", 0.0) * SlaveryMechanic.law_at(state, pop).get("output", 1.0)
		return share * StateSlaveryMechanic.output(state, pop) if pop.owner == SlaveryMechanic.STATE else share
	return share * HouseholdMechanic.hands(state, pop) * CharterMechanic.output(state, pop) * (1.0 - pop.crew_share)   ## Time spent on public works is lost to the job.


static func workers_by_site(state: GameState, province: Province) -> Dictionary:
	## Site -> people working there, whatever they make.
	var workers := {}
	for pop in province.pops:
		if pop.job != "":
			var where := site(state, pop.job)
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
	if province.owner == "":
		return result
	var needed := province.odd_jobs_share * province.population()
	var casual := minf(1.0, casual_work(state, province) / maxf(needed, 1.0))   ## Share of those who need it that find it.
	var farming := 0.0
	for pop in province.pops:
		if PopulationMechanic.is_jobless(state, pop):
			if pop.pop_class == "farmers":
				result.farmers.farmers = result.farmers.get("farmers", 0.0) + pop.size
			else:
				result.odd_jobs[pop.pop_class] = result.odd_jobs.get(pop.pop_class, 0.0) + pop.size * casual
				result.unemployed[pop.pop_class] = result.unemployed.get(pop.pop_class, 0.0) + pop.size * (1.0 - casual)
		elif pop.pop_class == "farmers":
			farming += pop.size
	var crowded := clampf(_in_fields(state, workers_by_site(state, province)) - LandMechanic.room(state, province), 0.0, farming)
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


static func assign_jobs(state: GameState, first := 0, last := 1 << 30, offered := {}) -> void:
	## first and last pick a run of provinces, so that the work can be spread out. offered: see offer_at, shared by all runs.
	var rules: Dictionary = state.rules.work
	var jobs_of := {}
	for pop_class: String in state.classes:
		jobs_of[pop_class] = state.jobs.keys().filter(func(job: String) -> bool: return state.jobs[job]["class"] == pop_class)
	for province: Province in state.provinces.values().slice(first, last):
		if province.owner == "":
			continue
		var market := state.market_at(province)
		var offer := offer_at(state, offered, province)
		var site_of: Dictionary = offer.site
		var crops: Dictionary = offer.fields
		var pay := {}   ## See pay_here.
		var free := free_here(state, province, offer)
		var barred := CharterMechanic.bars(state, province)
		var normal: float = state.rules.pops.normal_size
		var fewest: float = state.rules.pops.fewest_move
		var fewest_new: float = state.rules.pops.fewest_new_work
		var known := {}   ## [people, job] that somebody here already does. Joining them makes no new pop.
		for pop in province.pops:
			known[[pop.culture, pop.job]] = true
		for pop: Pop in province.pops.duplicate():
			if not SlaveryMechanic.is_owned(state, pop):   ## Owners fill their fields first.
				continue
			var left := pop.size if pop.job == "" else Portions.how_many(state, pop, rules.monthly_switch_chance, fewest_new)
			var going := {}   ## Job -> how many of the pop start there.
			while left > 0.0:
				var open := TreatyMechanic.open_to_newcomers(state, province, free)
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
			var left := pop.size
			if pop.job != "":
				var too_many := -room_at(free, crops, site_of[pop.job])
				if state.jobs[pop.job]["class"] != pop.pop_class:
					_fill(free, crops, site_of[pop.job], -pop.size)
					pop.job = ""
				elif IntoxicantMechanic.is_shut(state, state.countries[province.owner], state.jobs[pop.job]):   ## Sent home at once.
					_fill(free, crops, site_of[pop.job], -pop.size)
					pop.job = ""
				elif too_many > minf(0.5 * pop.size, 0.5 * normal):   ## Only those without a place have to go.
					var out := pop.size if pop.size - too_many < fewest else too_many
					_fill(free, crops, site_of[pop.job], -out)
					pop = Portions.take(state, pop, out)
					pop.job = ""
					left = pop.size
				else:
					left = Portions.how_many(state, pop, rules.monthly_switch_chance, fewest_new)
			var likes_fishing := FishingMechanic.pull(state, province, pop) if pop.pop_class == "farmers" else 1.0
			var to_beat: float = pay_here(state, province, offer, pay, pop.job) * (likes_fishing if pop.job == FishingMechanic.SHORE else 1.0) * (1.0 + rules.switch_if_pay_better_by) if pop.job != "" else 0.0
			var going := {}
			while left > 0.0:   ## Each hundred people choose for themselves.
				var open := free if province.treaty.is_empty() or TreatyMechanic.protects(province, pop) else TreatyMechanic.open_to_newcomers(state, province, free)
				if not barred.is_empty():
					open = CharterMechanic.open_to(state, barred, pop.culture, open)
				var people := left if left < normal + fewest else normal
				var options := {}
				var rooms := {}
				for job: String in jobs_of[pop.pop_class]:
					var room: float = open[site_of[job]]
					if pop.job != "" and site_of[pop.job] == site_of[job]:
						room += people   ## It can change what it makes without leaving the building.
					if crops.has(job):   ## Nor does a farmer leave the fields to sow something else.
						room = minf(room, open[FIELDS] + (people if crops.has(pop.job) else 0.0))
					var least := fewest if known.has([pop.culture, job]) else fewest_new
					if room < minf(least, 0.5 * people):
						continue
					var looks: float = pay_here(state, province, offer, pay, job) * (likes_fishing if job == FishingMechanic.SHORE else 1.0)
					if looks > to_beat and market.has_inputs(state.jobs[job].uses, 0.5 * minf(people, room)):
						options[job] = pow(looks, 3.0)
						rooms[job] = room
				var best := _pick(state, options)
				if best == "":
					break
				if rooms[best] < people - fewest:   ## The rest look elsewhere.
					people = maxf(rooms[best], fewest)
				if pop.job != "":
					_fill(free, crops, site_of[pop.job], -people)
				_fill(free, crops, site_of[best], people)
				market.claim_inputs(state.jobs[best].uses, people * MethodMechanic.output(state, province, best))
				known[[pop.culture, best]] = true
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
	var at_site := {}
	var hands := {}   ## Province -> job -> its pops there.
	var crowded := {}   ## Province -> share of its field workers for whom there is land.
	for province in provinces:
		province.rent_due = 0.0
		province.royalty = 0.0
		province.own_fish = 0.0
		var work := {}
		var by_job := {}
		for pop in province.pops:
			if pop.job != "":
				shares[pop] = output_share(state, pop)
				work[pop.job] = work.get(pop.job, 0.0) + pop.size * shares[pop]
				by_job.get_or_add(pop.job, []).append(pop)
		at_work[province] = work
		hands[province] = by_job
		at_site[province] = workers_by_site(state, province)
		crowded[province] = minf(1.0, LandMechanic.room(state, province) / maxf(_in_fields(state, at_site[province]), 1.0))
		for pop in province.pops:
			pop.income = 0.0
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		var workers := {}
		var total := 0.0
		var output := 0.0
		var people := 0.0
		for province in provinces:
			var count: float = at_work[province].get(job, 0.0)
			if count > 0.0 and IntoxicantMechanic.is_shut(state, state.countries[province.owner], entry):
				count = 0.0
			if count > 0.0:
				count *= min(1.0, places(state, province, job) / at_site[province][site(state, job)])
				if entry.get("field", false):
					count *= crowded[province]
				people += count
				if job != "grain_farm" and entry.building != "shore":   ## FishingMechanic counts the water by itself.
					count *= MethodMechanic.output(state, province, job)
				output += count * made_by(state.countries[province.owner], entry)
			workers[province] = count
			total += count
		if job == "grain_farm":
			for province in provinces:
				province.grain_labour += workers[province]
			continue
		if entry.building == "state":   ## Paid by the treasury, and harvested once a year like any other grain.
			for province in provinces:
				province.farm_labour += workers[province]
			continue
		if entry.building == "shore":
			for province in provinces:
				if workers[province] > 0.0:
					_share_out(state, province, job, FishingMechanic.bring_in(state, market, province, workers[province]), at_work[province][job], hands[province][job], shares)
			continue
		if total <= 0.0:
			market.input_supply[job] = _running(market, entry, state.rules.pops.normal_size)
			_ask_for_inputs(state, market, entry, provinces.any(func(place: Province) -> bool: return place.slots.get(site(state, job), 0) > 0 and is_open(state, state.countries[place.owner], entry)))
			continue
		var supplied := _running(market, entry, total)
		var ordered := OrdersMechanic.busy(market, entry.makes)
		if OrdersMechanic.to_order(state, entry.makes):
			ordered = maxf(ordered, state.rules.orders.least)
			OrdersMechanic.note_cost(state, market, entry, total, people, output)
		var running := minf(supplied, ordered)
		for good: String in entry.uses:
			var wanted: float = entry.uses[good] * total
			market.take(good, wanted * running)
			market.demand[good] += wanted * maxf(0.0, ordered - supplied)
		var extras := _take_extras(state, market, entry, job, workers, running)
		running *= extras.output
		market.input_supply[job] = running
		output *= running
		market.made[entry.makes] += output
		market.stock[entry.makes] += output
		var price: float = market.prices[entry.makes]
		var inputs := market.cost_of(entry.uses)
		var inputs_bulk := bulk_of(state, market, entry.uses)
		var made_bulk := bulk_of(state, market, {entry.makes: 1.0})
		for province in provinces:
			if workers[province] > 0.0:
				var each := made_by(state.countries[province.owner], entry)
				if entry.makes in ["timber", HeatingMechanic.GOOD] and entry.building == "land":
					province.cut[entry.makes] = province.cut.get(entry.makes, 0.0) + each * workers[province] * running
				if entry.makes in MintMechanic.METALS:
					MintMechanic.dig(state, market, province, job, each * workers[province] * running)
				var kept: float = OrdersMechanic.paid(market, entry.makes) * (1.0 - shops_keep(state, entry.makes))
				var carried: float = province.haul * (each * made_bulk + inputs_bulk)
				province.carrying += minf(carried, each * price) * running * workers[province]
				market.shop_money += each * price * OrdersMechanic.paid(market, entry.makes) * shops_keep(state, entry.makes) * workers[province] * running
				var pay: float = maxf(0.0, each * price * kept - inputs - extras.cost - carried + NearbyMechanic.saving(state, province, entry.uses)) * running
				market.note_seller(province.owner, each * price * workers[province] * running)
				if inputs > 0.0:
					market.note_buyer(province.owner, inputs * workers[province] * running)
				var money: float = pay * workers[province]
				if not province.trades.is_empty() and entry.building == "works":
					money = MethodMechanic.owners_take(state, province, job, money, province.workers_in(job) / at_site[province][site(state, job)])
				elif entry.building == "mine":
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
			if pop.income < best and pop.pop_class != TribeMechanic.CLASS and not SlaveryMechanic.is_owned(state, pop):
				needed += pop.size * (1.0 - pop.income / best)
		var room := casual_work(state, province)
		province.odd_jobs_share = needed / maxf(province.population(), 1.0)
		province.odd_jobs_pay = best * pow(minf(1.0, room / maxf(needed, 1.0)), state.rules.work.odd_jobs_crowding)
		for pop in province.pops:
			if pop.income < best and pop.pop_class != TribeMechanic.CLASS and not SlaveryMechanic.is_owned(state, pop):
				pop.income += (1.0 - pop.income / best) * province.odd_jobs_pay
