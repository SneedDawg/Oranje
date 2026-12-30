class_name TradePolicyMechanic
extends RefCounted
## The trade policy of a nation: one general tariff and up to five special rules, voted on together. This file knows what
## each rule charges, what it does to the estates by what they make and buy, and what follows from it: riots, boycotts,
## destroyed cargo, industries that rely on a tariff, and tariffs that other nations answer with.
## Numbers are in data/trade_policy.json. Merchants pay in TradeMechanic, shoppers in MarketMechanic.
##
## A policy is {tariff: level in rules.json, rules: [{kind, what}]}. what is a good, or the market center of a free port.
## Rules in Country.trade_rules also have since, the month they began.
## A change is {do: "add", "end" or "tariff"} with kind and what, or level. An estate brings a change, a ruler a policy.

const KINDS := ["protect", "exempt", "export_duty", "excise", "free_port"]
const FROM_HOMELAND := "homeland"


static func rate_of(state: GameState, kind: String) -> float:
	return state.trade_policy_rules.rules[kind].rate


static func policy_of(country: Country) -> Dictionary:
	return {"tariff": country.tariff, "rules": country.trade_rules.duplicate(true)}


static func find(policy: Dictionary, kind: String, what: String) -> Dictionary:
	for rule: Dictionary in policy.rules:
		if rule.kind == kind and rule.what == what:
			return rule
	return {}


static func same(a: Dictionary, b: Dictionary) -> bool:
	return a.tariff == b.tariff and a.rules.size() == b.rules.size() \
		and a.rules.all(func(rule: Dictionary) -> bool: return not find(b, rule.kind, rule.what).is_empty())


static func changed(policy: Dictionary, change: Dictionary) -> Dictionary:
	## The policy after one change.
	var result := policy.duplicate(true)
	match change["do"]:
		"tariff":
			result.tariff = change.level
		"add":
			if find(result, change.kind, change.what).is_empty():
				result.rules.append({"kind": change.kind, "what": change.what})
		"end":
			result.rules = result.rules.filter(func(rule: Dictionary) -> bool: return rule.kind != change.kind or rule.what != change.what)
	return result


static func wanted_by(country: Country, issue: Dictionary) -> Dictionary:
	## The policy that an issue of the assembly, or a demand, would bring.
	return changed(policy_of(country), issue.change) if issue.has("change") else {"tariff": issue.tariff, "rules": issue.rules}


static func problem_with(state: GameState, country: Country, policy: Dictionary) -> String:
	if not state.rules.tariffs.has(policy.tariff):
		return "There is no tariff called %s." % policy.tariff
	if policy.rules.size() > int(state.trade_policy_rules.most_rules):
		return "A trade policy holds at most %d special rules. End one first." % int(state.trade_policy_rules.most_rules)
	for i: int in policy.rules.size():
		var rule: Dictionary = policy.rules[i]
		if not rule.kind in KINDS:
			return "There is no such rule."
		if rule.kind == "free_port":
			if not state.markets.has(rule.what) or state.provinces[rule.what].owner != country.id:
				return "A free port needs a market center of your own."
		elif not state.goods.has(rule.what):
			return "Choose a good."
		elif rule.kind == "excise" and not rule.what in state.trade_policy_rules.excise_goods:
			return "There can be no excise on %s." % good_name(state, rule.what)
		for j: int in i:
			var other: Dictionary = policy.rules[j]
			if other.what == rule.what and (other.kind == rule.kind or rule.kind in ["protect", "exempt"] and other.kind in ["protect", "exempt"]):
				return "There is already a rule about %s." % good_name(state, rule.what)
	return ""


# --- Words ---

static func good_name(state: GameState, good: String) -> String:
	return state.goods[good].name.to_lower() if state.goods.has(good) else state.provinces[good].name


static func percent(rate: float) -> String:
	return "%d%%" % roundi(rate * 100.0)


static func rule_name(state: GameState, rule: Dictionary) -> String:
	## Such as "Excise on salt".
	var joins := {"protect": "on", "exempt": "for", "export_duty": "on", "excise": "on", "free_port": "at"}
	return "%s %s %s" % [state.trade_policy_rules.rules[rule.kind].name, joins[rule.kind], good_name(state, rule.what)]


static func change_text(state: GameState, change: Dictionary) -> String:
	## Such as "an excise on salt" or "an end to the excise on salt".
	if change["do"] == "tariff":
		return "a general tariff of %s" % percent(state.rules.tariffs[change.level])
	var name := rule_name(state, change)
	name = name.left(1).to_lower() + name.substr(1)
	return "an end to the %s" % name if change["do"] == "end" else EstateMechanic.with_article(name.get_slice(" ", 0)) + name.substr(name.find(" "))


static func differences(state: GameState, before: Dictionary, after: Dictionary) -> Array[String]:
	## What changes from one policy to the other, in words.
	var result: Array[String] = []
	if before.tariff != after.tariff:
		result.append("tariff %s → %s" % [percent(state.rules.tariffs[before.tariff]), percent(state.rules.tariffs[after.tariff])])
	for rule: Dictionary in after.rules:
		if find(before, rule.kind, rule.what).is_empty():
			result.append(change_text(state, {"do": "add", "kind": rule.kind, "what": rule.what}))
	for rule: Dictionary in before.rules:
		if find(after, rule.kind, rule.what).is_empty():
			result.append(change_text(state, {"do": "end", "kind": rule.kind, "what": rule.what}))
	return result


static func title(state: GameState, issue: Dictionary) -> String:
	if issue.has("change"):
		return "Trade policy: %s" % change_text(state, issue.change)
	return "Trade policy: tariff of %s and %s" % [percent(state.rules.tariffs[issue.tariff]), "no special rules" if issue.rules.is_empty() else ("1 special rule" if issue.rules.size() == 1 else "%d special rules" % issue.rules.size())]


# --- What merchants and shoppers pay ---

