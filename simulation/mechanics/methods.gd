class_name MethodMechanic
extends RefCounted
## How work is done in works: by hand, in a manufactory or with machines. A better method belongs to a whole trade in a
## province. One worker then makes more and uses more material, needs tools and perhaps fuel, and hands a larger
## share of the earnings to whoever paid for the works. A larger works also makes more with each worker.
## Province.trades is site -> {method, owned, idle, supplied, costs, earned, received, usual}. owned: payer -> coins, see
## WorksOwnerMechanic. idle: months it stood mostly empty.
## Province.orders is site -> {by, material, hold}: what the player has fixed there. material is a job, or "".
## Numbers are in data/methods.json.

const HAND := ""


static func rules(state: GameState) -> Dictionary:
	return state.method_rules.rules


static func about(state: GameState, method: String) -> Dictionary:
	return state.method_rules.methods[method]


static func name_of(state: GameState, method: String, site := "") -> String:
	## Fishing ships are the manufactory of a fishery.
	if method == HAND:
		return "By hand"
	return state.method_rules.trades.get(site, {}).get("names", {}).get(method, about(state, method).name)


# --- What a trade uses ---

static func first_method(state: GameState, site: String) -> String:
	## What new works begin with. Steel is never made by hand.
	return state.method_rules.trades.get(site, {}).get("starts", HAND)


static func first_pace(state: GameState, site: String) -> float:
	## What one worker in the first new places makes and uses, next to work by hand.
	return 1.0 if first_method(state, site) == HAND else about(state, first_method(state, site)).output


static func method_of(state: GameState, province: Province, site: String) -> String:
	## The method that was paid for.
	return province.trades.get(site, {}).get("method", first_method(state, site))


static func method_now(state: GameState, province: Province, site: String) -> String:
	## Machines without power stand still, and people work around them as in a manufactory.
	var method := method_of(state, province, site)
	return "manufactory" if method == "machines" and first_method(state, site) != method and power(state, province, site) == "" else method


static func power(state: GameState, province: Province, site: String) -> String:
	## What can drive machines here: "mills", "fuel" or nothing. A ship carries its own engine.
	if state.method_rules.trades.get(site, {}).has("power"):
		return state.method_rules.trades[site].power
	if province.mill_gain > 0.0:
		return "mills"
	return "fuel" if province.owner != "" and ResearchMechanic.opened(state, state.countries[province.owner], rules(state).power) else ""


static func pace(state: GameState, province: Province, job: String, method: String) -> float:
	## How much one worker makes and uses with a method, next to work by hand.
	if method == HAND:
		return 1.0
	var usual: float = about(state, method).output
	return state.method_rules.trades[WorkMechanic.site(state, job)].get("output", {}).get(job, usual) if method == "machines" else usual


static func output(state: GameState, province: Province, job: String) -> float:
	## For any job: how much the place adds to what a worker makes and uses.
	var result := WaterMechanic.output(state, province, job)
	if state.jobs[job].building != "works":
		return result
	if province.owner != "":
		result *= state.countries[province.owner].effect("works_output")
	var site := WorkMechanic.site(state, job)
	result *= size_gain(state, province, site) * NearbyMechanic.local_bonus(state, province, state.jobs[job].uses)
	## Without tools and fuel, the better method is no better.
	return result * (1.0 + (pace(state, province, job, method_now(state, province, site)) - 1.0) * province.trades.get(site, {}).get("supplied", 1.0))


static func size_gain(state: GameState, province: Province, site: String, levels := -1) -> float:
	## What the size of a works does to what each worker makes and uses. levels: as many as it has if left out.
	if MineMechanic.is_mine(state, site):
		return 1.0
	var gain: Dictionary = state.method_rules.levels
	return 1.0 + clampf(((province.slots.get(site, 0) if levels < 0 else levels) - 1) * gain.gain, 0.0, gain.most)


static func usual_share(state: GameState, method: String) -> float:
	## Share of the earnings that owners take if nothing runs short.
	return state.method_rules.owners.by_hand if method == HAND else about(state, method).owner


