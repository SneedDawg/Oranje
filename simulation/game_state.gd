class_name GameState
extends RefCounted
## Everything that is true about the world right now. Holds no rules of its own.

const NEWS_KEPT := 150

var goods := {}
var jobs := {}
var classes := {}
var cultures := {}
var rules := {}
var laws := {}
var families := {}           ## Groups of related peoples, from close kin to broad families. See Ancestry.
var distances := {}          ## "culture+culture" -> 0 to 1. Exceptions to the family distances.
var homeland := {}           ## From data/homeland.json.
var arrivals: Array = []     ## From data/arrivals.json.
var docks_rules := {}        ## From data/docks.json. See DocksMechanic.
var slave_trade := {}        ## From data/slave_trade.json.
var landed_last_year := 0.0  ## Captives landed in all countries in about the last 12 months. It sets their price.
var waiting_to_sail := {}    ## Number of a wave in arrivals -> people gathering in the Old World.
var sea := {}                ## coastal province -> {coastal province -> distance}. See Routes.
var areas := {}              ## From data/areas.json: a name and a region for each.
var regions := {}            ## From data/regions.json.
var place_names := {}        ## From data/province_names.json. See PlaceNames.
var sea_tiles := {}          ## From data/sea_tiles.json. See Seas.
var ports := {}              ## coastal province -> its sea tile.
var sea_ways := {}           ## tile -> {tile -> the next tile on the way there}.
var sea_far := {}            ## tile -> {tile -> distance}.
var sea_days := {}           ## Ways across the sea for each country, worked out when needed. See PresenceMechanic.
var presence := {}           ## country -> {tile -> 0 to 1}. See PresenceMechanic.
var to_west_edge := {}       ## coastal province -> distance to the ships from the Old World.
var open_days := {}          ## province -> {neighbour -> days without a road}. The ground never changes. See Travel.
var steps_known := {}        ## province -> {neighbour -> days along today's roads and boats}, worked out when needed. See Travel.
var hospital := {}           ## How the light and the hospital are doing. See HospitalMechanic.
var caste_names := {}        ## From data/castes.json.
var texts := {}              ## Sentences from data/encyclopedia.json.
var histories := {}          ## Each country before the game starts, from data/histories.json.
var gene_slots: Array = []   ## What each character of a gene code means. See Genes.

var news := {}                ## Kinds of news, from data/news.json.
var alert_rules := {}         ## From data/alerts.json. See Alerts.
var notices: Array[Dictionary] = []   ## News for the player that the interface has not looked at yet.

var calendar := Calendar.new()
var countries := {}   ## id -> Country
var markets := {}     ## Province id of its center -> Market. See MarketAreaMechanic.
var market_rules := {}   ## From data/markets.json.
var food_rules := {}      ## From food.json.
var provinces := {}   ## id -> Province
var units := {}       ## id -> ArmyUnit
var revolts := {}     ## province id -> Revolt
var records := {}        ## What the ledger shows of earlier months and years. See RecordsMechanic.
var public_works := {}   ## From data/public_works.json.
var roads := {}:         ## "province+province" -> {from, to, level, neglect}. Use Travel.road_level and PublicWorksMechanic.set_road.
	set(value):
		roads = value
		steps_known = {}
