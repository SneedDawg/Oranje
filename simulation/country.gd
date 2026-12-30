class_name Country
extends RefCounted
## An actor on the map. The player is simply the country named in countries.json.
## Computer-run countries give orders through Commands, exactly as the interface does.

var id: String
var name: String
var map_name: String
var style := "colonizer"       ## colonizer or native. For the map, and for gifts of jewelry.
var ruler := ""                ## How the computer runs it. See data/rulers.json.
var color: Color
var farm_wages_paid := 1.0  ## Share of the wages on state farms that the treasury could pay last month.
var treasury: float
var counts := {}                 ## Births, deaths and moves so far this month. See RecordsMechanic.
var changes := {}                ## Cause -> people gained or lost so far this month, for the figure in the top bar. See RecordsMechanic.
var people_before := -1.0        ## Its people when this month's count began, or -1 before the first count.
var last_change := {}            ## Last month's {people, causes}, or empty before the first count.
var movement := no_movement()    ## This year's newcomers and leavers. See MigrationMechanic.note_movement.
var movement_last_year := no_movement()
var trade := {}                  ## Last month's trade of its people and state: see TradeMechanic.no_trade.
var partners := {}               ## Country id, or "homeland" -> last month's value [sold to them, bought from them].
var provinces: Array[Province] = []   ## Kept up to date by GameState.give_province.
var events: Array[Dictionary] = []    ## Its own news, newest last. Each: {date, text}
var usual_marriage_law := "tolerance"   ## The laws it began with. A computer ruler that tightens them can go back to these.
var usual_caste_law := "open"
var usual_immigration_law := "kindred"
var usual_tariff := "normal"
var equipment := "new"          ## What its army gets: new patterns as they are learned, or repairs only. See EquipmentMechanic.
var patterns_since := {}        ## Pattern -> year its first unit had it.
var home_until := -100000       ## Month until which its army stays at home after going hungry abroad. See WarRulerMechanic.
var last_landing := -100000     ## Month its army last began to sail against an enemy coast. See WarRulerMechanic.
var law_changed := 0           ## Year of the last change of law by a computer ruler.

var homeland := false           ## Whether it can trade with a homeland in the Old World.
var docks := {}                 ## Who waits in the homeland for a paid passage. See DocksMechanic.
var homeland_trade := {}        ## good -> usual monthly amount traded with the homeland.

var society := ""               ## Kind of society in laws.json, such as tribal, or empty. It can keep some laws from changing.
var customs: Array[String] = []   ## Old customs it still keeps. See CustomMechanic.
var custom_ended := -1          ## Month it last ended one, or -1.
var capital := ""               ## Province the government sits in.
var untaxed := 0.0              ## Tax lost last month to weak control.
var pocketed := 0.0             ## Tax that unpaid officials kept last month.
var officials_paid := 1.0       ## Share of their pay officials have had lately. Unpaid ones let control and taxes slip.
var first_people := ""          ## The primary people. The law measures everyone else from them. See StandingMechanic.
var primary_since := -1         ## Month they became that, or -1 for as long as anyone remembers.
var exceptions := {}            ## People -> a standing other than the law of peoples gives it.
var raised := -1                ## Month strangers last became Accepted, or -1.
var charters := {}              ## People -> its charter. See CharterMechanic.
var resettling := {}            ## People -> the order that sends it to a province. See ResettleMechanic.
var removed := {}               ## People -> when and where it was last moved by force.
var broken_charters := {}       ## People -> month its charter was broken.