static func upkeep(state: GameState, province: Province, method: String, site: String) -> Dictionary:
	## Goods one worker needs a month besides the material.
	if method == HAND:
		return {}
	var entry := about(state, method)
	var goods: Dictionary = entry.upkeep.duplicate()
	if entry.has("fuel") and power(state, province, site) != "mills":
		var saves: bool = province.owner != "" and ResearchMechanic.opened(state, state.countries[province.owner], rules(state).electric)
		goods[HeatingMechanic.GOOD] = entry.fuel * (rules(state).electric_fuel if saves else 1.0)
	return goods


static func owner_share(state: GameState, province: Province, site: String) -> float:
	## Share of the earnings that owners take. It shrinks towards that of work by hand when tools or fuel run short.
	return lerpf(usual_share(state, HAND), usual_share(state, method_now(state, province, site)), province.trades.get(site, {}).get("supplied", 1.0))


static func worker_gets(state: GameState, province: Province, job: String, pay: float) -> float:
	## What is left for one worker of pay, which is what the job earns by hand after its material.
	var made := pay * output(state, province, job)
	var site := WorkMechanic.site(state, job)
	var method := method_now(state, province, site)
	if method == HAND:
		return made * (1.0 - usual_share(state, HAND))
	return maxf(0.0, made - state.market_at(province).cost_of(upkeep(state, province, method, site)) * province.trades.get(site, {}).get("supplied", 1.0)) * (1.0 - owner_share(state, province, site))


static func take_upkeep(state: GameState, market: Market) -> void:
	## Before anyone in this market starts work: buys tools and fuel. If they run short, every trade gets the same share.
	var needs: Array[Dictionary] = []
	var wanted := {}
	for province in market.provinces:
		if province.trades.is_empty() or province.owner == "":
			continue
		var workers := WorkMechanic.workers_by_site(state, province)
		for site: String in province.trades:
			var trade: Dictionary = province.trades[site]
			trade.earned = 0.0
			trade.costs = 0.0
			var people: float = minf(workers.get(site, 0.0), WorkMechanic.places(state, province, site))
			var goods := upkeep(state, province, method_now(state, province, site), site)
			if people > 0.0:
				needs.append({"province": province, "site": site, "trade": trade, "people": people, "goods": goods})
				for good: String in goods:
					wanted[good] = wanted.get(good, 0.0) + goods[good] * people
	_oil_machines(state, market, needs)
	var had := {}
	for good: String in wanted:
		had[good] = market.take(good, wanted[good]) / maxf(wanted[good], 0.001)
	for need in needs:
		need.trade.supplied = 1.0
		for good: String in need.goods:
			need.trade.supplied = minf(need.trade.supplied, had[good])
			need.trade.costs += need.goods[good] * need.people * had[good] * market.prices[good]
		market.note_buyer(need.province.owner, need.trade.costs)


static func _oil_machines(state: GameState, market: Market, needs: Array[Dictionary]) -> void:
	## Bearings, solder and wire: machines take a little of other goods, and nothing stops where there are none.
	var wanted := {}
	for need in needs:
		var method := method_now(state, need.province, need.site)
		var entry: Dictionary = {} if method == HAND else about(state, method)
		if state.calendar.year < entry.get("extras_from", 100000):
			continue
		for good: String in entry.extras:
			wanted[good] = wanted.get(good, 0.0) + entry.extras[good] * need.people
		if ResearchMechanic.opened(state, state.countries[need.province.owner], rules(state).electric):
			for good: String in entry.electric_extras:
				wanted[good] = wanted.get(good, 0.0) + entry.electric_extras[good] * need.people
	for good: String in wanted:
		market.take(good, wanted[good])


static func owners_take(state: GameState, province: Province, job: String, money: float, share_of_site: float) -> float:
	## Takes running costs and the owners' share out of what a job earned. Returns what is left for the workers.
	var site := WorkMechanic.site(state, job)
	if not province.trades.has(site):
		return money
	var trade: Dictionary = province.trades[site]
	var left := maxf(0.0, money - trade.costs * share_of_site)
	var cut := left * owner_share(state, province, site)
	trade.earned += cut
	return left - cut


