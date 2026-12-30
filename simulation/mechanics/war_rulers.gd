class_name WarRulerMechanic
extends RefCounted
## How computer nations start, fight and end wars. They use Commands like the player.
## Their appetite is under "war" in data/rulers.json and the pace is under "rulers" in data/war.json.

const HEAVY_SHIPS: Array[String] = ["ship_of_the_line", "ironclad", "steel_battleship"]   ## From oldest to newest.


static func run(state: GameState, country: Country, ruler: Dictionary, yearly: bool) -> void:
	var wars := WarMechanic.wars_of(state, country.id)
	FortRulerMechanic.run(state, country, ruler, yearly, not wars.is_empty())
	_keep_militia(state, country, wars)
	Commands.set_equipment(state, country.id, EquipmentMechanic.NEW if RulerMechanic.months_saved(country) >= 2.0 else EquipmentMechanic.REPAIRS)
	if wars.is_empty():
		_lay_up_ships(state, country)
		_keep_garrison(state, country)
		if not state.revolts.is_empty():
			_put_down(state, country)
		if yearly:
			_renew_fleet(state, country)
			_consider(state, country, ruler)
		return
	_raise(state, country, wars)
	_order_ships(state, country, wars)
	_order_army(state, country, wars)
	for war in wars:
		Commands.set_conduct(state, country.id, war.id, LootingMechanic.choose(state, country, war))
		if state.wars.has(war.id):
			_seek_peace(state, country, war)


static func garrison(state: GameState, country: Country) -> int:
	## Companies it keeps in peace, because many of its people are held down.
	var rules: Dictionary = state.war_rules.garrison
	if RulerMechanic.months_saved(country) < rules.months_saved:
		return 0
	var people := 0.0
	for province in country.provinces:
		for pop in province.pops:
			if pop.owner != 0 or StandingMechanic.entry(state, country.id, pop.culture).militancy > 0.0:
				people += pop.size
	return maxi(mini(ceili(people / rules.people), int(rules.most)), ClientMechanic.garrison_wanted(state, country))


static func companies(state: GameState, country: Country) -> int:
	return state.units_of(country.id).filter(func(unit: ArmyUnit) -> bool: return ArmyMechanic.is_regular(state, unit)).size()


static func _keep_garrison(state: GameState, country: Country) -> void:
	## One new company a month, in the province with the most people that has none.
	if companies(state, country) >= garrison(state, country):
		return
	var places := country.provinces.filter(func(place: Province) -> bool: return place.occupier == "" and not state.revolts.has(place.id) and state.units_in(place.id).is_empty())
	places.sort_custom(func(a: Province, b: Province) -> bool: return a.population() > b.population())
	_raise_one(state, country, places, "company")


static func compare(state: GameState, on: bool) -> void:
	## Switched on while a ruler compares many nations, so that each is only measured once. Nobody may gain or lose
	## people, soldiers or money until it is switched off again.
	state.comparing = on
	state.powers_known = {}


static func power(state: GameState, country: String) -> float:
	## Soldiers it has, and could soon raise and pay.
	if state.comparing:
		if not state.powers_known.has(country):
			state.powers_known[country] = _measure_power(state, country)
		return state.powers_known[country]
	return _measure_power(state, country)


static func _measure_power(state: GameState, country: String) -> float:
	var rules: Dictionary = state.war_rules.rulers
	var men := 0.0
	for unit in state.units_of(country):
		if ArmyMechanic.is_regular(state, unit):
			men += unit.pop.size
	var could: float = state.population_of(country) * rules.draft * clampf(state.countries[country].treasury / rules.treasury, 0.2, 1.5)
	return maxf(men, could)


# --- Starting ---

static func _consider(state: GameState, country: Country, ruler: Dictionary) -> void:
	var rules: Dictionary = state.war_rules.rulers
	var taste: Dictionary = ruler.get("war", {})
	if taste.is_empty() or state.calendar.year - int(state.rules.start.year) < rules.peaceful_years or state.rng.randf() > taste.eager * (rules.rival_eager if state.rivals.has(country.id) else 1.0):
		return
	if country.treasury < rules.treasury + RulerMechanic.monthly_costs(country) * 3.0 or country.provinces.any(func(place: Province) -> bool: return state.revolts.has(place.id)):
		return
	compare(state, true)
	var wish := choose(state, country, taste)
	compare(state, false)
	if not wish.is_empty():
		Commands.declare_war(state, country.id, wish.other, wish.aim, wish.province)


