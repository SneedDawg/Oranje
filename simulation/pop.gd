class_name Pop
extends RefCounted
## People who share one culture, faith, class, job and province. It can be any size.
## A pop serving in an army is the same object with "unit" set.

const MONTHS_REMEMBERED := 25

var id: int
var culture: String
var genes: String          ## Code for its portrait. Assimilation changes the customs in it, never the body.
var looks := {}            ## Where its people look different: place in the code -> character -> share. See Looks.
var ancestry := {}         ## Where its forebears came from, in eighths. See Ancestry.
var faith := ""             ## What it believes. See FaithMechanic.
var pop_class: String
var province: String
var size: float
var job := ""              ## Empty when jobless, and for merchants, gentry and soldiers.
var months_here := 0       ## Months since it came to this province.
var veteran := false       ## Settled here from an army.
var owner := 0             ## The gentry pop that holds an enslaved pop as property, SlaveryMechanic.STATE, or 0. See SlaveryMechanic.
var governs := false       ## Staffs a governor's seat and lives on its salary. See GovernorMechanic.
var crew_share := 0.0      ## Share of this month spent on roads and other public works.
var unit := 0              ## Army unit id, or 0 for a civilian pop.
var income := 0.0          ## Coins per person this month, after tax.
var usual_income := 0.0    ## Income averaged over recent months. Steadier than income.
var from_animals := 0.0    ## Coins a month that a farmer's own animals are worth to it. See FarmAnimalsMechanic.
var savings := 0.0         ## Coins per person kept for lean months.
var living_standard := 1.0 ## Usual income divided by the cost of everything it wants.
var food := 1.0            ## Share of its food needs met this month.
var warmth := 1.0          ## Share of the fuel it needed at home this month. See HeatingMechanic.
var expected := 0.9        ## The living standard it has come to expect. See ExpectationMechanic.
var militancy := 0.0       ## How angry it is, 0 to 10. See UnrestMechanic.
var consciousness := 0.0   ## How clearly it sees a cause and a remedy, 0 to 10.
var literacy := 0.0        ## Share of its people who can read, 0 to 1. See LiteracyMechanic.
var paid_work := 0.0       ## Women's paid work above that of a traditional household, 0 to 1. See HouseholdMechanic.
var debt := 0.0            ## Coins per person that gentry still owe for people they bought. See SlaveTradeMechanic.
var debt_payment := 0.0    ## Coins per person due each month until the debt is gone.
var growth := 0.0           ## Centimetres that food and comfort added to or took from its height. See BodyMechanic.
var months_behind := 0     ## Payments missed and not yet made up.
var freedom_fund := 0.0    ## Coins per person an enslaved pop has saved to buy its freedom.
var revolt := 0            ## The rising it takes part in, or 0. See RevoltMechanic.
var settles := ""         ## The country it is settling stateless land for, while the claim lasts. See ClaimMechanic.
var way := ""            ## A habit of living it follows, or empty. See WaysMechanic.
var came_from := ""      ## The nation it left to settle land without a state.
var past := PackedFloat32Array()   ## How many its people were at the end of each of the last months, oldest first.


func absorb(other: Pop, people: float) -> void:
	## Takes people, and their savings, from another pop.
	var total := size + people
	_add_past(other, people / maxf(other.size, 0.001))
	savings = (savings * size + other.savings * people) / total
	militancy = (militancy * size + other.militancy * people) / total
	consciousness = (consciousness * size + other.consciousness * people) / total
	literacy = (literacy * size + other.literacy * people) / total
	paid_work = (paid_work * size + other.paid_work * people) / total
	freedom_fund = (freedom_fund * size + other.freedom_fund * people) / total
	debt = (debt * size + other.debt * people) / total
	debt_payment = (debt_payment * size + other.debt_payment * people) / total
	months_behind = maxi(months_behind, other.months_behind) if debt > 0.0 else 0
	growth = (growth * size + other.growth * people) / total
	expected = (expected * size + other.expected * people) / total
	income = (income * size + other.income * people) / total
	usual_income = (usual_income * size + other.usual_income * people) / total
	from_animals = (from_animals * size + other.from_animals * people) / total
	living_standard = (living_standard * size + other.living_standard * people) / total
	food = (food * size + other.food * people) / total
	warmth = (warmth * size + other.warmth * people) / total
	crew_share = (crew_share * size + other.crew_share * people) / total
	months_here = roundi((months_here * size + other.months_here * people) / total)
	size = total
	other.size -= people


func split_off(people: float, twin: Pop) -> void:
	## Moves people into a new pop that is the same in every other way.
	var share := clampf(people / maxf(size, 0.001), 0.0, 1.0)
	twin.past = past.duplicate()
	for i in past.size():
		twin.past[i] *= share
		past[i] *= 1.0 - share
	size -= people
	twin.size = people
	twin.looks = looks.duplicate(true)
	twin.ancestry = ancestry.duplicate()
	twin.faith = faith
	twin.job = job
	twin.owner = owner
	twin.income = income
	twin.crew_share = crew_share
	twin.usual_income = usual_income
	twin.from_animals = from_animals
	twin.savings = savings
	twin.living_standard = living_standard
	twin.food = food
	twin.warmth = warmth
	twin.months_here = months_here
	twin.veteran = veteran
	twin.expected = expected
	twin.growth = growth
	twin.militancy = militancy
	twin.consciousness = consciousness
	twin.literacy = literacy
	twin.paid_work = paid_work
	twin.freedom_fund = freedom_fund
	twin.debt = debt
	twin.debt_payment = debt_payment
	twin.months_behind = months_behind
	twin.revolt = revolt
	twin.settles = settles
	twin.way = way
	twin.came_from = came_from


func remember_size() -> void:
	past.append(size)
	if past.size() > MONTHS_REMEMBERED:
		past = past.slice(past.size() - MONTHS_REMEMBERED)


func size_before(months: int) -> float:
	## How many these people were some months ago. Those who joined from another pop bring their own past along,
	## so joining and dividing do not look like growth. Returns -1 when it is not known.
	return past[past.size() - 1 - months] if past.size() > months else -1.0


func _add_past(other: Pop, share: float) -> void:
	if other.past.size() > past.size():
		var older := PackedFloat32Array()
		older.resize(other.past.size() - past.size())
		past = older + past
	var gap := past.size() - other.past.size()
	for i in other.past.size():
		past[gap + i] += other.past[i] * share
		other.past[i] *= 1.0 - share


func matches(other: Pop) -> bool:
	## People of one kind, whatever their work. They can serve in one unit.
	return culture == other.culture and pop_class == other.pop_class \
		and province == other.province and owner == other.owner and governs == other.governs and revolt == other.revolt and settles == other.settles \
		and faith == other.faith and way == other.way and came_from == other.came_from and unit == 0 and other.unit == 0