static func _sum(numbers: Dictionary) -> float:
	var total := 0.0
	for key: String in numbers:
		total += numbers[key]
	return total


# --- Better methods ---

static func next(state: GameState, province: Province, site: String) -> String:
	## The method above the one it has, or "" if there is none for this trade. Work by hand goes straight to machines where they can run.
	if not state.method_rules.trades.has(site):
		return ""
	var names: Array = state.method_rules.methods.keys()
	var at := names.find(method_of(state, province, site)) + 1
	if at >= names.size() or names[at] == "machines" and not state.method_rules.trades[site].has("machines"):
		return ""
	return "machines" if can_use_machines(state, province, site) and power(state, province, site) != "" else names[at]


static func can_use_machines(state: GameState, province: Province, site: String) -> bool:
	## Whether its nation knows them and the trade is large enough. Power is not asked.
	if province.owner == "" or not state.method_rules.trades.get(site, {}).has("machines"):
		return false
	var country: Country = state.countries[province.owner]
	var entry := about(state, "machines")
	return country.embraced.has(entry.needs) and ResearchMechanic.opened(state, country, state.method_rules.trades[site].machines) \
		and province.slots.get(site, 0) * state.rules.pops.normal_size >= entry.places


static func gain_from_power(state: GameState, province: Province) -> float:
	## Coins a month more that the trades here would earn if something could drive machines.
	var total := 0.0
	for site: String in state.method_rules.trades:
		if province.slots.get(site, 0) <= 0 or not can_use_machines(state, province, site) or power(state, province, site) != "":
			continue
		var people := 0.0
		for job in jobs_of(state, site):
			people += province.workers_in(job)
		var usual := forecast(state, province, site, method_now(state, province, site))
		var better := forecast(state, province, site, "machines")
		var factor := PrudenceMechanic.price_factor(state, state.market_at(province), state.jobs[site].makes, better.made - usual.made)
		usual = forecast(state, province, site, method_now(state, province, site), factor)
		better = forecast(state, province, site, "machines", factor)
		total += maxf(0.0, better.owner - usual.owner + (better.worker - usual.worker) * people)
	return total


static func under_way(province: Province, site: String) -> Dictionary:
	for project in province.construction:
		if project.job == site and project.has("method"):
			return project
	return {}


static func price(state: GameState, country: Country, province: Province, site: String, method: String) -> float:
	var levels: int = province.slots.get(site, 0)
	return about(state, method).cost * levels * country.effect("building") + _goods_price(state, province, goods_for(state, site, method, levels))


static func goods_for(state: GameState, site: String, method: String, levels: int) -> Dictionary:
	## What so many levels with a method take from the market. Works that begin with the method take none.
	var goods := {}
	if method != HAND and method != first_method(state, site):
		for good: String in about(state, method).get("goods", {}):
			goods[good] = about(state, method).goods[good] * levels
	return goods


static func _goods_price(state: GameState, province: Province, goods: Dictionary) -> float:
	## Paid when the work begins. Where nobody bought the good yet, its low price means nothing, so the base price counts.
	var total := 0.0
	for good: String in goods:
		total += goods[good] * maxf(state.market_at(province).prices[good], state.goods[good].base_price)
	return total


static func deliver(state: GameState) -> void:
	## Each month: works under construction take what they still wait for, as far as the market has it. See BuildingMechanic.
	for market: Market in state.markets.values():
		for province in market.provinces:
			for project in province.construction:
				var goods: Dictionary = project.get("goods", {})
				for good: String in goods.keys():
					goods[good] -= market.take(good, goods[good], province.owner)
					if goods[good] < 0.5:
						goods.erase(good)


static func extra_place_cost(state: GameState, country: Country, province: Province, site: String) -> float:
	## Another 100 places in a trade with a better method need the same equipment.
	var total := 0.0
	var own := method_of(state, province, site)
	if own != HAND:
		total = about(state, own).cost
	return total * country.effect("building") + _goods_price(state, province, goods_for(state, site, own, 1))


