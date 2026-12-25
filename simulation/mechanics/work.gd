class_name WorkMechanic
extends RefCounted
## Step 1: pops take jobs, make goods and earn an income.
## Pops who earn too little scrape by on odd jobs.

const FIELDS := "fields"   ## Stands beside the sites in free_here: room in the fields for any crop.


static func run(state: GameState) -> void:
	assign_jobs(state)
	for country: String in state.countries:
		pay_country(state, country)


static func pay_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	var shares := {}   ## Pop -> its output_share this month.
	_produce(state, country, shares)
	_make_home_goods(state, country)
	_pay_grain_farmers(state, country, shares)
	SlaveryMechanic.settle_estates(state, country)
	_pay_merchants(state, country)
	ClerisyMechanic.pay(state, country)
	_add_odd_jobs(state, country)


static func offers(state: GameState, country: Country) -> Dictionary:
	## What is the same everywhere in a country while prices stand still, worked out once for many provinces:
	## job -> pay before rent, job -> worth of its home goods, job -> site, and class -> cost of its needs.
	var market := country.market
	## Also the jobs a whole new pop could find inputs for.
	var result := {"pay": {}, "home": {}, "site": {}, "needs": {}, "supplied": {}, "fields": fields(state)}
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		var pay: float = made_by(country, entry) * market.prices[entry.makes] - market.cost_of(entry.uses)
		result.pay[job] = max(0.0, pay) * market.input_supply.get(job, 1.0)
		result.home[job] = market.cost_of(state.classes[entry["class"]].get("home_goods", {}))
		result.site[job] = site(state, job)
		if market.has_inputs(entry.uses, state.rules.pops.normal_size):
			result.supplied[job] = entry["class"]
	for pop_class: String in state.classes:
		result.needs[pop_class] = MarketMechanic.needs_cost(state, market, pop_class)
	return result


static func made_by(country: Country, entry: Dictionary) -> float:
	## What one worker makes in a month, before soil.
	return entry.amount * (country.effect("works_output") if entry.building == "works" else 1.0)


static func pay_here(state: GameState, province: Province, offer: Dictionary) -> Dictionary:
	## Job -> the same as pay_for, for every job at once.
	var result := {}
	var kept := 1.0 - OwnersMechanic.rent_share(state, province)
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		if entry.makes == "grain":
			result[job] = pay_for(state, province, job)
		else:
			result[job] = (offer.pay[job] * kept if entry.building == "land" else offer.pay[job]) + offer.home[job]
	return result


static func free_here(state: GameState, province: Province, offer: Dictionary) -> Dictionary:
	## Site -> people who can still be hired. Every crop also needs room under FIELDS: ask room_at().
	var free := {FIELDS: LandMechanic.room(state, province)}
	var workers := workers_by_site(state, province)
	for job: String in offer.site:
		var where: String = offer.site[job]
		var room := INF
		var entry: Dictionary = state.jobs[job]
		if entry.building != "none":
			room = places(state, province, job)
		free[where] = room - workers.get(where, 0.0)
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


static func pay_for(state: GameState, province: Province, job: String) -> float:
	## Expected monthly pay for one worker at today's prices, before tax.
	var entry: Dictionary = state.jobs[job]
	var market := state.market_at(province)
	var amount: float = made_by(state.countries[province.owner], entry) * (province.fertility * WaysMechanic.soil(state, province) if entry.makes == "grain" else 1.0)
	var pay: float = amount * market.prices[entry.makes] - market.cost_of(entry.uses)
	pay = max(0.0, pay) * market.input_supply.get(job, 1.0)
	if entry.building == "land":
		pay *= 1.0 - OwnersMechanic.rent_share(state, province)
	return pay + market.cost_of(state.classes[entry["class"]].get("home_goods", {}))


static func places(state: GameState, province: Province, job: String) -> float:
	## People this job has room for. Jobs that need no building have no limit.
	if state.jobs[job].building == "none":
		return INF
	var where := site(state, job)
	var built: float = province.slots.get(where, 0) * float(state.rules.pops.normal_size)
	if where == "forest":
		built *= LandMechanic.timber_left(province)
	elif state.jobs[job].get("field", false) and built > 0.0:
		return _ground_for(state, province, job, built)
	return minf(built, WaysMechanic.room_for(state, province, job))


static func _ground_for(state: GameState, province: Province, job: String, usual: float) -> float:
	## How many people a crop could take if nobody grew anything else. Grain grows on any field. The other crops need
	## ground that suits them, which grows with the fields.
	var room := LandMechanic.room(state, province)
	if job == "grain_farm":
		return room
	var all := 0.0
	for other: String in province.slots:
		if state.jobs[other].get("field", false):
			all += province.slots[other]
	return minf(room, maxf(usual, room * province.slots[job] / all))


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
		return share
	return share * CharterMechanic.output(state, pop) * (1.0 - pop.crew_share)   ## Time spent on public works is lost to the job.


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


static func open_places(state: GameState, province: Province) -> float:
	## People that the works, mines and forests here could still hire. Fields are not counted.
	var open := 0.0
	for job: String in state.jobs:
		var entry: Dictionary = state.jobs[job]
		if entry.building != "none" and not entry.get("field", false) and not entry.has("shares"):
			open += maxf(0.0, free_places(state, province, job))
	return open


static func casual_work(state: GameState, province: Province) -> float:
	## People who can live on odd jobs here at full pay.
	return province.population() * state.rules.work.odd_jobs_for_share * state.countries[province.owner].effect("odd_jobs")


