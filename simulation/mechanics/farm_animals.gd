class_name FarmAnimalsMechanic
extends RefCounted
## Farms feed the grain that nobody needs to their own pigs, hens and cows, and the farmers live better for it.
## The numbers are under "animals" in food.json.


static func feed(state: GameState, market: Market) -> void:
	var rules: Dictionary = state.food_rules.animals
	var held := MarketMechanic.grain_held(market)
	var eaten := 0.0
	for province in market.provinces:
		eaten += FoodMechanic.eats(state, province)
	var months: float = posmod(state.calendar.months_until(int(state.rules.harvest.month)) - 1, 12) + rules.barns_keep_months
	var fed: float = maxf(0.0, held - rules.barns_keep_times * eaten * months) * rules.fed_monthly
	if fed > 0.0:
		market.stock.grain *= 1.0 - fed / held
		for province in market.provinces:
			province.store *= 1.0 - fed / held
	for province in market.provinces:
		var each: float = fed * province.harvest_share * state.goods.grain.base_price * rules.worth / maxf(province.people_in("farmers"), 1.0)
		if province.owner != "" and not "common_fields" in state.countries[province.owner].customs:   ## On the common, cattle graze for free.
			each *= 1.0 - OwnersMechanic.rent_share(state, province)
		for pop: Pop in province.pops:
			if pop.pop_class == "farmers":
				pop.from_animals = lerpf(pop.from_animals, minf(each, rules.most), 1.0 / 12.0)
