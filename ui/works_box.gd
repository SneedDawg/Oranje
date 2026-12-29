class_name WorksBox
extends VBoxContainer
## The works of a province: a table with one row for each building that stands, the details of the one the player chose,
## and what else can be built. Orders go out through the "order" signal. Buttons are kept between refreshes so that they
## never vanish under the mouse.

signal order(action: Callable)

var state: GameState
var province_id := ""
var chosen := ""       ## The building whose details are shown. Kept when the player looks at another province.
var _rows := {}        ## Building -> its controls in the table.
var _offers := {}      ## Building -> its controls among those not built yet.
var _owners := {}      ## Payer -> the controls of its stake in the chosen building.
var _owned := ""       ## The building _owners belongs to.
var _table := GridContainer.new()
var _nothing := Style.wrapped("No works or mines stand here.")
var _details := VBoxContainer.new()
var _title := Style.heading("")
var _facts := GridContainer.new()
var _warning := Style.wrapped("", Style.BAD)
var _coming := Style.wrapped("", Style.ACCENT)   ## Levels and methods being built.
var _shafts: Button
var _enlarge: Button   ## Several levels at once. One level is built from the table.
var _fixed := Style.wrapped("", Style.ACCENT)
var _choices := HBoxContainer.new()
var _picker := OptionButton.new()
var _hold := CheckBox.new()
var _stakes := GridContainer.new()
var _better := GridContainer.new()
var _better_note := Style.wrapped("")
var _pay: Button
var _offers_title := Style.heading("Not built yet")
var _offers_table := GridContainer.new()


func _init() -> void:
	_table.columns = 6
	Style.ledger(_table)
	_facts.columns = 2
	Style.ledger(_facts, false)
	_stakes.columns = 4
	Style.ledger(_stakes)
	_better.columns = 4
	Style.ledger(_better)
	_offers_table.columns = 3
	Style.ledger(_offers_table, false)
	add_child(Style.heading("Works and mines"))
	for part: Control in [_nothing, _table, _details, _offers_title, _offers_table]:
		add_child(part)
	_picker.focus_mode = Control.FOCUS_NONE
	_picker.tooltip_text = "Fix the material this building uses. The choice stays until you change it or lose the province."
	_picker.item_selected.connect(func(index: int) -> void:
		var site := chosen
		var material: String = _picker.get_item_metadata(index)
		order.emit(func() -> String: return Commands.set_material(state, state.player, province_id, site, material)))
	_hold.focus_mode = Control.FOCUS_NONE
	_hold.text = "Lock production method"
	_hold.tooltip_text = "Merchants will not pay for a better production method here."
	_hold.toggled.connect(func(on: bool) -> void:
		var site := chosen
		order.emit(func() -> String: return Commands.hold_method(state, state.player, province_id, site, on)))
	_choices.add_child(Style.small(_picker))
	_choices.add_child(_hold)
	_pay = Style.small(Style.button("", func() -> void:
		var site := chosen
		order.emit(func() -> String: return Sounds.play_if_done(Commands.improve_works(state, state.player, province_id, site), "build_start"))))
	_pay.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_enlarge = _build_button(func() -> String: return chosen, _most_levels)
	_enlarge.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_shafts = Style.small(Style.button("", func() -> void:
		var site := chosen
		order.emit(func() -> String: return Sounds.play_if_done(Commands.sink_shafts(state, state.player, province_id, site), "build_start"))))
	_shafts.size_flags_horizontal = SIZE_SHRINK_BEGIN
	for part: Control in [_title, _facts, _warning, _coming, _enlarge, _shafts, _choices, _fixed, _stakes, _better, _better_note, _pay]:
		_details.add_child(part)


