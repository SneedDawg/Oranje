class_name MarketPanel
extends VBoxContainer
## One market: where its center stands, who trades there, and its prices and stocks.

signal place_chosen(province: String)

var state: GameState
var center := ""   ## Province id of the center shown, or "" for the market of the capital.

var _pick := OptionButton.new()
var _show: Button
var _about := Style.wrapped("", Style.TEXT)
var _traders := GridContainer.new()
var _table := GridContainer.new()


func _init() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	_pick.size_flags_horizontal = SIZE_EXPAND_FILL
	_pick.focus_mode = Control.FOCUS_NONE
	_pick.item_selected.connect(func(index: int) -> void:
		center = _pick.get_item_metadata(index)
		refresh())
	row.add_child(_pick)
	_show = Style.button("Show on the map", func() -> void: place_chosen.emit(center))
	row.add_child(_show)
	add_child(_about)
	add_child(Style.heading("Who trades here"))
	_traders.columns = 5
	Style.ledger(_traders)
	add_child(_traders)
	add_child(Style.heading("Goods"))
	add_child(Style.wrapped("Figures are for the past month. Arrived and sent count trade with other markets. A price is red when a good is scarce and green when it is cheap."))
	_table.columns = 7
	Style.ledger(_table)
	add_child(_table)


func refresh() -> void:
	if not state.markets.has(center):
		center = state.home_market(state.countries[state.player]).center
	_fill_list()
	_show.disabled = center == ""
	_table.visible = center != ""
	_traders.visible = center != ""
	if center == "":
		_about.text = "Your nation has no land, so it has no market."
		return
	var market: Market = state.markets[center]
	_describe(market)
	_show_traders(market)
	_show_goods(market)


func _fill_list() -> void:
	_pick.clear()
	var mine := {}
	for province in state.provinces_of(state.player):
		mine[province.market] = mine.get(province.market, 0) + 1
	var ids: Array = state.markets.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return mine.get(a, 0) > mine.get(b, 0) if mine.get(a, 0) != mine.get(b, 0) else state.provinces[a].name < state.provinces[b].name)
	for id: String in ids:
		var text: String = "%s, %s" % [state.provinces[id].name, state.countries[state.provinces[id].owner].map_name if state.provinces[id].owner != "" else "no owner"]
		if mine.has(id):
			text += " (%d of your provinces)" % mine[id]
		_pick.add_item(text)
		_pick.set_item_metadata(_pick.item_count - 1, id)
		if id == center:
			_pick.select(_pick.item_count - 1)


func _describe(market: Market) -> void:
	var owner: Country = state.countries.get(MarketAreaMechanic.owner_of(state, market))
	var place := state.provinces[center] as Province
	_about.text = "The center stands in %s%s. The market serves %d provinces with %s people." % [
		place.name, ", which belongs to %s" % owner.name if owner != null else "", market.provinces.size(), Style.number(MarketAreaMechanic.people_of(market))]
	if market.local:
		_about.text += " It is a local market, opened by people whom an embargo or the distance keeps from every other market. It closes when a better one has been within reach for a year."
	_about.text += "\nGoods sold to a market of another nation pay %d%% market dues to the owner of each center, and the tariff of the nation they enter. Between two centers of one nation %d%% is lost." % [
		roundi(state.market_rules.dues * 100.0), roundi(state.market_rules.own_centers * 100.0)]
	_about.text += "\nIts provinces hold %s grain in stores of their own. The price of grain follows all of it." % Style.number(FoodMechanic.in_stores(market))
	_about.text += "\nIts merchants earned %s coins last month." % Style.number(market.merchant_income)
	if market.missed_trade > 1.0:
		_about.text += " Cargoes worth %s coins stayed behind because there were too few merchants to carry them." % Style.number(market.missed_trade)


func _show_traders(market: Market) -> void:
	Style.clear(_traders)
	for title: String in ["Nation", "Provinces", "People", "Sold", "Bought"]:
		_traders.add_child(Style.label(title, Style.QUIET))
	var provinces := {}
	var people := {}
	for province in market.provinces:
		provinces[province.owner] = provinces.get(province.owner, 0) + 1
		people[province.owner] = people.get(province.owner, 0.0) + province.population()
	var nations: Array = provinces.keys()
	for id: String in market.buyers:   ## Armies buy where they stand.
		if not provinces.has(id) and market.buyers[id] >= 1.0:
			nations.append(id)
	nations.sort_custom(func(a: String, b: String) -> bool: return market.sellers.get(a, 0.0) > market.sellers.get(b, 0.0))
	for id: String in nations:
		_traders.add_child(Style.label(state.countries[id].map_name))
		_traders.add_child(Style.label(str(provinces.get(id, 0))))
		_traders.add_child(Style.label(Style.number(people.get(id, 0.0))))
		_traders.add_child(Style.label(Style.number(market.sellers.get(id, 0.0))))
		_traders.add_child(Style.label(Style.number(market.buyers.get(id, 0.0))))


func _show_goods(market: Market) -> void:
	Style.clear(_table)
	for title: String in ["Good", "Price", "Made", "Wanted", "Stock", "Arrived", "Sent"]:
		_table.add_child(Style.label(title, Style.QUIET))
	var last_type := ""
	for good: String in state.goods:
		var entry: Dictionary = state.goods[good]
		if entry.type != last_type:
			last_type = entry.type
			_table.add_child(Style.label(last_type, Style.ACCENT))
			for i in 6:
				_table.add_child(Style.label(""))
		var ratio: float = market.prices[good] / entry.base_price
		var color := Style.BAD if ratio > 1.4 else (Style.GOOD if ratio < 0.8 else Style.TEXT)
		_table.add_child(Style.label(entry.name))
		_table.add_child(Style.label("%.2f" % market.prices[good], color))
		for column: Dictionary in [market.made, market.demand, market.stock, market.imported, market.exported]:
			_table.add_child(Style.label(Style.number(column[good])))
