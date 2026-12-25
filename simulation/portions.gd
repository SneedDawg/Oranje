class_name Portions
extends RefCounted
## People move, change their work, class, people or faith a part at a time and not a whole pop at once.
## A rule asks how many act this month with "how_many", then takes them out of their pop with "take".


static func how_many(state: GameState, pop: Pop, chance: float, fewest: float = state.rules.pops.fewest_move) -> float:
	## chance: the share that should act this month. At least "fewest" people act together, so when fewer
	## should, it is that many now and then. Units, governors and pops too small to divide act whole.
	if chance <= 0.0:
		return 0.0
	if pop.unit != 0 or pop.governs or pop.size < fewest * 2.0:
		return pop.size if state.rng.randf() < chance else 0.0
	var people := pop.size * minf(chance, 1.0)
	if people < fewest:
		return fewest if state.rng.randf() < people / fewest else 0.0
	return pop.size if pop.size - people < fewest else people


static func take(state: GameState, pop: Pop, people: float, leaving := false) -> Pop:
	## A pop of its own for these people, or the pop itself if that is everyone. leaving: they go somewhere else.
	if people >= pop.size - 0.5:
		return pop
	var share := people / pop.size
	var part := state.add_pop(pop.culture, pop.genes, pop.pop_class, pop.province, 0.0)
	pop.split_off(people, part)
	if leaving:
		Looks.sample(state, part)
	SlaveryMechanic.divide(state, pop, part, share)
	return part