static func choose(state: GameState, country: Country, taste: Dictionary) -> Dictionary:
	## The war it would start now: {other, aim, province}, or {} if none is worth it.
	var rules: Dictionary = state.war_rules.rulers
	var ours := power(state, country.id)
	var seats := ClaimMechanic.seats_of(state, country)
	var ways := MarchingMechanic.ways_from(state, country.id, country.capital)
	var best: Province = null
	var most: float = state.war_rules.weighing.least
	var debtor := ""   ## Whom to fight for a payment, if no land is worth a war.
	var owed: float = state.war_rules.weighing.payment_least
	for other: Country in state.countries.values():
		if other.id == state.hospital_rules.country or WarMechanic.problem(state, country.id, other.id) != "":
			continue
		var odds := (ours + DiplomacyMechanic.help_in_attack(state, country.id, other.id)) / maxf(power(state, other.id) + DiplomacyMechanic.help_expected(state, other.id, country.id), 1.0)
		if odds < rules.stronger_by:
			continue
		var due := _weigh_payment(state, country, other.id)
		if due > owed:
			owed = due
			debtor = other.id
		for province in WarMechanic.targets(state, country.id, other.id):
			var next_door := province.neighbours.any(func(id: String) -> bool: return state.provinces[id].owner == country.id)
			if not next_door and not taste.get("by_sea", false) or province.id == other.capital:
				continue
			var control := ClaimMechanic.expected_control(state, province, seats)
			if control < rules.least_control:
				continue
			var parts := weigh(state, country, province, control, ways)
			var score := 0.0
			for part: String in parts:
				score += parts[part]
			if score > most:
				most = score
				best = province
	if best != null:
		return {"other": best.owner, "aim": "province", "province": best.id}
	return {"other": debtor, "aim": "payment", "province": ""} if debtor != "" else {}


static func _weigh_payment(state: GameState, country: Country, other: String) -> float:
	## Points for a war that takes coins and no land: against a rival, a closed market or a nation that breaks its word.
	var parts := _grievances(state, country, other)
	if not (parts.has("Their rival") or parts.has("Trade dispute") or parts.has("Broken promises")) or not DiplomacyMechanic.can_reach(state, country.id, other):
		return -INF
	if WarMechanic.cause(state, country.id, other, "payment", "") == "":
		parts["No just cause"] = -float(state.war_rules.weighing.no_cause)
	if not DiplomacyMechanic.share_border(state, country.id, other):
		parts["No shared border"] = -float(state.war_rules.weighing.no_border)
	return DiplomacyMechanic.total(parts) - _their_share(state, country.id, other) * state.war_rules.weighing.their_strength


static func _their_share(state: GameState, country: String, other: String) -> float:
	## How strong the other side would be for each soldier of its own, at most 2.
	return minf((power(state, other) + DiplomacyMechanic.help_expected(state, other, country)) / maxf(power(state, country), 1.0), 2.0)


static func weigh(state: GameState, country: Country, province: Province, control: float, ways: Dictionary) -> Dictionary:
	## Reason -> points for or against a war for a province. Numbers are under "weighing" in data/war.json.
	## control: what the country could keep there, from ClaimMechanic.expected_control. ways: from its capital, as in peace.
	var rules: Dictionary = state.war_rules.weighing
	var other: String = province.owner
	var parts := {"The land": state.claims_rules.rulers.worth.get(province.worth, 1) * rules.worth}
	var goods: Array = state.rulers[country.ruler].get("claims", {}).get("wants", []).filter(func(good: String) -> bool: return province.known_for.has(good))
	if not goods.is_empty():
		parts["Goods they want"] = goods.size() * rules.wanted_good
	if province.neighbours.any(func(id: String) -> bool: return state.provinces[id].owner == country.id):
		parts["Next to their land"] = float(rules.next_door)
	if WarMechanic.cause(state, country.id, other, "province", province.id) != "":
		parts["A just cause"] = float(rules.cause)
	else:
		parts["No just cause"] = -float(rules.no_cause)
	parts.merge(_grievances(state, country, other))
	if province.defences >= FortMechanic.fort_level(state):
		parts["A fort"] = -float(rules.fort)
	parts["Control they could keep"] = (control - rules.control_expected) * rules.control
	var trip := _trip(state, country, province, ways)
	parts["Distance"] = -trip.days / 30.0 * rules.month_away
	if not DiplomacyMechanic.share_border(state, country.id, other):
		parts["No shared border"] = -rules.no_border - trip.days / 30.0 * rules.far_month_away
	var ours := maxf(power(state, country.id), 1.0)
	parts["Enemy strength"] = -_their_share(state, country.id, other) * rules.their_strength
	var needed: float = (power(state, other) + DiplomacyMechanic.help_expected(state, other, country.id)) * state.war_rules.expedition.stronger_by   ## A small enemy needs a small army.
	var companies := clampi(ceili(minf(ours, needed) / state.rules.armies.men), int(state.war_rules.expedition.least_companies), int(state.war_rules.rulers.most_companies))
	var cost: float = companies * (trip.fare + state.rules.armies.men * (state.unit_types[ArmyMechanic.foot_of(state, country.id)].pay_per_man + trip.freight) * rules.war_months)
	parts["Money"] = -minf(cost / maxf(country.treasury, 1.0), 2.0) * rules.money
	if trip.fare > 0.0:
		var ships := _fleet(state, other) - _fleet(state, country.id)
		if ships > 0:
			parts["Enemy ships"] = -ships * rules.their_ships
		var unfed: float = 1.0 - _can_feed(state, country, province.id) / (companies * state.rules.armies.men)
		if unfed > 0.0:
			parts["Too little food for an army"] = -unfed * rules.overseas_supply
		parts["Strange water"] = -(1.0 - PresenceMechanic.of(state, country.id, Seas.port(state, province.id))) * rules.strange_water
		var rested: float = (PoliticsMechanic.months(state) - country.last_landing) / (rules.rest_years * 12.0)
		if rested < 1.0:
			parts["The last landing"] = -(1.0 - rested) * rules.last_landing
	return parts