func begin(game: GameState, province: String) -> void:
	state = game
	province_id = province
	_rows.clear()
	_offers.clear()
	_owned = ""
	Style.clear(_table)
	Style.clear(_offers_table)
	var titles := {"Building": "Choose a building to see its details below", "Level": "Each level has places for %d workers" % int(state.rules.pops.normal_size),
		"Workers": "People at work, and places for them", "Pay": "Coins each worker earns a month", "Profit": "Coins the owners received last month", "": ""}
	for title: String in titles:
		_table.add_child(_heading(title, titles[title]))
	for site: String in state.jobs:
		if WorksOwnerMechanic.has_owners(state, site) and not state.jobs[site].has("needs_way"):
			_add_row(site)
			_add_offer(site)


static func _heading(title: String, about: String) -> Label:
	var node := Style.label(title)
	node.tooltip_text = about
	node.mouse_filter = Control.MOUSE_FILTER_PASS
	return node


func _most_levels(site: String) -> int:
	## As many as can be begun at once here.
	return maxi(1, Commands.most_levels(state, state.provinces[province_id], site))


static func _one(_site: String) -> int:
	return 1


func _build_button(site_of: Callable, levels_of: Callable) -> Button:
	return Style.small(Style.button("", func() -> void:
		var site: String = site_of.call()
		var levels: int = levels_of.call(site)
		order.emit(func() -> String: return Sounds.play_if_done(Commands.build(state, state.player, province_id, site, levels), "build_start"))))


func _add_row(site: String) -> void:
	var name := Style.small(Style.button(MethodMechanic.building_name(state, site), func() -> void:
		chosen = site
		refresh()))
	name.toggle_mode = true
	name.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name.tooltip_text = _recipes(site)
	var row := {"name": name, "level": Style.label(""), "workers": Style.label(""), "pay": Style.label(""), "profit": Style.label(""),
		"build": _build_button(func() -> String: return site, _one)}
	for cell: Control in row.values():
		_table.add_child(cell)
	_rows[site] = row


func _add_offer(site: String) -> void:
	var name := Style.label(MethodMechanic.building_name(state, site))
	name.tooltip_text = _recipes(site)
	name.mouse_filter = Control.MOUSE_FILTER_STOP
	var row := {"name": name, "note": Style.wrapped(""), "buttons": HBoxContainer.new()}
	row.note.size_flags_horizontal = SIZE_EXPAND_FILL   ## Long lists of goods take a second line.
	row.buttons.add_theme_constant_override("separation", 4)
	for cell: Control in row.values():
		_offers_table.add_child(cell)
	name.size_flags_horizontal = SIZE_FILL   ## The goods take the spare room.
	row.one = _build_button(func() -> String: return site, _one)
	row.many = _build_button(func() -> String: return site, _most_levels)
	row.buttons.add_child(row.one)
	row.buttons.add_child(row.many)
	for button: Button in [row.one, row.many]:
		button.size_flags_vertical = SIZE_SHRINK_CENTER
	_offers[site] = row


func _materials(province: Province, site: String) -> String:
	## What the building works with, for example "timber or coal".
	var ways: Array[String] = []
	for job in MethodMechanic.open_jobs(state, province, site):
		var goods: Array = state.jobs[job].uses.keys().map(func(good: String) -> String: return String(state.goods[good].name).to_lower())
		if not Chronicle.join_words(goods) in ways:
			ways.append(Chronicle.join_words(goods))
	var words := " or ".join(ways)
	return words.left(1).to_upper() + words.substr(1) + _from_area(province, site)


func _from_area(province: Province, site: String) -> String:
	## For works not built yet: which materials their own area or province makes, plus river waterpower.
	var parts: Array[String] = []
	var local_best := 0.0
	for job in MethodMechanic.open_jobs(state, province, site):
		local_best = maxf(local_best, NearbyMechanic.local_bonus(state, province, state.jobs[job].uses) - 1.0)
		for good: String in state.jobs[job].uses:
			var share := roundi(province.near.get(good, 0.0) * 100.0)
			var words := "%s %d%%" % [String(state.goods[good].name).to_lower(), share]
			if share > 0 and not words in parts:
				parts.append(words)
	var notes: Array[String] = []
	if not parts.is_empty():
		notes.append("From this area: " + ", ".join(parts))
	if local_best >= 0.01:
		notes.append("On-site inputs +%d%%" % roundi(local_best * 100.0))
	var rpower := WaterMechanic.river_power_bonus(state, province, site)
	if rpower >= 0.01:
		notes.append("River waterpower +%d%%" % roundi(rpower * 100.0))
	return "" if notes.is_empty() else ". " + ". ".join(notes)