var mint_rules := {}         ## From data/mint.json.
var debt_rules := {}         ## From data/debt.json.
var banks := {}              ## Country -> its bank. See DebtMechanic.
var pattern_rules := {}  ## From data/patterns.json. See EquipmentMechanic and MilitiaMechanic.
var hospital_rules := {} ## From data/hospital.json.
var claims_rules := {}   ## From data/claims.json.
var institution_rules := {}   ## From data/institutions.json. See InstitutionMechanic for the six below.
var area_provinces := {}   ## Area -> the ids of its provinces.
var coastal_areas := {}    ## Area -> true if any of its provinces has a coast.
var boats := {}            ## Coast -> {coast of another area -> days in a small boat}. Worked out when needed.
var held := {}             ## Area -> {institution -> 0 to 1, the share of its people who live with it}.
var lessons := {}          ## Area -> {institution -> what it learns in a year, and from where}.
var places_know := {}      ## Place off the map -> {institution: true}.
var fuel_rules := {}          ## From data/fuel.json. See HeatingMechanic.
var method_rules := {}        ## From data/methods.json. See MethodMechanic.
var deposit_rules := {}       ## From data/deposits.json. See MineMechanic.
var fishing_rules := {}       ## From data/fishing.json. See FishingMechanic.
var research_rules := {}      ## From data/research.json. See ResearchMechanic and LiteracyMechanic.
var began := {}            ## Institution -> year it began, anywhere.
var possible_until := {}   ## Institution -> last year in which some nation could have begun it.
var ways := {}           ## From data/ways.json.
var mixing_rules := {}   ## From data/mixing.json. See OriginMechanic.
var standing := {}       ## From data/standing.json.
var events := {}         ## From data/events.json.
var decisions := {}      ## From data/decisions.json.
var customs := {}        ## From data/customs.json.
var war_rules := {}      ## From data/war.json.
var wars := {}           ## id -> war. See WarMechanic.
var next_war := 1
var war_history: Array = []   ## Records of the wars that are over, oldest first. See WarRecordMechanic.
var diplomacy_rules := {}   ## From data/diplomacy.json, with the types of clients.json among its pacts.
var client_rules := {}      ## From data/clients.json.
var former_nations := {}    ## Nations of the past, from data/former_nations.json.
var nation_rules := {}      ## From data/nations.json.
var next_client := 1
var pacts := {}:         ## id -> agreement between two nations. See DiplomacyMechanic. After any change call DiplomacyMechanic.pacts_changed.
	set(value):
		pacts = value
		pacts_known = {}
var pacts_known := {}    ## Country, and "country>country" -> its agreements, worked out when needed. See DiplomacyMechanic.
var powers_known := {}   ## Country -> its strength, only while a ruler compares nations. See WarRulerMechanic.compare.
var comparing := false
var next_pact := 1
var trust := {}          ## Country id -> how well it keeps its word, 0 to 100.
var rivals := {}         ## Country id -> the nation it sees as its rival. Only computer nations have one.
var memories := {}       ## "a>b" -> {cause -> {points, month}}: what a remembers of b.
var offers: Array = []   ## Agreements offered to the player: {id, from, kind, good, target, month}.
var refusals := {}       ## "from>to>kind" -> month the offer was refused.
var threats := {}        ## "from>to" -> month of the last threat.
var calls: Array = []    ## Calls to war waiting for the player: {war, from, friend, side, month}.
var truces := {}         ## "country+country" -> month the truce ends.
var battles := {}        ## Province id -> the battle there. See BattleMechanic.
var blockades := {}      ## country -> {tile -> {enemy: true}}. See NavyMechanic.
var sea_lanes := {}      ## country -> {coast -> its lane this month}. Only for armies abroad. See SeaLaneMechanic.
var claims := {}         ## Country id -> the claim on stateless land it is working on. See ClaimMechanic.
var estate_rules := {}   ## From data/estates.json.
var assembly_rules := {}   ## From data/assembly.json.
var settling_rules := {}   ## From data/settling.json.
var land_rules := {}     ## From data/land.json.
var water_rules := {}    ## From data/water.json. See WaterMechanic for the seven below.
var rivers := {}         ## From data/rivers.json.
var lakes := {}          ## From data/lakes.json. Only the map uses them.
var river_at := {}       ## Province id -> the rivers it lies on.
var water := {}          ## River -> the great projects on it.
var boat_ways := {}:     ## "province+province" -> true where boats run today. Replace it whole.
	set(value):
		boat_ways = value
		steps_known = {}