static func _grievances(state: GameState, country: Country, other: String) -> Dictionary:
	## What it holds against a nation, whichever province it wants.
	var rules: Dictionary = state.war_rules.weighing
	var parts := {}
	var feeling := DiplomacyMechanic.standing(state, country.id, other)
	if absf(feeling) >= 1.0:
		parts["Bad blood" if feeling < 0.0 else "Friendship"] = -feeling / 10.0 * rules.ten_standing
	if state.rivals.get(country.id, "") == other:
		parts["Their rival"] = float(rules.rival)
	if state.countries[other].embargoes.has(country.id):
		parts["Trade dispute"] = float(rules.embargo)
	var broken: float = state.diplomacy_rules.trust.start - state.trust[other]
	if broken > 0.0:
		parts["Broken promises"] = broken / 10.0 * rules.ten_trust
	if DiplomacyMechanic.defenders(state, other, country.id).is_empty() and power(state, other) * rules.weak_by < power(state, country.id):
		parts["Weak and alone"] = float(rules.weak_alone)
	return parts


static func _trip(state: GameState, country: Country, province: Province, ways: Dictionary) -> Dictionary:
	## Days for an army to reach a province from the capital, the fare of a landing for one unit, 0 if it can march,
	## and the freight for one man's food each month.
	## The enemy's other provinces are left out: ways is worked out in peace, when their land is closed.
	var best := {"days": INF, "fare": 0.0, "freight": 0.0}
	for id: String in province.neighbours:
		if ways.has(id):
			var days: float = ways[id].days + MarchingMechanic.days_between(state, id, province.id, country.id)
			if days < best.days:
				best = {"days": days, "fare": 0.0, "freight": 0.0}
	for from: String in state.sea.get(province.id, {}):
		if ways.has(from) and state.provinces[from].owner == country.id:
			var days: float = ways[from].days + MarchingMechanic.days_between(state, from, province.id, country.id) + state.war_rules.landing.gather_ships_days
			if days < best.days:
				best = {"days": days, "fare": Seas.fare(state, from, province.id, true),
					"freight": PresenceMechanic.days_between(state, country.id, from, province.id) * state.market_rules.between_centers_a_day * state.goods.grain.bulk}
	return best if best.days < INF else {"days": 360.0, "fare": 0.0, "freight": 0.0}


static func _can_feed(state: GameState, country: Country, coast: String) -> float:
	## Men it could feed after a landing: from its ships, across the beach or in the harbour, and off the land.
	if state.unit_types[ArmyMechanic.foot_of(state, country.id)].get("lives_off_land", false):
		return INF
	var ships := state.units_of(country.id).filter(func(unit: ArmyUnit) -> bool:
		return NavyMechanic.is_ship(state, unit) and unit.mustering == 0 and not unit.laid_up and unit.hull > 0.6 and NavyMechanic.can_reach(state, unit, Seas.port(state, coast)))
	return SeaLaneMechanic.men_fed(state, country.id, coast, ships) + SupplyMechanic.larder(state, state.provinces[coast]) / state.war_rules.expedition.larder_months


static func _fleet(state: GameState, country: String) -> float:
	## Its strength at sea, counted in frigates.
	var sum := 0.0
	for unit in state.units_of(country):
		if NavyMechanic.is_ship(state, unit):
			sum += NavyMechanic.guns(state, unit)
	return sum


# --- Fighting ---

