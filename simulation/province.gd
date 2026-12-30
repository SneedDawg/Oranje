class_name Province
extends RefCounted

var id: String
var name: String              ## What its owner calls it now. See PlaceNames.
var base_name: String         ## Its name in provinces.json, and without a state.
var description: String
var owner: String             ## Country id. Empty for land without a state. Change it with GameState.give_province.
var fertility: float
var market := ""              ## Province id of the market center its people use. Change it with MarketAreaMechanic.join.
var haul := 0.0               ## Coins to carry one unit of bulk 1 to or from that center while prices are normal.
var bread_grown := 1.0        ## Share of the grain its people eat that grew here or in its area. They pay no carrying for that.
var near := {}                ## Good -> share of what the works of its area need that the area makes itself. See NearbyMechanic.
var on_site := {}             ## Good -> share of what this province's works need that this province makes itself. See NearbyMechanic.
var grain_sent := 0.0         ## Share of its harvest that leaves the province.
var store := 0.0              ## Grain in its barns and town stores. See FoodMechanic.
var wild_fed := 0.0           ## Tribesmen whom the wild land fed this month. See TribeMechanic.
var store_own := 0.0          ## The part of it that grew here.
var state_grain := 0.0        ## Grain in the state granary here, for the whole area.
var grain_given := 0.0        ## What it sold or gave this month.
var granary_quiet := 12       ## Months since it last gave any. Below 0 just after it ran empty.
var granary := 0              ## Level of its granary, 0 for none.
var granary_neglect := 0      ## Months its upkeep went unpaid.
var fish_eaten := 0.0         ## Share of their food that people ate as fish this month.
var arrived := 0.0            ## Grain brought from the market center this month.
var stored_lately := PackedFloat32Array()   ## Months of food in store at the end of each of the last 12 months.
var bread_sales := 0.0        ## Coins people paid this month for grain that grew here and never left.
var last_bread_sales := 0.0
var carrying := 0.0           ## What people here paid this month to have goods carried, until PaidWorkMechanic pays it out.
var rent_due := 0.0           ## Rent from this month's work, until OwnersMechanic pays it out.
var neighbours: Array[String] = []
var area := ""                ## In data/areas.json. An area lies in a region.
var number := 0               ## Red + 256 * green of its colour in map/provinces.png.
var km2 := 0                  ## Its size in square kilometres, measured from map/provinces.png. Towns cover it, see LandMechanic.built_goal.
var center := Vector2.ZERO    ## Where its name is written on the map.
var worth := ""               ## Poor, Fair, Good or Rich. For the map only.
var known_for: Array[String] = []   ## Goods and features the map shows.
var ground := "grassland"     ## How hard it is to cross. See travel in public_works.json.
var occupier := ""            ## The enemy that holds it in a war, or empty. See BattleMechanic.
var siege_by := ""            ## The country that is taking it now.
var siege := 0.0              ## 0 to 1, how far that has come.
var control_before := 0.0     ## Control before it was occupied.
var looted := 0.0              ## 0 to 1, how much of it enemy soldiers have stripped. It recovers over years. See LootingMechanic.
var looting := {}             ## Country id -> how much its soldiers have stripped since the last settling.
var lost_by := {}             ## Country id -> month it lost this province in a war.
var harbour := 0              ## Level of its harbour works, 0 for an open beach. See Seas.harbour.
var harbour_neglect := 0      ## Months its upkeep went unpaid.
var defences := 0             ## Level of its defences, 0 for none. See FortMechanic.
var defences_neglect := 0     ## Months their upkeep went unpaid.
var fort_food := 1.0          ## 0 to 1, how full the stores of its fort are.
var storm_by := ""            ## The country that is storming its fort now, or empty.
var manor := 0                ## Level of the manor of the gentry here, 0 for none. See EstateBuildingMechanic.
var mill := ""                ## The estate that owns the grain mill here, or empty.
var mill_toll := 0.0          ## Coins its owners took last month.
var trade_works := {}         ## Trade building -> its level. See TradeWorksMechanic.
var trade_neglect := {}       ## Trade building -> months its upkeep went unpaid.
var heating := 0.0            ## Fuel one person burns at home in an average month. See HeatingMechanic.
var gathered := 1.0           ## Share of it that farmers find for themselves.
var cut := {}                 ## Timber and peat taken this month: good -> amount.
var post_income := 0.0        ## What its trading post earned last month.
var barter := {}              ## What its people trade without a state, and with whom. See BarterMechanic.
var public_work := {}         ## The road, seat, harbour, granary or defences being built. See PublicWorksMechanic.
var has_seat := false         ## A governor's seat stands here.
var governor_paid := 1.0      ## Share of the governor's salary paid last month.
var no_slavery := false       ## The state forbids holding people here. See SlaveryMechanic.is_allowed_in.
var factor := ""              ## The province with the factor's post that holds this area, or empty. See FactorMechanic.
var control := 0.0            ## 0 to 1, how firmly the owner holds it. See ControlMechanic.
var control_target := 0.0     ## Where control is heading.
var taxable := 0.0            ## Last month's tax on its people, if the state could collect all of it.
var odd_jobs_share := 0.0     ## Share of its people who needed odd jobs last month.
var odd_jobs_pay := 0.0       ## What a month of odd jobs paid. It falls when many need them.
var slots := {}               ## job id -> how many pops of 100 can work there. For crops, how much of the first fields suited them.
var land := {}                ## Woods, fields and soil. See LandMechanic.begin.
var owners := {}              ## Who owns the land: class -> share by worth. Empty without a state. See OwnersMechanic.
var church_rent := 0.0         ## Rent from land of the clergy, waiting to be paid out this month.
var learned := {}              ## Posts and pay of the clergy last month. See ClergyMechanic.
var pops: Array[Pop] = []     ## Civilians only. Soldiers are held by their unit.
var construction: Array[Dictionary] = []  ## Each: {job, levels, days_left, payer, coins}, with a method if the trade gets a better one.
var trades := {}              ## Building -> its working method, its owners and their profit. See WorksOwnerMechanic and MethodMechanic.
var deep_shafts := {}         ## Mines with deep shafts, as job -> true. See MineMechanic.
var royalty := 0.0             ## Coins its mines paid last month for the right to the ground.
var own_fish := 0.0            ## Fish people here caught last month and ate themselves. See FishingMechanic.
var orders := {}              ## Building -> the material and method the player has fixed there. See MethodMechanic.