func _recipes(site: String) -> String:
	var lines: Array[String] = []
	for job in MethodMechanic.jobs_of(state, site):
		var entry: Dictionary = state.jobs[job]
		var uses: Array[String] = []
		for good: String in entry.uses:
			uses.append("%s %s" % [entry.uses[good], String(state.goods[good].name).to_lower()])
		var pace := MethodMechanic.first_pace(state, site)
		for good: String in entry.uses if pace != 1.0 else {}:
			uses[entry.uses.keys().find(good)] = "%s %s" % [entry.uses[good] * pace, String(state.goods[good].name).to_lower()]
		lines.append("%s each worker makes %s %s a month from %s." % ["By hand," if pace == 1.0 else entry.name + ":", entry.amount * pace, String(state.goods[entry.makes].name).to_lower(), " and ".join(uses)])
	return "\n".join(lines)


func refresh() -> void:
	var province: Province = state.provinces[province_id]
	if province.owner == "":
		return
	var mine := province.owner == state.player
	var country: Country = state.countries[province.owner]
	var standing: Array[String] = []
	var offered := false
	for site: String in _rows:
		var stands: bool = province.slots.get(site, 0) > 0
		var can_build: bool = mine and Commands.can_build(state, province, site)
		var coming := _levels_coming(province, site)
		if stands:
			standing.append(site)
			_show_row(country, province, site, can_build, coming)
		for cell: Control in _rows[site].values():
			cell.visible = stands
		var offer: Dictionary = _offers[site]
		## Why works that begin with machines have to wait, once the nation knows the trade.
		var wait := MethodMechanic.problem_with_start(state, country, province, site) if mine and WorkMechanic.is_open(state, country, state.jobs[site]) else ""
		_rows[site].name.text = MethodMechanic.building_name(state, site, province)
		offer.name.text = MethodMechanic.building_name(state, site, province)
		var shown: bool = not stands and (can_build or coming.levels > 0 or wait != "")
		offered = offered or shown
		for part: String in ["name", "note", "buttons"]:
			offer[part].visible = shown
		if shown:
			offer.note.text = "Ready in %d days" % coming.days if coming.levels > 0 else wait if wait != "" else _materials(province, site)
			_show_build(offer.one, country, province, site, 1, can_build)
			_show_build(offer.many, country, province, site, _most_levels(site), can_build and _most_levels(site) > 1)
	_nothing.visible = standing.is_empty()
	_table.visible = not standing.is_empty()
	_offers_title.visible = offered
	_offers_table.visible = offered
	_details.visible = not standing.is_empty()
	if standing.is_empty():
		return
	var site := chosen if chosen in standing else standing[0]
	chosen = site
	for other: String in _rows:
		_rows[other].name.set_pressed_no_signal(other == site)
	_title.text = "%s, level %d" % [MethodMechanic.building_name(state, site, province), province.slots[site]]
	_show_facts(province, site)
	_show_coming(province, site)
	var can_build: bool = mine and Commands.can_build(state, province, site)
	_enlarge.visible = can_build and _most_levels(site) > 1
	_show_build(_enlarge, country, province, site, _most_levels(site), can_build)
	_show_shafts(country, province, site, mine)
	_show_orders(province, site, mine)
	_show_stakes(country, province, site, mine)
	_show_better(country, province, site, mine)


static func _levels_coming(province: Province, site: String) -> Dictionary:
	## How many levels are being built, and the days until the first are ready.
	var found := {"levels": 0, "days": 0}
	for project in province.construction:
		if project.job == site and not project.has("method") and not project.has("shafts"):
			found.days = project.days_left if found.levels == 0 else mini(found.days, project.days_left)
			found.levels += int(project.get("levels", 1))
	return found


