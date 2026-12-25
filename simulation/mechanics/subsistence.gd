class_name SubsistenceMechanic
extends RefCounted
## People on land without a state feed themselves from it. They have no market, taxes or jobs.
## When there are more of them than the land can feed, some go hungry and their numbers fall back.


static func run(state: GameState) -> void:
	var rules: Dictionary = state.rules.stateless
	for province: Province in state.provinces.values():
		if province.owner != "":
			continue
		var fed: float = min(1.0, feeds(state, province) / max(province.population(), 1.0))
		for pop in province.pops:
			pop.job = ""
			pop.food = fed
			pop.warmth = 1.0   ## They live by their own fires.
			pop.living_standard = rules.living_standard * fed * (1.0 if province.barter.is_empty() else 1.0 + state.market_rules.barter.living)
			pop.expected = ExpectationMechanic.from_living(state, pop.living_standard)   ## What they start from if a state comes.


static func feeds(state: GameState, province: Province) -> float:
	return state.rules.stateless.feeds * province.fertility
