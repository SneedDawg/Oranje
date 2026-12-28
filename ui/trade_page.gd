class_name TradePage
extends VBoxContainer
## The Trade page of the Province tab: market halls, warehouses, trading posts, the exchange, and founding a market center.

signal order(action: Callable)

const KINDS: Array[String] = ["hall", "warehouse", "post", "exchange"]

var state: GameState
var province_id := ""
var _seen := {}        ## What a market center here would change, and when that was worked out.


func refresh() -> void:
	Style.clear(self)
	var province: Province = state.provinces[province_id]
	if province.owner == "":
		add_child(Style.wrapped(_barter_text(province), Style.TEXT))
		return
	var country: Country = state.countries[province.owner]
	var mine := province.owner == state.player
	var market: Market = state.markets.get(province.market)
	if market != null:
		var merchants := province.people_in("merchants")
		add_child(Style.wrapped("Merchants: %s. Each earned %.2f coins last month from cargoes and %.2f from the shops of the market of %s." % [Style.number(merchants), TradeMechanic.each_earns(market, country.id), WorkMechanic.shops_pay(state, market), state.provinces[market.center].name], Style.TEXT))
		var parts := TradeWorksMechanic.advantage_parts(state, country, market)
		var words: Array[String] = []
		for part: String in parts:
			words.append("%s %+d%%" % [part, roundi(parts[part] * 100.0)])
		add_child(Style.wrapped("Trade advantage there: %d%%.%s It decides who carries a cargo that several nations want." % [
			roundi(TradeWorksMechanic.advantage(state, country, market) * 100.0), " " + ", ".join(words) + "." if not words.is_empty() else ""]))
	add_child(Style.heading("Trade buildings"))
	if not province.public_work.is_empty():
		var work := province.public_work
		add_child(Style.wrapped("Being built: %s, %d%% done. %s can begin the next building after that." % [String(PublicWorksMechanic.rules_of(state, work).name).to_lower(), roundi(100.0 * (1.0 - work.labour / work.labour_total)), province.name], Style.ACCENT))
	for kind in KINDS:
		if kind == "warehouse" and not state.markets.has(province_id):   ## Warehouses stand at market centers.
			continue
		_show(country, province, kind, mine)
	if mine and province.public_work.is_empty() and TradeWorksMechanic.problem_with_center(state, country, province) == "":
		_show_founding(country, province)


func _barter_text(province: Province) -> String:
	var text := BarterMechanic.text(state, province)
	return text if text != "" else "Its people have nothing that merchants come for."


func _show(country: Country, province: Province, kind: String, mine: bool) -> void:
	var now := TradeWorksMechanic.rules(state, province, kind)
	var level := TradeWorksMechanic.level(province, kind)
	if level > 0:
		add_child(Style.wrapped("%s. %s" % [now.name, _does(province, kind, now)], Style.TEXT))
	var next := TradeWorksMechanic.next(state, province, kind)
	if not mine or next.is_empty() or not province.public_work.is_empty():
		return
	var problem := TradeWorksMechanic.problem(state, country, province, kind)
	_build(province, kind, next, problem, _change(province, kind, now, next))


func _build(province: Province, kind: String, next: Dictionary, problem: String, does: String) -> void:
	var plan := PublicWorksMechanic.plan(state, province, kind)
	var button := Style.button("Build %s (about %s coins)" % [String(next.name).to_lower(), Style.number(PublicWorksMechanic.price(state, province, plan))], func() -> void:
		order.emit.call_deferred(func() -> String: return Sounds.play_if_done(Commands.build_trade_work(state, state.player, province_id, kind), "build_start")))
	button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	button.disabled = problem != ""
	var goods: Array[String] = []
	for good: String in plan.goods:
		goods.append("%s %s" % [Style.number(plan.goods[good]), String(state.goods[good].name).to_lower()])
	var price := "%s and %s months of labour. Upkeep %d coins a month." % [Chronicle.join_words(goods), Style.number(plan.labour), next.upkeep]
	if next.has("fee"):
		price = "%s coins now, " % Style.number(next.fee) + price
	button.tooltip_text = does + "\n" + price + ("\n" + problem if problem != "" else "")
	add_child(button)
	if problem != "":
		add_child(Style.wrapped(problem))