static func problem(state: GameState, country: Country, province: Province, site: String, payer := "state") -> String:
	## Why the next method cannot come to this trade, or "". Money is not counted.
	var method := next(state, province, site)
	if method == "":
		return "There is no better method for this trade."
	var entry := about(state, method)
	if province.owner != country.id:
		return "You can only improve works in your own provinces."
	if not under_way(province, site).is_empty():
		return "A better method is already on its way."
	if RebellionMechanic.is_held(state, province.id):
		return "Rebels hold %s." % province.name
	if entry.has("needs") and not country.embraced.has(entry.needs):
		return "%s: embrace the institution %s first." % [name_of(state, method, site), InstitutionMechanic.about(state, entry.needs).name.to_lower()]
	if method == "machines":
		if not ResearchMechanic.opened(state, country, state.method_rules.trades[site].machines):
			return "%s: learn %s first." % [name_of(state, method, site), tech_for(state, state.method_rules.trades[site].machines)]
		if power(state, province, site) == "":
			return "%s: build great mills here, or learn %s." % [name_of(state, method, site), tech_for(state, rules(state).power)]
	if province.slots.get(site, 0) * state.rules.pops.normal_size < entry.places:
		return "%s: needs %d places." % [name_of(state, method, site), int(entry.places)]
	if payer != "state":
		if state.jobs[site].get("state_only", false):
			return "Only the state can pay for this."
		var barred := WorksOwnerMechanic.problem(state, country, payer)
		if barred != "":
			return barred
		if entry.has("private_needs") and WorksOwnerMechanic.home_of(payer) == "" and not country.embraced.has(entry.private_needs):
			return "Private owners need %s." % InstitutionMechanic.about(state, entry.private_needs).name.to_lower()
		if order(province, site).get("hold", false):
			return "The state holds this trade at its method."
	return ""


static func problem_with_start(state: GameState, country: Country, province: Province, site: String) -> String:
	## Why works that begin with a better method cannot be built here, or "". Whether the nation knows the trade is not asked.
	var method := first_method(state, site)
	if method == HAND:
		return ""
	var entry := about(state, method)
	if entry.has("needs") and not country.embraced.has(entry.needs):
		return "%s: embrace the institution %s first." % [building_name(state, site), InstitutionMechanic.about(state, entry.needs).name.to_lower()]
	if method == "machines" and power(state, province, site) == "":
		return "%s: build great mills here, or learn %s." % [building_name(state, site), tech_for(state, rules(state).power)]
	return ""


static func tech_for(state: GameState, thing: String) -> String:
	for tech: String in state.research_rules.techs:
		if thing in state.research_rules.techs[tech].get("opens", []):
			return String(state.research_rules.techs[tech].name).to_lower()
	return thing


static func begin(state: GameState, country: Country, province: Province, site: String, payer: String) -> void:
	## Whoever calls this has already paid.
	var method := next(state, province, site)
	province.construction.append({"job": site, "method": method, "days_left": int(about(state, method).days), "payer": payer,
		"coins": price(state, country, province, site, method), "goods": goods_for(state, site, method, province.slots.get(site, 0))})


static func finish(state: GameState, province: Province, project: Dictionary) -> void:
	var trade := WorksOwnerMechanic.trade_of(state, province, project.job)
	trade.method = project.method
	trade.idle = 0
	WorksOwnerMechanic.note_payment(state, province, project.job, project.payer, project.coins)
	if project.payer == "state":
		state.log_event(province.owner, "%s in %s now works with a better method: %s." % [building_name(state, project.job), province.name, name_of(state, project.method, project.job).to_lower()], "routine", province.id)


static func building_name(state: GameState, site: String, province: Province = null) -> String:
	## Some mines are called after what they dig.
	if province != null and MineMechanic.is_mine(state, site):
		return MineMechanic.name_of(state, province, site)
	return state.jobs[site].get("building_name", state.jobs[site].name)