static func import_rate(state: GameState, policy: Dictionary, good: String) -> float:
	## What imports of a good pay, before treaties.
	var general: float = state.rules.tariffs[policy.tariff]
	for rule: Dictionary in policy.rules:
		if rule.what == good:
			if rule.kind == "exempt":
				return 0.0
			if rule.kind == "protect":
				return maxf(general, rate_of(state, "protect"))
	return general


static func special_goods(state: GameState, buyer: Country, seller: Country) -> Dictionary:
	## The goods of one nation that do not pay the general tariff of another, as good -> true.
	var result := {}
	for rule: Dictionary in buyer.trade_rules:
		if rule.kind in ["protect", "exempt"]:
			result[rule.what] = true
	for pact in DiplomacyMechanic.pacts_of(state, buyer.id):
		if pact.kind == "exemption" and seller != null and pact.b == buyer.id and pact.a == seller.id:
			result[pact.good] = true
		elif pact.kind == "customs_union":
			for rule: Dictionary in state.countries[DiplomacyMechanic.partner(pact, buyer.id)].trade_rules:
				if rule.kind in ["protect", "exempt"]:
					result[rule.what] = true
	return result


static func export_rate(state: GameState, seller: Country, good: String) -> float:
	for rule: Dictionary in seller.trade_rules:
		if rule.kind == "export_duty" and rule.what == good:
			return rate_of(state, "export_duty")
	return 0.0


static func is_free_port(country: Country, center: String) -> bool:
	return country.trade_rules.any(func(rule: Dictionary) -> bool: return rule.kind == "free_port" and rule.what == center)


static func excises(state: GameState, country: Country) -> Dictionary:
	## Good -> what it adds to the price where control is full.
	var result := {}
	if country != null:
		for rule: Dictionary in country.trade_rules:
			if rule.kind == "excise":
				result[rule.what] = rate_of(state, "excise")
	return result


static func boycotted(state: GameState, country: Country, good: String) -> float:
	## What people buy of a good next to usual.
	return 1.0 - state.trade_policy_rules.trouble.boycott.share if country != null and country.boycotts.has(good) else 1.0


# --- What is traded ---

static func note_flow(from: Country, to: Country, good: String, coins: float) -> void:
	## One cargo between two nations. A nation of null is the homeland.
	if from != null:
		_note(from, good, "out", to.id if to != null else FROM_HOMELAND, coins)
	if to != null:
		_note(to, good, "in", from.id if from != null else FROM_HOMELAND, coins)


static func _note(country: Country, good: String, way: String, other: String, coins: float) -> void:
	var those: Dictionary = country.trade_month.get_or_add(good, {"in": {}, "out": {}})[way]
	those[other] = those.get(other, 0.0) + coins


static func remember_flows(state: GameState) -> void:
	## Moves the usual trade in each good towards that of this month.
	for country: Country in state.countries.values():
		var first := country.trade_flows.is_empty()
		for good: String in country.trade_month:
			country.trade_flows.get_or_add(good, {"in": {}, "out": {}})
		for good: String in country.trade_flows.keys():
			var left := false
			for way: String in ["in", "out"]:
				var usual: Dictionary = country.trade_flows[good][way]
				var now: Dictionary = country.trade_month.get(good, {}).get(way, {})
				for other: String in now:
					usual.get_or_add(other, 0.0)
				for other: String in usual.keys():
					usual[other] = now.get(other, 0.0) if first else lerpf(usual[other], now.get(other, 0.0), state.trade_policy_rules.memory.flow)
					if usual[other] < 0.05:
						usual.erase(other)
				left = left or not usual.is_empty()
			if not left:
				country.trade_flows.erase(good)
		country.trade_month = {}


static func flow(country: Country, good: String, way: String) -> float:
	## Coins a month of a good that come in or go out.
	var total := 0.0
	for coins: float in country.trade_flows.get(good, {}).get(way, {}).values():
		total += coins
	return total


static func main_partner(state: GameState, country: Country, good: String, way: String) -> String:
	## The nation that sells it most of a good, or buys most. Empty if only the homeland does.
	var best := ""
	var those: Dictionary = country.trade_flows.get(good, {}).get(way, {})
	for other: String in those:
		if state.countries.has(other) and not state.countries[other].provinces.is_empty() and (best == "" or those[other] > those[best]):
			best = other
	return best


static func count_stakes(state: GameState, country: Country) -> void:
	## What each estate makes and buys in a month, in coins. Tariffs only reach those who use the nation's own markets.
	var stakes := {"makes": {}, "buys": {}, "taxed": {}, "excised": {}}   ## Each: good -> estate -> coins. taxed: bought by people anywhere in the nation. excised, good -> coins an excise could reach.
	var here := {}   ## Center -> people of the nation there.
	var goods: Array = state.trade_policy_rules.excise_goods
	for province in country.provinces:
		var market := state.market_at(province)
		var ours := MarketAreaMechanic.owner_of(state, market) == country.id
		if ours:
			here[market.center] = here.get(market.center, 0.0) + province.population()
		var lists := {}
		for pop in province.pops:
			if pop.job != "" and ours:
				_count_work(state, province, market, pop, stakes)
			if SlaveryMechanic.is_owned(state, pop):
				continue
			var list: Dictionary = lists.get_or_add(pop.pop_class, _list_of(state, province, market, pop.pop_class))
			var rich: float = pop.usual_income / maxf(list.cost, 0.001)
			for good: String in list.goods:
				var coins: float = list.goods[good] * minf(rich, 1.0) * pop.size
				if ours:
					_add(stakes.buys, good, pop.pop_class, coins)
				if good in goods:
					_add(stakes.taxed, good, pop.pop_class, coins)
					stakes.excised[good] = stakes.excised.get(good, 0.0) + coins * province.control
			var spare: float = state.rules.market.comforts_share * maxf(0.0, pop.usual_income - list.cost) * pop.size
			if spare <= 0.0:
				continue
			for good: String in list.comforts:
				var coins: float = list.comforts[good] * spare
				if ours:
					_add(stakes.buys, good, pop.pop_class, coins)
				if good in goods:
					_add(stakes.taxed, good, pop.pop_class, coins)
					stakes.excised[good] = stakes.excised.get(good, 0.0) + coins * province.control
	country.trade_stakes = stakes
	country.trade_towns = here
	var fades: float = pow(1.0 - state.trade_policy_rules.memory.fades, state.trade_policy_rules.memory.count_months)
	for good: String in state.goods:
		var used := 0.0
		for coins: float in stakes.buys.get(good, {}).values():
			used += coins
		var came := flow(country, good, "in")
		var went := flow(country, good, "out")
		var made := 0.0
		for coins: float in stakes.makes.get(good, {}).values():
			made += coins
		var before: Array = country.trade_need.get(good, [0.0, 0.0])
		var need: Array = [maxf(before[0] * fades, minf(1.0, 2.0 * came / maxf(maxf(used, came), 1.0))), maxf(before[1] * fades, minf(1.0, 2.0 * went / maxf(maxf(made, went), 1.0)))]
		if need[0] + need[1] > 0.01:
			country.trade_need[good] = need
		else:
			country.trade_need.erase(good)