func _people(province: Province, site: String) -> float:
	var people := 0.0
	for job in MethodMechanic.jobs_of(state, site):
		people += province.workers_in(job)
	return people


func _pay_text(province: Province, site: String) -> String:
	## What a worker here earns on average, or "" while nobody works here.
	var people := _people(province, site)
	var pay := 0.0
	for job in MethodMechanic.jobs_of(state, site):
		pay += province.workers_in(job) * WorkMechanic.pay_for(state, province, job)
	return "%.2f" % (pay / people) if people > 0.0 else ""


func _show_row(country: Country, province: Province, site: String, can_build: bool, coming: Dictionary) -> void:
	var row: Dictionary = _rows[site]
	row.level.text = str(province.slots[site]) + (" (+%d)" % coming.levels if coming.levels > 0 else "")
	row.workers.text = "%s / %s" % [Style.number(_people(province, site)), Style.number(WorkMechanic.places(state, province, site))]
	row.pay.text = _pay_text(province, site)
	row.profit.text = Style.number(province.trades.get(site, {}).get("received", 0.0))
	_show_build(row.build, country, province, site, 1, can_build)


func _show_build(button: Button, country: Country, province: Province, site: String, levels: int, can_build: bool) -> void:
	## The button keeps its cell in the table when nothing can be built.
	button.modulate.a = 1.0 if can_build else 0.0
	button.mouse_filter = Control.MOUSE_FILTER_STOP if can_build else Control.MOUSE_FILTER_IGNORE
	if not can_build:
		button.text = ""
		button.disabled = true
		return
	var price := BuildingMechanic.total(state, site, country, province, levels)
	button.text = "+%d%s (%s)" % [levels, " levels" if button == _enlarge else "", Style.number(price)]
	button.disabled = country.treasury < price
	button.tooltip_text = _bigger(province, site, levels) + _short_of(country, price)


static func _short_of(country: Country, price: float) -> String:
	return "\nThe treasury has %s of %s coins." % [Style.number(country.treasury), Style.number(price)] if country.treasury < price else ""


func _show_facts(province: Province, site: String) -> void:
	Style.clear(_facts)
	var trade: Dictionary = province.trades.get(site, {})
	var method := MethodMechanic.method_of(state, province, site)
	if MineMechanic.is_mine(state, site):
		_show_ground(province, site)
	else:
		_fact("Production method", MethodMechanic.name_of(state, method, site))
	if state.jobs[site].get("harbour", false):
		_fact("Places the harbour can serve", Style.number(FishingMechanic.harbour_room(state, province) * state.rules.pops.normal_size))
	var people := _people(province, site)
	var shares: Array[String] = []
	var jobs := MethodMechanic.jobs_of(state, site)
	for job in jobs:
		if jobs.size() > 1 and province.workers_in(job) > 0.0:
			shares.append("%s %d%%" % [MethodMechanic.material(state, job), roundi(100.0 * province.workers_in(job) / people)])
	if not shares.is_empty():
		var words := ", ".join(shares)
		_fact("Curing" if state.jobs[site].get("harbour", false) else "Material", words.left(1).to_upper() + words.substr(1))
	_show_busy(province, site)
	_show_area(province, site, people)
	var size := roundi((MethodMechanic.size_gain(state, province, site) - 1.0) * 100.0)
	if size > 0:
		_fact("Output and material for each worker from size", "+%d%%" % size)
	if method == "machines":
		_fact("The machines run on", {"mills": "Great mills", "fuel": "Fuel"}.get(MethodMechanic.power(state, province, site), "Nothing. They stand still."))
	_warning.visible = trade.get("supplied", 1.0) < 0.95
	if _warning.visible:
		_warning.text = "Only %d%% of the tools and fuel they need could be bought last month. The gain from the method and the owners' share fall by as much." % roundi(trade.supplied * 100.0)