static func forecast(state: GameState, province: Province, site: String, method: String, price_factor := 1.0) -> Dictionary:
	## What the people at work there now would make, use and earn in a month with a method, if material does not run short
	## and prices stand still, or change by price_factor. made, used, worker (coins each), owner (coins), and extra: job -> material for how many more.
	var result := {"made": 0.0, "used": 0.0, "worker": 0.0, "owner": 0.0, "paces": {}}
	var goods := upkeep(state, province, method, site)
	var costs := state.market_at(province).cost_of(goods)
	var owner := usual_share(state, method)
	var people := 0.0
	var base: float = WaterMechanic.output(state, province, site) * state.countries[province.owner].effect("works_output") * size_gain(state, province, site)
	for job in jobs_of(state, site):
		var workers := province.workers_in(job)
		if workers <= 0.0:
			continue
		var times: float = base * pace(state, province, job, method)
		var left := maxf(0.0, WorkMechanic.before_method(state, province, job, price_factor) * times - costs)
		people += workers
		result.paces[job] = times
		result.made += workers * times * state.jobs[job].amount
		result.used += workers * times * _sum(state.jobs[job].uses)
		result.worker += workers * left * (1.0 - owner)
		result.owner += workers * left * owner
	result.worker /= maxf(people, 1.0)
	return result


static func best(state: GameState, country: Country, payer: String) -> Dictionary:
	## The trade whose next method would pay its price back soonest: {province, job, method, months}, or empty.
	var found := {}
	var soonest := patience(state, payer)
	for province in WorksOwnerMechanic.reach(state, country, payer):
		for site: String in state.method_rules.trades:
			if province.slots.get(site, 0) < 3 or problem(state, country, province, site, payer) != "":
				continue
			var places := WorkMechanic.places(state, province, site)
			var workers := 0.0
			for job in jobs_of(state, site):
				workers += province.workers_in(job)
			if workers < places * rules(state).staffed:
				continue
			var months := pays_back(state, country, province, site, payer)
			if months < soonest:
				soonest = months
				found = {"province": province.id, "job": site, "method": next(state, province, site), "months": months, "people": workers, "payer": payer}
	return found


static func patience(state: GameState, payer: String) -> float:
	## The most months a payer waits to see the price again.
	return rules(state).state_payback_months if payer == "state" else rules(state).private_payback_months


static func pays_back(state: GameState, country: Country, province: Province, site: String, payer: String) -> float:
	## Months until the next method returns its price to a careful payer. INF if its workers would live from less
	## than now and less than odd jobs. Scarce material shows in its price.
	var method := next(state, province, site)
	var usual := forecast(state, province, site, method_now(state, province, site))
	var better := forecast(state, province, site, method)
	var factor := PrudenceMechanic.price_factor(state, state.market_at(province), state.jobs[site].makes, better.made - usual.made)
	var now := forecast(state, province, site, method_now(state, province, site), factor)
	var then := forecast(state, province, site, method, factor)
	if then.worker < minf(now.worker * 0.95, state.rules.work.odd_jobs_pay):
		return INF
	var coins := price(state, country, province, site, method)
	var trade: Dictionary = province.trades.get(site, {"owned": {}})
	var stake: float = WorksOwnerMechanic.stakes(province, site).get(payer, 0.0)
	var paid := _sum(trade.owned)
	var after := (paid * stake + coins) / maxf(paid + coins, 1.0)
	return coins / maxf(then.owner * after - now.owner * stake, 0.01)


static func rule(state: GameState, country: Country, spare: float) -> bool:
	## A computer ruler pays for the best one it can afford, but leaves to merchants what they may pay for while they have
	## nothing left to pay on earlier works.
	var found := best(state, country, "state")
	if found.is_empty():
		return false
	var province: Province = state.provinces[found.province]
	if price(state, country, province, found.job, found.method) > spare:
		return false
	if province.people_in("merchants") > 0.0 and country.estates.get("merchants", {}).get("owed", 0.0) <= 0.0 and problem(state, country, province, found.job, "merchants") == "":
		return false
	return Commands.improve_works(state, country.id, found.province, found.job) == ""


# --- Materials ---

static func jobs_of(state: GameState, site: String) -> Array[String]:
	## The jobs that use one building, each with its own material.
	var result: Array[String] = []
	for job: String in state.jobs:
		if WorkMechanic.site(state, job) == site:
			result.append(job)
	return result


static func open_jobs(state: GameState, province: Province, site: String) -> Array[String]:
	return jobs_of(state, site).filter(func(job: String) -> bool: return WorkMechanic.is_open(state, state.countries[province.owner], state.jobs[job]))


