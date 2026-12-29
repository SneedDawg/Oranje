class_name NearbyMechanic
extends RefCounted
## Works buy what their own area produces straight from the producers, at the price those get after carrying it to the
## market center. Everything else is carried from the center. So works do well in the area their materials come from,
## the more so the heavier the material and the further away the center.
## Province.near is good -> share of what the works of its area need that the area makes itself, from 0 to 1.


static func note(state: GameState, market: Market) -> void:
	## Each month before anyone here works. Only provinces that use the same market supply each other, whoever owns them.
	var made := {}   ## Area -> good -> what it makes in a month.
	var used := {}   ## The same for what its works need.
	var prov_made := {}   ## Province id -> good -> what this province makes.
	var prov_used := {}   ## Province id -> good -> what this province's works need.
	for province in market.provinces:
		if province.area == "":
			continue
		var here_made: Dictionary = made.get_or_add(province.area, {})
		var here_used: Dictionary = used.get_or_add(province.area, {})
		var p_made: Dictionary = prov_made.get_or_add(province.id, {})
		var p_used: Dictionary = prov_used.get_or_add(province.id, {})
		var workers := province.people_by("job")
		for job: String in workers:
			if job == "" or job == "grain_farm" or state.jobs[job].building == "state":
				continue
			var entry: Dictionary = state.jobs[job]
			var work: float = workers[job] * MethodMechanic.output(state, province, job)
			var produced: float = work * WorkMechanic.made_by(state.countries[province.owner], entry) * market.input_supply.get(job, 1.0)
			here_made[entry.makes] = here_made.get(entry.makes, 0.0) + produced
			p_made[entry.makes] = p_made.get(entry.makes, 0.0) + produced
			for good: String in entry.uses:
				var taken: float = work * entry.uses[good]
				here_used[good] = here_used.get(good, 0.0) + taken
				p_used[good] = p_used.get(good, 0.0) + taken
	var inputs := materials(state)
	var least_need: float = state.market_rules.nearby.least_need
	for province in market.provinces:
		province.near = {}
		province.on_site = {}
		for good: String in made.get(province.area, {}):
			if inputs.has(good):
				province.near[good] = minf(1.0, made[province.area][good] / maxf(used[province.area].get(good, 0.0), least_need))
		for good: String in prov_made.get(province.id, {}):
			if inputs.has(good):
				province.on_site[good] = minf(1.0, prov_made[province.id][good] / maxf(prov_used[province.id].get(good, 0.0), least_need * 0.5))


static func materials(state: GameState) -> Dictionary:
	## Every good that some works use, as keys.
	var result := {}
	for job: String in state.jobs:
		result.merge(state.jobs[job].uses)
	return result


static func saving(state: GameState, province: Province, uses: Dictionary) -> float:
	## How much less these materials cost here than if all of them came from the market center.
	if province.near.is_empty() or province.haul <= 0.0:
		return 0.0
	var market := state.market_at(province)
	var total := 0.0
	for good: String in uses:
		var share: float = province.near.get(good, 0.0)
		if share > 0.0:
			var carrying: float = province.haul * state.goods[good].bulk / state.goods[good].base_price
			total += uses[good] * market.prices[good] * share * (carrying + minf(carrying, 1.0))
	return total


static func share_of(province: Province, uses: Dictionary) -> float:
	## For the interface: how much of these materials comes from the area, by amount.
	var all := 0.0
	var local := 0.0
	for good: String in uses:
		all += uses[good]
		local += uses[good] * province.near.get(good, 0.0)
	return local / all if all > 0.0 else 0.0


static func on_site_share(province: Province, uses: Dictionary) -> float:
	## Share of these materials produced in this exact province, by amount.
	var all := 0.0
	var local := 0.0
	for good: String in uses:
		all += uses[good]
		local += uses[good] * province.on_site.get(good, 0.0)
	return local / all if all > 0.0 else 0.0


static func local_bonus(state: GameState, province: Province, uses: Dictionary) -> float:
	## Efficiency multiplier when a workshop's raw materials are produced in the same province.
	var share := on_site_share(province, uses)
	return 1.0 + share * float(state.market_rules.nearby.same_province_bonus) if share > 0.0 else 1.0
