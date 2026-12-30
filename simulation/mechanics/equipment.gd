class_name EquipmentMechanic
extends RefCounted
## What soldiers carry, ride and wear. Learning a tech opens a new pattern of weapon. A unit gets stronger only as its men
## receive it, one sixth of them a month, if the goods arrive. Patterns and numbers are in data/patterns.json.
## ArmyUnit.pattern is what the men have, next_pattern what they are being given, and swapped the share who have it.

const NEW := "new"           ## Country.equipment: units get new patterns, the ones nearest the capital first.
const REPAIRS := "repairs"   ## Only worn weapons are replaced. New units still start with the newest pattern.


static func rules(state: GameState) -> Dictionary:
	return state.pattern_rules.rules


static func about(state: GameState, pattern: String) -> Dictionary:
	return state.pattern_rules.patterns[pattern]


static func patterns_of(state: GameState, arms: String) -> Array[String]:
	## From worst to best.
	var result: Array[String] = []
	for pattern: String in state.pattern_rules.patterns:
		if about(state, pattern).arms == arms:
			result.append(pattern)
	return result


static func newest(state: GameState, country: Country, arms: String) -> String:
	## The best pattern a nation knows. "" for units that have none.
	var best := ""
	for pattern in patterns_of(state, arms):
		if not about(state, pattern).has("tech") or country.techs.has(about(state, pattern).tech):
			best = pattern
	return best


static func pattern_of(state: GameState, unit: ArmyUnit) -> String:
	if unit.pattern != "":
		return unit.pattern
	var all := patterns_of(state, ArmyMechanic.kind(state, unit).get("arms", "")).filter(func(pattern: String) -> bool: return not about(state, pattern).has("until"))   ## From a save made before there were patterns.
	return "" if all.is_empty() else all[0]


static func blend(state: GameState, unit: ArmyUnit, number: String, usual := 1.0) -> float:
	## A number of its pattern, between the old and the new while its men are swapping weapons.
	if not ArmyMechanic.kind(state, unit).has("arms"):
		return usual
	var now := pattern_of(state, unit)
	var value: float = about(state, now).get(number, usual)
	return value if unit.next_pattern == "" else lerpf(value, about(state, unit.next_pattern).get(number, usual), unit.swapped)


static func start(state: GameState, country: Country, unit: ArmyUnit) -> void:
	## A new unit. Those who buy their weapons get the newest pattern at once, and warriors bring their own.
	unit.pattern = first_pattern(state, country, unit.type)
	if unit.pattern != "":
		note_first(state, country, unit.pattern)


static func first_pattern(state: GameState, country: Country, type: String) -> String:
	var kind: Dictionary = state.unit_types[type]
	if not kind.has("arms"):
		return ""
	if kind.weapons_per_man <= 0.0:
		return patterns_of(state, kind.arms)[0]
	var old := makeshift(state, country, kind.arms)   ## Bought weapons replace it later, as they arrive.
	return newest(state, country, kind.arms) if old == "" else old


static func makeshift(state: GameState, country: Country, arms: String) -> String:
	## A pattern the nation can make by itself while it has not learned the tech that ends it, such as bronze arms, or "".
	for pattern in patterns_of(state, arms):
		var entry := about(state, pattern)
		if entry.has("until") and country.techs.has(entry.tech) and not country.techs.has(entry.until):
			return pattern
	return ""


static func goods_to_arm(state: GameState, country: Country, type: String) -> Dictionary:
	## What each man of a new unit carries: good -> amount. {} for those who bring their own.
	var kind: Dictionary = state.unit_types[type]
	if kind.weapons_per_man <= 0.0:
		return {}
	var pattern := first_pattern(state, country, type)
	return about(state, pattern).needs if pattern != "" and about(state, pattern).has("until") else {"weapons": kind.weapons_per_man}


static func is_outdated(state: GameState, country: Country, tech: String) -> bool:
	## Whether a tech opens a weapon that is worse than one the nation knows.
	for pattern: String in state.pattern_rules.patterns:
		if about(state, pattern).get("tech", "") == tech and not country.techs.has(tech):
			var all := patterns_of(state, about(state, pattern).arms)
			return all.find(newest(state, country, about(state, pattern).arms)) > all.find(pattern)
	return false


static func note_first(state: GameState, country: Country, pattern: String) -> void:
	## The year the nation's first unit had a pattern.
	if not country.patterns_since.has(pattern):
		country.patterns_since[pattern] = state.calendar.year


static func arms_good(state: GameState, unit: ArmyUnit) -> String:
	## What its worn weapons are replaced with. Bronze is cast again.
	var pattern := pattern_of(state, unit)
	return about(state, pattern).needs.keys()[0] if pattern != "" and about(state, pattern).has("until") else "weapons"


