class_name Market
extends RefCounted
## One market. It stands in a province, its center, and serves the area around it, whoever rules there.
## See MarketAreaMechanic for which provinces belong to it.

const IN_BOOKS := ["made", "demand", "stock", "exported", "imported", "sellers", "buyers"]

var closed := {}      ## Last month's figures, only while a new month is being counted.
var center := ""       ## Province id. The market belongs to whoever owns that province.
var local := false     ## Opened by people who were shut out of every other market.
var better_since := -1 ## For a local market: month since when a better one has been open to its people, or -1.
var provinces: Array[Province] = []   ## The provinces it serves. Kept up to date by MarketAreaMechanic.
var days := PackedFloat32Array()      ## By number of the province: days of carrying to the center.
var boarded := PackedStringArray()    ## The same: the coast near the center where ships load for the province, or "" overland.
var landed := PackedStringArray()     ## The same: the coast near the province where they call.
var to_homeland := INF                ## Coins to carry one unit of bulk 1 to or from the Old World.

var size := 1.0        ## 1 for a market of 21,600 people. Scales opening stocks and reserves.
var prices := {}
var appetite := {}     ## Good -> how much people want of it next to its usual price. See MarketMechanic.appetite.
var usual_prices := {} ## The average of about the last two years. See PrudenceMechanic.
var stock := {}
var made := {}         ## Produced this month.
var demand := {}       ## Wanted this month, by pops, workshops and the state.
var sold := {}         ## Actually bought here this month.
var exported := {}
var imported := {}
var sellers := {}      ## Country id -> value its people sold here this month.
var buyers := {}       ## Country id -> value its people and state bought here this month.
var spare := {}        ## Goods new workshops could count on: last month's surplus and part of the stock.
var orders := {}       ## Wanted from its makers this month. This and the next ones: see OrdersMechanic.
var can_make := {}     ## What they could have made last month with enough orders and materials.
var can_make_now := {} ## The same for this month.
var paid_share := {}   ## Share of what is made that is paid for, because it sold.
var cost_to_make := {} ## Materials, wages and the shops' share for one of each made good, averaged over a year or so.
var costs_now := {}    ## Good -> [coins, amount] this month.
var for_ships := {}    ## 0 to 1: how far makers stock up for merchants to take away.
var mixes := {}        ## Class (and " dry") -> beer, wine, spirits, tobacco -> share of the money. See IntoxicantMechanic.
var made_at_home := {} ## What farm families made last month.
var shop_money := 0.0  ## What its merchants keep of this month's sales.
var input_supply := {} ## job id -> share of its inputs it could get last month.
var grain_revenue := 0.0
var last_grain_revenue := 0.0
var usual_fish := 0.0  ## Fish people wanted last month for its own sake, besides what they ate in place of grain.
var hearths := 0.0     ## Fuel its homes buy in an average month.
var hearths_now := 0.0 ## Fuel they wanted this month.
var hearths_swing := 0.0   ## How much more than average they want in January.
var poor_months := 0     ## For a founded center: months with too few merchants.
var earned := {}         ## Country id -> coins each of its merchants here earned last month.
var merchant_income := 0.0
var merchant_room := 0.0 ## Value its merchants could still have carried last month.
var missed_trade := 0.0  ## Value of cargoes that would have paid but had nobody to carry them.
var missed_profit := 0.0 ## What those cargoes would have earned.


func setup(goods: Dictionary) -> void:
	for good: String in goods:
		prices[good] = float(goods[good].base_price)
		stock[good] = float(goods[good].start_stock)
	start_month()


func close_books() -> void:
	## Keeps last month's figures for the player while this month is being counted. See Simulation.
	for what: String in IN_BOOKS:
		closed[what] = get(what).duplicate()


func books(what: String) -> Dictionary:
	## One of IN_BOOKS, as the player should see it.
	return closed.get(what, get(what))


func start_month() -> void:
	last_grain_revenue = grain_revenue
	grain_revenue = 0.0
	sellers = {}
	buyers = {}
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


func take(good: String, wanted: float, buyer := "") -> float:
	## Buys up to the wanted amount. Returns what was actually available. buyer is a country, for the records of trade.
	if wanted <= 0.0:
		return 0.0
	demand[good] += wanted
	var got: float = min(wanted, stock[good])
	stock[good] -= got
	sold[good] += got
	if good == "grain":
		grain_revenue += got * prices[good]
	if buyer != "":
		note_buyer(buyer, got * prices[good])
	return got


func note_buyer(country: String, value: float) -> void:
	buyers[country] = buyers.get(country, 0.0) + value


func note_seller(country: String, value: float) -> void:
	sellers[country] = sellers.get(country, 0.0) + value


func cost_of(basket: Dictionary) -> float:
	## At the center itself. People elsewhere also pay for carrying: see MarketMechanic.cost_at.
	var total := 0.0
	for good: String in basket:
		total += basket[good] * prices[good]
	return total
