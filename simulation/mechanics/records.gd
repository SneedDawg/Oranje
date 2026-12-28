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


static func count_move(state: GameState, from: Province, to: Province, people: float) -> void:
	count(from, "left", people)
	count(to, "came", people)
	if from.owner == to.owner:
		return
	if from.owner != "":
		count(state.countries[from.owner], "left", people)
	if to.owner != "":
		count(state.countries[to.owner], "came", people)


static func count_landing(state: GameState, to: Province, people: float) -> void:
	## People from overseas, free or captive.
	count(to, "came", people)
	if to.owner != "":
		count(state.countries[to.owner], "came", people)


# --- Writing it down ---

static func run(state: GameState) -> void:
	var cache := {}
	open_page(state, cache)
	note_provinces(state, 0, 1 << 30, cache)
	for id: String in state.countries:
		note_country(state, id, cache)


static func open_page(state: GameState, cache := {}) -> void:
	if state.records.is_empty():   ## A new game, or a save from before there were records.
		state.records = {"last": 0, "recent": 0, "years": 0, "provinces": {}, "countries": {}, "living_scale": true}
	state.records.last = state.calendar.year * 12 + state.calendar.month - 1
	state.records.recent = mini(state.records.recent + 1, MONTHS_KEPT)
	if state.calendar.month == 1:
		state.records.years += 1
	for province in state.province_list():
		for pop in province.pops:
			pop.remember_size()
	var soldiers_in_prov := {}
	var units_by_country := {}
	for unit: ArmyUnit in state.units.values():
		unit.pop.remember_size()
		soldiers_in_prov[unit.pop.province] = soldiers_in_prov.get(unit.pop.province, 0.0) + unit.pop.size
		units_by_country.get_or_add(unit.country, []).append(unit.pop)
	cache["soldiers_in_prov"] = soldiers_in_prov
	cache["units_by_country"] = units_by_country
	cache["prov_raw"] = {}


static func note_provinces(state: GameState, first := 0, last := 1 << 30, cache := {}) -> void:
	## first and last pick a run of provinces, so that the work can be spread over several frames.
	var has_soldiers_cache := cache.has("soldiers_in_prov")
	var soldiers_in_prov: Dictionary = cache.get("soldiers_in_prov", {})
	var prov_raw: Dictionary = cache.get("prov_raw", {})
	var store_raw := cache.has("prov_raw")
	var all_provs := state.province_list()
	var prov_records: Dictionary = state.records.provinces
	for pi in range(first, mini(last, all_provs.size())):
		var province := all_provs[pi]
		var raw := _sum_pops(state, province.pops)
		if store_raw and province.owner != "":
			prov_raw[province.id] = raw
		var values := _finalize_values(raw, false)
		var soldiers: float = soldiers_in_prov.get(province.id, 0.0) if has_soldiers_cache else DriftMechanic.people_in(state.soldiers_in(province.id))
		if soldiers > 0.0:
			values.soldiers = soldiers
		var idle := WorkMechanic.spare_hands(state, province)
		for kind: String in idle:
			values["idle/" + kind] = _total(idle[kind])
		_write(state, prov_records, province.id, values, province.counts)
		province.counts = {}


static func note_country(state: GameState, id: String, cache := {}) -> void:
	## Comes after its provinces.
	var country: Country = state.countries[id]
	var soldiers: Array[Pop] = []
	if cache.has("units_by_country"):
		var cached: Array = cache.units_by_country.get(id, [])
		soldiers.assign(cached)
	else:
		for unit in state.units_of(id):
			soldiers.append(unit.pop)
	var values: Dictionary
	if cache.has("prov_raw") and not country.provinces.is_empty():
		var prov_raw: Dictionary = cache.prov_raw
		var agg := {"people": 0.0, "living": 0.0, "expected": 0.0, "food": 0.0, "militancy": 0.0, "consciousness": 0.0, "height": 0.0, "classes": {}, "cultures": {}, "living_by_class": {}}
		for province in country.provinces:
			var r: Variant = prov_raw.get(province.id)
			if r == null:
				r = _sum_pops(state, province.pops)
			agg.people += r.people
			agg.living += r.living
			agg.expected += r.expected
			agg.food += r.food
			agg.militancy += r.militancy
			agg.consciousness += r.consciousness
			agg.height += r.height
			var r_cls: Dictionary = r.classes
			var a_cls: Dictionary = agg.classes
			for k: String in r_cls:
				a_cls[k] = a_cls.get(k, 0.0) + r_cls[k]
			var r_cul: Dictionary = r.cultures
			var a_cul: Dictionary = agg.cultures
			for k: String in r_cul:
				a_cul[k] = a_cul.get(k, 0.0) + r_cul[k]
			var r_lbc: Dictionary = r.living_by_class
			var a_lbc: Dictionary = agg.living_by_class
			for k: String in r_lbc:
				a_lbc[k] = a_lbc.get(k, 0.0) + r_lbc[k]
		if not soldiers.is_empty():
			_add_pops_to_raw(state, soldiers, agg)
		values = _finalize_values(agg, true)
	else:
		var pops: Array[Pop] = []
		for province in country.provinces:
			pops.append_array(province.pops)
		pops.append_array(soldiers)
		values = _describe(state, pops, true)
	if not soldiers.is_empty():
		values.soldiers = DriftMechanic.people_in(soldiers)
	var prov_records: Dictionary = state.records.provinces
	for province in country.provinces:
		var written: Dictionary = prov_records[province.id].recent
		if written.has("idle/unemployed"):
			values["idle/unemployed"] = values.get("idle/unemployed", 0.0) + written["idle/unemployed"][-1]
		if written.has("idle/odd_jobs"):
			values["idle/odd_jobs"] = values.get("idle/odd_jobs", 0.0) + written["idle/odd_jobs"][-1]
		if written.has("idle/farmers"):
			values["idle/farmers"] = values.get("idle/farmers", 0.0) + written["idle/farmers"][-1]
		count(country, "born", written["born"][-1])
		count(country, "died", written["died"][-1])
	_write(state, state.records.countries, id, values, country.counts)
	country.counts = {}