static func _list_of(state: GameState, province: Province, market: Market, pop_class: String) -> Dictionary:
	## goods: coins one person of a class spends on each good on its list. comforts: good -> share of what it spends beyond that.
	var result := {"goods": {}, "cost": 0.0, "comforts": MarketMechanic.comfort_shares(state, market, pop_class)}
	for tier: String in MarketMechanic.TIERS:
		var basket := MarketMechanic.basket_of(state, market, pop_class, tier)
		for good: String in basket:
			var coins: float = basket[good] * market.prices[good]
			result.goods[good] = result.goods.get(good, 0.0) + coins
			result.cost += coins
	return result


static func _count_work(state: GameState, province: Province, market: Market, pop: Pop, stakes: Dictionary) -> void:
	## What it makes and uses up, shared between the workers and the owners of the place.
	var entry: Dictionary = state.jobs[pop.job]
	var done := pop.size * WorkMechanic.output_share(state, pop)
	var made: float = entry.amount * market.prices.get(entry.makes, 0.0) * done
	var shares := {}
	if pop.owner == SlaveryMechanic.STATE:
		return
	if SlaveryMechanic.is_owned(state, pop):
		shares.gentry = 1.0
	else:
		var owners := {}
		var part := 0.0
		if entry.building in ["works", "mine"]:
			owners = WorksOwnerMechanic.stakes(province, WorkMechanic.site(state, pop.job))
			part = 0.3 if not owners.is_empty() else 0.0
		elif entry.building == "land":
			owners = province.owners
			part = OwnersMechanic.rent_share(state, province)
		for owner: String in owners:
			if state.estate_rules.estates.has(owner):
				shares[owner] = owners[owner] * part
		shares[pop.pop_class] = shares.get(pop.pop_class, 0.0) + 1.0 - part
	for id: String in shares:
		_add(stakes.makes, entry.makes, id, made * shares[id])
		for good: String in entry.uses:
			_add(stakes.buys, good, id, entry.uses[good] * market.prices[good] * done * shares[id])


static func _add(table: Dictionary, good: String, id: String, coins: float) -> void:
	var those: Dictionary = table.get_or_add(good, {})
	those[id] = those.get(id, 0.0) + coins


# --- What a policy does ---

static func price_change(state: GameState, country: Country, good: String, imports: float, exports: float) -> float:
	## The part by which tariffs and duties move the price of a good at home, as a guess from last year's trade.
	var need: Array = country.trade_need.get(good, [0.0, 0.0])
	return state.trade_policy_rules.effects.passes_on * (imports * need[0] - exports * need[1])


static func _leak(country: Country, policy: Dictionary) -> float:
	## The part of the nation that a free port supplies without tariff.
	var all := 0.0
	var free := 0.0
	for center: String in country.trade_towns:
		all += country.trade_towns[center]
		if not find(policy, "free_port", center).is_empty():
			free += country.trade_towns[center]
	return free / all if all > 0.0 else 0.0


static func _points(state: GameState, country: Country, id: String, good: String, imports: float, exports: float, excise: float) -> float:
	## Satisfaction that an estate gains or loses by these rates on one good, before any limit.
	var rules: Dictionary = state.trade_policy_rules.effects
	var stakes: Dictionary = country.trade_stakes
	var coins := 0.0
	if imports != 0.0 or exports != 0.0:
		coins += (stakes.makes.get(good, {}).get(id, 0.0) - stakes.buys.get(good, {}).get(id, 0.0)) * price_change(state, country, good, imports, exports)
		if id == "merchants":
			coins -= (imports * flow(country, good, "in") + exports * flow(country, good, "out")) * rules.merchants_pay
	if excise != 0.0:
		coins -= excise * (stakes.taxed.get(good, {}).get(id, 0.0) + stakes.makes.get(good, {}).get(id, 0.0) * rules.makers_pay)
	return coins / maxf(country.estates[id].taxable, 1.0) * 100.0 * rules.point_per_percent


static func views(state: GameState, country: Country, policy: Dictionary, id: String) -> Dictionary:
	## What an estate thinks of each part of a policy: text -> points of satisfaction, next to free trade.
	if country.trade_stakes.is_empty() or not country.estates.has(id):
		return {}
	var most: float = state.trade_policy_rules.effects.most_points
	var general: float = state.rules.tariffs[policy.tariff]
	var result := {}
	var sum := 0.0
	if general > 0.0:
		for good: String in country.trade_need:
			sum += _points(state, country, id, good, general, 0.0, 0.0)
		result["Tariff of %s on imports" % percent(general)] = clampf(sum, -most, most)
	for rule: Dictionary in policy.rules:
		var points := 0.0
		match rule.kind:
			"protect", "exempt":
				points = _points(state, country, id, rule.what, import_rate(state, policy, rule.what) - general, 0.0, 0.0)
			"export_duty":
				points = _points(state, country, id, rule.what, 0.0, rate_of(state, "export_duty"), 0.0)
			"excise":
				points = _points(state, country, id, rule.what, 0.0, 0.0, rate_of(state, "excise"))
			"free_port":
				var all := sum
				for other: Dictionary in policy.rules:
					if other.kind in ["protect", "exempt"]:
						all += _points(state, country, id, other.what, import_rate(state, policy, other.what) - general, 0.0, 0.0)
				var town: float = country.trade_towns.get(rule.what, 0.0)
				var everyone := 0.0
				for people: float in country.trade_towns.values():
					everyone += people
				points = -all * town / maxf(everyone, 1.0)
		result[rule_name(state, rule)] = clampf(points, -most, most)
	return result


