class_name Market
extends RefCounted
## One country's shared market.

var size := 1.0        ## 1 for a country of 21,600 people. Scales opening stocks and reserves.
var prices := {}
var stock := {}
var made := {}         ## Produced this month.
var demand := {}       ## Wanted this month, by pops, workshops and the state.
var sold := {}         ## Actually bought at home this month.
var exported := {}
var imported := {}
var partners := {}     ## Country id, or "homeland" -> last month's value [sold to them, bought from them].
var spare := {}        ## Goods new workshops could count on: last month's surplus and part of the stock.
var input_supply := {} ## job id -> share of its inputs it could get last month.
var grain_revenue := 0.0
var last_grain_revenue := 0.0
var merchant_income := 0.0
var merchant_room := 0.0 ## Value its merchants could still have carried last month.
var missed_trade := 0.0  ## Value of cargoes that would have paid but had nobody to carry them.
var missed_profit := 0.0 ## What those cargoes would have earned.


func setup(goods: Dictionary) -> void:
	for good: String in goods:
		prices[good] = float(goods[good].base_price)
		stock[good] = float(goods[good].start_stock)
	start_month()


func start_month() -> void:
	last_grain_revenue = grain_revenue
	grain_revenue = 0.0
	partners = {}
	for good: String in prices:
		spare[good] = made.get(good, 0.0) - sold.get(good, 0.0) + 0.25 * stock[good]
		made[good] = 0.0
		demand[good] = 0.0
		sold[good] = 0.0
		exported[good] = 0.0
		imported[good] = 0.0


func has_inputs(uses: Dictionary, workers: float) -> bool:
	for good: String in uses:
		if spare[good] < uses[good] * workers:
			return false
	return true


func claim_inputs(uses: Dictionary, workers: float) -> void:
	for good: String in uses:
		spare[good] -= uses[good] * workers


func take(good: String, wanted: float) -> float:
	## Buys up to the wanted amount. Returns what was actually available.
	if wanted <= 0.0:
		return 0.0
	demand[good] += wanted
	var got: float = min(wanted, stock[good])
	stock[good] -= got
	sold[good] += got
	if good == "grain":
		grain_revenue += got * prices[good]
	return got


func cost_of(basket: Dictionary) -> float:
	var total := 0.0
	for good: String in basket:
		total += basket[good] * prices[good]
	return total