static func _raise(state: GameState, country: Country, wars: Array[Dictionary]) -> void:
	var rules: Dictionary = state.war_rules.rulers
	var companies := 0
	var ships := {}   ## Kind -> how many.
	for unit in state.units_of(country.id):
		match ArmyMechanic.kind(state, unit).category:
			"soldiers":
				companies += int(ArmyMechanic.is_regular(state, unit) and ArmyMechanic.holds_land(state, unit))   ## Horse and guns come on top.
			"ships":
				ships[unit.type] = ships.get(unit.type, 0) + 1
	var theirs := 0
	for war in wars:
		for enemy: String in WarMechanic.foes(war, country.id):
			for unit in state.units_of(enemy):
				theirs += int(ArmyMechanic.is_regular(state, unit))
	var wanted := clampi(ceili(state.population_of(country.id) * rules.draft_raised / state.rules.armies.men), int(rules.least_companies), int(rules.most_companies))
	wanted = mini(maxi(wanted, theirs + 1), int(rules.most_companies))
	var places := country.provinces.filter(func(place: Province) -> bool: return place.occupier == "" and not state.revolts.has(place.id))
	places.sort_custom(func(a: Province, b: Province) -> bool: return a.population() > b.population())
	var spare := 250.0 if wars.any(func(war: Dictionary) -> bool: return country.id in war.defenders) else 500.0
	for i in int(rules.raise_monthly):
		var type := _next_kind(state, country)
		if type != "company" and country.treasury > spare * 4.0 and _raise_one(state, country, places, type):
			continue
		if companies < wanted and country.treasury > spare and _raise_one(state, country, places, "company"):
			companies += 1
	if country.treasury > rules.treasury:
		var type := _next_ship(state, country, ships, rules)
		if type != "":
			_raise_one(state, country, places.filter(func(place: Province) -> bool: return place.harbour > 0 and Routes.is_coast(state, place.id)), type)


static func _next_kind(state: GameState, country: Country) -> String:
	## Marines, Horse and guns in proportion to its Foot.
	var rules: Dictionary = state.war_rules.rulers
	var have := {}
	for unit in state.units_of(country.id):
		have[unit.type] = have.get(unit.type, 0) + 1
	var foot: int = have.get(ArmyMechanic.foot_of(state, country.id), 0)
	if country.techs.has(state.unit_types.marines.tech) and foot >= rules.foot_per_marines * (have.get("marines", 0) + 0.5) \
			and country.provinces.any(func(place: Province) -> bool: return place.harbour >= state.unit_types.marines.harbour and place.occupier == "" and Routes.is_coast(state, place.id)):
		return "marines"
	for type: String in ["battery", "horse"]:
		if foot >= rules["foot_per_" + type] * (have.get(type, 0) + 0.5):
			return type
	return "company"


static func _keep_militia(state: GameState, country: Country, wars: Array[Dictionary]) -> void:
	## Called out while a stronger enemy stands on its land, and sent home when nobody does.
	var out := MilitiaMechanic.is_out(state, country.id)
	if wars.is_empty() and not out:
		return
	var theirs := 0.0
	for province in country.provinces:
		theirs += enemies_in(state, country.id, province)
		if province.occupier != "":
			theirs += 1.0
	if out and (wars.is_empty() or theirs <= 0.0):
		Commands.call_militia(state, country.id, false)
	elif not out and theirs > _army_of(state, country.id):
		Commands.call_militia(state, country.id, true)


static func _next_ship(state: GameState, country: Country, ships: Dictionary, rules: Dictionary) -> String:
	## Frigates first, and then the best heavy ship it knows. War boats only while it knows nothing better.
	if not country.techs.has("frigates"):
		return "war_boats" if ships.get("war_boats", 0) < rules.warships else ""
	if ships.get("frigate", 0) + ships.get("steam_frigate", 0) < rules.warships:
		return "steam_frigate" if country.techs.has(state.unit_types.steam_frigate.tech) else "frigate"
	if country.techs.has(state.unit_types.torpedo_boat.tech) and ships.get("torpedo_boat", 0) < rules.torpedo_boats \
			and state.home_market(country).stock.steel >= state.unit_types.torpedo_boat.goods.steel:   ## Small ports can build these.
		return "torpedo_boat"
	var heavy := 0
	for type: String in HEAVY_SHIPS:
		heavy += ships.get(type, 0)
	return best_heavy_ship(state, country) if heavy < rules.ships_of_the_line else ""


static func best_heavy_ship(state: GameState, country: Country) -> String:
	var best := ""
	for type: String in HEAVY_SHIPS:
		if country.techs.has(state.unit_types[type].tech):
			best = type
	return best


static func _renew_fleet(state: GameState, country: Country) -> void:
	## In peace, a rich nation builds the newest kind of heavy ship and then breaks up its oldest, one at a time.
	var best := best_heavy_ship(state, country)
	if best == "" or RulerMechanic.months_saved(country) < state.war_rules.rulers.mans_ships_above:
		return
	var oldest: ArmyUnit = null
	for unit in state.units_of(country.id):
		if unit.type in HEAVY_SHIPS and (oldest == null or HEAVY_SHIPS.find(unit.type) < HEAVY_SHIPS.find(oldest.type)):
			oldest = unit
	if oldest == null or oldest.type == best:
		return
	var yards := country.provinces.filter(func(place: Province) -> bool: return place.harbour >= state.unit_types[best].harbour and Routes.is_coast(state, place.id) and place.occupier == "")
	if _raise_one(state, country, yards, best):
		Commands.disband_unit(state, country.id, oldest.id)