static func liking(state: GameState, country: Country, policy: Dictionary, id: String) -> float:
	var total := 0.0
	for points: float in views(state, country, policy, id).values():
		total += points
	return total


static func opinions(state: GameState, country: Country, policy: Dictionary) -> Dictionary:
	## Estate -> opinion from -100 to 100 of changing to a policy.
	var now := policy_of(country)
	var result := {}
	var poor := AssemblyMechanic.is_poor(country) and income(state, country, policy) > income(state, country, now) + 1.0
	for id: String in country.estates:
		result[id] = (liking(state, country, policy, id) - liking(state, country, now, id)) * state.trade_policy_rules.effects.opinion + (state.assembly_rules.rules.empty_treasury if poor else 0.0)
	return result


static func income(state: GameState, country: Country, policy: Dictionary, stopped: Array[String] = []) -> float:
	## Coins a month from tariffs, export duties and excise under a policy, as a guess from usual trade.
	## stopped: goods that would no longer come in.
	var now := policy_of(country)
	var falls: float = state.trade_policy_rules.effects.imports_fall
	var total := 0.0
	var free := 1.0 - _leak(country, policy)
	for good: String in country.trade_flows:
		var rate := import_rate(state, policy, good)
		var coins := flow(country, good, "in")
		if rate > 0.0 and coins > 0.0 and not good in stopped:
			total += rate * coins * free * clampf(1.0 - falls * (rate - import_rate(state, now, good)), 0.0, 1.5)
	for rule: Dictionary in policy.rules:
		var old := not find(now, rule.kind, rule.what).is_empty()
		if rule.kind == "export_duty":
			total += rate_of(state, rule.kind) * flow(country, rule.what, "out") * (1.0 if old else 1.0 - falls * rate_of(state, rule.kind))
		elif rule.kind == "excise":
			total += rate_of(state, rule.kind) * country.trade_stakes.get("excised", {}).get(rule.what, 0.0) * (1.0 if old else 0.9)
	return total


static func would_stop(state: GameState, country: Country, good: String, rate: float) -> bool:
	## Whether at today's prices no foreign cargo of a good would pay any more at this tariff.
	if flow(country, good, "in") <= 0.0:
		return false
	var rise := 1.0 + price_change(state, country, good, maxf(0.0, rate - import_rate(state, policy_of(country), good)), 0.0)
	for to: Market in state.markets.values():
		if MarketAreaMechanic.owner_of(state, to) != country.id or is_free_port(country, to.center):
			continue
		var worth: float = to.prices[good] * rise * (1.0 - rate)
		if country.homeland and state.homeland.sells.has(good) and TradeMechanic.homeland_has(state, good) \
				and worth - to.to_homeland * state.goods[good].bulk > TradeMechanic.homeland_price(state, country, good):
			return false
		for from: Market in state.markets.values():
			var seller: Country = state.countries[MarketAreaMechanic.owner_of(state, from)]
			if seller == country or not TradeMechanic.may_trade(state, seller, country):
				continue
			var share := TradeMechanic.dues(state, seller.id, country.id)
			if worth - to.prices[good] * share > from.prices[good] * (1.0 + share):
				var freight := Routes.freight(state, from.center, to.center)
				if not is_inf(freight) and worth - to.prices[good] * share - freight * state.goods[good].bulk > from.prices[good] * (1.0 + share):
					return false
	return true


static func effect_lines(state: GameState, country: Country, policy: Dictionary) -> PackedStringArray:
	## What changing to a policy would do, before it is agreed.
	var now := policy_of(country)
	var lines := PackedStringArray()
	var before := maxf(0.0, country.books().get("Tariffs", 0.0)) + maxf(0.0, country.books().get("Export duties", 0.0)) + maxf(0.0, country.books().get("Excise", 0.0))
	var stopped: Array[String] = []
	for good: String in state.goods:
		var will := import_rate(state, policy, good)
		if will > import_rate(state, now, good) and will >= rate_of(state, "protect") - 0.001 and would_stop(state, country, good, will):
			stopped.append(good)
	var after := maxf(0.0, before + income(state, country, policy, stopped) - income(state, country, now))
	lines.append("Income from trade policy about %s → %s coins a month." % [_coins(before), _coins(after)])
	var changes: Array = []
	for good: String in state.goods:
		var was := import_rate(state, now, good)
		var will := import_rate(state, policy, good)
		var exports_was := rate_of(state, "export_duty") if not find(now, "export_duty", good).is_empty() else 0.0
		var exports_will := rate_of(state, "export_duty") if not find(policy, "export_duty", good).is_empty() else 0.0
		var excise_was := rate_of(state, "excise") if not find(now, "excise", good).is_empty() else 0.0
		var excise_will := rate_of(state, "excise") if not find(policy, "excise", good).is_empty() else 0.0
		var price := (1.0 + price_change(state, country, good, will, exports_will)) * (1.0 + excise_will) / ((1.0 + price_change(state, country, good, was, exports_was)) * (1.0 + excise_was)) - 1.0
		if absf(price) >= 0.01:
			changes.append([good, price])
	for good in stopped:
		lines.append("At today's prices all imports of %s would stop." % good_name(state, good))
	changes.sort_custom(func(a: Array, b: Array) -> bool: return absf(a[1]) > absf(b[1]))
	var words: Array[String] = []
	for change: Array in changes.slice(0, 6):
		words.append("%s %+d%%" % [good_name(state, change[0]), roundi(change[1] * 100.0)])
	if not words.is_empty():
		lines.append("Prices at home, about: %s." % ", ".join(words))
	for rule: Dictionary in policy.rules:
		if rule.kind == "protect" and find(now, "protect", rule.what).is_empty():
			var seller := main_partner(state, country, rule.what, "in")
			if seller != "":
				lines.append("Standing with %s %d. They sell you the most %s." % [state.countries[seller].name, int(state.trade_policy_rules.abroad.standing), good_name(state, rule.what)])
	for rule: Dictionary in now.rules:
		if find(policy, rule.kind, rule.what).is_empty() and relies(state, rule):
			lines.append("Makers of %s have relied on their tariff for %d years. About %s of their works close." % [good_name(state, rule.what), years_of(state, rule), percent(state.trade_policy_rules.reliance.closes)])
	return lines