var dry_regions := {}    ## Region -> month its dry year ends.
var low_rivers := {}     ## River -> {country -> the use that gets water first}, while it runs low.
var water_touched := {}  ## Provinces that a project served last month.
var faith_rules := {}     ## From data/faiths.json.
var tribe_rules := {}     ## From data/tribes.json.
var clans_landed := 0     ## Clans that have come over the sea. The next one takes the next name.
var clergy_rules := {}   ## From data/clergy.json.
var intoxicant_rules := {}   ## From data/intoxicants.json.
var trade_policy_rules := {}   ## From data/trade_policy.json.
var spending_rules := {}  ## From data/spending.json.
var household_rules := {}   ## From data/households.json.
var revolt_rules := {}    ## From data/revolts.json.
var rulers := {}      ## From data/rulers.json.
var unit_types := {}  ## From data/units.json.
var player := ""
var dev_tools_used := false   ## So that nobody takes a game with shortcuts in it for a fair trial. See DevTools.
var rng := RandomNumberGenerator.new()

var known_distances := {}     ## "country culture" -> distance to its first people, worked out once. See CasteMechanic.
var known_faiths := {}        ## "country culture" -> faith -> share, worked out once. See FaithMechanic.
var known_kin := {}           ## "country culture" -> whether it is kin to the first people.
var known_standings := {}     ## "country culture" -> how the state treats it. See StandingMechanic.
var known_lists := {}         ## class -> what its basic list costs at base prices. See ExpectationMechanic.list_cost.
var known_spread := {}        ## Where each people lives, counted once a day when asked. See NationMechanic.share_ruled.
var _working_classes := {}
var _sea_groups := {}         ## Coast -> its sea, worked out once. See sea_group_of.
var known_contact := {}       ## class -> class -> [attention, closeness], worked out once. See ContactMechanic.
var _next_pop := 1
var _next_unit := 1
var _next_revolt := 1


func add_pop(culture: String, genes: String, pop_class: String, province: String, size: float) -> Pop:
	var pop := Pop.new()
	pop.id = _next_pop
	_next_pop += 1
	pop.culture = culture
	pop.genes = genes
	pop.ancestry = Ancestry.of_culture(self, culture).duplicate()
	pop.pop_class = pop_class
	pop.way = cultures[culture].get("way", "")
	pop.province = province
	pop.faith = FaithMechanic.usual_of(self, culture, provinces[province].owner, pop.id)
	pop.size = size
	pop.literacy = LiteracyMechanic.usual(self, provinces[province].owner, pop_class)
	provinces[province].pops.append(pop)
	return pop


func class_works(pop_class: String) -> bool:
	## True for classes that take jobs. Merchants and gentry do not.
	if _working_classes.is_empty():
		for job: String in jobs:
			_working_classes[jobs[job]["class"]] = true
	return _working_classes.has(pop_class)


func new_unit_id() -> int:
	_next_unit += 1
	return _next_unit - 1


func new_revolt_id() -> int:
	_next_revolt += 1
	return _next_revolt - 1


func sea_group_of(province: String) -> int:
	## A number that all coasts share between which ships can sail, or -1 inland.
	if not sea.has(province):
		return -1
	if _sea_groups.is_empty():
		var next_group := 0
		for coast: String in sea:
			if _sea_groups.has(coast):
				continue
			var group := next_group
			next_group += 1
			_sea_groups[coast] = group
			var stack: Array[String] = [coast]
			while not stack.is_empty():
				var here: String = stack.pop_back()
				var links: Dictionary = sea[here]
				for other: String in links:
					if not _sea_groups.has(other) and links[other] < INF:
						_sea_groups[other] = group
						stack.append(other)
	return _sea_groups.get(province, -1)


func provinces_of(country: String) -> Array[Province]:
	return countries[country].provinces


func give_province(province: Province, country: String) -> void:
	## An empty country leaves the land without a state.
	if province.owner != country:
		RecordsMechanic.note_change(self, province.owner, "Provinces lost", -province.population())
		RecordsMechanic.note_change(self, country, "Provinces gained", province.population())
	if countries.has(province.owner):
		countries[province.owner].provinces.erase(province)
	if province.owner != country:
		province.control = 0.0
		province.public_work = {}
		province.has_seat = false
		province.factor = ""
		province.trade_works.erase("mint")   ## Whoever loses the capital loses the mint.
		province.trade_neglect.erase("mint")
		province.no_slavery = false   ## A new ruler starts without the old one's orders.
		for pop in province.pops:
			pop.governs = false
		for id in province.neighbours:   ## Nobody goes on building a road into another country.
			var other: Province = provinces.get(id)
			if other != null and other.public_work.get("to", "") == province.id and country != "" and other.owner != country:
				other.public_work = {}
	province.owner = country
	known_spread = {}
	if country != "":
		countries[country].provinces.append(province)
	PlaceNames.give(self, province)
	MarketAreaMechanic.new_owner(self, province)