# Policies
var taxes := {}                 ## Estate -> share of its income it pays. See estates.json.
var peoples_law := "kin_first"   ## How it treats peoples by kinship to the primary people.
var marriage_law := "tolerance"
var caste_law := "open"
var slavery_law := "property"
var immigration_law := "kindred"
var slave_trade_law := "banned"
var slave_owners_law := "gentry"   ## Who may hold people as property: gentry, the state or both. See StateSlaveryMechanic.
var wardship_law := "none"       ## Whom ward peoples have to serve. See WardshipMechanic.
var wards := {}                 ## People -> the month it was made a ward.
var could_be_wards: Array[String] = []   ## Peoples of low standing that are large enough to be named.
var ward_service := 0.0         ## Coins their service was worth last month.
var slaves_wanted := 0          ## The state buys people until it holds this many.
var slaves_seized := -100000    ## Month the state last took people from the gentry without paying.
var steel_rails := false        ## Whether it relays its railways with steel. See SteelMechanic.
var tariff := "normal"            ## The general tariff on imports. See TradePolicyMechanic for the special rules.
var trade_rules: Array[Dictionary] = []   ## Special rules of its trade policy: {kind, what, since}.
var trade_voted := -1           ## Month of the last vote on the trade policy or the last order that changed it.
var trade_flows := {}           ## Good -> {in, out}: nation or "homeland" -> usual coins a month.
var trade_month := {}           ## The same for this month so far.
var trade_need := {}            ## Good -> [how far it depends on imports, how far on exports], 0 to 1.
var trade_stakes := {}          ## What each estate makes and buys. See TradePolicyMechanic.count_stakes.
var trade_towns := {}           ## Its own market centers -> its people who use them.
var trade_losses := {}          ## "protect" or "free" -> votes on trade that side has lost in a row.
var trade_answered := {}        ## Nation -> month the two last answered a tariff with a tariff.
var trade_trouble := -100000    ## Month of the last riot, boycott or destroyed cargo.
var boycotts := {}              ## Good -> month until which people buy less of it.
var meeting_law := "four"       ## How often its assembly meets.
var assembly_name := ""
var seats := ""                 ## Who sits in the assembly: see assembly.json. Empty where the ruler decides alone.
var faith := ""                ## The faith the state holds to, or empty. See FaithMechanic.
var faith_law := "free"        ## How it treats other faiths.
var sparks := {}               ## Kind of revolt -> month until which it is much likelier. See RevoltMechanic.spark.
var old_order := {}            ## What the last won revolt undid, and who lost by it. See RevoltMechanic._remember_the_losers.
var veto := false               ## Whether the ruler can stop what the assembly has passed.
var assembly := {}              ## See AssemblyMechanic.
var border_law := "tolerated"   ## What its people may do on land without a state. See SettlingMechanic.
var rank_law := "hereditary"    ## Who stands above whom, and why. See LawEffectMechanic.
var press_law := "licensed"     ## What may be printed.
var household_law := "fathers"  ## Who holds the property of a family. See HouseholdMechanic.
var household_since := -100000   ## Month that law began. Long ago for the laws a nation starts with.
var trade_law := "protected"   ## How far foreign markets reach into the nation. See MarketAreaMechanic.push.
var works_law := "own"         ## Who may own works. See WorksOwnerMechanic.
var drink_law := "free"        ## What the state does about drink. See IntoxicantMechanic.
var stills_until := -1         ## Month from which grain may be distilled again after a famine.
var mining_law := "land"       ## Who receives the royalty on what mines dig. See MineMechanic.
var works_seized := -100000    ## Month it last took works without paying.
var contracts: Array[Dictionary] = []   ## Goods the state has brought from a market: {good, from}. See TradeMechanic.
var center_founded := -100000   ## Month it last founded a market center.
var center_fund := 0.0          ## Coins a computer ruler has put aside for the next one.
var embraced := {}              ## Institution -> month the state embraced it. See InstitutionMechanic.
var lives_with := {}            ## Institution -> share of its people who live with it, counted each month.
var told_of := {}               ## Institutions the government has been told it can embrace.
var wakes := {}                 ## Class or "everyone" -> consciousness that laws and institutions add.
var armed_since := -1           ## Month since when it has kept many of its people under arms, or -1.
var schooled_since := -1        ## Month since when the state has paid many learned people, or -1.
var last_war := 0               ## Last month it was at war, or the month the game began.
var land_law := "none"          ## Who gets newly cleared land. Each setting also counts as a privilege of the class it favours.
var embargoes := {}             ## Country id -> true. Trade stops in both directions.
var export_bans := {}           ## good -> true.
var granary_open := false        ## The state keeps grain in every province for the hungry.
var spending := SpendingMechanic.usual()   ## What it chose to spend on officials, soldiers and learned people. See SpendingMechanic.
var spends := SpendingMechanic.usual()     ## What it spends on them now. This follows spending month by month.
var war_pay := true             ## In a war soldiers get at least their usual pay.
var learning := "few"           ## The word in clergy.json for the learned people it pays now.
var scholars := "both"          ## What the learned people the state pays do: teach, both or inquire. See research.json.
var literacy := -1.0            ## Share of its people who can read, or -1 before that was first counted.
var techs := {}                 ## Tech -> month it learned it. See ResearchMechanic.
var research := {}              ## Tech it does not know yet -> 0 to 1, how much of it is learned.
var queue: Array[String] = []   ## Techs to research, the first one now.
var researched := {}            ## Last month: {points, tech}, for display.
var contacts: Array[String] = []   ## Neighbours and trade partners it can learn from. Counted once a year.
var masters := {}               ## The foreign masters it hosts: {tech, months left}, or empty.
var leaning := -1.0             ## Its clergy: 0 clerical to 100 secular, or -1 where there is none.
var petition := {}              ## The petition waiting for an answer, or empty. See PoliticsMechanic.
var estates := {}              ## Class -> Dictionary. See EstateMechanic.new_estate.
var effects := {}              ## What the estates add to other rules this month. See EstateDeals.
var starting_privileges := {}   ## Estate -> privileges it holds from before the game starts.
var land_shares := {}           ## Owner -> share of all its land, by worth. See OwnersMechanic.
var used_to_owning := {}        ## The same, as people remember it.
var land_worth := 0.0           ## Coins all its land earns in a month.
var landless := 0.0             ## Share of its people who have neither land nor work.
var landless_months := 0        ## How long that has been too many.
var refused := {}               ## Demand -> month it was last refused, so that people wait before asking again.
var beliefs := {}               ## Law -> the setting most people here think is right, whatever their class.
var settlement_province := ""   ## Empty when no settlement is being paid for.