static func material(state: GameState, job: String) -> String:
	## What sets a job apart from the others in its building, such as "wool", or everything it uses if it is alone there.
	var others := jobs_of(state, WorkMechanic.site(state, job))
	if state.jobs[WorkMechanic.site(state, job)].get("harbour", false):   ## Fisheries differ by how they cure the catch.
		return String(state.jobs[job].name).get_slice("(", 1).trim_suffix(")")
	var words: Array[String] = []
	for good: String in state.jobs[job].uses:
		if others.size() < 2 or not others.all(func(other: String) -> bool: return state.jobs[other].uses.has(good)):
			words.append(String(state.goods[good].name).to_lower())
	if words.is_empty():   ## The same goods in other amounts. Then its name tells them apart, such as "open hearth".
		return String(state.jobs[job].name).get_slice("(", 1).trim_suffix(")")
	return Chronicle.join_words(words)


static func order(province: Province, site: String) -> Dictionary:
	## What the player has fixed here. An order ends when the province changes hands.
	var found: Dictionary = province.orders.get(site, {})
	return found if found.get("by", "") == province.owner else {}


static func is_barred(state: GameState, province: Province, job: String) -> bool:
	## The building is kept to another material.
	if province.orders.is_empty():
		return false
	var only: String = order(province, WorkMechanic.site(state, job)).get("material", "")
	return only != "" and only != job


static func best_job(state: GameState, province: Province, site: String, workers: float) -> String:
	## The material that pays best here among those the market can supply, or the site itself.
	var found := site
	var most := -1.0
	for job in jobs_of(state, site):
		if WorkMechanic.is_open(state, state.countries[province.owner], state.jobs[job]) and not is_barred(state, province, job) \
				and state.market_at(province).has_inputs(state.jobs[job].uses, workers):
			var pay := WorkMechanic.pay_for(state, province, job)
			if pay > most:
				most = pay
				found = job
	return found


static func set_order(province: Province, site: String, what: Dictionary) -> void:
	var now := order(province, site).duplicate()
	now.merge(what, true)
	now.by = province.owner
	if now.get("material", "") == "" and not now.get("hold", false):
		province.orders.erase(site)
	else:
		province.orders[site] = now


# --- Each month ---

static func run(state: GameState) -> void:
	for province: Province in state.provinces.values():
		for site: String in province.orders.keys():
			if order(province, site).is_empty():
				province.orders.erase(site)
		if province.owner == "":
			continue
		WorksOwnerMechanic.fill_in(state, province)
		if province.trades.is_empty():
			continue
		WorksOwnerMechanic.tidy(state, province)
		var workers := WorkMechanic.workers_by_site(state, province)
		for site: String in province.trades.keys():
			if province.slots.get(site, 0) <= 0:
				province.trades.erase(site)
				continue
			var trade: Dictionary = province.trades[site]
			var places: float = province.slots[site] * state.rules.pops.normal_size
			trade.idle = trade.idle + 1 if workers.get(site, 0.0) < places * rules(state).empty_below else 0
			if trade.idle >= rules(state).empty_months and not MineMechanic.is_mine(state, site):   ## A shaft stays where it is.
				_fall_back(state, province, site)


static func _fall_back(state: GameState, province: Province, site: String) -> void:
	## First the better methods go, then a level at a time, down to one.
	var trade: Dictionary = province.trades[site]
	var names: Array = state.method_rules.methods.keys()
	var at := names.find(trade.method)
	var now := ""
	if at >= 0 and trade.method != first_method(state, site):
		trade.method = names[at - 1] if at > 0 else HAND
		now = "It now works %s." % ("as a manufactory" if at > 0 else "by hand")
	elif province.slots[site] > 1:
		WorksOwnerMechanic.lose_levels(province, site, 1)
		now = "Level %d → %d." % [province.slots[site] + 1, province.slots[site]]
	trade.idle = int(rules(state).empty_months - rules(state).close_months)
	if now != "":
		state.log_event(province.owner, "%s in %s stood mostly empty. %s" % [building_name(state, site), province.name, now], "routine", province.id)
