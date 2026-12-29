class_name SubsistenceMechanic
extends RefCounted
## People on land without a state feed themselves from it: Farmers from fields, and Tribesmen from the wild land. They have no market, taxes or jobs.
## When there are more of them than the land can feed, some go hungry and their numbers fall back.


static func run(state: GameState) -> void:
	var rules: Dictionary = state.rules.stateless
	for province: Province in state.provinces.values():
		if province.owner != "":
			continue
		var hunters := TribeMechanic.people(province)
		var fed: float = min(1.0, feeds(state, province) / max(province.population() - hunters, 1.0))
		for pop in province.pops:
			var hunts := pop.pop_class == TribeMechanic.CLASS
			pop.job = ""
			pop.food = TribeMechanic.own_share(province) if hunts else fed
			pop.warmth = 1.0   ## They live by their own fires.
			pop.living_standard = (TribeMechanic.living(state, province, pop, 0.0) if hunts else rules.living_standard * fed) * (1.0 if province.barter.is_empty() else 1.0 + state.market_rules.barter.living)
			pop.expected = ExpectationMechanic.from_living(state, pop.living_standard)   ## What they start from if a state comes.


static func feeds(state: GameState, province: Province) -> float:
	return state.rules.stateless.feeds * province.fertility