static func _raise_one(state: GameState, country: Country, places: Array, type: String) -> bool:
	var goods := ArmyMechanic.goods_to_raise(state, type, country)
	var asked := {}   ## Markets that do not have what it takes, and now know that someone wants it.
	for place: Province in places:
		var market := state.market_at(place)
		var missing := goods.keys().filter(func(good: String) -> bool: return good != "weapons" and market.stock[good] < goods[good])
		if not missing.is_empty():
			if not asked.has(market):
				asked[market] = true
				for good: String in missing:
					market.demand[good] += goods[good]
			continue
		for pop in place.pops:
			if pop.pop_class in ["farmers", "labourers", "tribesmen"] and not SlaveryMechanic.is_owned(state, pop) and Commands.raise_unit(state, country.id, pop.id, type) == "":
				return true
	return false


static func _order_ships(state: GameState, country: Country, wars: Array[Dictionary]) -> void:
	## Stay with their own landing, or cut off that of the enemy, or else blockade its best harbour, if its ships there
	## are no stronger. If they are, guard the home port.
	## Damaged ships, and those that stronger enemies wait for outside, stay in port. Mothballed ones are manned again.
	for unit in state.units_of(country.id):
		if unit.laid_up and unit.mustering == 0:
			Commands.return_to_service(state, country.id, unit.id)
	var ships := state.units_of(country.id).filter(func(unit: ArmyUnit) -> bool: return NavyMechanic.is_ship(state, unit) and unit.tile != "" and not unit.retreating and not unit.laid_up)
	if ships.is_empty():
		return
	var target := ""
	var best := -1
	for province in state.countries[WarMechanic.foe(wars[0], country.id)].provinces:
		if Seas.port(state, province.id) != "" and province.harbour > best:
			best = province.harbour
			target = Seas.port(state, province.id)
	var landing := _landing_water(state, country, wars)
	if landing != "":
		target = landing
	var ours := 0.0
	var theirs := 0.0
	for ship: ArmyUnit in ships:
		ours += NavyMechanic.strength(state, ship) if ship.hull > 0.6 and target != "" and NavyMechanic.can_reach(state, ship, target) else 0.0
	for unit: ArmyUnit in state.units.values():
		if unit.tile == target and target != "" and NavyMechanic.is_ship(state, unit) and WarMechanic.at_war(state, country.id, unit.country):
			theirs += NavyMechanic.strength(state, unit)
	var guards := {}   ## Home tile -> strength of the ships fit to guard it.
	var waiting := {}  ## Tile -> strength of the enemy patrols there.
	for ship: ArmyUnit in ships:
		if ship.hull > 0.6:
			var port := Seas.port(state, ship.province())
			guards[port] = guards.get(port, 0.0) + NavyMechanic.strength(state, ship)
	for unit: ArmyUnit in state.units.values():
		if NavyMechanic.on_patrol(state, unit) and WarMechanic.at_war(state, country.id, unit.country):
			waiting[unit.tile] = waiting.get(unit.tile, 0.0) + NavyMechanic.strength(state, unit)
	for ship: ArmyUnit in ships:
		var home := Seas.port(state, ship.province())
		var to := target if target != "" and ours > theirs and ship.hull > 0.6 and NavyMechanic.can_reach(state, ship, target) else home
		if ship.tile != to and (ship.voyage.is_empty() or ship.voyage.back() != to):
			Commands.sail(state, country.id, ship.id, to)
		ship.patrol = ship.hull > 0.6 and (to != home or waiting.get(home, 0.0) <= guards.get(home, 0.0))


static func _landing_water(state: GameState, country: Country, wars: Array[Dictionary]) -> String:
	## The sea tile where its own army lands or gets its supplies, or else where an enemy army does. "" if there is none.
	## An army that goes home needs the boats where it stands.
	var leaves := PoliticsMechanic.months(state) < country.home_until
	for unit in state.units_of(country.id):
		if not unit.at_sea and unit.line < 1.0 and Seas.port(state, unit.province()) != "" and (leaves or unit.coast == ""):
			return Seas.port(state, unit.province())
		if not unit.at_sea and unit.coast != "":
			return Seas.port(state, unit.coast)
		if (unit.landing or unit.boarding > 0) and not unit.route.is_empty() and WarMechanic.holder(state.provinces[unit.route[0]]) != country.id:
			return Seas.port(state, unit.route[0])
	for war in wars:
		for enemy: String in WarMechanic.foes(war, country.id):
			for coast: String in state.sea_lanes.get(enemy, {}):
				return Seas.port(state, coast)
	return ""