static func assign_jobs(state: GameState, first := 0, last := 1 << 30) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	var rules: Dictionary = state.rules.work
	var jobs_of := {}
	for pop_class: String in state.classes:
		jobs_of[pop_class] = state.jobs.keys().filter(func(job: String) -> bool: return state.jobs[job]["class"] == pop_class)
	var offered := {}
	for province: Province in state.provinces.values().slice(first, last):
		if province.owner == "":
			continue
		var market := state.market_at(province)
		if not offered.has(province.owner):
			offered[province.owner] = offers(state, state.countries[province.owner])
		var site_of: Dictionary = offered[province.owner].site
		var crops: Dictionary = offered[province.owner].fields
		var pay := pay_here(state, province, offered[province.owner])
		var free := free_here(state, province, offered[province.owner])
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
				elif too_many > minf(0.5 * pop.size, 0.5 * normal):   ## Only those without a place have to go.
					var out := pop.size if pop.size - too_many < fewest else too_many
					_fill(free, crops, site_of[pop.job], -out)
					pop = Portions.take(state, pop, out)
					pop.job = ""
					left = pop.size
				else:
					left = Portions.how_many(state, pop, rules.monthly_switch_chance, fewest_new)
			var to_beat: float = pay[pop.job] * (1.0 + rules.switch_if_pay_better_by) if pop.job != "" else 0.0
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
					if room >= minf(least, 0.5 * people) and pay[job] > to_beat \
							and market.has_inputs(state.jobs[job].uses, 0.5 * minf(people, room)):
						options[job] = pow(pay[job], 3.0)
						rooms[job] = room
				var best := _pick(state, options)
				if best == "":
					break
				if rooms[best] < people - fewest:   ## The rest look elsewhere.
					people = maxf(rooms[best], fewest)
				if pop.job != "":
					_fill(free, crops, site_of[pop.job], -people)
				_fill(free, crops, site_of[best], people)
				market.claim_inputs(state.jobs[best].uses, people)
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


static func _produce(state: GameState, country: Country, shares: Dictionary) -> void:
	var market := country.market
	var provinces := state.provinces_of(country.id)
	var land_rent := {}
	var at_work := {}
	var at_site := {}
	var hands := {}   ## Province -> job -> its pops there.
	var crowded := {}   ## Province -> share of its field workers for whom there is land.
	for province in provinces:
		land_rent[province] = 0.0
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
		for province in provinces:
			var count: float = at_work[province].get(job, 0.0)
			if count > 0.0:
				count *= min(1.0, places(state, province, job) / at_site[province][site(state, job)])
				if entry.get("field", false):
					count *= crowded[province]
			workers[province] = count
			total += count
		if job == "grain_farm":
			for province in provinces:
				province.grain_labour += workers[province]
			continue
		if total <= 0.0:
			market.input_supply[job] = _running(market, entry, state.rules.pops.normal_size)
			_ask_for_inputs(state, market, entry, provinces.any(func(place: Province) -> bool: return place.slots.get(site(state, job), 0) > 0))
			continue
		var running := _running(market, entry, total)
		for good: String in entry.uses:
			var wanted: float = entry.uses[good] * total
			market.take(good, wanted * running)
			market.demand[good] += wanted * (1.0 - running)
		market.input_supply[job] = running
		var each := made_by(country, entry)
		var output: float = each * total * running
		market.made[entry.makes] += output
		market.stock[entry.makes] += output
		var pay: float = max(0.0, each * market.prices[entry.makes] - market.cost_of(entry.uses)) * running
		for province in provinces:
			if workers[province] > 0.0:
				_share_out(state, province, job, pay * workers[province], land_rent, at_work[province].get(job, 0.0), hands[province][job], shares)
	OwnersMechanic.pay_rents(state, country, land_rent)


static func _ask_for_inputs(state: GameState, market: Market, entry: Dictionary, has_works: bool) -> void:
	## An idle trade that would pay well still wants its inputs, so that someone starts to supply them.
	if entry.building == "works" and not has_works:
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


static func _pay_grain_farmers(state: GameState, country: Country, shares: Dictionary) -> void:
	## Grain is grown all year, harvested once and sold month by month.
	var rents := {}
	for province in state.provinces_of(country.id):
		var rent := {province: 0.0}
		var farmers := province.pops.filter(func(pop: Pop) -> bool: return pop.job == "grain_farm")
		var work := 0.0
		for pop: Pop in farmers:
			work += pop.size * shares[pop]
		_share_out(state, province, "grain_farm", country.market.last_grain_revenue * province.harvest_share, rent, work, farmers, shares)
		rents[province] = rent[province]
	OwnersMechanic.pay_rents(state, country, rents)


static func _share_out(state: GameState, province: Province, job: String, money: float, rent: Dictionary, workers: float, hands: Array, shares: Dictionary) -> void:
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
			rent[province] += earned * rent_share * pop.size
			earned *= 1.0 - rent_share
		pop.income += earned


static func _make_home_goods(state: GameState, country: Country) -> void:
	## Free farmers also spin, brew and mend at home, and sell or use what they make.
	var market := country.market
	for province in state.provinces_of(country.id):
		for pop in province.pops:
			var goods: Dictionary = state.classes[pop.pop_class].get("home_goods", {})
			if pop.job == "" or goods.is_empty():
				continue
			for good: String in goods:
				market.made[good] += goods[good] * pop.size * (1.0 - pop.crew_share)
				market.stock[good] += goods[good] * pop.size * (1.0 - pop.crew_share)
			pop.income += market.cost_of(goods) * (1.0 - pop.crew_share)


static func _pay_merchants(state: GameState, country: Country) -> void:
	var people := 0.0
	for province in state.provinces_of(country.id):
		people += province.people_by("pop_class").get("merchants", 0.0)
	for province in state.provinces_of(country.id):
		for pop in province.pops:
			if pop.pop_class == "merchants":
				pop.income += country.market.merchant_income / people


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
