class_name Country
extends RefCounted
## An actor on the map. The player is simply the country named in countries.json.
## Computer-run countries give orders through Commands, exactly as the interface does.

var id: String
var name: String
var map_name: String
var style := "colonizer"       ## colonizer or native. For the map only.
var ruler := ""                ## How the computer runs it. See data/rulers.json.
var color: Color
var treasury: float
var counts := {}                 ## Births, deaths and moves so far this month. See RecordsMechanic.
var movement := no_movement()    ## This year's newcomers and leavers. See MigrationMechanic.note_movement.
var movement_last_year := no_movement()
var market := Market.new()
var provinces: Array[Province] = []   ## Kept up to date by GameState.give_province.
var events: Array[Dictionary] = []    ## Its own news, newest last. Each: {date, text}
var usual_marriage_law := "tolerance"   ## The laws it began with. A computer ruler that tightens them can go back to these.
var usual_caste_law := "open"
var usual_immigration_law := "kindred"
var usual_tariff := "normal"
var law_changed := 0           ## Year of the last change of law by a computer ruler.

var homeland := false           ## Whether it can trade with a homeland in the Old World.
var homeland_trade := {}        ## good -> usual monthly amount traded with the homeland.

var capital := ""               ## Province the government sits in.
var untaxed := 0.0              ## Tax lost last month to weak control.
var pocketed := 0.0             ## Tax that unpaid officials kept last month.
var officials_paid := 1.0       ## Share of their pay officials have had lately. Unpaid ones let control and taxes slip.
var first_people := ""          ## The people a caste system puts at the top.

# Policies
var taxes := {}                 ## Estate -> share of its income it pays. See estates.json.
var marriage_law := "tolerance"
var caste_law := "open"
var slavery_law := "property"
var immigration_law := "kindred"
var slave_trade_law := "banned"
var tariff := "normal"
var meeting_law := "four"       ## How often its assembly meets.
var assembly_name := ""
var seats := ""                 ## Who sits in the assembly: see assembly.json. Empty where the ruler decides alone.
var veto := false               ## Whether the ruler can stop what the assembly has passed.
var assembly := {}              ## See AssemblyMechanic.
var land_law := "none"          ## Who gets newly cleared land. Each setting also counts as a privilege of the class it favours.
var embargoes := {}             ## Country id -> true. Trade stops in both directions.
var export_bans := {}           ## good -> true.
var granary_open := false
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

var last_claim := -100000        ## Month its last claim on stateless land ended. See ClaimMechanic.
var moment := {}                ## A hard choice waiting for an answer, or empty: {id, province, culture, people, month}. See MomentMechanic.
var answers := {}               ## Moment id -> the answer given: {id, answer, province, culture, month, date}.
var next_moment := 0            ## Month from which the next one may come.
var broken_treaties := {}       ## Province id -> month it broke its treaty there.

var rally_points: Array[String] = []   ## Provinces where new units gather.

var granary := 0.0
var budget := {}                ## Last month's money in and out, for display.


func tax_on(estate: String) -> float:
	## The share of income this class pays, before control is counted.
	return taxes.get(estate, 0.0)


func effect(what: String) -> float:
	## What a rule should multiply by because of the estates. Usually 1.
	return maxf(0.1, 1.0 + effects.get(what, 0.0))


static func no_movement() -> Dictionary:
	## Each: culture -> people. came: from other nations. by_ship: from the Old World.
	## by_force: captives landed and sold. died_crossing: those who did not live to land.
	return {"came": {}, "left": {}, "by_ship": {}, "by_force": {}, "died_crossing": {}}


func note_money(label: String, amount: float) -> void:
	treasury += amount
	budget[label] = budget.get(label, 0.0) + amount