static func weapons_needed(state: GameState, unit: ArmyUnit) -> float:
	## Small arms the whole unit carries, or the copper in them.
	var kind := ArmyMechanic.kind(state, unit)
	if arms_good(state, unit) != "weapons":
		return about(state, pattern_of(state, unit)).needs[arms_good(state, unit)] * unit.pop.size
	var each: float = kind.weapons_per_man
	if each <= 0.0 and kind.has("arms"):
		var old: float = about(state, pattern_of(state, unit)).needs.get("weapons", 0.0)
		each = old if unit.next_pattern == "" else lerpf(old, about(state, unit.next_pattern).needs.get("weapons", 0.0), unit.swapped)
		each *= BattleMechanic.known(state, unit.country, "trade_muskets")
	return each * unit.pop.size


static func gunpowder_needed(state: GameState, unit: ArmyUnit) -> float:
	return (ArmyMechanic.kind(state, unit).gunpowder_per_man + blend(state, unit, "gunpowder", 0.0)) * unit.pop.size


static func gets_uniforms(state: GameState, country: Country, unit: ArmyUnit) -> bool:
	return ArmyMechanic.kind(state, unit).get("uniform", false) and country.embraced.has(rules(state).uniforms_need)


static func share_of(unit: ArmyUnit, good: String) -> float:
	## Share of its horses or cannon that a unit still has.
	return unit.kit.get(good, 1.0)


static func kit_share(state: GameState, unit: ArmyUnit) -> float:
	var least := 1.0
	for good: String in ArmyMechanic.kind(state, unit).get("keeps", {}):
		least = minf(least, share_of(unit, good))
	return least


static func deaths(state: GameState, unit: ArmyUnit) -> float:
	## Share of the usual deaths from sickness and weather that still happen.
	return 1.0 - rules(state).uniform_saves * unit.uniforms


# --- Every month, called by SupplyMechanic ---

static func supply(state: GameState, country: Country, units: Array[ArmyUnit]) -> void:
	## Replaces what was lost, and then gives out new patterns.
	var numbers := rules(state)
	var swapping: Array[ArmyUnit] = []
	for unit in units:
		if FortMechanic.is_surrounded(state, unit):
			continue
		var keeps: Dictionary = ArmyMechanic.kind(state, unit).get("keeps", {})
		for good: String in keeps:
			var lost: float = numbers.cannon_worn_monthly if good == "cannon" else numbers.horses_lost_monthly + numbers.marching_horses_lost * minf(1.0, unit.days_marched / 30.0)
			var full: float = keeps[good] * unit.pop.size
			unit.kit[good] = maxf(0.0, share_of(unit, good) - lost)
			unit.kit[good] += SupplyMechanic.issue(state, country, unit, good, (1.0 - unit.kit[good]) * full) / full
		unit.uniforms = maxf(0.0, unit.uniforms - 1.0 / numbers.uniform_months)
		if gets_uniforms(state, country, unit):
			var short := minf(1.0 - unit.uniforms, numbers.uniforms_issued_monthly)
			unit.uniforms += SupplyMechanic.issue(state, country, unit, "uniforms", short * unit.pop.size) / unit.pop.size
		if country.equipment == NEW and not unit.at_sea and unit.mustering == 0 and _wants(state, country, unit) != "":
			swapping.append(unit)
	if swapping.is_empty():
		return
	var capital: Vector2 = state.provinces[country.capital].center
	swapping.sort_custom(func(a: ArmyUnit, b: ArmyUnit) -> bool:
		return capital.distance_squared_to(state.provinces[a.province()].center) < capital.distance_squared_to(state.provinces[b.province()].center))
	for unit in swapping:
		_swap(state, country, unit)


static func _wants(state: GameState, country: Country, unit: ArmyUnit) -> String:
	## The pattern it is being given or should get next, or "" if it has the newest.
	if unit.next_pattern != "":
		return unit.next_pattern
	var arms: String = ArmyMechanic.kind(state, unit).get("arms", "")
	var best := "" if arms == "" else newest(state, country, arms)
	return "" if best == pattern_of(state, unit) else best