static func _coins(value: float) -> String:
	return String.num(roundf(value), 0)


# --- What the estates want ---

static func candidates(state: GameState, country: Country) -> Array[Dictionary]:
	## Every single change that could matter to anyone, as changes.
	var result: Array[Dictionary] = []
	var now := policy_of(country)
	var levels: Array = state.rules.tariffs.keys()
	var at := levels.find(country.tariff)
	for step: int in [-1, 1]:
		if at + step >= 0 and at + step < levels.size():
			result.append({"do": "tariff", "level": levels[at + step]})
	for rule: Dictionary in now.rules:
		result.append({"do": "end", "kind": rule.kind, "what": rule.what})
	if now.rules.size() >= int(state.trade_policy_rules.most_rules):
		return result
	for good: String in country.trade_need:
		if good in state.trade_policy_rules.nobody_asks:
			continue
		var need: Array = country.trade_need[good]
		if need[0] > 0.05 and find(now, "protect", good).is_empty() and find(now, "exempt", good).is_empty():
			result.append({"do": "add", "kind": "protect", "what": good})
			if state.rules.tariffs[country.tariff] > 0.0:
				result.append({"do": "add", "kind": "exempt", "what": good})
		if need[1] > 0.05 and find(now, "export_duty", good).is_empty():
			result.append({"do": "add", "kind": "export_duty", "what": good})
	if state.rules.tariffs[country.tariff] > 0.0:
		var best := ""
		for center: String in country.trade_towns:
			if state.markets.has(center) and find(now, "free_port", center).is_empty() and state.provinces[center].owner == country.id and (best == "" or country.trade_towns[center] > country.trade_towns[best]):
				best = center
		if best != "" and country.trade_towns.size() > 1 and not now.rules.any(func(rule: Dictionary) -> bool: return rule.kind == "free_port"):
			result.append({"do": "add", "kind": "free_port", "what": best})
	return result


static func wishes(state: GameState, country: Country, id: String) -> Array[Dictionary]:
	## Every change that would please an estate, the most welcome first: {asks, change, points}.
	var now := policy_of(country)
	var result: Array[Dictionary] = []
	if country.trade_stakes.is_empty() or not country.estates.has(id):
		return result
	var before := liking(state, country, now, id)
	for change in candidates(state, country):
		var points := liking(state, country, changed(now, change), id) - before
		if points > 0.0:
			result.append({"asks": "trade", "change": change, "points": points})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.points > b.points)
	return result


static func requests(state: GameState, country: Country, id: String) -> Dictionary:
	## The change an estate most wants made, and the rule it most wants ended: {add, end}, each empty or as in wishes().
	var result := {"add": {}, "end": {}}
	for wish in wishes(state, country, id):
		var which := "end" if wish.change["do"] == "end" else "add"
		if result[which].is_empty() and wish.points >= state.estate_rules.rules.worth_asking:
			result[which] = wish
	return result


# --- The two sides ---

static func side_of(state: GameState, country: Country, id: String) -> int:
	## 1 for protectionists, who gain by tariffs, -1 for free traders, 0 for those to whom it matters little.
	var high := liking(state, country, {"tariff": state.rules.tariffs.keys()[-1], "rules": []}, id)
	var from: float = state.trade_policy_rules.effects.side_from
	return 1 if high >= from else (-1 if high <= -from else 0)


static func sides(state: GameState, country: Country) -> Dictionary:
	## {protect, free: share of the seats, or of all power without an assembly, protectors, traders: estates}
	var result := {"protect": 0.0, "free": 0.0, "protectors": [], "traders": []}
	var shares := AssemblyMechanic.seats(state, country) if AssemblyMechanic.exists(country) else {}
	for id: String in country.estates:
		var share: float = shares.get(id, 0.0) if AssemblyMechanic.exists(country) else country.estates[id].power
		match side_of(state, country, id):
			1:
				result.protect += share
				result.protectors.append(id)
			-1:
				result.free += share
				result.traders.append(id)
	return result


static func _protection(state: GameState, country: Country, policy: Dictionary) -> float:
	## The average tariff on what the nation usually imports.
	var sum := 0.0
	var all := 0.0
	for good: String in country.trade_need:
		sum += import_rate(state, policy, good) * country.trade_need[good][0]
		all += country.trade_need[good][0]
	return sum / all if all > 0.0 else state.rules.tariffs[policy.tariff]


static func _count_losses(state: GameState, country: Country, higher: float, passed: bool) -> void:
	## A side that has lost several votes in a row grows angry.
	if absf(higher) < 0.002:
		return
	var winner := "protect" if (higher > 0.0) == passed else "free"
	var loser := "free" if winner == "protect" else "protect"
	country.trade_losses[winner] = 0
	country.trade_losses[loser] = country.trade_losses.get(loser, 0) + 1
	var rules: Dictionary = state.trade_policy_rules.votes
	if country.trade_losses[loser] < int(rules.losses):
		return
	country.trade_losses[loser] = 0
	var angry: Array = sides(state, country)["protectors" if loser == "protect" else "traders"]
	if angry.is_empty():
		return
	for province in country.provinces:
		for pop in province.pops:
			if pop.pop_class in angry and pop.owner == 0:
				UnrestMechanic.stir(pop, rules.militancy)
	state.log_event(country.id, "%s have lost %d votes on trade in a row. Militancy of the %s %+.1f." % ["The protectionists" if loser == "protect" else "The free traders", int(rules.losses),
		Chronicle.join_words(angry.map(func(id: String) -> String: return EstateMechanic.name_of(state, id))), rules.militancy], "estates")


