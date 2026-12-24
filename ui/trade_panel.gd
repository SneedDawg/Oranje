class_name TradePanel
extends VBoxContainer
## What the player's country buys and sells abroad, with whom, and the rules it sets for its merchants.

signal order(action: Callable)

var state: GameState
var _summary := Style.wrapped("", Style.TEXT)
var _tariffs := HBoxContainer.new()
var _homeland_title := Style.heading("The homeland")
var _homeland_note := Style.wrapped("The Old World pays less the more you send, and asks more the more you order. Both recover slowly when you stop.")
var _homeland := GridContainer.new()
var _goods := GridContainer.new()
var _partners := GridContainer.new()
var _good_rows := {}      ## good -> {bought, sold, ban}
var _partner_rows := {}   ## country -> {sold, bought, freight, embargo}


func _init() -> void:
	add_child(_summary)
	add_child(Style.heading("Tariff on imports"))
	add_child(_tariffs)
	add_child(_homeland_title)
	add_child(_homeland_note)
	_homeland.columns = 4
	Style.ledger(_homeland)
	add_child(_homeland)
	add_child(Style.heading("Nations"))
	add_child(Style.wrapped("Last month's trade in coins. Freight is the cost of carrying one unit of grain. An embargo stops trade in both directions."))
	_partners.columns = 5
	Style.ledger(_partners)
	add_child(_partners)
	add_child(Style.heading("Goods"))
	_goods.columns = 5
	Style.ledger(_goods)
	add_child(_goods)


func setup() -> void:
	## Buttons are made once, so that they never vanish under the mouse.
	for level: String in state.rules.tariffs:
		var button := Style.button("%s %d%%" % [level.capitalize(), roundi(state.rules.tariffs[level] * 100.0)], func() -> void:
			order.emit(func() -> String: return Commands.set_tariff(state, state.player, level)))
		button.toggle_mode = true
		button.name = level
		_tariffs.add_child(button)
	for title: String in ["Nation", "Sold to", "Bought from", "Freight", "Embargo"]:
		_partners.add_child(Style.label(title, Style.QUIET))
	for id: String in state.countries:
		if id == state.player:
			continue
		var row := {"name": Style.label(state.countries[id].map_name), "sold": Style.label(""), "bought": Style.label(""), "freight": Style.label(""),
			"embargo": _switch("Embargo", func(on: bool) -> String: return Commands.set_embargo(state, state.player, id, on))}
		for cell: Control in row.values():
			_partners.add_child(cell)
		_partner_rows[id] = row
	for title: String in ["Good", "Price", "Bought", "Sold", "Ban export"]:
		_goods.add_child(Style.label(title, Style.QUIET))
	for good: String in state.goods:
		var row := {"name": Style.label(state.goods[good].name), "price": Style.label(""), "bought": Style.label(""), "sold": Style.label(""),
			"ban": _switch("Ban export", func(on: bool) -> String: return Commands.set_export_ban(state, state.player, good, on))}
		for cell: Control in row.values():
			_goods.add_child(cell)
		_good_rows[good] = row


func _switch(text: String, action: Callable) -> CheckBox:
	var box := CheckBox.new()
	box.tooltip_text = text
	box.size_flags_horizontal = SIZE_SHRINK_CENTER
	box.focus_mode = Control.FOCUS_NONE
	box.toggled.connect(func(on: bool) -> void: order.emit(func() -> String: return action.call(on)))
	return box


func refresh() -> void:
	var country: Country = state.countries[state.player]
	var market := country.market
	var sold := 0.0
	var bought := 0.0
	for trade: Array in market.partners.values():
		sold += trade[0]
		bought += trade[1]
	_summary.text = "Last month your country sold goods worth %s coins abroad and bought goods worth %s. Your merchants earned %s and the state collected %s in tariffs." % [
		Style.number(sold), Style.number(bought), Style.number(market.merchant_income), Style.number(country.budget.get("Tariffs", 0.0))]
	if market.missed_trade > 1.0:
		_summary.text += "\nCargoes worth %s coins stayed behind because there were too few merchants to carry them." % Style.number(market.missed_trade)
	for button: Button in _tariffs.get_children():
		button.set_pressed_no_signal(button.name == country.tariff)

	for part: Control in [_homeland_title, _homeland_note, _homeland]:
		part.visible = country.homeland
	if country.homeland:
		_show_homeland(country)

	for id: String in _partner_rows:
		var row: Dictionary = _partner_rows[id]
		var trade: Array = market.partners.get(id, [0.0, 0.0])
		row.sold.text = Style.number(trade[0])
		row.bought.text = Style.number(trade[1])
		row.freight.text = "%.2f" % Routes.freight(state, state.player, id)
		row.embargo.set_pressed_no_signal(country.embargoes.has(id))
		row.name.add_theme_color_override("font_color", Style.TEXT if TradeMechanic.may_trade(state, country, state.countries[id]) else Style.BAD)
		row.name.tooltip_text = "They have an embargo against you." if state.countries[id].embargoes.has(state.player) else ""
	for good: String in _good_rows:
		var row: Dictionary = _good_rows[good]
		row.price.text = "%.2f" % market.prices[good]
		row.bought.text = Style.number(market.imported[good])
		row.sold.text = Style.number(market.exported[good])
		row.ban.set_pressed_no_signal(country.export_bans.has(good))


func _show_homeland(country: Country) -> void:
	Style.clear(_homeland)
	for title: String in ["", "Price there", "Price here", "Traded a month"]:
		_homeland.add_child(Style.label(title, Style.QUIET))
	for side: String in ["buys", "sells"]:
		for good: String in state.homeland[side]:
			var level := TradeMechanic.homeland_level(state, country, good)
			var better := level > 1.0 if side == "buys" else level < 1.0
			_homeland.add_child(Style.label("%s %s" % ["Buys" if side == "buys" else "Sells", state.goods[good].name.to_lower()]))
			_homeland.add_child(Style.label("%.2f (%d%%)" % [TradeMechanic.homeland_price(state, country, good), roundi(level * 100.0)],
				Style.GOOD if better else (Style.TEXT if is_equal_approx(level, 1.0) else Style.BAD)))
			_homeland.add_child(Style.label("%.2f" % country.market.prices[good]))
			_homeland.add_child(Style.label("%s of %s" % [Style.number(country.homeland_trade.get(good, 0.0)), Style.number(TradeMechanic.homeland_normal(state, good))]))
