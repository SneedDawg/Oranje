class_name RecordsMechanic
extends RefCounted
## Writes down the state of every province and country at the end of each month, for the ledger and its graphs.
## It changes nothing in the world.
##
## GameState.records holds {last, recent, years, provinces, countries}. Each place has:
##   recent: series -> its values for the last MONTHS_KEPT months, oldest first
##   yearly: series -> its values on every 1 January, oldest first
##   sums: births, deaths and moves so far this year
## All the lists under recent are equally long, and so are those under yearly.
## Series: people, soldiers, class/<id>, culture/<id>, living, living/<class> (countries only), food, militancy,
## consciousness, height (living and expected on the scale of LivingScale), idle/unemployed, idle/odd_jobs, idle/farmers, and the FLOWS.

const MONTHS_KEPT := 121   ## Ten years, with the month before them to compare with.
const FLOWS := ["born", "died", "came", "left"]   ## Counted over a month, or a year in the yearly lists.


# --- Counting during the month ---

static func count(place: RefCounted, flow: String, people: float) -> void:
	## place is a Province or a Country.
	place.counts[flow] = place.counts.get(flow, 0.0) + people


static func note_change(state: GameState, country: String, cause: String, people: float) -> void:
	## Why a nation has more people (above 0) or fewer (below 0). cause is shown to the player as it is written.
	## Rebels and land without a state are no nation, and are left out. What nobody notes is shown as "Other causes".
	if people != 0.0 and state.countries.has(country):
		var changes: Dictionary = state.countries[country].changes
		changes[cause] = changes.get(cause, 0.0) + people


static func begin_changes(state: GameState, country: Country) -> void:
	## At the start of a month, for a nation whose people have not been counted yet.
	if country.people_before < 0.0:
		country.people_before = state.population_of(country.id)
		country.changes = {}


static func _close_changes(country: Country, people: float) -> void:
	if country.people_before >= 0.0:
		var other := people - country.people_before
		for cause: String in country.changes:
			other -= country.changes[cause]
		if absf(other) >= 0.5:
			country.changes["Other causes"] = other
		country.last_change = {"people": people - country.people_before, "causes": country.changes}
	country.people_before = people
	country.changes = {}


static func count_move(state: GameState, from: Province, to: Province, people: float, enslaved := false) -> void:
	count(from, "left", people)
	count(to, "came", people)
	if from.owner == to.owner:
		return
	note_change(state, from.owner, "Enslaved people taken, sold or escaped" if enslaved else "People who moved away", -people)
	note_change(state, to.owner, "Enslaved people brought from other lands" if enslaved else "People who moved in", people)
	if from.owner != "":
		count(state.countries[from.owner], "left", people)
	if to.owner != "":
		count(state.countries[to.owner], "came", people)


static func count_landing(state: GameState, to: Province, people: float, cause := "Newcomers by ship") -> void:
	## People from overseas, free or captive.
	count(to, "came", people)
	note_change(state, to.owner, cause, people)
	if to.owner != "":
		count(state.countries[to.owner], "came", people)


# --- Writing it down ---

static func run(state: GameState) -> void:
	open_page(state)
	note_provinces(state)
	for id: String in state.countries:
		note_country(state, id)


static func open_page(state: GameState) -> void:
	if state.records.is_empty():   ## A new game, or a save from before there were records.
		state.records = {"last": 0, "recent": 0, "years": 0, "provinces": {}, "countries": {}, "living_scale": true}
	state.records.last = state.calendar.year * 12 + state.calendar.month - 1
	state.records.recent = mini(state.records.recent + 1, MONTHS_KEPT)
	if state.calendar.month == 1:
		state.records.years += 1
	for pop in _everyone(state):
		pop.remember_size()