func _show_busy(province: Province, site: String) -> void:
	## How busy the market keeps works of this kind.
	var market: Market = state.markets.get(province.market)
	var good: String = state.jobs[site].makes
	if market == null or market.can_make.get(good, 0.0) <= 0.0:
		return
	_fact("Busy", "%d%% (%s: %s ordered, %s possible)" % [roundi(OrdersMechanic.busy(market, good) * 100.0), state.goods[good].name.to_lower(),
		Style.number(market.orders[good]), Style.number(market.can_make[good])])


func _show_ground(province: Province, site: String) -> void:
	## What kind of deposit it is, and who gets the royalty.
	var kind := MineMechanic.deposit(state, province, site)
	var hundred: float = state.rules.pops.normal_size
	_fact("Deposit", String(kind.name))
	_fact("People it has room for before places get expensive", Style.number(MineMechanic.size(state, province, site) * hundred))
	if kind.has("deep"):
		_fact("Deep shafts", "Open" if province.deep_shafts.has(site) else "None")
	var fifth := MintMechanic.fifth(state, province, site)
	var royalty := MineMechanic.royalty(state, province, site)
	if fifth > 0.0:
		_fact("The mint's share", "%d%%" % roundi(fifth * 100.0))
	elif royalty > 0.0:
		var to_state: bool = state.laws.mining[state.countries[province.owner].mining_law].royalty_to == "state"
		_fact("Royalty to the %s" % ("state" if to_state else "owners of the land"), "%d%%" % roundi(royalty * 100.0))


func _show_shafts(country: Country, province: Province, site: String, mine: bool) -> void:
	_shafts.visible = mine and MineMechanic.is_mine(state, site) and MineMechanic.can_go_deep(state, province, site)
	if not _shafts.visible:
		return
	var price := MineMechanic.shaft_price(state, country, province, site)
	var problem := MineMechanic.problem_with_shafts(state, country, province, site)
	var hundred: float = state.rules.pops.normal_size
	var kind := MineMechanic.deposit(state, province, site)
	_shafts.text = "Sink deep shafts (%s)" % Style.number(price)
	_shafts.disabled = problem != "" or country.treasury < price
	_shafts.tooltip_text = problem if problem != "" else "People it has room for before places get expensive: %s → %s. Ready in %d months. The state gets a stake as large as the price.%s" % [
		Style.number(kind.size * hundred), Style.number(kind.deep * hundred), roundi(kind.days / 30.4), _short_of(country, price)]


func _show_area(province: Province, site: String, people: float) -> void:
	## How much of the material is made in this area, and what that takes off its cost.
	var share := 0.0
	var before := 0.0
	var saved := 0.0
	for job in MethodMechanic.jobs_of(state, site):
		var workers := province.workers_in(job)
		share += workers * NearbyMechanic.share_of(province, state.jobs[job].uses)
		before += workers * MarketMechanic.cost_at(state, province, state.jobs[job].uses)
		saved += workers * NearbyMechanic.saving(state, province, state.jobs[job].uses)
	if people <= 0.0 or before <= 0.0:
		return
	_fact("Material from this area", "%d%%" % roundi(share / people * 100.0))
	if saved / before >= 0.005:
		_fact("Cost of material for each worker", "-%d%%. %.2f → %.2f" % [roundi(saved / before * 100.0), before / people, (before - saved) / people])


func _fact(title: String, value: String) -> void:
	_facts.add_child(Style.label(title, Style.QUIET))
	_facts.add_child(Style.label(value))


func _show_coming(province: Province, site: String) -> void:
	var lines: Array[String] = []
	for project in province.construction:
		if project.job != site:
			continue
		var what := "Deep shafts" if project.has("shafts") else MethodMechanic.name_of(state, project.method, site) if project.has("method") else "+%d level%s" % [project.get("levels", 1), "s" if project.get("levels", 1) > 1 else ""]
		lines.append("%s: ready in %d days, paid for by %s." % [what, project.days_left, _owner_name(project.get("payer", WorksOwnerMechanic.STATE))])
		if not project.get("goods", {}).is_empty():
			lines[-1] += " Still to be delivered: %s." % _goods_words(project.goods)
	_coming.text = "\n".join(lines)
	_coming.visible = not lines.is_empty()