static func _everyone(state: GameState) -> Array[Pop]:
	var result: Array[Pop] = []
	for province in state.province_list():
		result.append_array(province.pops)
	for unit: ArmyUnit in state.units.values():
		result.append(unit.pop)
	return result


static func _total(groups: Dictionary) -> float:
	var people := 0.0
	for group: String in groups:
		people += groups[group]
	return people


static func _sum_pops(state: GameState, pops: Array[Pop]) -> Dictionary:
	var raw := {"people": 0.0, "living": 0.0, "expected": 0.0, "food": 0.0, "militancy": 0.0, "consciousness": 0.0, "height": 0.0, "classes": {}, "cultures": {}, "living_by_class": {}}
	_add_pops_to_raw(state, pops, raw)
	return raw


static func _add_pops_to_raw(state: GameState, pops: Array[Pop], raw: Dictionary) -> void:
	var classes: Dictionary = raw.classes
	var cultures: Dictionary = raw.cultures
	var living_by_class: Dictionary = raw.living_by_class
	var people: float = raw.people
	var living: float = raw.living
	var expected: float = raw.expected
	var food: float = raw.food
	var militancy: float = raw.militancy
	var consciousness: float = raw.consciousness
	var height: float = raw.height
	for pop in pops:
		var ps := pop.size
		var pc := pop.pop_class
		var cul := pop.culture
		people += ps
		var pts := LivingScale.points(state, pc, pop.living_standard)
		living += pts * ps
		expected += LivingScale.points(state, pc, pop.expected) * ps
		food += pop.food * ps
		militancy += pop.militancy * ps
		consciousness += pop.consciousness * ps
		height += BodyMechanic.height(state, pop) * ps
		classes[pc] = classes.get(pc, 0.0) + ps
		cultures[cul] = cultures.get(cul, 0.0) + ps
		living_by_class[pc] = living_by_class.get(pc, 0.0) + pts * ps
	raw.people = people
	raw.living = living
	raw.expected = expected
	raw.food = food
	raw.militancy = militancy
	raw.consciousness = consciousness
	raw.height = height


static func _finalize_values(raw: Dictionary, living_by_class: bool) -> Dictionary:
	var denom := maxf(raw.people, 1.0)
	var values := {
		"people": raw.people,
		"living": raw.living / denom,
		"expected": raw.expected / denom,
		"food": raw.food / denom,
		"militancy": raw.militancy / denom,
		"consciousness": raw.consciousness / denom,
		"height": raw.height / denom,
	}
	var classes: Dictionary = raw.classes
	for pc: String in classes:
		values["class/" + pc] = classes[pc]
	var cultures: Dictionary = raw.cultures
	for cul: String in cultures:
		values["culture/" + cul] = cultures[cul]
	if living_by_class:
		var lbc: Dictionary = raw.living_by_class
		for pc: String in lbc:
			values["living/" + pc] = lbc[pc] / maxf(classes[pc], 1.0)
	return values


static func _describe(state: GameState, pops: Array[Pop], living_by_class: bool) -> Dictionary:
	return _finalize_values(_sum_pops(state, pops), living_by_class)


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
		if list.size() > length:
			lists[series] = list.slice(list.size() - length)
		else:
			lists[series] = list
