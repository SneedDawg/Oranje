class_name WorksBox
extends VBoxContainer
## The works of a province: one entry for each building, with its level, working method, materials and owners. Orders go out
## through the "order" signal. Entries are kept between refreshes so that buttons never vanish under the mouse.

signal order(action: Callable)

var state: GameState
var province_id := ""
var _rows := {}   ## Building -> its controls.


func begin(game: GameState, province: String) -> void:
	state = game
	province_id = province
	_rows.clear()
	Style.clear(self)
	add_child(Style.heading("Works"))
	for site: String in state.jobs:
		if state.jobs[site].building == "works" and not state.jobs[site].has("shares"):
			_add_entry(site)


func _add_entry(site: String) -> void:
	var box := VBoxContainer.new()
	var top := HBoxContainer.new()
	var title := Style.label(MethodMechanic.building_name(state, site))
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	title.tooltip_text = _recipes(site)
	var workers := Style.label("")
	var build := {}   ## Levels -> its button.
	for part: Control in [title, workers]:
		top.add_child(part)
	for levels: int in [1, int(state.method_rules.owners.most_levels)]:
		build[levels] = Style.small(Style.button("", func() -> void:
			order.emit(func() -> String: return Sounds.play_if_done(Commands.build(state, state.player, province_id, site, levels), "build_start"))))
		top.add_child(build[levels])
	box.add_child(top)
	var about := Style.wrapped("", Style.TEXT)
	var stakes := VBoxContainer.new()
	var fixed := Style.wrapped("", Style.ACCENT)
	var choices := HBoxContainer.new()
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.tooltip_text = "Fix the material this building uses. The choice stays until you change it or lose the province."
	picker.item_selected.connect(func(index: int) -> void:
		var material: String = picker.get_item_metadata(index)
		order.emit(func() -> String: return Commands.set_material(state, state.player, province_id, site, material)))
	var hold := CheckBox.new()
	hold.focus_mode = Control.FOCUS_NONE
	hold.text = "Hold at this method"
	hold.tooltip_text = "Merchants will not pay for a better working method here."
	hold.toggled.connect(func(on: bool) -> void:
		order.emit(func() -> String: return Commands.hold_method(state, state.player, province_id, site, on)))
	choices.add_child(picker)
	choices.add_child(hold)
	var better := Style.wrapped("")
	var pay := Style.small(Style.button("", func() -> void:
		order.emit(func() -> String: return Sounds.play_if_done(Commands.improve_works(state, state.player, province_id, site), "build_start"))))
	pay.size_flags_horizontal = SIZE_SHRINK_BEGIN
	for part: Control in [about, stakes, fixed, choices, better, pay]:
		box.add_child(part)
	add_child(box)
	_rows[site] = {"box": box, "title": title, "stakes": stakes, "owners": {}, "workers": workers, "build": build, "about": about, "fixed": fixed, "choices": choices, "picker": picker, "hold": hold, "better": better, "pay": pay}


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
	for site: String in _rows:
		var row: Dictionary = _rows[site]
		var stands: bool = province.slots.get(site, 0) > 0
		var can_build: bool = mine and Commands.can_build(state, province, site)
		var wait := MethodMechanic.problem_with_start(state, state.countries[province.owner], province, site) if mine and WorkMechanic.is_open(state, state.countries[province.owner], state.jobs[site]) else ""
		row.box.visible = stands or can_build or wait != ""
		if not row.box.visible:
			continue
		var country: Country = state.countries[province.owner]
		var people := 0.0
		for job in MethodMechanic.jobs_of(state, site):
			people += province.workers_in(job)
		row.workers.text = "%s / %s workers" % [Style.number(people), Style.number(WorkMechanic.places(state, province, site))] if stands else ""
		var price := BuildingMechanic.cost(state, site, country, province)
		row.title.text = MethodMechanic.building_name(state, site) + (", level %d" % province.slots[site] if stands else "")
		for levels: int in row.build:
			var button: Button = row.build[levels]
			button.visible = can_build
			button.text = "+%d (%s)" % [levels, Style.number(price * levels)]
			button.disabled = country.treasury < price * levels
			button.tooltip_text = _bigger(province, site, levels)
		for part: String in ["about", "stakes", "fixed", "choices", "better", "pay"]:
			row[part].visible = stands
		if not stands and wait != "":
			row.about.visible = true
			row.about.text = wait
		if stands:
			row.about.text = _about(country, province, site, people)
			_show_stakes(country, province, site, row, mine)
			_show_orders(province, site, row, mine)
			_show_better(country, province, site, row, mine, people)


