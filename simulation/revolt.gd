class_name Revolt
extends RefCounted
## A rising in one province, being prepared or in arms. The pops that take part carry its id.

var id: int
var province: String
var country := ""         ## The state it rises against.
var kind := "hunger"     ## One of the nine kinds in revolts.json.
var faith := ""           ## The faith behind a religious revolt.
var culture := ""         ## The people behind a national revolt.
var demand := {}          ## What it wants. "asks" says what for. See RevoltMechanic._demand_of.
var classes := []         ## Classes behind a rebellion of the estates. They join however calm they are.
var damage := {}          ## What a slave revolt has burned: works, fields and coins. See RevoltMechanic._lay_waste.
var gathering := 0        ## Days until it breaks out. 0 once the rebels are in arms.
var beaten := false       ## Its army has broken, and the rising ends with the battle.
var months := 0
var held := false         ## They have won their province and hold it. See RebellionMechanic.
var group := 0            ## Held provinces that act together share this, the id of the oldest of their revolts.
var began_in := ""        ## The province where that one began.
var scale := ""           ## What they had reached last month: local, regional or overthrow.
var since := {}           ## Scale -> month since when they have kept it.
var target := ""          ## The province its army marches on, or empty. See RebelMarchMechanic.
var leaving := 0          ## Days until the army sets out.
var advance := 0.0        ## How far it has come in taking the target from the people there, 0 to 1.
var rests_until := 0      ## Month before which it does not march.
var told := {}            ## What the player has been stopped for: march, capital.
var progress := 0.0       ## Below 0 it is losing and above 0 winning. It ends at the limit in rules.json.
var rebels := 0.0         ## Fighting strength last month.
var defenders := 0.0
