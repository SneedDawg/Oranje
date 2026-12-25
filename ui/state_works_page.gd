class_name StateWorksPage
extends TradePage
## The state's buildings at the top of the Buildings page: the granary, school, courthouse, mission and barracks of the area,
## with their buttons, and a list of everything else the state has built in the province.


func refresh() -> void:
	Style.clear(self)
	var province: Province = state.provinces[province_id]
	if province.owner == "":
		return
	var country: Country = state.countries[province.owner]
	var mine := province.owner == state.player
	add_child(Style.heading("State buildings of the area"))
	add_child(Style.wrapped("One of each serves all %s in the area %s, with %s people." % [
		"your provinces" if mine else "provinces of %s" % country.name, state.areas[province.area].name, Style.number(StateWorksMechanic.people_in(state, country, province.area))]))
	if mine and not province.public_work.is_empty():
		var work := province.public_work
		add_child(Style.wrapped("Being built: %s, %d%% done. %s can begin the next building after that." % [String(PublicWorksMechanic.rules_of(state, work).name).to_lower(), roundi(100.0 * (1.0 - work.labour / work.labour_total)), province.name]))
	_show_granary(country, province, mine)
	for kind in StateWorksMechanic.KINDS:
		_show(country, province, kind, mine)
	var short := StateWorksMechanic.staffed(state, country)
	if mine and short < 0.995:
		add_child(Style.wrapped("Your schools, courthouses and missions have %d%% of their staff, and do that much less. The Estates tab sets how many learned people you pay, under the Clerisy." % roundi(short * 100.0), Style.BAD))
	var others := _others(province)
	add_child(Style.heading("Other state buildings here"))
	add_child(Style.wrapped(Chronicle.join_words(others) + "." if not others.is_empty() else "None. The Roads, Trade and Health pages show what can be built.", Style.TEXT))


func _others(province: Province) -> Array[String]:
	var names: Array[String] = []
	if province.has_seat:
		names.append("Governor's seat")
	if province.harbour > 0:
		names.append(state.public_works.harbours[province.harbour].name)
	if province.defences > 0:
		names.append(FortMechanic.level(state, province).name)
	for kind: String in province.trade_works:
		if not kind in StateWorksMechanic.KINDS:
			names.append(TradeWorksMechanic.rules(state, province, kind).name)
	return names


# --- The granary ---

func _show_granary(country: Country, province: Province, mine: bool) -> void:
	var place := StateWorksMechanic.in_area(state, country, province.area, "granary")
	var levels: Array = state.public_works.granaries
	if place != null:
		var full := FoodMechanic.holds(state, place)
		add_child(Style.wrapped("%s in %s: %s of %s grain. It feeds the area for %.1f months." % [levels[place.granary].name, "this province" if place == province else place.name,
			Style.number(place.state_grain), Style.number(full), place.state_grain / maxf(FoodMechanic.fed_by(state, place), 1.0)], Style.TEXT))
		if mine:
			add_child(Style.wrapped(_what_it_does_now(country, place, full)))
	if not mine or not province.public_work.is_empty() or province.granary + 1 >= levels.size() or place != null and place != province:
		return
	var now: Dictionary = levels[province.granary]
	var next: Dictionary = levels[province.granary + 1]
	var problem := FoodMechanic.problem_with_granary(state, country, province)
	var plan := PublicWorksMechanic.plan(state, province, "granary")
	var button := Style.button("Build %s (about %s coins)" % [String(next.name).to_lower(), Style.number(PublicWorksMechanic.price(state, province, plan))], func() -> void:
		order.emit.call_deferred(func() -> String: return Sounds.play_if_done(Commands.build_granary(state, state.player, province_id), "build_start")))
	button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	button.disabled = problem != ""
	var goods: Array[String] = []
	for good: String in plan.goods:
		goods.append("%s %s" % [Style.number(plan.goods[good]), String(state.goods[good].name).to_lower()])
	var rooms := FoodMechanic.holds(state, province, province.granary + 1)
	var text := "Food the state can keep for the area: %d → %d months, or %s grain." % [int(now.months), int(next.months), Style.number(rooms)]
	text += "\nGrain that spoils in it: %d%% less than in barns." % roundi((1.0 - next.lost_monthly / state.food_rules.stores.lost_monthly) * 100.0)
	text += "\nFilling the new room costs about %s coins at the usual price, over at least %d months." % [Style.number((rooms - FoodMechanic.holds(state, province)) * state.goods.grain.base_price), int(state.food_rules.stores.state_fills_months)]
	var fort: float = FortMechanic.fort_months(state)
	text += "\nFood of a fort in %s %+d%%. %d → %d months." % [province.name, roundi(((fort + next.fort_months) / (fort + now.fort_months) - 1.0) * 100.0), int(fort + now.fort_months), int(fort + next.fort_months)]
	text += "\n%s and %s months of labour. Upkeep %d coins a month." % [Chronicle.join_words(goods), Style.number(plan.labour), next.upkeep]
	button.tooltip_text = text + ("\n" + problem if problem != "" else "")
	add_child(button)
	var best := StateWorksMechanic.best_site(state, country, province.area)
	if place == null and best != null and best != province:
		add_child(Style.wrapped("Suggested place in this area: %s." % best.name))


