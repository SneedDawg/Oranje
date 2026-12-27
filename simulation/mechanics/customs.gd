class_name CustomMechanic
extends RefCounted
## Old customs: handicaps some countries keep from before the modern age. Each is liked by one estate and lasts
## until the decision end_custom ends it. They are described in data/customs.json.


static func about(state: GameState, custom: String) -> Dictionary:
	return state.customs.customs[custom]


static func add_effects(state: GameState, country: Country, sum: Dictionary) -> void:
	## Adds what its customs do to the effects of the estates. See EstateDeals.effects_of.
	for custom in country.customs:
		var effects: Dictionary = about(state, custom).effects
		for effect: String in effects:
			sum[effect] = sum.get(effect, 0.0) + effects[effect]


static func end(state: GameState, country: Country, custom: String, points: float) -> void:
	if not country.customs.has(custom):
		return
	country.customs.erase(custom)
	country.custom_ended = PoliticsMechanic.months(state)
	country.effects = EstateDeals.effects_of(state, country)
	var estate: String = about(state, custom).estate
	if country.estates.has(estate):
		EstateMechanic.remember(state, country.estates[estate], "You ended a custom: %s" % about(state, custom).name, points)


static func years_since_last(state: GameState, country: Country) -> int:
	## Whole years since it last ended a custom, or -1 if it never did.
	return -1 if country.custom_ended < 0 else (PoliticsMechanic.months(state) - country.custom_ended) / 12


# --- Words ---

static func effect_lines(state: GameState, custom: String) -> PackedStringArray:
	var result := PackedStringArray()
	var effects: Dictionary = about(state, custom).effects
	for effect: String in effects:
		result.append("%s %s by %d%%. 100 → %d." % ["Reduces" if effects[effect] < 0.0 else "Increases", state.customs.words[effect],
			roundi(absf(effects[effect]) * 100.0), roundi((1.0 + effects[effect]) * 100.0)])
	return result


static func ending_lines(state: GameState, country: Country, custom: String) -> PackedStringArray:
	## What changes when it ends.
	var result := PackedStringArray()
	var effects: Dictionary = about(state, custom).effects
	for effect: String in effects:
		var before: float = 1.0 + effects[effect]
		result.append("%s %s by %d%%. %d → 100." % ["Increases" if before < 1.0 else "Reduces", state.customs.words[effect],
			roundi(absf(1.0 / before - 1.0) * 100.0), roundi(before * 100.0)])
	if effects.has("control_reach"):
		var now := _held(country, ControlMechanic.targets_of(state, country))
		var effects_now := country.effects
		country.effects = effects_now.duplicate()
		country.effects.control_reach = country.effects.get("control_reach", 0.0) - effects.control_reach
		var then := _held(country, ControlMechanic.targets_of(state, country))
		country.effects = effects_now
		result.append("Share of its people the state will come to hold: %d%% → %d%%." % [roundi(now * 100.0), roundi(then * 100.0)])
	return result


static func _held(country: Country, targets: Dictionary) -> float:
	var held := 0.0
	var people := 0.0
	for province in country.provinces:
		held += targets[province.id] * province.population()
		people += province.population()
	return held / maxf(people, 1.0)


static func text(state: GameState, custom: String) -> String:
	## The custom in one paragraph, for the State tab and the encyclopedia.
	var entry := about(state, custom)
	return " ".join(PackedStringArray(["%s. %s" % [entry.name, entry.about]]) + effect_lines(state, custom) + PackedStringArray(["The %s want to keep it." % EstateMechanic.name_of(state, entry.estate)]))