static func _lay_up_ships(state: GameState, country: Country) -> void:
	## In peace, ships guard their home port, and are mothballed while money is short.
	var saved := RulerMechanic.months_saved(country)
	for unit in state.units_of(country.id):
		if not NavyMechanic.is_ship(state, unit) or unit.tile == "":
			continue
		var home := Seas.port(state, unit.province())
		if unit.laid_up:
			if unit.mustering == 0 and saved > state.war_rules.rulers.mans_ships_above:
				Commands.return_to_service(state, country.id, unit.id)
		elif saved < state.war_rules.rulers.mothballs_below and NavyMechanic.nearest_port(state, unit) != "":
			if NavyMechanic.in_port(state, unit):
				Commands.mothball(state, country.id, unit.id)
			elif unit.voyage.is_empty():
				Commands.go_into_port(state, country.id, unit.id)
		elif saved < 2.0:
			Commands.disband_unit(state, country.id, unit.id)   ## It has no harbour to lie in.
		elif unit.tile != home and unit.voyage.is_empty():
			Commands.sail(state, country.id, unit.id, home)
		else:
			unit.patrol = unit.hull > 0.6 if unit.patrol else unit.hull >= 1.0


static func enemies_in(state: GameState, country: String, province: Province) -> float:
	var sum := 0.0
	for unit in state.units_in(province.id):
		if not unit.at_sea and not NavyMechanic.is_ship(state, unit) and not FortMechanic.in_fort(state, unit) and WarMechanic.at_war(state, country, unit.country):
			sum += BattleMechanic.strength(state, unit, province)
	return sum


static func _order_army(state: GameState, country: Country, wars: Array[Dictionary]) -> void:
	## Everyone goes to one place: first to free their own land, and then to what the war is about.
	var units := state.units_of(country.id).filter(func(unit: ArmyUnit) -> bool:
		return not NavyMechanic.is_ship(state, unit) and not ArmyMechanic.kind(state, unit).get("stays", false) and not unit.at_sea and unit.mustering == 0 and not unit.retreating and not unit.garrison and not BattleMechanic.in_battle(state, unit))
	if units.is_empty():
		return
	var ours := 0.0
	for unit: ArmyUnit in units:
		ours += BattleMechanic.strength(state, unit, state.provinces[unit.province()])
	var target := ""
	var least := INF
	var in_danger := false
	for province in country.provinces:
		var against := enemies_in(state, country.id, province)
		if (against > 0.0 or province.occupier != "" or province.siege_by != "") and against < least:
			in_danger = true
			least = against
			target = province.id
	var going_home := _goes_home(state, country, units)
	if in_danger and ours < least * 0.7:
		target = ""   ## Too strong for us now. Stay together at home until more companies are ready.
	elif not in_danger and not going_home:
		target = _attack_target(state, country, wars, units, ours)
	if target == "":
		target = country.capital if state.provinces[country.capital].occupier == "" else WarMechanic.nearest_own(state, country.id, units[0].province())
	var known := {}
	var landing: Array[ArmyUnit] = []   ## Those who can only get there by a landing abroad.
	var coast := ""
	for unit: ArmyUnit in units:
		if target == "" or unit.province() == target or unit.boarding > 0 or not going_home and _is_holding(state, unit):
			continue
		var from := unit.province()
		var key := from + "|" + unit.entered_from
		if not known.has(key):
			known[key] = MarchingMechanic.ways_from(state, country.id, from, unit.entered_from)
		var dest := target
		var route := MarchingMechanic.route_to(known[key], dest)
		if route.is_empty():
			var zoc := FortMechanic.hostile_zoc(state, country.id)
			var blocking: String = zoc[from][0] if zoc.has(from) else zoc[target][0] if zoc.has(target) else ""
			if blocking != "" and blocking != from and not MarchingMechanic.route_to(known[key], blocking).is_empty():
				dest = blocking
				route = MarchingMechanic.route_to(known[key], dest)
		var beach := _landing_on(state, country.id, from, route)
		if beach != "":
			landing.append(unit)
			coast = beach
		elif unit.route.is_empty() or unit.route.back() != dest:
			Commands.move_unit(state, country.id, unit.id, dest, known)
	if not landing.is_empty():
		_land(state, country, wars, landing, target, coast, known)


static func _goes_home(state: GameState, country: Country, units: Array) -> bool:
	## An army that has gone hungry abroad for too long gives up, and does not come back at once.
	var rules: Dictionary = state.war_rules.expedition
	var month := PoliticsMechanic.months(state)
	if units.any(func(unit: ArmyUnit) -> bool: return unit.hungry_months >= rules.hungry_months and state.provinces[unit.province()].owner != country.id):
		country.home_until = month + int(rules.home_months)
	return month < country.home_until


static func _landing_on(state: GameState, country: String, from: String, route: Array[String]) -> String:
	## The first coast abroad that a route goes ashore on, or "" if it does not. Coasts already taken count
	## too, so that no stream of reinforcements follows.
	for next in route:
		if not state.provinces[from].neighbours.has(next) and (state.provinces[next].owner != country or WarMechanic.holder(state.provinces[next]) != country):
			return next
		from = next
	return ""


