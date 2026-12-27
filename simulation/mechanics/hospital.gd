class_name HospitalMechanic
extends RefCounted
## One small nation keeps a lighthouse and a hospital for everyone else. It lives on dues from ships that
## pass its light and on gifts from the Old World, and sends physicians to outbreaks on any coast.
## If it cannot pay its staff the light goes out, and voyages past it cost more. Numbers are in data/hospital.json.


static func begin(state: GameState) -> void:
	state.hospital = {"lit": true, "funding": 1.0, "income": 0.0, "dues": 0.0, "last_dues": 0.0, "visits": 0}


static func country(state: GameState) -> Country:
	## The nation that keeps the light, or null if it holds no land.
	var keeper: Country = state.countries.get(state.hospital_rules.country)
	return keeper if keeper != null and not keeper.provinces.is_empty() else null


static func rock(state: GameState) -> Province:
	## Where the light stands.
	return state.provinces.get(state.countries[state.hospital_rules.country].capital)


# --- Ships ---

static func guides(state: GameState, a: String, b: String) -> bool:
	## Whether ships between two market centers steer by the light. Its own nation's ships pay nothing.
	var keeper := country(state)
	return keeper != null and state.provinces[a].owner != keeper.id and state.provinces[b].owner != keeper.id and Routes.passes(state, a, b, rock(state).id, state.hospital_rules.detour)


static func dues_between(state: GameState, a: String, b: String) -> float:
	## Share of a cargo's value that merchants pay to the light.
	return state.hospital_rules.dues if state.hospital.lit and guides(state, a, b) else 0.0


static func danger(state: GameState, a: String, b: String) -> float:
	## How many times more expensive freight is because the light is out.
	return state.hospital_rules.dark_freight if not state.hospital.lit and guides(state, a, b) else 1.0


static func take_dues(state: GameState, amount: float) -> void:
	if amount > 0.0:
		country(state).note_money("Light dues", amount)
		state.hospital.dues += amount


# --- The hospital ---

static func vows_kept(state: GameState) -> float:
	## 1 while it stays neutral and owns nobody. Gifts and recruits shrink with it.
	var keeper := country(state)
	if keeper == null:
		return 0.0
	var kept := 1.0
	if keeper.slavery_law != "forbidden":
		kept -= state.hospital_rules.vows.no_slavery
	if not keeper.embargoes.is_empty():
		kept -= state.hospital_rules.vows.no_embargo
	return maxf(kept, 0.0)


static func pay_staff(state: GameState) -> void:
	## Takes in the gifts and pays the people who keep the light and the wards. Runs before anyone shops.
	var keeper := country(state)
	if keeper == null:
		return
	var rules: Dictionary = state.hospital_rules
	var gifts: float = rules.gifts_yearly / 12.0 * vows_kept(state)
	keeper.note_money("Gifts from the Old World", gifts)
	state.hospital.income = lerpf(state.hospital.income, gifts + state.hospital.dues + state.hospital.get("interest", 0.0), 1.0 / 12.0)
	state.hospital.last_dues = state.hospital.dues
	state.hospital.dues = 0.0

	var cost := maxf(rules.wards.least, rules.wards.share_of_income * state.hospital.income)
	var paid := clampf(keeper.treasury, 0.0, cost)
	var oil: float = rules.oil_monthly
	if state.hospital.lit and keeper.treasury > cost:
		var bought := state.home_market(keeper).take("lamp_oil", oil, keeper.id)
		keeper.note_money("Lamp oil", -bought * state.home_market(keeper).prices.lamp_oil)
	var shares := 0.0
	for pop in rock(state).pops:
		shares += pop.size * _share(state, pop)
	if shares > 0.0:
		keeper.note_money("Light and hospital", -paid)
		for pop in rock(state).pops:
			pop.income += paid / shares * _share(state, pop)
	state.hospital.funding = move_toward(state.hospital.funding, paid / cost, 1.0 / rules.patience_months)
	_tend_light(state, keeper)


static func _share(state: GameState, pop: Pop) -> float:
	return 0.0 if SlaveryMechanic.is_owned(state, pop) else state.hospital_rules.wards.staff.get(pop.pop_class, 0.0)


static func _tend_light(state: GameState, keeper: Country) -> void:
	var rules: Dictionary = state.hospital_rules
	if not WarMechanic.wars_of(state, keeper.id).is_empty():
		if state.hospital.lit:
			state.hospital.lit = false
			_tell(state, "The light on %s has gone out. The hospital is under attack." % rock(state).name)
		return
	if state.hospital.lit and state.hospital.funding < rules.dark_below:
		state.hospital.lit = false
		_tell(state, "The light on %s has gone out. Its keepers have not been paid, and freight on the Middle Sea will cost more until it burns again." % rock(state).name)
	elif not state.hospital.lit and state.hospital.funding > rules.lit_above:
		state.hospital.lit = true
		_tell(state, "The light on %s is burning again." % rock(state).name)
	if state.hospital.lit:
		return
	for giver: Country in state.countries.values():
		if giver.id == state.player or giver == keeper or giver.provinces.is_empty() or not state.rulers.has(giver.ruler):
			continue
		if RulerMechanic.months_saved(giver) > state.rulers[giver.ruler].saves * rules.rescue.savings and state.rng.randf() < rules.rescue.chance:
			if Commands.give_to_hospital(state, giver.id) == "":
				return


static func _tell(state: GameState, text: String) -> void:
	var keeper: String = state.hospital_rules.country
	state.log_event(keeper, text, "hospital", rock(state).id)
	if keeper != state.player:
		state.log_event(state.player, text, "hospital", rock(state).id)


# --- Physicians ---

static func visit_the_sick(state: GameState) -> void:
	## Runs just after disease has spread. Physicians go wherever a ship can, whoever rules there.
	var keeper := country(state)
	if keeper == null:
		return
	var rules: Dictionary = state.hospital_rules.physicians
	var left := int(rules.at_once)
	for province: Province in state.provinces.values():
		if left == 0 or keeper.treasury < rules.cost:
			return
		if province.sick_months != int(state.rules.disease.months) or not Routes.is_coast(state, province.id):
			continue
		if state.hospital.get("foes", {}).has(province.owner):
			continue   ## They do not come to a nation that has attacked them.
		if state.rng.randf() > rules.chance * state.hospital.funding:
			continue
		left -= 1
		province.sick_months = maxi(1, province.sick_months - int(rules.months_shorter))
		province.outbreak_severity *= rules.deaths_left
		keeper.note_money("Physicians", -rules.cost)
		state.hospital.visits += 1
		state.log_event(province.owner, "Physicians from %s have landed in %s. The sickness will be shorter and kill fewer." % [keeper.map_name, province.name], "hospital", province.id)
