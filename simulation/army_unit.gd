class_name ArmyUnit
extends RefCounted
## One pop taken out of the workforce, as soldiers or to carry supplies. See data/units.json.

var id: int
var name: String
var type := "company"
var country: String
var stack := 0                   ## Units of one country with the same number are chosen and ordered as one. 0 means none. See Commands.merge_units.
var pop: Pop

var mustering := 0              ## Days until it is ready to move.
var route: Array[String] = []   ## Provinces still to pass through. A step to one that is no neighbour goes by sea.
var days_left := 0              ## Days until it reaches route[0]. 0 means it has not set out yet.
var at_sea := false             ## Aboard ship. Its province is the coast it left.
var tile := ""                  ## The sea tile it is in while at sea.
var voyage: Array[String] = []  ## The tiles of the crossing, from first to last.
var voyage_days := 0            ## Days the whole crossing takes.
var boarding := 0               ## Days until its ships are gathered. 0 means none have been hired.
var landing := false            ## Whether its ships are fitted out for a landing in wartime.
var waiting := ""               ## Why it cannot set out, for the interface.
var days_marched := 0           ## On the road this month.
var days_here := 0              ## Since it last marched. See BattleMechanic.is_dug_in.
var entered_from := ""          ## Where it came from when stepping into an enemy fort's zone of control.
var landed_in := ""             ## The province where it came ashore, until it marches on.
var landed_month := 0           ## And when.
var crossed_river := false      ## Entered across a river into a fight. Cleared after battle or a quiet day.

var raised_in := ""            ## The province its men came from and its recruits come from. See EquipmentMechanic.recruit.
var home := ""                 ## Rebels only. The province where it took up arms.
var marches := false           ## Rebels only. Whether it goes with the army that marches on the next province. See RebelMarchMechanic.

var morale := 1.0               ## 0 to 1. A side whose morale breaks retreats.
var retreating := false         ## Falling back. It cannot fight or take orders until it arrives.
var garrison := false           ## Whether it is inside the fort of its province. See FortMechanic.
var hull := 1.0                 ## Ships only. 0 to 1.
var patrol := true              ## Ships only. Whether it patrols the tile it is in. If not, it lies in port where there is one.
var fires := 1.0                ## Ships only. Share of the fuel for its engines that it got last month.
var laid_up := false            ## Ships only. Mothballed, with only a watch aboard, or being fitted out again. See NavyMechanic.

var stores := {}                ## good -> amount. Only supply units have any.
var rations := 0.0              ## Months of food for each man, loaded for a sea crossing.
var foraging := false           ## Whether it lives off the province it is in.
var foraged := 0.0              ## Grain taken from the province this month.
var line := 1.0                 ## How well its own country can reach it, 0 to 1.
var coast := ""                 ## The coast its supplies land on, or "" when they come by land. See SeaLaneMechanic.
var hungry_months := 0          ## Months in a row with less than half its food.
var warned := false             ## Whether the player has been told that it runs short of food.
var extra_food := 0.0           ## Grain the state bought this month for marching.

var paid := 1.0                 ## Share of its pay received last month.
var gunpowder := 1.0            ## Share of its gunpowder received last month.
var weapons := 1.0              ## Share of its men who still have a usable weapon.
var pattern := ""               ## The weapon its men carry. See patterns.json. The three below: what they are being given,
var next_pattern := ""          ## or "",
var swapped := 0.0              ## the share of them who have it,
var kit := {}                   ## and good -> share of its horses or cannon that it still has.
var uniforms := 0.0             ## Share of its men in uniform.
var supply := 1.0               ## The lowest of pay, food, gunpowder, weapons, horses and cannon.


func province() -> String:
	return pop.province


func by_sea_next(state: GameState) -> bool:
	return not route.is_empty() and not state.provinces[pop.province].neighbours.has(route[0])
