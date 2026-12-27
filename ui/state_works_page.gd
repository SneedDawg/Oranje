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
	_show_mint(country, province, mine)
	_show_farm(country, province, mine)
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
		if not kind in StateWorksMechanic.KINDS and kind != "mint":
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


# --- The mint ---

func _show_mint(country: Country, province: Province, mine: bool) -> void:
	## Only the capital can have one.
	if country.capital != province.id:
		return
	var stands := province.trade_works.has("mint")
	if not mine and not stands:
		return
	add_child(Style.heading("Mint"))
	var dug: Dictionary = country.minted.get("dug", {})
	var share := roundi(state.mint_rules.fifth * 100.0)
	add_child(Style.wrapped("Your mines dug %s silver and %.1f gold last month." % [Style.number(dug.get("silver", 0.0)), dug.get("gold", 0.0)] if mine else "It coins silver and gold for %s." % country.name, Style.TEXT))
	if not mine:
		return
	super._show(country, province, "mint", mine)
	if not stands:
		return
	if not MintMechanic.has_mint(state, country):
		add_child(Style.wrapped("The enemy is there, so it stands still.", Style.BAD))
		return
	if dug.get("silver", 0.0) <= 0.0:
		add_child(Style.wrapped("You have no working silver mines."))
		return
	var plan := MintMechanic.forecast(state, country)
	add_child(Style.wrapped("The state's %d%% of the silver" % share, Style.TEXT))
	var row := HFlowContainer.new()
	add_child(row)
	row.add_child(_silver_button(country, true, "Coin it (%+d coins)" % roundi(plan.coins - plan.dear), "%s coins a month from the mint.\n%s" % [Style.number(plan.coins), _dear_text(country, plan)]))
	row.add_child(_silver_button(country, false, "Sell it raw (%+d coins)" % roundi(plan.raw), "%s coins a month at today's price of silver. No dear money." % Style.number(plan.raw)))
	if country.coins_silver:
		add_child(Style.wrapped(_dear_text(country, plan), Style.BAD if plan.dear > 0.5 else Style.QUIET))


func _silver_button(country: Country, coins: bool, label: String, tip: String) -> Button:
	var button := Style.small(Style.button(label, func() -> void:
		order.emit.call_deferred(func() -> String: return Commands.coin_silver(state, state.player, coins))))
	button.toggle_mode = true
	button.set_pressed_no_signal(country.coins_silver == coins)
	button.tooltip_text = tip
	return button


func _dear_text(country: Country, plan: Dictionary) -> String:
	## What the coins do to the costs of the state.
	var part: float = MintMechanic.coins_from(state, country, "silver") / maxf(country.minted.get("income", 0.0), 1.0)
	var free := roundi(state.mint_rules.free_share * 100.0)
	if plan.dear < 0.5:
		return "The new silver coins are %.1f%% of what your people earn. Up to %d%% costs nothing." % [part * 100.0, free]
	var costs := MintMechanic.costs(country)
	return "Dear money: the new silver coins are %.1f%% of what your people earn. Each point above %d%% raises state costs by %d%%. Costs %+d%%. %s → %s coins a month." % [
		part * 100.0, free, roundi(state.mint_rules.dear_times), roundi(MintMechanic.dearness(state, country) * 100.0), Style.number(costs), Style.number(costs + plan.dear)]


# --- The farms of the state ---

