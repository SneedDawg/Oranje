class_name MintMechanic
extends RefCounted
## Silver and gold. Mines sell what they dig. A state with a mint in its capital takes a fifth of it out of the rent on
## the mines, and coins it. It can also sell its silver raw at the market. Coining much silver next to what the people
## earn makes money cheap, and everything the state pays for costs more. Gold can also be found on land where nobody knew of it.
## Country.minted holds last month: {dug: metal -> amount, raw: what the state's share of the silver fetches unminted,
## income: what the people earned, dear: how much more the state's costs were}. Numbers are in data/mint.json.

const METALS: Array[String] = ["silver", "gold"]
const GOLD_MINE := "gold_mine"
const DEAR := "Dear money"   ## Its line in the budget.


# --- The mint and the state's fifth ---

static func has_mint(state: GameState, country: Country) -> bool:
	## It stands in the capital, and works unless an enemy is there.
	var seat: Province = state.provinces.get(country.capital)
	return seat != null and seat.owner == country.id and seat.trade_works.has("mint") and seat.occupier == ""


static func problem(country: Country, province: Province) -> String:
	return "" if country.capital == province.id else "A mint stands in the capital."


static func fifth(state: GameState, province: Province, job: String) -> float:
	## The share of what this work makes that goes to the state.
	if not state.jobs[job].makes in METALS or province.owner == "" or not has_mint(state, state.countries[province.owner]):
		return 0.0
	return state.mint_rules.fifth


static func workers_keep(state: GameState, province: Province, job: String, rent: float) -> float:
	## The share left to free workers on the land. The state takes its fifth out of the rent, and out of their pay only where the rent is less.
	return 1.0 - maxf(rent, fifth(state, province, job))


static func dig(state: GameState, market: Market, province: Province, job: String, amount: float) -> void:
	## Notes what a mine brought up. The state's share does not reach the market if it is coined.
	var country: Country = state.countries[province.owner]
	var good: String = state.jobs[job].makes
	var share: float = amount * state.mint_rules.fifth
	country.digging[good] = country.digging.get(good, 0.0) + amount
	if good == "silver":
		country.digging.raw = country.digging.get("raw", 0.0) + share * MarketMechanic.price_for_makers(state, province, good)
	if fifth(state, province, job) > 0.0 and (good != "silver" or country.coins_silver):
		market.made[good] -= share
		market.stock[good] = maxf(0.0, market.stock[good] - share)


static func run(state: GameState) -> void:
	## After all wages: what the state's share brings in, and how dear the coins make its own costs.
	for country: Country in state.countries.values():
		var dug := {"silver": country.digging.get("silver", 0.0), "gold": country.digging.get("gold", 0.0)}
		var income := 0.0
		if dug.silver > 0.0:
			for province in country.provinces:
				for pop in province.pops:
					income += pop.income * pop.size
		country.minted = {"dug": dug, "raw": country.digging.get("raw", 0.0), "income": income, "dear": 0.0}
		country.digging = {}
		if not has_mint(state, country):
			continue
		if dug.gold > 0.0:
			country.note_money("Coined gold", coins_from(state, country, "gold"))
		if dug.silver > 0.0 and country.coins_silver:
			country.note_money("Coined silver", coins_from(state, country, "silver"))
			country.minted.dear = dearness(state, country)
		elif dug.silver > 0.0:
			country.note_money("Silver sold", country.minted.raw)
	_look_for_gold(state)


static func charge_dear_money(state: GameState) -> void:
	## Once everything else of the month is paid.
	for country: Country in state.countries.values():
		if country.minted.get("dear", 0.0) > 0.0:
			country.note_money(DEAR, -clampf(costs(country) * country.minted.dear, 0.0, maxf(0.0, country.treasury)))


static func coins_from(state: GameState, country: Country, metal: String) -> float:
	## Coins a month that a mint makes out of the state's share.
	return country.minted.get("dug", {}).get(metal, 0.0) * state.mint_rules.fifth * state.mint_rules.coins[metal]


static func dearness(state: GameState, country: Country) -> float:
	## How much more the state pays for everything while it coins its silver. 0.12 is 12%.
	var share: float = coins_from(state, country, "silver") / maxf(country.minted.get("income", 0.0), 1.0)
	return maxf(0.0, share - state.mint_rules.free_share) * state.mint_rules.dear_times


static func costs(country: Country) -> float:
	## What the state's costs are apart from dear money.
	return RulerMechanic.monthly_costs(country) + minf(0.0, country.budget.get(DEAR, 0.0))


static func forecast(state: GameState, country: Country) -> Dictionary:
	## Coins a month from the silver either way, going by last month: {coins, dear, raw}.
	return {"coins": coins_from(state, country, "silver"), "dear": costs(country) * dearness(state, country), "raw": country.minted.get("raw", 0.0)}


# --- Gold strikes ---

static func knows_gold(province: Province) -> bool:
	return province.slots.get(GOLD_MINE, 0) > 0


static func _look_for_gold(state: GameState) -> void:
	var rules: Dictionary = state.mint_rules.strikes
	for id: String in rules.places:
		var province: Province = state.provinces.get(id)
		if province != null and province.owner != "" and not knows_gold(province) and province.population() > 0.0 and state.rng.randf() < rules.chance:
			strike(state, province)


static func strike(state: GameState, province: Province) -> void:
	province.slots[GOLD_MINE] = int(state.mint_rules.strikes.places[province.id])
	show_gold(province)
	var places := WorkMechanic.places(state, province, GOLD_MINE)
	state.log_event(province.owner, "Gold has been found in %s. The mine has room for %d workers." % [province.name, roundi(places)], "gold", province.id)
	if province.owner != state.player:
		state.log_event(state.player, "%s has found gold in %s." % [state.countries[province.owner].name, province.name], "abroad", province.id)


static func show_gold(province: Province) -> void:
	## The map shows a gold mine wherever there is one.
	if knows_gold(province) and not province.known_for.has("gold"):
		province.known_for.append("gold")


# --- Computer rulers ---

static func rule(state: GameState, country: Country) -> void:
	## Uses its silver whichever way leaves the state more.
	if not has_mint(state, country):
		return
	var plan := forecast(state, country)
	var coined: float = plan.coins - plan.dear
	var better: float = 1.0 + state.mint_rules.rulers.better_by
	if country.coins_silver and plan.raw > maxf(coined, 0.0) * better or not country.coins_silver and coined > plan.raw * better:
		Commands.coin_silver(state, country.id, not country.coins_silver)


static func rule_building(state: GameState, country: Country, spare: float) -> bool:
	## True once work on a mint begins.
	var dug: Dictionary = country.minted.get("dug", {})
	var seat: Province = state.provinces.get(country.capital)
	if dug.get("silver", 0.0) < state.mint_rules.rulers.silver and dug.get("gold", 0.0) <= 0.0 or seat == null or seat.owner != country.id or seat.trade_works.has("mint"):
		return false
	return PublicWorksMechanic.price(state, seat, PublicWorksMechanic.plan(state, seat, "mint")) <= spare and Commands.build_trade_work(state, country.id, seat.id, "mint") == ""