static func _land(state: GameState, country: Country, wars: Array[Dictionary], units: Array[ArmyUnit], target: String, coast: String, known: Dictionary) -> void:
	## A landing is prepared: the army gathers in its best harbour, and sails only if it is strong, rich and safe enough.
	## Without that it waits. Numbers are under "expedition" in data/war.json.
	var rules: Dictionary = state.war_rules.expedition
	var month := PoliticsMechanic.months(state)
	var harbour := _harbour_for(state, country, coast)
	if harbour == "":
		return
	var ready: Array[ArmyUnit] = []
	for unit in units:
		if unit.province() == harbour:
			ready.append(unit)
		elif state.provinces[unit.province()].owner == country.id and (unit.route.is_empty() or unit.route.back() != harbour):
			Commands.move_unit(state, country.id, unit.id, harbour, known)
	var rest: int = rules.load_months if state.provinces[target].owner == country.id else rules.rest_months   ## Less to free its own land.
	if month - country.last_landing < rest:
		return   ## The last fleet may still be loading. Its units keep their orders.
	ready.resize(mini(ready.size(), int(Seas.harbour(state, harbour).loads * rules.load_months)))
	if state.provinces[coast].owner != country.id:   ## No more than can be fed there.
		var fed := _can_feed(state, country, coast)
		while not ready.is_empty() and FortMechanic.men_in(ready) > fed:
			ready.pop_back()
	var against := 0.0
	for war in wars:
		for enemy: String in WarMechanic.foes(war, country.id):
			if enemy in [state.provinces[target].owner, state.provinces[target].occupier]:
				against += _army_of(state, enemy)
	var ours := 0.0
	for unit in ready:
		ours += BattleMechanic.strength(state, unit, state.provinces[target])
	if ready.size() < rules.least_companies or ours < against * rules.stronger_by \
			or country.treasury < ready.size() * Seas.fare(state, harbour, coast, true) or not _is_safe(state, country.id, harbour, coast):
		return
	country.last_landing = month
	for unit in ready:
		if unit.route.is_empty() or unit.route.back() != target:
			Commands.move_unit(state, country.id, unit.id, target, known)


static func _harbour_for(state: GameState, country: Country, coast: String) -> String:
	## Its own harbour that can load the most units for a coast, and the nearest of those.
	var best := ""
	var most := 0
	for province in country.provinces:
		if province.occupier != "" or state.revolts.has(province.id) or Routes.at_sea(state, province.id, coast) == INF:
			continue
		var loads := int(Seas.harbour(state, province.id).loads)
		if loads > most or loads == most and Routes.at_sea(state, province.id, coast) < Routes.at_sea(state, best, coast):
			best = province.id
			most = loads
	return best


static func _is_safe(state: GameState, country: String, from: String, to: String) -> bool:
	## Whether no enemy patrols the way, unless its own frigates are there too.
	var tiles := Seas.voyage(state, from, to)
	var hunted := {}
	var guarded := {}
	for unit: ArmyUnit in state.units.values():
		if unit.tile in tiles and NavyMechanic.on_patrol(state, unit):
			if unit.country == country:
				guarded[unit.tile] = true
			elif WarMechanic.at_war(state, country, unit.country):
				hunted[unit.tile] = true
	return hunted.keys().all(func(tile: String) -> bool: return guarded.has(tile))


static func _is_holding(state: GameState, unit: ArmyUnit) -> bool:
	## An army that is about to take a province stays to finish.
	return state.provinces[unit.province()].siege_by == unit.country


static func _attack_target(state: GameState, country: Country, wars: Array[Dictionary], units: Array, ours: float) -> String:
	var fronts: Array = []   ## [war, enemy], leaders first.
	for war in wars:
		for enemy: String in WarMechanic.foes(war, country.id):
			fronts.append([war, enemy])
	for front: Array in fronts:
		var war: Dictionary = front[0]
		var enemy: String = front[1]
		var aims: bool = country.id in war.attackers and war.aim == "province" and state.provinces[war.province].owner == enemy
		if ours < 0.8 * _army_of(state, enemy) or ours < 200.0:
			continue
		if aims and not state.provinces[war.province].occupier in war.attackers and FortMechanic.can_surround(state, state.provinces[war.province], units):
			return war.province
		var held: bool = war.attacker == country.id and war.aim == "province"
		var ways := MarchingMechanic.ways_from(state, country.id, units[0].province())
		var best := ""
		var nearest := INF
		for province in state.countries[enemy].provinces:
			if held and _landing_on(state, country.id, units[0].province(), MarchingMechanic.route_to(ways, province.id)) != "":
				continue   ## It stays to hold what it came for.
			if not ways.has(province.id):
				continue
			var days: float = ways[province.id].days - province.harbour * state.war_rules.expedition.harbour_days
			if days < nearest and province.occupier == "" and FortMechanic.can_surround(state, province, units) and enemies_in(state, country.id, province) < ours * 0.8:
				best = province.id
				nearest = days
		if best != "":
			return best
		if aims:
			return war.province
	return ""