func units_of(country: String) -> Array[ArmyUnit]:
	var result: Array[ArmyUnit] = []
	for unit: ArmyUnit in units.values():
		if unit.country == country:
			result.append(unit)
	return result


func units_in(province: String) -> Array[ArmyUnit]:
	var result: Array[ArmyUnit] = []
	for unit: ArmyUnit in units.values():
		if unit.pop.province == province:
			result.append(unit)
	return result


func population_of(country: String) -> float:
	## Civilians and soldiers.
	var total := 0.0
	for province in provinces_of(country):
		total += province.population()
	for unit in units_of(country):
		total += unit.pop.size
	return total


func total_population() -> float:
	var total := 0.0
	for province: Province in provinces.values():
		total += province.population()
	for unit: ArmyUnit in units.values():
		total += unit.pop.size
	return total


func soldiers_in(province: String) -> Array[Pop]:
	var result: Array[Pop] = []
	for unit in units_in(province):
		result.append(unit.pop)
	return result


func everyone_in(province: Province) -> Array[Pop]:
	## Civilians, then soldiers standing there.
	if units.is_empty():
		return province.pops
	var result: Array[Pop] = province.pops.duplicate()
	result.append_array(soldiers_in(province.id))
	return result


func market_at(province: Province) -> Market:
	## Where its people buy and sell. While a game is being set up, and for land without a state, only the usual prices.
	return markets[province.market] if markets.has(province.market) else _usual_prices()


func home_market(country: Country) -> Market:
	## Where the government itself buys: the market of the capital.
	var capital: Province = provinces.get(country.capital)
	if capital != null and capital.owner == country.id:
		return market_at(capital)
	return market_at(country.provinces[0]) if not country.provinces.is_empty() else _usual_prices()


func _usual_prices() -> Market:
	var market := Market.new()
	market.setup(goods)
	for good: String in market.stock:
		market.stock[good] = 0.0
	return market


func marriage_law_in(country: String) -> Dictionary:
	return laws.marriage[countries[country].marriage_law if country != "" else rules.stateless.marriage_law]


func caste_law_in(country: String) -> Dictionary:
	return laws.castes[countries[country].caste_law if country != "" else rules.stateless.caste_law]


func log_event(country: String, text: String, kind := "routine", province := "", culture := "", war := 0, nation := "") -> void:
	## kind is one of those in data/news.json. war: whose record it opens. nation: the country it tells of, whose facts its card shows. Land without a state has nobody to send the news to.
	if not countries.has(country):   ## Nor do rebels.
		return
	var events: Array[Dictionary] = countries[country].events
	var event := {"date": calendar.text(), "text": text, "kind": kind, "province": province, "culture": culture}
	if war != 0:
		event.war = war
	if nation != "":
		event.nation = nation
	events.append(event)
	if events.size() > NEWS_KEPT:
		# Great events are remembered longer than routine ones.
		var oldest := events.find_custom(func(old: Dictionary) -> bool: return not news.get(old.kind, {}).get("important", false))
		events.remove_at(maxi(oldest, 0))
	if country == player and kind != "routine":
		notices.append(event)
		if notices.size() > NEWS_KEPT:
			notices.pop_front()


func log_abroad(country: String, text: String, province := "", culture := "") -> void:
	## Tells the player of a great event in someone else's land.
	if country == player:
		return
	var place: String = countries[country].name if country != "" else "the lands without a state"
	log_event(player, "News from %s. %s" % [place, text], "abroad", province, culture)