static func _swap(state: GameState, country: Country, unit: ArmyUnit) -> void:
	var to := _wants(state, country, unit)
	var needs: Dictionary = about(state, to).needs
	var part := minf(1.0 - unit.swapped, 1.0 / rules(state).swap_months)
	for good: String in needs:
		var full: float = needs[good] * unit.pop.size * (country.effect("trade_muskets") if about(state, to).arms == "trade_arms" else 1.0)
		part = minf(part, SupplyMechanic.issue(state, country, unit, good, part * full) / full)
	if part <= 0.001:
		return
	if not country.patterns_since.has(to):
		note_first(state, country, to)
		state.log_event(country.id, "%s is the first unit to receive a new weapon: %s. Every other unit follows, if the goods arrive." % [unit.name, name_of(state, to)], "routine", unit.province())
	unit.pattern = pattern_of(state, unit)
	unit.next_pattern = to
	unit.swapped += part
	if unit.swapped < 0.999:
		return
	unit.pattern = to
	unit.next_pattern = ""
	unit.swapped = 0.0
	var arms: String = about(state, to).arms
	if newest(state, country, arms) == to and state.units_of(country.id).all(func(other: ArmyUnit) -> bool:
			return ArmyMechanic.kind(state, other).get("arms", "") != arms or pattern_of(state, other) == to):
		state.log_event(country.id, "The whole army now has it: %s." % name_of(state, to), "routine", unit.province())


static func recruit(state: GameState) -> void:
	## Units that stand in their own land fill up again with people from the province they were raised in, if they are paid.
	for unit: ArmyUnit in state.units.values():
		if unit.raised_in == "" or unit.paid < 1.0 or unit.mustering > 0 or unit.at_sea or unit.retreating or ArmyMechanic.kind(state, unit).get("stays", false) \
				or NavyMechanic.is_ship(state, unit) or not state.countries.has(unit.country) or not SpendingMechanic.gets_replacements(state, state.countries[unit.country]):
			continue
		var home: Province = state.provinces[unit.raised_in]
		var here: Province = state.provinces[unit.province()]
		var missing := minf(rules(state).recruits_monthly * StateWorksMechanic.refills(state, here), ArmyMechanic.men_in(state, unit.type) - unit.pop.size)
		if missing < 1.0 or home.owner != unit.country or home.occupier != "" or home.siege_by != "" or state.revolts.has(home.id) \
				or here.owner != unit.country or here.occupier != "" or FortMechanic.is_surrounded(state, unit) or BattleMechanic.in_battle(state, unit):
			continue
		for pop: Pop in home.pops.duplicate():
			if pop.culture != unit.pop.culture or pop.pop_class != unit.pop.pop_class or pop.faith != unit.pop.faith or pop.owner != unit.pop.owner \
					or pop.revolt != 0 or pop.governs or pop.settles != "" or pop.size < missing + state.rules.pops.fewest_move:
				continue
			var before := unit.pop.size
			Looks.join(state, unit.pop, pop, missing)
			unit.pop.absorb(pop, missing)
			var kept := before / unit.pop.size   ## Recruits come with empty hands.
			unit.weapons *= kept
			unit.uniforms *= kept
			for good: String in unit.kit:
				unit.kit[good] *= kept
			break


# --- Words ---

static func name_of(state: GameState, pattern: String) -> String:
	return String(about(state, pattern).name).to_lower()


static func tech_lines(state: GameState, country: Country, tech: String) -> PackedStringArray:
	## What a tech changes for units, with the numbers before and after.
	var lines := PackedStringArray()
	var before := {}   ## Arms -> the pattern before.
	for pattern: String in state.pattern_rules.patterns:
		var entry := about(state, pattern)
		if entry.get("tech", "") == tech:
			if is_outdated(state, country, tech):
				lines.append("Your units already have a better weapon.")
				continue
			var old: Dictionary = before.get(entry.arms, entry)
			for type: String in state.unit_types:
				var kind: Dictionary = state.unit_types[type]
				if kind.get("arms", "") == entry.arms and (not kind.has("tech") or country.techs.has(kind.tech)):
					lines.append("Opens a weapon for %s: %s. Strength of each man %+d%%. %s → %s." % [kind.name, entry.name.to_lower(), roundi((entry.strength / old.strength - 1.0) * 100.0), old.strength, entry.strength])
			if entry.has("horse") and entry.horse != old.horse:
				lines.append("Enemy Horse on open ground, facing men who have it: strength %+d%%. %s → %s." % [roundi((entry.horse / old.horse - 1.0) * 100.0), old.horse, entry.horse])
			if old.get("march", 1.0) != entry.get("march", 1.0):
				lines.append("March time of batteries that have it %+d%%." % roundi((entry.get("march", 1.0) / old.get("march", 1.0) - 1.0) * 100.0))
			for good: String in entry.needs:
				if not old.needs.has(good):
					lines.append("Each unit takes %d %s." % [entry.needs[good] * state.rules.armies.men, state.goods[good].name.to_lower()])
			lines.append("A unit swaps its weapons over %d months, if the goods arrive." % rules(state).swap_months)
		if not entry.has("tech") or country.techs.has(entry.tech) or not before.has(entry.arms):   ## What the nation has now.
			before[entry.arms] = entry
	return lines