func _bigger(province: Province, site: String, levels: int) -> String:
	var now: int = province.slots.get(site, 0)
	var hundred := int(state.rules.pops.normal_size)
	var text := "Level %d → %d. Places %d → %d." % [now, now + levels, now * hundred, (now + levels) * hundred]
	var before := roundi((MethodMechanic.size_gain(state, province, site) - 1.0) * 100.0)
	var after := roundi((MethodMechanic.size_gain(state, province, site, now + levels) - 1.0) * 100.0)
	if after != before:
		text += "\nOutput and material for each worker from size: +%d%% → +%d%%." % [before, after]
	text += _goods_line(MethodMechanic.goods_for(state, site, MethodMechanic.method_of(state, province, site), levels))
	return text + "\nReady in %d months. The state owns what it pays for." % roundi(BuildingMechanic.days(state, site) / 30.4)


func _goods_words(goods: Dictionary) -> String:
	var parts: Array[String] = []
	for good: String in goods:
		parts.append("%d %s" % [ceili(goods[good]), String(state.goods[good].name).to_lower()])
	return Chronicle.join_words(parts)


func _goods_line(goods: Dictionary) -> String:
	return "" if goods.is_empty() else "\nTakes %s from the market, which the price includes. The work finishes once all of it has arrived." % _goods_words(goods)


func _owner_name(payer: String) -> String:
	var name := WorksOwnerMechanic.name_of(state, payer)
	return name if payer == WorksOwnerMechanic.STATE or WorksOwnerMechanic.home_of(payer) != "" else "the " + name


func _show_stakes(country: Country, province: Province, site: String, mine: bool) -> void:
	## One row for each owner, with what the state can do about its stake.
	var shares := WorksOwnerMechanic.stakes(province, site)
	_stakes.visible = not shares.is_empty()
	if _owned != site or _owners.keys() != shares.keys():
		_owned = site
		_owners = {}
		Style.clear(_stakes)
		for title: String in ["Owners", "Stake", "Profit", ""]:
			_stakes.add_child(_heading(title, "Owners receive a share of the earnings, by their stakes" if title == "Owners" else ("Coins received last month" if title == "Profit" else "")))
		for payer: String in shares:
			_owners[payer] = _add_stake(site, payer)
	if not shares.is_empty():
		_stakes.get_child(0).text = "Owners (%d%% of earnings)" % roundi(MethodMechanic.owner_share(state, province, site) * 100.0)
	for payer: String in shares:
		var parts: Dictionary = _owners[payer]
		var name := WorksOwnerMechanic.name_of(state, payer)
		parts.name.text = name.left(1).to_upper() + name.substr(1)
		parts.stake.text = "%d%%" % roundi(shares[payer] * 100.0)
		parts.profit.text = Style.number(province.trades[site].received * shares[payer])
		parts.trade.visible = mine
		parts.seize.visible = mine and payer != WorksOwnerMechanic.STATE
		if not mine:
			continue
		var price := WorksOwnerMechanic.price(state, country, province, site, payer)
		if payer == WorksOwnerMechanic.STATE:
			var problem := Commands.problem_with_selling(state, state.player, province_id, site)
			var share := WorksOwnerMechanic.buyers_share(state, country, province, site)
			parts.trade.visible = not state.jobs[site].get("state_only", false)
			parts.trade.text = "Sell (%s)" % Style.number(price * share) if problem == "" else "Sell"
			parts.trade.disabled = problem != ""
			parts.trade.tooltip_text = problem if problem != "" else "Your merchants pay %s coins from their purse. The state's stake %d%% → %d%%.%s" % [Style.number(price * share),
				roundi(shares[payer] * 100.0), roundi(shares[payer] * (1.0 - share) * 100.0), " They cannot pay for all of it." if share < 1.0 else ""]
			continue
		parts.trade.text = "Buy out (%s)" % Style.number(price)
		parts.trade.disabled = country.treasury < price
		parts.trade.tooltip_text = "The state's stake %d%% → %d%%. The price is %d years of usual profit.%s" % [roundi(shares.get(WorksOwnerMechanic.STATE, 0.0) * 100.0),
			roundi((shares.get(WorksOwnerMechanic.STATE, 0.0) + shares[payer]) * 100.0), int(WorksOwnerMechanic.rules(state).price_years), _short_of(country, price)]
		parts.seize.text = "Confirm: seize" if parts.sure else "Seize"
		parts.seize.tooltip_text = _seizing(country, province, site, payer)