func _show_farm(country: Country, province: Province, mine: bool) -> void:
	var levels: int = province.slots.get(StateFarmMechanic.JOB, 0)
	var coming := 0
	for project in province.construction:
		if project.job == StateFarmMechanic.JOB:
			coming += int(project.get("levels", 1))
	if not mine and levels == 0:
		return
	add_child(Style.heading("State farm"))
	var workers := province.workers_in(StateFarmMechanic.JOB)
	if levels > 0:
		add_child(Style.wrapped("Workers %s of %s. Last harvest %s grain, for the state granary of the area first.\nWages last month: %s coins. Grain sold: %s coins. Result: %+d coins." % [
			Style.number(workers), Style.number(StateFarmMechanic.places(state, province)), Style.number(province.farm_grown),
			Style.number(province.farm_wages), Style.number(province.farm_sales), roundi(province.farm_sales - province.farm_wages)], Style.TEXT))
	elif coming == 0:
		add_child(Style.wrapped("The state clears land, hires labourers and keeps the grain. A state farm grows less than farmers do and often loses money."))
	if coming > 0:
		add_child(Style.wrapped("Being built: places for %s workers." % Style.number(coming * state.rules.pops.normal_size)))
	if not mine:
		return
	var buttons := HBoxContainer.new()
	for count: int in [1, int(StateFarmMechanic.rules(state).most_levels)]:
		buttons.add_child(_farm_button(country, province, count))
	if levels > 0:
		var shut := Style.small(Style.button("Close 100 places", func() -> void:
			order.emit.call_deferred(func() -> String: return Commands.close_state_farm(state, state.player, province_id))))
		shut.tooltip_text = "Places on the state farm %s → %s. The land becomes ordinary fields that anyone can farm." % [Style.number(levels * state.rules.pops.normal_size), Style.number((levels - 1) * state.rules.pops.normal_size)]
		buttons.add_child(shut)
	add_child(buttons)


func _farm_button(country: Country, province: Province, count: int) -> Button:
	var people: float = count * state.rules.pops.normal_size
	var cost := BuildingMechanic.cost(state, StateFarmMechanic.JOB, country) * count
	var button := Style.small(Style.button("+%d places (%s)" % [int(people), Style.number(cost)], func() -> void:
		order.emit.call_deferred(func() -> String: return Sounds.play_if_done(Commands.build_state_farm(state, state.player, province_id, count), "build_start"))))
	var problem := StateFarmMechanic.problem(state, country, province, count)
	button.disabled = problem != "" or country.treasury < cost
	var grain := StateFarmMechanic.yearly(state, province, people) / 12.0
	var wages := people * StateFarmMechanic.wage(state, province, MarketMechanic.needs_at(state, province, state.jobs[StateFarmMechanic.JOB]["class"]))
	var worth := grain * MarketMechanic.price_for_makers(state, province, "grain")
	var farmer: float = WorkMechanic.made_by(country, state.jobs.grain_farm)
	var hand: float = WorkMechanic.made_by(country, state.jobs[StateFarmMechanic.JOB])
	var text := "Grain grown here %+d a month in an average year. It feeds %d people." % [roundi(grain), roundi(grain)]
	text += "\nGrain from each worker %d%% next to a farmer. %.2f → %.2f a month." % [roundi((hand / farmer - 1.0) * 100.0), farmer, hand]
	text += "\nWages %d coins a month. The grain is worth %d at today's price. Result: %+d coins a month." % [roundi(wages), roundi(worth), roundi(worth - wages)]
	text += "\nThe grain fills the state granary of the area first, and the rest is sold." if not FoodMechanic.granaries_for(state, province).is_empty() else "\nThis area has no state granary, so all of the grain is sold."
	text += "\nLabourers without work here: %d. Places nobody takes grow nothing and cost no wages. Open land for %s workers." % [roundi(WorkMechanic.jobless(state, province, "labourers")), Style.number(StateFarmMechanic.open_land(state, province))]
	text += "\nReady in %d months." % roundi(BuildingMechanic.days(state, StateFarmMechanic.JOB) / 30.4)
	button.tooltip_text = text + ("\n" + problem if problem != "" else "")
	return button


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
		"mint":
			var gold := MintMechanic.coins_from(state, country, "gold")
			return "It takes %d%% of the silver and gold your mines dig, out of the rent on the mines.%s" % [roundi(state.mint_rules.fifth * 100.0), " Gold brought %s coins last month." % Style.number(gold) if gold > 0.0 else ""]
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
	if kind == "mint":
		var plan := MintMechanic.forecast(state, country)
		return "The state takes %d%% of the silver and gold your mines dig, out of the rent on the mines.\nSilver now: %d coins a month if you coin it, less %d of dear money, or %d if you sell it raw.\nGold now: %d coins a month. If the capital falls, the mint is lost." % [
			roundi(state.mint_rules.fifth * 100.0), roundi(plan.coins), roundi(plan.dear), roundi(plan.raw), roundi(MintMechanic.coins_from(state, country, "gold"))]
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