func _what_it_does_now(country: Country, place: Province, full: float) -> String:
	var rules: Dictionary = state.food_rules.stores
	if place.occupier != "" or place.siege_by != "":
		return "The enemy is there. It feeds nobody outside %s." % place.name
	var market := state.market_at(place)
	var dear := MarketMechanic.dearness(state, market) if market != null else 1.0
	var price := "Grain costs %d%% of its usual price at your market." % roundi(dear * 100.0)
	if dear >= rules.state_sells_above:
		return price + " The granary sells to whoever the barns cannot feed" + (", and gives to those who cannot pay." if country.granary_open else ".")
	if place.state_grain >= full * 0.98:
		return price + " The granary is full."
	if dear > rules.state_buys_below:
		return price + " The granary buys again at %d%% or less." % roundi(rules.state_buys_below * 100.0)
	return price + " The granary buys what the market can spare."


# --- The others ---

func _show(country: Country, province: Province, kind: String, mine: bool) -> void:
	var place := StateWorksMechanic.in_area(state, country, province.area, kind)
	if place != null and place != province:
		add_child(Style.wrapped("%s in %s. %s" % [TradeWorksMechanic.rules(state, place, kind).name, place.name, _does(place, kind, TradeWorksMechanic.rules(state, place, kind))], Style.TEXT))
		return
	super(country, province, kind, mine)


func _does(province: Province, kind: String, now: Dictionary) -> String:
	var country: Country = state.countries[province.owner]
	var filled := StateWorksMechanic.staffed(state, country)
	match kind:
		"school":
			return "It teaches %d%% of the people of the area to read." % roundi(StateWorksMechanic.school_teaches(state, country, province.area, filled) * 100.0)
		"courthouse":
			return "Control in the area %+d points, up to %d%%." % [roundi(now.control * filled * 100.0), roundi(now.most * 100.0)]
		"mission":
			return "People in the area take up the %s %d%% faster. Militancy of other faiths there up to %+.1f." % [FaithMechanic.name_of(state, country.faith), roundi(now.converts * filled * 100.0), now.militancy]
	return "New units from the area are ready %d%% sooner. Recruits for units that stand there %+d%%." % [roundi(-now.musters * 100.0), roundi(now.recruits * 100.0)]


func _change(province: Province, kind: String, _now: Dictionary, next: Dictionary) -> String:
	var country: Country = state.countries[province.owner]
	var text := ""
	match kind:
		"school":
			var more := StateWorksMechanic.school_teaches(state, country, province.area, 1.0)
			text = "People in the area who can read, in the end: %+d points. It takes decades. Readers speed up research and grow conscious sooner." % roundi(more * 100.0)
		"courthouse":
			var before := 0.0
			var after := 0.0
			var people := maxf(StateWorksMechanic.people_in(state, country, province.area), 1.0)
			for place in StateWorksMechanic.land_of(state, country, province.area):
				before += place.control_target * place.population() / people
				after += StateWorksMechanic.with_court(state, place.control_target) * place.population() / people
			if after - before < 0.005:
				text = "Control in the area is %d%%. A courthouse raises it to %d%% at most, so it changes nothing here." % [roundi(before * 100.0), roundi(next.most * 100.0)]
			else:
				text = "Control in the area %+d%%. %d%% → %d%%. More of the tax arrives." % [roundi((after / maxf(before, 0.01) - 1.0) * 100.0), roundi(before * 100.0), roundi(after * 100.0)]
		"mission":
			var yearly: float = state.faith_rules.rules.yearly * FaithMechanic.law_of(state, country).conversion * state.faith_rules.faiths[country.faith].converts * 100.0
			text = "People in the area take up the %s %d%% faster. %.1f%% → %.1f%% a year where nearly everyone follows it.\nMilitancy of people of other faiths there up to %+.1f." % [
				FaithMechanic.name_of(state, country.faith), roundi(next.converts * 100.0), yearly, yearly * (1.0 + next.converts), next.militancy] if country.faith != "" else ""
		"barracks":
			var days: float = state.rules.armies.muster_days * country.effect("muster")
			var men: float = EquipmentMechanic.rules(state).recruits_monthly
			return "Time to muster a unit from the area %d%%. %d → %d days.\nRecruits for a unit that stands there %+d%%. %d → %d men a month." % [roundi(next.musters * 100.0), roundi(days), roundi(days * (1.0 + next.musters)),
				roundi(next.recruits * 100.0), roundi(men), roundi(men * (1.0 + next.recruits))]
	var free := HealthMechanic.scholars(state, country)
	if free < next.staff:
		text += "\nThe state pays too few learned people. With %d of %d staff it does %d%% of that." % [roundi(free), int(next.staff), roundi(100.0 * free / next.staff)]
	return text + "\nIts staff are %d learned people whom the state pays. Those left to teach and inquire: %d → %d." % [int(next.staff), roundi(free), roundi(maxf(0.0, free - next.staff))]