var trust := 0.0                ## How native peoples beyond the border see it, in points of welcome. See SettlingMechanic.
var settled := {}               ## People who settled new land in about the last 12 months: {home, beyond}.
var capital_lost := -100000    ## Month its capital last fell to someone else. See NationMechanic.collapse.
var unpaid_months := 0         ## Months its officials have gone mostly unpaid.
var held_at_first := {}        ## Its first people -> share of them it ruled when that was first counted. See NationMechanic.
var proclaimed := ""           ## The people whose nation it has proclaimed itself, or empty.
var founding := {}              ## How it was made during play, or empty for a nation from countries.json. See ClientMechanic.
var last_client := -100000      ## Month a computer ruler last made a client.
var last_quarrel := -100000      ## Month it last decided a quarrel between settlers and natives.
var last_claim := -100000        ## Month its last claim on stateless land ended. See ClaimMechanic.
var event := {}                 ## A choice waiting for an answer, or empty. See ConditionMechanic for what a scope holds.
var urgent: Array[Dictionary] = []   ## Events that come before all others: {id, culture, province}. See EventMechanic.fire.
var answers := {}               ## "event" or "event people" -> the answer given: its scope with {answer, month, since, date}.
var next_event := 0             ## Month from which the next choice may come.
var last_events := {}           ## "event people" -> month it last came.
var holding := {}               ## "event people" -> month since which its conditions have held.
var last_decisions := {}        ## "decision people" -> month it was last taken.
var known_decisions := {}       ## Decisions the player has been told of.
var broken_treaties := {}       ## Province id -> month it broke its treaty there.

var rally_points: Array[String] = []   ## Provinces where new units gather.

var water_work := {}             ## The great water project being built, or empty. See WaterMechanic.
var food_subsidy := "none"      ## What the state pays towards food. See food.json.
var food_aid := 0.0             ## Coins it owes for food this month.
var aid_paid := 1.0             ## Share of the subsidy it could pay last month.
var aid_cut := {}               ## A subsidy it took away: {month, losses: class -> part of the price}.
var food_warnings := {}         ## Area -> month the player was last warned that its food runs out.
var food_short := {}            ## The player only. Area whose food runs out -> {months, province}, counted each month. See Alerts.
var fallen := 0.0               ## Soldiers it lost in battle lately, fading month by month. See RebellionMechanic.haste.
var debts := {}                 ## Lender -> coins it owes. See DebtMechanic.
var credit := DebtMechanic.new_credit()   ## What lenders know of it.
var coins_silver := true        ## Whether its mint coins the state's silver. Otherwise it is sold raw.
var digging := {}               ## Silver and gold its mines have dug so far this month. See MintMechanic.
var minted := {}                ## The same for last month, and what came of it.
var office_money := 0.0         ## What administration cost, until PaidWorkMechanic pays it to the people in the offices.
var building_money := 0.0       ## The same for building, paid out over some months.
var budget := {}                ## Last month's money in and out, for display.
var closed_budget := {}   ## Last month's, only while the monthly rules are at work on a new one. See Simulation.


func tax_on(estate: String) -> float:
	## The share of income this class pays, before control is counted.
	return taxes.get(estate, 0.0)


func effect(what: String) -> float:
	## What a rule should multiply by because of the estates. Usually 1.
	return maxf(0.1, 1.0 + effects.get(what, 0.0))


func claims_reset() -> void:
	## Forgets the orders of a nation that fell, before it is restored.
	rally_points.clear()
	embargoes.clear()
	trade_rules.clear()
	boycotts.clear()
	export_bans.clear()
	exceptions.clear()
	wards.clear()
	charters.clear()
	resettling.clear()
	petition = {}
	event = {}
	urgent.clear()
	sparks.clear()
	budget = {}
	debts = {}
	credit = DebtMechanic.new_credit()
	settlement_province = ""


static func no_movement() -> Dictionary:
	## Each: culture -> people. came: from other nations. by_ship: from the Old World.
	## by_force: captives landed and sold. died_crossing: those who did not live to land.
	return {"came": {}, "left": {}, "by_ship": {}, "by_force": {}, "died_crossing": {}}


func books() -> Dictionary:
	## The budget as the player should see it: that of last month while this month is still being counted.
	return budget if closed_budget.is_empty() else closed_budget


func note_money(label: String, amount: float) -> void:
	treasury += amount
	if amount < 0.0 and PaidWorkMechanic.SET_ASIDE.has(label):
		set(PaidWorkMechanic.SET_ASIDE[label], get(PaidWorkMechanic.SET_ASIDE[label]) - amount)
	budget[label] = budget.get(label, 0.0) + amount
