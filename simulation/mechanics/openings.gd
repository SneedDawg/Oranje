class_name OpeningsMechanic
extends RefCounted
## Trades take newcomers only when there is work, and let people go when there is not.
## ClassMechanic asks here before anyone changes class. The numbers are under "openings" in rules.json.


static func note(state: GameState, known: Dictionary, province: Province) -> Dictionary:
	## How the market of a province stands, worked out once a month for all its provinces:
	## crafts: share of its craftsmen who have orders. merchants: whether more could live there.
	if known.has(province.market):
		return known[province.market]
	var rules: Dictionary = state.rules.openings
	var market := state.market_at(province)
	var craftsmen := 0.0
	var at_work := 0.0
	var merchants := 0.0
	var living := 0.0
	for place in market.provinces:
		for pop: Pop in place.pops:
			if pop.pop_class == "artisans":
				craftsmen += pop.size
				if state.jobs.has(pop.job):
					at_work += pop.size * OrdersMechanic.busy(market, state.jobs[pop.job].makes)
			elif pop.pop_class == "merchants":
				merchants += pop.size
				living += pop.size * pop.living_standard
	## With nobody there yet, the first are welcome.
	var goods_wait: bool = market.merchant_room <= rules.merchants_idle * merchants * state.rules.merchants.trade_value_per_person
	known[province.market] = {
		"crafts": at_work / craftsmen if craftsmen > 0.0 else 1.0,
		"merchants": merchants < 0.5 * state.rules.pops.normal_size or goods_wait or living / merchants >= rules.merchants_live}
	return known[province.market]


static func is_open(state: GameState, province: Province, about: Dictionary, pop_class: String) -> bool:
	## Whether people may join this class here. about is from note.
	match pop_class:
		"artisans":
			return about.crafts > state.rules.openings.crafts_open
		"merchants":
			return about.merchants
		ClerisyMechanic.CLASS:
			return _clerisy_lives(province) >= state.rules.openings.clerisy_live
	return true


static func hires(state: GameState, province: Province, entry: Dictionary) -> bool:
	## Works, mines and forests take on nobody while too little is ordered.
	return entry["class"] != "labourers" or OrdersMechanic.busy(state.market_at(province), entry.makes) >= state.rules.openings.works_hire


static func let_go(state: GameState, province: Province) -> void:
	## Works without orders send some of their labourers away. They look for fields or other work.
	var rules: Dictionary = state.rules.openings
	var market := state.market_at(province)
	for pop: Pop in province.pops.duplicate():
		if pop.pop_class != "labourers" or pop.revolt != 0 or pop.governs or not state.jobs.has(pop.job):
			continue
		if OrdersMechanic.busy(market, state.jobs[pop.job].makes) >= rules.works_let_go_below:
			continue
		var people := Portions.how_many(state, pop, rules.works_let_go_monthly)
		if people > 0.0:
			Portions.take(state, pop, people).job = ""


static func leave_crafts(state: GameState, province: Province, about: Dictionary, outlook: Dictionary) -> void:
	## Craftsmen without enough orders go to the fields or the works, unless their own trade is busy or life there is much worse.
	var rules: Dictionary = state.rules.openings
	var market := state.market_at(province)
	var to := "labourers" if outlook.labourers > outlook.farmers else "farmers"
	for pop: Pop in province.pops.duplicate():
		if pop.pop_class != "artisans" or pop.revolt != 0 or pop.governs:
			continue
		if pop.job != "" and (about.crafts >= rules.crafts_leave_below or OrdersMechanic.busy(market, state.jobs[pop.job].makes) > rules.craft_is_busy):
			continue
		if outlook[to] <= pop.living_standard * rules.crafts_leave_for:
			continue
		if not CasteMechanic.may_enter(state, province.owner, pop.culture, pop.pop_class, to) or not WaysMechanic.may_enter(state, pop, to):
			continue
		var people := Portions.how_many(state, pop, rules.crafts_leave_monthly * (2.0 if pop.job == "" else 1.0))
		if people > 0.0:
			var part := Portions.take(state, pop, people)
			ExpectationMechanic.change_class(state, part, to)
			part.job = ""


static func _clerisy_lives(province: Province) -> float:
	## Their living standard here, or a full one where there are none yet.
	var people := 0.0
	var living := 0.0
	for pop: Pop in province.pops:
		if pop.pop_class == ClerisyMechanic.CLASS:
			people += pop.size
			living += pop.size * pop.living_standard
	return living / people if people > 0.0 else INF