func _add_stake(site: String, payer: String) -> Dictionary:
	var parts := {"sure": false, "name": Style.label(""), "stake": Style.label(""), "profit": Style.label("")}
	parts.trade = Style.small(Style.button("", func() -> void:
		order.emit(func() -> String:
			if payer == WorksOwnerMechanic.STATE:
				return Commands.sell_works(state, state.player, province_id, site)
			return Commands.buy_out_works(state, state.player, province_id, site, payer))))
	parts.seize = Style.small(Style.button("Seize", func() -> void:   ## The first press only asks.
		if not parts.sure:
			parts.sure = true
			refresh()
			return
		parts.sure = false
		order.emit(func() -> String: return Commands.seize_works(state, state.player, province_id, site, payer))))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 4)
	buttons.add_child(parts.trade)
	buttons.add_child(parts.seize)
	for cell: Control in [parts.name, parts.stake, parts.profit, buttons]:
		_stakes.add_child(cell)
	return parts


func _seizing(country: Country, province: Province, site: String, payer: String) -> String:
	var rules := WorksOwnerMechanic.rules(state)
	var home := WorksOwnerMechanic.home_of(payer)
	var text := "The state takes this stake without paying."
	if home != "":
		text += " %s thinks %d less of you and has a just cause for war." % [state.countries[home].name, int(rules.seized_standing)]
	else:
		text += " Satisfaction of the %s %+.1f." % [EstateMechanic.name_of(state, payer), WorksOwnerMechanic.anger(state, country, province, site, payer)]
	return text + " Nobody but the state builds works in your nation for %d years." % int(rules.seized_years)


func _show_orders(province: Province, site: String, mine: bool) -> void:
	var fixed := MethodMechanic.order(province, site)
	var material: String = fixed.get("material", "")
	var open := MethodMechanic.open_jobs(state, province, site)
	var words: Array[String] = []
	if material != "":
		var best := material
		for job in open:
			if WorkMechanic.pay_for(state, province, job) > WorkMechanic.pay_for(state, province, best):
				best = job
		var text := "Fixed by you: only %s." % MethodMechanic.material(state, material)
		if best != material:
			var now := WorkMechanic.pay_for(state, province, material)
			var then := WorkMechanic.pay_for(state, province, best)
			text += " With %s, workers would earn%s. %.2f → %.2f a month." % [MethodMechanic.material(state, best),
				" %+d%%" % roundi((then / now - 1.0) * 100.0) if now > 0.0 else " more", now, then]
		words.append(text)
	if fixed.get("hold", false):
		words.append("Production method locked by you.")
	_fixed.text = "\n".join(words)
	_fixed.visible = not words.is_empty()
	_picker.visible = open.size() > 1
	var options := {"": "Curing: most profitable" if state.jobs[site].get("harbour", false) else "Material: most profitable"}
	for job in open:
		options[job] = "Only %s" % MethodMechanic.material(state, job)
	var listed := range(_picker.item_count).map(func(i: int) -> String: return _picker.get_item_metadata(i))
	if listed != options.keys():
		_picker.clear()
		for job: String in options:
			_picker.add_item(options[job])
			_picker.set_item_metadata(_picker.item_count - 1, job)
	var chosen := options.keys().find(material)
	if _picker.selected != chosen:
		_picker.select(chosen)
	_hold.visible = fixed.get("hold", false) or (MethodMechanic.next(state, province, site) != "" and province.slots[site] * state.rules.pops.normal_size >= MethodMechanic.about(state, MethodMechanic.next(state, province, site)).places)
	_hold.set_pressed_no_signal(fixed.get("hold", false))
	_choices.visible = mine and (_picker.visible or _hold.visible)