func _does(province: Province, kind: String, now: Dictionary) -> String:
	match kind:
		"hall":
			return "Merchants here carry %d%% more goods." % roundi(now.carries * 100.0)
		"warehouse":
			return "The market keeps goods for %d more months, so prices move less, and %d%% less spoils." % [int(now.stock_months), roundi(now.spoils * 100.0)]
		"post":
			return "It gathers the barter of people without a state within %d days. It earned %d coins last month, which go to %s." % [int(now.reach_days), roundi(province.post_income),
				"the merchants here" if province.people_in("merchants") > 0.0 else "the treasury until merchants settle here"]
	return "Trade advantage of your merchants %+d%% in every market." % roundi(now.advantage * 100.0)


func _change(province: Province, kind: String, now: Dictionary, next: Dictionary) -> String:
	## What the next level does: the effect, how much, and before and after.
	match kind:
		"hall":
			var load: float = state.rules.merchants.trade_value_per_person * state.countries[province.owner].effect("trade")
			return "Goods that merchants here can carry %+d%%. %.1f → %.1f coins for each merchant." % [roundi(((1.0 + next.carries) / (1.0 + now.carries) - 1.0) * 100.0), load * (1.0 + now.carries), load * (1.0 + next.carries)]
		"warehouse":
			var usual: float = 1.0 + state.rules.market.stock_months_wanted
			return "Goods the market keeps %+d%%. %d → %d months. Prices move less.\nGoods that spoil at the center %+d%%." % [roundi(((usual + next.stock_months) / (usual + now.stock_months) - 1.0) * 100.0),
				int(usual + now.stock_months), int(usual + next.stock_months), roundi(((1.0 - next.spoils) / (1.0 - now.spoils) - 1.0) * 100.0)]
		"post":
			var worth := BarterMechanic.worth_of_post(state, province)
			return "It would earn about %d coins a month from the barter of %s people without a state within %d days." % [roundi(worth.coins), Style.number(worth.people), int(next.reach_days)]
	return "Trade advantage of your merchants in every market %+d%%." % roundi(next.advantage * 100.0)


# --- A market center ---

func _show_founding(country: Country, province: Province) -> void:
	add_child(Style.heading("Found a market center"))
	var month := PoliticsMechanic.months(state)
	if _seen.get("province", "") != province_id or _seen.get("month", -1) != month:   ## Measuring every road takes a moment.
		_seen = {"province": province_id, "month": month, "plan": TradeWorksMechanic.preview(state, country, province)}
	var plan: Dictionary = _seen.plan
	var text := "%d of your provinces with %s people would join at once. Their market access: %d%% → %d%%." % [plan.joins.size(), Style.number(plan.people), roundi(plan.before * 100.0), roundi(plan.after * 100.0)]
	for owner: String in plan.loses:
		if owner != country.id and state.countries.has(owner):
			text += "\n%s loses %s people from its markets. Its standing with you %d." % [state.countries[owner].name, Style.number(plan.loses[owner]), state.market_rules.founding.standing]
	add_child(Style.wrapped(text, Style.TEXT))
	add_child(Style.wrapped("You would collect the dues and tariffs there. A small market has fewer goods, and what it lacks comes from other markets with freight and dues on top."))
	var needs: float = state.market_rules.founding.people
	var problem := "At least %d of your people must join." % int(needs) if plan.people < needs else ""
	var next: Dictionary = state.market_rules.works.center[1]
	if problem == "" and country.treasury < next.fee:
		problem = "You need %s coins to begin." % Style.number(next.fee)
	_build(province, "center", next, problem, "Opens a market of your own in %s." % province.name)