func _about(country: Country, province: Province, site: String, people: float) -> String:
	var method := MethodMechanic.method_of(state, province, site)
	var text := MethodMechanic.name_of(state, method) + "."
	var jobs := MethodMechanic.jobs_of(state, site)
	if people > 0.0:
		var shares: Array[String] = []
		var pay := 0.0
		for job in jobs:
			var here := province.workers_in(job)
			pay += here * WorkMechanic.pay_for(state, province, job)
			if here > 0.0 and jobs.size() > 1:
				shares.append("%s %d%%" % [MethodMechanic.material(state, job), roundi(100.0 * here / people)])
		if not shares.is_empty():
			var words := ", ".join(shares)
			text += " %s." % (words.left(1).to_upper() + words.substr(1))
		text += " Workers earn %.2f a month." % (pay / people)
	var size := roundi((MethodMechanic.size_gain(state, province, site) - 1.0) * 100.0)
	if size > 0:
		text += " Output for each worker from size +%d%%." % size
	var trade: Dictionary = province.trades.get(site, {})
	if trade.is_empty():
		return text
	text += "\nOwners receive %d%% of earnings, %s coins last month." % [roundi(MethodMechanic.owner_share(state, province, site) * 100.0), Style.number(trade.received)]
	if method == "machines":
		match MethodMechanic.power(state, province):
			"mills":
				text += " Great mills drive the machines."
			"fuel":
				text += " The machines run on fuel."
			_:
				text += " The machines have no power and stand still."
	if trade.supplied < 0.95:
		text += "\nOnly %d%% of the tools and fuel they need could be bought last month. The gain from the method and the owners' share fall by as much." % roundi(trade.supplied * 100.0)
	return text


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
	return "" if goods.is_empty() else " Takes %s from the market, which the price includes. The work finishes once all of it has arrived." % _goods_words(goods)


func _owner_name(payer: String) -> String:
	var name := WorksOwnerMechanic.name_of(state, payer)
	return name if payer == WorksOwnerMechanic.STATE or WorksOwnerMechanic.home_of(payer) != "" else "the " + name


func _show_stakes(country: Country, province: Province, site: String, row: Dictionary, mine: bool) -> void:
	## One line for each owner, with what the state can do about its stake.
	var shares := WorksOwnerMechanic.stakes(province, site)
	if row.owners.keys() != shares.keys():
		Style.clear(row.stakes)
		row.owners = {}
		for payer: String in shares:
			row.owners[payer] = _add_stake(row.stakes, site, payer)
	for payer: String in shares:
		var parts: Dictionary = row.owners[payer]
		var text := WorksOwnerMechanic.name_of(state, payer)
		text = "%s%s %d%%, %s coins last month" % [text.left(1).to_upper(), text.substr(1), roundi(shares[payer] * 100.0), Style.number(province.trades[site].received * shares[payer])]
		var price := WorksOwnerMechanic.price(state, country, province, site, payer)
		parts.text.text = text
		parts.trade.visible = mine
		parts.seize.visible = mine and payer != WorksOwnerMechanic.STATE
		if not mine:
			continue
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
		parts.trade.tooltip_text = "The state's stake %d%% → %d%%. The price is %d years of usual profit." % [roundi(shares.get(WorksOwnerMechanic.STATE, 0.0) * 100.0),
			roundi((shares.get(WorksOwnerMechanic.STATE, 0.0) + shares[payer]) * 100.0), int(WorksOwnerMechanic.rules(state).price_years)]
		parts.seize.text = "Confirm: seize" if parts.sure else "Seize"
		parts.seize.tooltip_text = _seizing(country, province, site, payer)