# --- Changing the policy ---

static func voted(state: GameState, country: Country, issue: Dictionary, passed: bool) -> void:
	## Called by the assembly after its vote.
	var policy := wanted_by(country, issue)
	var views_of := opinions(state, country, policy)
	var higher := _protection(state, country, policy) - _protection(state, country, policy_of(country))
	for id: String in views_of:
		var estate: Dictionary = country.estates[id]
		if passed and views_of[id] < 0.0:
			EstateMechanic.shock(state, estate, views_of[id] / 100.0 * state.trade_policy_rules.votes.outvoted)
		elif not passed and id != issue.by and views_of[id] >= state.assembly_rules.rules.backs_from:
			EstateMechanic.shock(state, estate, state.assembly_rules.rules.lost)
	country.trade_voted = PoliticsMechanic.months(state)
	if passed:
		enact(state, country, policy)
	_count_losses(state, country, higher, passed)


static func order(state: GameState, country: Country, policy: Dictionary) -> void:
	## A ruler without an assembly decides alone. Those who lose by it are angrier than after a vote.
	var views_of := opinions(state, country, policy)
	var higher := _protection(state, country, policy) - _protection(state, country, policy_of(country))
	for id: String in views_of:
		EstateMechanic.shock(state, country.estates[id], clampf(views_of[id], -100.0, 100.0) / 100.0 * state.trade_policy_rules.votes[("by_order" if views_of[id] < 0.0 else "outvoted")])
	country.trade_voted = PoliticsMechanic.months(state)
	enact(state, country, policy)
	_count_losses(state, country, higher, true)


static func enact(state: GameState, country: Country, policy: Dictionary, as_answer := false) -> void:
	var before := policy_of(country)
	var liked := {}   ## Ended rule -> estate -> what it gave them.
	for rule: Dictionary in before.rules:
		if rule.kind == "protect" and find(policy, rule.kind, rule.what).is_empty() and relies(state, rule):
			liked[rule] = {}
			for id: String in country.estates:
				liked[rule][id] = views(state, country, before, id).get(rule_name(state, rule), 0.0)
	country.tariff = policy.tariff
	country.trade_rules = []
	for rule: Dictionary in policy.rules:
		var old := find(before, rule.kind, rule.what)
		country.trade_rules.append({"kind": rule.kind, "what": rule.what, "since": old.since if old.has("since") else PoliticsMechanic.months(state)})
	for rule: Dictionary in liked:
		_lose_shelter(state, country, rule, liked[rule])
	for rule in country.trade_rules:
		if rule.kind == "protect" and find(before, rule.kind, rule.what).is_empty():
			_offend(state, country, rule.what, as_answer)


static func end_rule(state: GameState, country: Country, kind: String, what: String) -> void:
	enact(state, country, changed(policy_of(country), {"do": "end", "kind": kind, "what": what}))


# --- Industries that rely on a tariff ---

static func years_of(state: GameState, rule: Dictionary) -> int:
	return floori((PoliticsMechanic.months(state) - rule.get("since", PoliticsMechanic.months(state))) / 12.0)


static func relies(state: GameState, rule: Dictionary) -> bool:
	return rule.kind == "protect" and years_of(state, rule) >= int(state.trade_policy_rules.reliance.years)


static func _lose_shelter(state: GameState, country: Country, rule: Dictionary, liked: Dictionary) -> void:
	var rules: Dictionary = state.trade_policy_rules.reliance
	for id: String in liked:
		if liked[id] >= 0.5:
			EstateMechanic.remember(state, country.estates[id], "Lost the protective tariff on %s" % good_name(state, rule.what), -liked[id] * rules.times)
	var closed := 0
	for province in country.provinces:
		for site: String in province.slots:
			if state.jobs[site].building != "works" or province.slots[site] <= 0:
				continue
			var makes := state.jobs.keys().any(func(job: String) -> bool: return WorkMechanic.site(state, job) == site and state.jobs[job].makes == rule.what)
			if makes:
				var gone := floori(province.slots[site] * rules.closes + state.rng.randf())
				if gone > 0:
					WorksOwnerMechanic.lose_levels(province, site, gone)
					closed += gone
	state.log_event(country.id, "The protective tariff on %s has ended after %d years.%s" % [good_name(state, rule.what), years_of(state, rule), " Levels of works that closed: %d." % closed if closed > 0 else ""], "estates")


# --- Other nations ---

static func _offend(state: GameState, country: Country, good: String, as_answer: bool) -> void:
	## A protective tariff costs standing with whoever sells the most of that good, and that nation may answer it once.
	var rules: Dictionary = state.trade_policy_rules.abroad
	var id := main_partner(state, country, good, "in")
	if id == "":
		return
	var lost: float = country.trade_flows[good]["in"][id]
	if lost < rules.answers_from:
		return
	var seller: Country = state.countries[id]
	DiplomacyMechanic.remember(state, id, country.id, "Protective tariffs", rules.standing, rules.most)
	if id == state.player and not as_answer:
		state.log_event(id, "%s has put a tariff of %s on %s. You sold them %s coins of it a month." % [country.name, percent(import_rate(state, policy_of(country), good)), good_name(state, good), _coins(lost)], "diplomacy")
	var now := PoliticsMechanic.months(state)
	if as_answer or id == state.player or now - seller.trade_answered.get(country.id, -100000) < rules.again_years * 12 or state.rng.randf() >= rules.answers:
		return
	if seller.trade_rules.size() >= int(state.trade_policy_rules.most_rules) or SubjectMechanic.bond(state, id).get("a", "") == country.id:
		return
	var target := ""
	for other: String in seller.trade_flows:
		if seller.trade_flows[other]["in"].get(country.id, 0.0) >= rules.answers_from and find(policy_of(seller), "protect", other).is_empty() and find(policy_of(seller), "exempt", other).is_empty() \
				and (target == "" or seller.trade_flows[other]["in"][country.id] > seller.trade_flows[target]["in"][country.id]):
			target = other
	if target == "":
		return
	seller.trade_answered[country.id] = now
	country.trade_answered[id] = now   ## The matter ends there.
	var coins: float = seller.trade_flows[target]["in"][country.id]
	enact(state, seller, changed(policy_of(seller), {"do": "add", "kind": "protect", "what": target}), true)
	state.log_event(country.id, "%s has answered our tariff on %s with a tariff of %s on %s. We sold them %s coins of it a month." % [seller.name, good_name(state, good), percent(rate_of(state, "protect")), good_name(state, target), _coins(coins)], "diplomacy")