static func _army_of(state: GameState, country: String) -> float:
	var sum := 0.0
	for unit in state.units_of(country):
		if not NavyMechanic.is_ship(state, unit) and not ArmyMechanic.kind(state, unit).get("stays", false):
			sum += BattleMechanic.strength(state, unit, state.provinces[unit.province()])
	return sum


static func _block_the_road(state: GameState, country: Country) -> bool:
	## Meets rebels on the march in the province they go to, if its soldiers can beat them there. The capital comes first.
	## True when they have their orders. Otherwise it raises a company there, and _put_down looks for a weaker place.
	var coming := RebelMarchMechanic.marching_on(state, country.id)
	coming.sort_custom(func(a: Revolt, b: Revolt) -> bool: return a.target == country.capital and b.target != country.capital)
	for revolt in coming:
		var place: Province = state.provinces[revolt.target]
		var against := RebelMarchMechanic.strength_of(state, revolt)
		var ready := _ready_for(state, country, place)
		var ours := BattleMechanic.power_of(state, ready, place)
		if ours < against * 1.1:
			if country.treasury > 250.0 and not state.revolts.has(place.id):
				_raise_one(state, country, [place], "company")
			continue
		var known := {}
		for unit in ready:
			if unit.province() != place.id and (unit.route.is_empty() or unit.route.back() != place.id):
				Commands.move_unit(state, country.id, unit.id, place.id, known)
		return true
	return false


static func _ready_for(state: GameState, country: Country, target: Province) -> Array[ArmyUnit]:
	## Soldiers who can be sent to a province of their own.
	return state.units_of(country.id).filter(func(unit: ArmyUnit) -> bool:
		return ArmyMechanic.is_regular(state, unit) and unit.mustering == 0 and not unit.at_sea and not unit.retreating \
			and not FortMechanic.is_surrounded(state, unit) and (not unit.garrison or unit.province() == target.id) and not BattleMechanic.in_battle(state, unit))


static func _put_down(state: GameState, country: Country) -> void:
	## Gathers soldiers against the weakest rising and marches when they are strong enough.
	if _block_the_road(state, country):
		return
	var rules: Dictionary = state.war_rules.rulers
	var target: Province = null
	var against := 0.0
	for province in RevoltMechanic.in_arms(state, country.id):
		var theirs := enemies_in(state, country.id, province)
		if target == null or theirs < against:
			target = province
			against = theirs
	if target == null:
		return
	var men := FortMechanic.men_in(state.units_of(country.id).filter(func(unit: ArmyUnit) -> bool: return ArmyMechanic.is_regular(state, unit)))
	var ready := _ready_for(state, country, target)
	var ours := BattleMechanic.power_of(state, ready, target)
	if men < against * rules.against_rebels and country.treasury > 250.0:
		var places := country.provinces.filter(func(place: Province) -> bool: return place.occupier == "" and not state.revolts.has(place.id))
		places.sort_custom(func(a: Province, b: Province) -> bool: return a.population() > b.population())
		for i in int(rules.raise_monthly):
			_raise_one(state, country, places, "company")
	if ours < against * 1.1:
		return
	var known := {}
	for unit in ready:
		if unit.province() != target.id and (unit.route.is_empty() or unit.route.back() != target.id):
			Commands.move_unit(state, country.id, unit.id, target.id, known)


# --- Peace ---

static func _seek_peace(state: GameState, country: Country, war: Dictionary) -> void:
	## Asks for as much as its score will buy, gives up what it must, or calls it even.
	if not WarMechanic.leads(war, country.id):
		return
	var enemy := WarMechanic.foe(war, country.id)
	var score := WarMechanic.score(state, war, country.id)
	if score > 0.0:
		var terms := PeaceMechanic.choose(state, war, country.id)
		var has_aim: bool = war.aim in ["payment", "freedom"] or war.defender == country.id \
			or terms.demands.any(func(demand: Dictionary) -> bool: return demand.get("province", "") == war.province)
		if has_aim and not terms.demands.is_empty() and (enemy == state.player or PeaceMechanic.can_impose(state, war, country.id, terms) or PeaceMechanic.would_accept(state, war, enemy, terms)):
			Commands.offer_peace(state, country.id, war.id, terms)
			return
	elif enemy == state.player:
		var terms := PeaceMechanic.choose(state, war, enemy)
		if not terms.demands.is_empty() and PeaceMechanic.would_accept(state, war, country.id, terms):
			Commands.offer_peace(state, country.id, war.id, terms)
			return
	if PeaceMechanic.would_accept(state, war, country.id, PeaceMechanic.even()) and state.rng.randf() < 0.25:
		Commands.offer_peace(state, country.id, war.id, PeaceMechanic.even())