func _add_stake(box: VBoxContainer, site: String, payer: String) -> Dictionary:
	var parts := {"sure": false}
	parts.text = Style.wrapped("", Style.TEXT)
	parts.text.size_flags_horizontal = SIZE_EXPAND_FILL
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
	var line := HBoxContainer.new()
	for part: String in ["text", "trade", "seize"]:
		line.add_child(parts[part])
	box.add_child(line)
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


func _show_orders(province: Province, site: String, row: Dictionary, mine: bool) -> void:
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
		words.append("Held by you at this working method.")
	row.fixed.text = "\n".join(words)
	row.fixed.visible = not words.is_empty()
	row.choices.visible = mine
	row.picker.visible = open.size() > 1
	var options := {"": "Material: most profitable"}
	for job in open:
		options[job] = "Only %s" % MethodMechanic.material(state, job)
	if row.picker.item_count != options.size():
		row.picker.clear()
		for job: String in options:
			row.picker.add_item(options[job])
			row.picker.set_item_metadata(row.picker.item_count - 1, job)
	var chosen := options.keys().find(material)
	if row.picker.selected != chosen:
		row.picker.select(chosen)
	row.hold.visible = fixed.get("hold", false) or (MethodMechanic.next(state, province, site) != "" and province.slots[site] * state.rules.pops.normal_size >= MethodMechanic.about(state, MethodMechanic.next(state, province, site)).places)
	row.hold.set_pressed_no_signal(fixed.get("hold", false))


func _show_better(country: Country, province: Province, site: String, row: Dictionary, mine: bool, people: float) -> void:
	row.pay.visible = false
	var coming := MethodMechanic.under_way(province, site)
	if not coming.is_empty():
		row.better.text = "%s: ready in %d days, paid for by %s." % [MethodMechanic.name_of(state, coming.method), coming.days_left,
			_owner_name(coming.payer)]
		if not coming.get("goods", {}).is_empty():
			row.better.text += " Still to be delivered: %s." % _goods_words(coming.goods)
		return
	var method := MethodMechanic.next(state, province, site)
	row.better.visible = mine and method != ""
	if not row.better.visible:
		return
	var problem := MethodMechanic.problem(state, country, province, site)
	if problem != "":
		row.better.text = problem
		return
	var price := MethodMechanic.price(state, country, province, site, method)
	var about := MethodMechanic.about(state, method)
	var text := "%s." % about.name
	if people > 0.0:
		var now := MethodMechanic.forecast(state, province, site, MethodMechanic.method_now(state, province, site))
		var then := MethodMechanic.forecast(state, province, site, method)
		var more := roundi((then.made / maxf(now.made, 0.01) - 1.0) * 100.0)
		text += " %s made %+d%%. %s → %s a month. Material used %+d%%. %s → %s a month." % [state.goods[state.jobs[site].makes].name,
			more, Style.number(now.made), Style.number(then.made), roundi((then.used / maxf(now.used, 0.01) - 1.0) * 100.0), Style.number(now.used), Style.number(then.used)]
		text += " Workers' pay %.2f → %.2f." % [now.worker, then.worker]
		var stakes := WorksOwnerMechanic.stakes(province, site)
		var paid := 0.0
		for coins: float in province.trades.get(site, {}).get("owned", {}).values():
			paid += coins
		var before: float = stakes.get(WorksOwnerMechanic.STATE, 0.0)
		var after := (paid * before + price) / maxf(paid + price, 1.0)
		text += " Owners receive %d%% → %d%% of earnings. The state's stake grows, %d%% → %d%%, and brings %s → %s coins a month." % [
			roundi(MethodMechanic.owner_share(state, province, site) * 100.0), roundi(about.owner * 100.0), roundi(before * 100.0), roundi(after * 100.0),
			Style.number(now.owner * before), Style.number(then.owner * after)]
	text += _goods_line(MethodMechanic.goods_for(state, site, method, province.slots.get(site, 0)))
	row.better.text = text + " Ready in %d months." % roundi(about.days / 30.4)
	row.pay.visible = true
	row.pay.text = "%s (%s)" % [about.name, Style.number(price)]
	row.pay.disabled = country.treasury < price
