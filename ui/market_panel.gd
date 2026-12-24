class_name MarketPanel
extends VBoxContainer
## Prices and stocks for the player's market.

var state: GameState
var _table := GridContainer.new()


func _init() -> void:
	add_child(Style.wrapped("Figures are for the past month. Bought and sold count trade with other nations. A price is red when a good is scarce and green when it is cheap."))
	_table.columns = 7
	Style.ledger(_table)
	add_child(_table)


func refresh() -> void:
	var market: Market = state.countries[state.player].market
	Style.clear(_table)
	for title: String in ["Good", "Price", "Made", "Wanted", "Stock", "Bought", "Sold"]:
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