func _show_better(country: Country, province: Province, site: String, mine: bool) -> void:
	## The next working method: what it changes, now and after.
	var method := MethodMechanic.next(state, province, site)
	var wanted := mine and method != "" and MethodMechanic.under_way(province, site).is_empty()
	var problem := MethodMechanic.problem(state, country, province, site) if wanted else ""
	_better_note.visible = wanted
	_better.visible = wanted and problem == ""
	_pay.visible = _better.visible
	if not wanted:
		return
	if problem != "":
		_better_note.text = problem
		return
	var price := MethodMechanic.price(state, country, province, site, method)
	var about := MethodMechanic.about(state, method)
	Style.clear(_better)
	for title: String in [MethodMechanic.name_of(state, method, site), "Change", "Now", "After"]:
		_better.add_child(Style.label(title))
	if _people(province, site) > 0.0:
		var now := MethodMechanic.forecast(state, province, site, MethodMechanic.method_now(state, province, site))
		var then := MethodMechanic.forecast(state, province, site, method)
		_change("%s made a month" % state.goods[state.jobs[site].makes].name, now.made, then.made, 1)
		_change("Material used a month", now.used, then.used, 0)
		_change("Pay of a worker", now.worker, then.worker, 1, "%.2f")
		var stakes := WorksOwnerMechanic.stakes(province, site)
		var paid := 0.0
		for coins: float in province.trades.get(site, {}).get("owned", {}).values():
			paid += coins
		var before: float = stakes.get(WorksOwnerMechanic.STATE, 0.0)
		var after := (paid * before + price) / maxf(paid + price, 1.0)
		_change_in_share("Owners' share of earnings", MethodMechanic.owner_share(state, province, site), about.owner, 0)
		_change_in_share("The state's stake", before, after, 1)
		_change("Profit of the state a month", now.owner * before, then.owner * after, 1)
	else:
		_better.visible = false
	_better_note.text = ("Nobody works here, so its effect cannot be forecast. " if not _better.visible else "") + "Ready in %d months." % roundi(about.days / 30.4) \
		+ _goods_line(MethodMechanic.goods_for(state, site, method, province.slots.get(site, 0)))
	_pay.text = "%s (%s)" % [MethodMechanic.name_of(state, method, site), Style.number(price)]
	_pay.disabled = country.treasury < price
	_pay.tooltip_text = "The state pays for this and receives a stake in return." + _short_of(country, price)


func _change(title: String, now: float, then: float, good: int, figure := "") -> void:
	## good: 1 if more is better for the player, 0 if it is neither good nor bad.
	var change := "%s%%" % Style.signed((then / now - 1.0) * 100.0) if now > 0.005 else Style.signed(then - now)
	var write := func(value: float) -> String: return Style.number(value) if figure == "" else figure % value
	_change_row(title, change, write.call(now), write.call(then), (then - now) * good)


func _change_in_share(title: String, now: float, then: float, good: int) -> void:
	_change_row(title, "%s%%" % Style.signed((then - now) * 100.0), "%d%%" % roundi(now * 100.0), "%d%%" % roundi(then * 100.0), (then - now) * good)


func _change_row(title: String, change: String, now: String, then: String, better: float) -> void:
	_better.add_child(Style.label(title))
	_better.add_child(Style.label(change, Style.GOOD if better > 0.0001 else (Style.BAD if better < -0.0001 else Style.TEXT)))
	_better.add_child(Style.label(now))
	_better.add_child(Style.label(then))