# --- Each month ---

static func run_country(state: GameState, id: String) -> void:
	var country: Country = state.countries[id]
	if country.provinces.is_empty():
		return
	var now := PoliticsMechanic.months(state)
	if country.trade_voted < 0:   ## Policies are of different ages when the game begins.
		country.trade_voted = now - state.rng.randi_range(0, int(state.trade_policy_rules.again_years) * 12)
	if country.trade_stakes.is_empty() or (now + state.countries.keys().find(id)) % int(state.trade_policy_rules.memory.count_months) == 0:
		count_stakes(state, country)
	for rule in country.trade_rules.duplicate():
		if rule.kind == "free_port" and problem_with(state, country, {"tariff": country.tariff, "rules": [rule]}) != "":
			country.trade_rules.erase(rule)
	for good: String in country.boycotts.keys():
		if now >= country.boycotts[good] or country.trade_rules.is_empty() and state.rules.tariffs[country.tariff] < state.trade_policy_rules.trouble.boycott.tariff_from:
			country.boycotts.erase(good)
			state.log_event(country.id, "The boycott of %s is over." % good_name(state, good), "estates")
	if country.estates.is_empty():
		return
	if not country.boycotts.is_empty() or now - country.trade_trouble >= state.trade_policy_rules.trouble.gap_years * 12:
		_trouble(state, country)


static func is_old(state: GameState, country: Country) -> bool:
	return PoliticsMechanic.months(state) - country.trade_voted >= state.trade_policy_rules.again_years * 12


# --- Riots, boycotts and destroyed cargo ---

static func town_of(country: Country) -> Province:
	## Where the most craftsmen and labourers live.
	var best: Province = country.provinces[0]
	for province in country.provinces:
		if province.people_in("artisans") + province.people_in("labourers") > best.people_in("artisans") + best.people_in("labourers"):
			best = province
	return best


static func _trouble(state: GameState, country: Country) -> void:
	var rules: Dictionary = state.trade_policy_rules.trouble
	if country.boycotts.is_empty():
		for rule in country.trade_rules:
			var riots: bool = rule.kind == "excise" and rule.what in rules.riot.goods or rule.kind == "protect" and rule.what == "grain" and MarketMechanic.dearness(state, state.home_market(country)) >= rules.riot.bread
			if riots and state.rng.randf() < rules.riot.yearly / 12.0:
				begin_riot(state, country, rule)
				return
		for good in _resented(state, country):
			if state.rng.randf() < rules.boycott.yearly / 12.0:
				begin_boycott(state, country, good)
				return
	if state.rng.randf() >= rules.cargo.yearly / 12.0 or country.event.get("id", "") == "cargo_destroyed":
		return
	for good: String in country.boycotts:
		if main_partner(state, country, good, "in") != "":
			destroy_cargo(state, country, good)
			return
	for rule in country.trade_rules:
		if rule.kind != "exempt" or main_partner(state, country, rule.what, "in") == "":
			continue
		for id: String in country.trade_stakes.makes.get(rule.what, {}):
			if country.estates.has(id) and country.estates[id].satisfaction < rules.boycott.below and views(state, country, policy_of(country), id).get(rule_name(state, rule), 0.0) <= -rules.cargo.hurts:
				destroy_cargo(state, country, rule.what)
				return


static func _resented(state: GameState, country: Country) -> Array[String]:
	## Goods that pay an excise or a high tariff, whose largest buyers are dissatisfied.
	var rules: Dictionary = state.trade_policy_rules.trouble.boycott
	var result: Array[String] = []
	for good: String in state.trade_policy_rules.excise_goods:
		if good == "salt":   ## Nobody can do without it.
			continue
		var policy := policy_of(country)
		if find(policy, "excise", good).is_empty() and (import_rate(state, policy, good) < rules.tariff_from or flow(country, good, "in") < 1.0):
			continue
		var buyers: Dictionary = country.trade_stakes.taxed.get(good, {})
		var most := ""
		for id: String in buyers:
			if country.estates.has(id) and (most == "" or buyers[id] > buyers[most]):
				most = id
		if most != "" and country.estates[most].satisfaction < rules.below:
			result.append(good)
	return result


static func begin_riot(state: GameState, country: Country, rule: Dictionary) -> void:
	country.trade_trouble = PoliticsMechanic.months(state)
	var town := town_of(country)
	var name := rule_name(state, rule)
	EventMechanic.fire(state, country, "trade_riot", town.largest_culture(), town.id, {"rule": {"kind": rule.kind, "what": rule.what}, "good": name.left(1).to_lower() + name.substr(1)})


static func begin_boycott(state: GameState, country: Country, good: String) -> void:
	var rules: Dictionary = state.trade_policy_rules.trouble.boycott
	country.trade_trouble = PoliticsMechanic.months(state)
	country.boycotts[good] = PoliticsMechanic.months(state) + int(rules.months)
	state.log_event(country.id, "People boycott %s because of what the state charges on it. Purchases -%s for %d months." % [good_name(state, good), percent(rules.share), int(rules.months)], "estates")