static func note_provinces(state: GameState, first := 0, last := 1 << 30) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	for province: Province in state.provinces.values().slice(first, last):
		var values := _describe(state, province.pops, false)
		var soldiers := DriftMechanic.people_in(state.soldiers_in(province.id))
		if soldiers > 0.0:
			values.soldiers = soldiers
		var idle := WorkMechanic.spare_hands(state, province)
		for kind: String in idle:
			values["idle/" + kind] = _total(idle[kind])
		_write(state, state.records.provinces, province.id, values, province.counts)
		province.counts = {}


static func note_country(state: GameState, id: String) -> void:
	## Comes after its provinces.
	var country: Country = state.countries[id]
	var pops: Array[Pop] = []
	for province in country.provinces:
		pops.append_array(province.pops)
	var soldiers: Array[Pop] = []
	for unit in state.units_of(id):
		soldiers.append(unit.pop)
	pops.append_array(soldiers)
	var values := _describe(state, pops, true)
	if not soldiers.is_empty():
		values.soldiers = DriftMechanic.people_in(soldiers)
	for province in country.provinces:
		var written: Dictionary = state.records.provinces[province.id].recent
		for series: String in ["idle/unemployed", "idle/odd_jobs", "idle/farmers"]:
			if written.has(series):
				values[series] = values.get(series, 0.0) + written[series][-1]
		for flow: String in ["born", "died"]:
			count(country, flow, written[flow][-1])
	_write(state, state.records.countries, id, values, country.counts)
	_close_changes(country, values.people)
	country.counts = {}


static func _everyone(state: GameState) -> Array[Pop]:
	var result: Array[Pop] = []
	for province: Province in state.provinces.values():
		result.append_array(province.pops)
	for unit: ArmyUnit in state.units.values():
		result.append(unit.pop)
	return result


static func _total(groups: Dictionary) -> float:
	var people := 0.0
	for group: String in groups:
		people += groups[group]
	return people


static func _describe(state: GameState, pops: Array[Pop], living_by_class: bool) -> Dictionary:
	var values := {"people": 0.0, "living": 0.0, "expected": 0.0, "food": 0.0, "militancy": 0.0, "consciousness": 0.0, "height": 0.0}
	var living := {}
	for pop in pops:
		values.people += pop.size
		var points := LivingScale.of_pop(state, pop)
		values.living += points * pop.size
		values.expected += LivingScale.expected_by(state, pop) * pop.size
		values.food += pop.food * pop.size
		values.militancy += pop.militancy * pop.size
		values.consciousness += pop.consciousness * pop.size
		values.height += BodyMechanic.height(state, pop) * pop.size
		for series: String in ["class/" + pop.pop_class, "culture/" + pop.culture]:
			values[series] = values.get(series, 0.0) + pop.size
		living[pop.pop_class] = living.get(pop.pop_class, 0.0) + points * pop.size
	for series: String in ["living", "expected", "food", "militancy", "consciousness", "height"]:
		values[series] /= maxf(values.people, 1.0)
	if living_by_class:
		for pop_class: String in living:
			values["living/" + pop_class] = living[pop_class] / maxf(values["class/" + pop_class], 1.0)
	return values


static func _write(state: GameState, book: Dictionary, id: String, values: Dictionary, counts: Dictionary) -> void:
	if not book.has(id):
		book[id] = {"recent": {}, "yearly": {}, "sums": {}}
	var record: Dictionary = book[id]
	for flow: String in FLOWS:
		values[flow] = counts.get(flow, 0.0)
		record.sums[flow] = record.sums.get(flow, 0.0) + values[flow]
	_add(record.recent, values, state.records.recent)
	if state.calendar.month == 1:
		values.merge(record.sums, true)
		_add(record.yearly, values, state.records.years)
		record.sums = {}


static func _add(lists: Dictionary, values: Dictionary, length: int) -> void:
	for series: String in values:
		if not lists.has(series):   ## Something new, such as a people nobody had seen here. It was 0 until now.
			var empty := PackedFloat32Array()
			empty.resize(length - 1)
			lists[series] = empty
	for series: String in lists:
		var list: PackedFloat32Array = lists[series]
		list.append(values.get(series, 0.0))
		lists[series] = list.slice(list.size() - length) if list.size() > length else list