var counts := {}              ## Births, deaths and moves so far this month. See RecordsMechanic.
var burns: Array[Dictionary] = []   ## Woods burned for farmland. Each: {month, timber, share}. See WaysMechanic.

var familiarity := {}         ## "culture+culture" -> 0 to 1, how used to each other two peoples are.
var weddings: Array = []      ## Brides brought over the sea: {brides, until}. See DocksMechanic.
var wedding_births := 0.0     ## Births a year they add, for each free person here.
var born_free := {}           ## culture -> children of enslaved parents, born free and still too few to be a pop.
var taken := 0                ## Month in which another nation conquered it, or 0.
var sparked_until := 0         ## Month until which hunger here is likelier to turn into a revolt, after a failed harvest.
var quiet_until := 0          ## Month before which nobody dares another rising. See RevoltMechanic.
var liberties := {}           ## What its rebels won: {since, kinds}. See RebellionMechanic.
var freed := 0.0               ## People who escaped or won their freedom and came to live here. See ClientTypeMechanic.freed_in.
var weak_years := 0            ## Years a computer ruler has failed to hold it. See ClientMechanic.rule.
var neglected := 0.0           ## Months under little control, less those under more. See NationMechanic.note_neglect.
var treaty := {}              ## What the owner promised the people here, or empty. See TreatyMechanic.
var lost_land := {}           ## Whose land was taken and when, or empty. See TreatyMechanic.
var newcomers := 0.0          ## People who came here for new land in about the last 12 months. See SettlingMechanic.
var quarrel := 0.0            ## 0 to 100, between settlers and natives on land without a state.
var headmen := ""             ## The people here that is led by headmen of its own, or empty. See StandingMechanic.find_headmen.
var left_alone := {}          ## Country id -> month since when its settlers here have been left to themselves.
var own_laws := {}            ## Country id -> month its settlers here wrote laws of their own.
var amends := {}              ## Country id -> month it made amends to these people for squatters or a broken treaty.
var refusals := {}            ## Country id -> month these people last refused it.
var courtships := {}          ## Mixed families still too few to be a pop. See BlendingMechanic.
var meetings := {}            ## "culture+culture" -> how the first mixed families met. See OriginMechanic.
var mixed_since := {}         ## Mixed people's id -> month their first pop appeared here.

var leading_culture := ""     ## The largest people at the last yearly count.
var years_apart := {}         ## culture -> years with few newcomers of that culture.

var grain_labour := 0.0       ## Worker-months spent on grain since the last harvest.
var farm_labour := 0.0        ## The same on the farms of the state. See StateFarmMechanic.
var farm_grown := 0.0         ## Grain they brought in at the last harvest.
var farm_share := 0.0         ## Their part of the last harvest that was not kept in a granary, and is being sold.
var farm_sales := 0.0         ## What that earned the state last month.
var farm_wages := 0.0         ## Wages it paid there last month.
var harvest_share := 0.0      ## Share of the grain in its market's last harvest that grew here.
var last_harvest := "normal"
var watered := 0.0            ## Share of its fields that a great water project reaches. See WaterMechanic.
var mill_gain := 0.0          ## What great mills add to its works.
var parched := false          ## A project should water its fields, but the river is too low.
var ships_loaded := 0         ## Units that left by ship this month.
var plundered := 0.0          ## Share of its larder armies have taken, 0 to 1. It recovers. See SupplyMechanic.
var taken_by_army := 0.0      ## Grain foraged here this month.
var sick_months := 0
var immune_months := 0
var outbreak_severity := 0.0
var foul := 0.0               ## Added to the share of its people who die in a year, because the town is foul. See HealthMechanic.
var closed := false           ## The state has closed the town until the sickness passes.


func population() -> float:
	var total := 0.0
	for pop in pops:
		total += pop.size
	return total


func people_by(property: String) -> Dictionary:
	## People grouped by "culture", "pop_class" or "job".
	var result := {}
	for pop in pops:
		var key: String = pop.get(property)
		result[key] = result.get(key, 0.0) + pop.size
	return result


func people_in(pop_class: String) -> float:
	var total := 0.0
	for pop in pops:
		if pop.pop_class == pop_class:
			total += pop.size
	return total


func largest_culture() -> String:
	var best := ""
	var most := -1.0
	var groups := people_by("culture")
	for culture: String in groups:
		if groups[culture] > most:
			most = groups[culture]
			best = culture
	return best


func has_class(pop_class: String) -> bool:
	for pop in pops:
		if pop.pop_class == pop_class:
			return true
	return false


func workers_in(job: String) -> float:
	var total := 0.0
	for pop in pops:
		if pop.job == job:
			total += pop.size
	return total