static func destroy_cargo(state: GameState, country: Country, good: String) -> void:
	var rules: Dictionary = state.trade_policy_rules.trouble.cargo
	var owner := main_partner(state, country, good, "in")
	country.trade_trouble = PoliticsMechanic.months(state)
	var home := state.home_market(country)
	var center := home.center if state.provinces[home.center].owner == country.id else country.capital
	for market_id: String in country.trade_towns:
		if state.markets.has(market_id) and state.provinces[market_id].owner == country.id and state.markets[market_id].imported.get(good, 0.0) > state.markets[center].imported.get(good, 0.0) if state.markets.has(center) else false:
			center = market_id
	var coins := clampf(country.trade_flows[good]["in"][owner] * rules.months, rules.least, rules.most)
	if state.markets.has(center):
		state.markets[center].take(good, coins / state.markets[center].prices[good])
	EventMechanic.fire(state, country, "cargo_destroyed", state.provinces[center].largest_culture(), center, {"nation": owner, "good": good_name(state, good), "coins": roundi(coins)})


static func answer(state: GameState, country: Country, scope: Dictionary, choice: String) -> void:
	var rules: Dictionary = state.trade_policy_rules.trouble
	var town: Province = state.provinces[scope.province]
	match choice:
		"repeal":
			end_rule(state, country, scope.rule.kind, scope.rule.what)
			_stir(state, town, rules.riot.calm)
		"wait":
			for province in country.provinces:
				_stir(state, province, rules.riot.wait if province == town else rules.riot.wait_everywhere)
		"soldiers":
			_stir(state, town, rules.riot.soldiers, rules.riot.soldiers_aware)
			for id: String in ["labourers", "artisans"]:
				if country.estates.has(id):
					EstateMechanic.remember(state, country.estates[id], "Soldiers sent against a riot", rules.riot.soldiers_points)
		"pay":
			var coins := minf(scope.coins, maxf(country.treasury, 0.0))
			country.note_money("Compensation", -coins)
			state.countries[scope.nation].note_money("Compensation", coins)
		"refuse":
			DiplomacyMechanic.remember(state, scope.nation, country.id, "Destroyed cargo", rules.cargo.standing)


static func _stir(state: GameState, province: Province, militancy: float, aware := 0.0) -> void:
	for pop in province.pops:
		if not SlaveryMechanic.is_owned(state, pop):
			UnrestMechanic.stir(pop, militancy, aware)


static func answer_lines(state: GameState, country: Country, scope: Dictionary, choice: String) -> PackedStringArray:
	var rules: Dictionary = state.trade_policy_rules.trouble
	var town: Province = state.provinces[scope.province]
	var free: Array[Pop] = []
	for pop in town.pops:
		if not SlaveryMechanic.is_owned(state, pop):
			free.append(pop)
	var now := EffectMechanic.average_militancy(free)
	var stirred := func(points: float) -> String:
		return "Militancy in %s %+.1f. %.1f → %.1f." % [town.name, points, now, clampf(now + points, 0.0, UnrestMechanic.MOST)]
	var lines := PackedStringArray()
	match choice:
		"repeal":
			lines.append("%s ends." % rule_name(state, scope.rule))
			var policy := changed(policy_of(country), {"do": "end", "kind": scope.rule.kind, "what": scope.rule.what})
			lines.append("Income about %+d coins a month." % roundi(income(state, country, policy) - income(state, country, policy_of(country))))
			lines.append(stirred.call(rules.riot.calm))
		"wait":
			lines.append(stirred.call(rules.riot.wait))
			lines.append("Militancy in the rest of the nation %+.1f." % rules.riot.wait_everywhere)
		"soldiers":
			lines.append(stirred.call(rules.riot.soldiers))
			lines.append("Consciousness in %s %+.1f." % [town.name, rules.riot.soldiers_aware])
			lines.append_array(EffectMechanic.lines(state, country, scope, [{"type": "estates", "estates": ["labourers", "artisans"], "points": rules.riot.soldiers_points}]))
		"pay":
			lines.append("Costs %d coins." % scope.coins)
		"refuse":
			lines.append("Standing with %s %d." % [state.countries[scope.nation].name, int(rules.cargo.standing)])
	return lines


# --- Computer-run countries ---

static func review(state: GameState, country: Country, ruler: Dictionary) -> void:
	## Once a year a ruler looks for a better policy: one that the strong estates like more, and that pays when money is short.
	if country.trade_stakes.is_empty() or country.estates.is_empty():
		return
	var rules: Dictionary = state.trade_policy_rules.rulers
	var now := PoliticsMechanic.months(state)
	var short: bool = RulerMechanic.months_saved(country) < 1.0
	var assembly := AssemblyMechanic.exists(country)
	if assembly:
		if country.assembly.is_empty() or not country.assembly.yours.is_empty() or now < country.assembly.rests.get("trade", -100000) + state.assembly_rules.rules.ask_again_years * 12 \
				or not is_old(state, country) and not short:
			return
	elif now - country.trade_voted < (rules.short_years if short else rules.order_years) * 12:
		return
	var before := policy_of(country)
	var best := {}
	var most: float = _score(state, country, ruler, before) + rules.better_by
	var changes := candidates(state, country)
	if short and before.rules.size() < int(state.trade_policy_rules.most_rules):
		for good: String in state.trade_policy_rules.excise_goods:
			if find(before, "excise", good).is_empty():
				changes.append({"do": "add", "kind": "excise", "what": good})
	for change in changes:
		var policy := changed(before, change)
		var score := _score(state, country, ruler, policy)
		if score > most and problem_with(state, country, policy) == "":
			most = score
			best = policy
	if best.is_empty():
		return
	if assembly:
		best.asks = "trade"
		Commands.bring_issue(state, country.id, best)
	else:
		Commands.set_trade_policy(state, country.id, best)


static func _score(state: GameState, country: Country, ruler: Dictionary, policy: Dictionary) -> float:
	var rules: Dictionary = state.trade_policy_rules.rulers
	var score := 0.0
	for id: String in country.estates:
		score += liking(state, country, policy, id) * country.estates[id].power
	var levels: Array = state.rules.tariffs.keys()
	score -= absi(levels.find(policy.tariff) - levels.find(country.usual_tariff)) * rules.usual
	var saved := RulerMechanic.months_saved(country)
	if saved < ruler.saves:
		score += rules.money * (1.0 - saved / maxf(ruler.saves, 0.1)) * income(state, country, policy) / maxf(RulerMechanic.monthly_costs(country), 1.0)
	return score
