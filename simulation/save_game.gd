class_name SaveGame
extends RefCounted
## Writes the whole world to a file and builds it again.
## Every variable of the classes that hold the world is saved by itself, so a new one needs nothing here.
## A variable that is missing from an older save keeps the value it has in a new game.

const FOLDER := "user://saves/"
const ENDING := ".save"
const VERSION := 11   ## Raise it only when older saves can no longer be read.

## What comes from the data folder and never changes in play. It is read again from there when a
## game is loaded, so changes to the data files also reach saved games.
const FROM_DATA := {
	"GameState": ["goods", "jobs", "classes", "rules", "laws", "families", "distances", "homeland", "arrivals", "docks_rules",
		"debt_rules", "mint_rules", "spending_rules", "intoxicant_rules",
		"slave_trade", "market_rules", "food_rules", "sea", "sea_tiles", "areas", "regions", "place_names", "ports", "sea_ways", "sea_far", "sea_days", "open_days", "steps_known", "known_lists", "known_spread", "pacts_known", "powers_known", "comparing", "to_west_edge", "caste_names", "texts", "histories", "gene_slots", "public_works", "claims_rules", "war_rules", "diplomacy_rules", "client_rules", "nation_rules", "former_nations", "ways", "standing", "events", "decisions", "customs", "hospital_rules", "pattern_rules", "rulers", "estate_rules", "land_rules", "water_rules", "rivers", "lakes", "river_at", "settling_rules", "assembly_rules", "faith_rules", "revolt_rules", "known_faiths", "clergy_rules", "tribe_rules", "household_rules", "institution_rules", "research_rules", "fuel_rules", "method_rules", "deposit_rules", "fishing_rules", "area_provinces", "coastal_areas", "boats",
		"unit_types", "news", "_working_classes", "_sea_groups", "known_contact"],
	"Market": ["closed"],
	"Country": ["closed_budget", "name", "map_name", "style", "ruler", "color"],
	"Province": ["name", "base_name", "description", "fertility", "neighbours", "number", "km2", "area", "center", "worth", "known_for", "ground", "heating"],
}
## A nation made during play is in no data file, so these are saved for it.
const IDENTITY := ["name", "map_name", "style", "ruler", "color"]
## What holds other objects. These are packed and unpacked by name below.
const BY_HAND := {
	"GameState": ["calendar", "countries", "provinces", "units", "revolts", "rng", "cultures", "markets"],
	"Country": ["provinces"],
	"Market": ["provinces"],
	"Province": ["pops"],
	"ArmyUnit": ["pop"],
}


# --- Files ---

static var _writing := -1        ## The task that is writing an autosave, or -1.
static var _went_wrong := ""


static func finish_writing() -> void:
	## Waits for an autosave that is still being written. Everything that touches the files calls it first.
	if _writing != -1:
		WorkerThreadPool.wait_for_task_completion(_writing)
		_writing = -1


static func write(state: GameState, name: String, in_background := false) -> String:
	## Saves under a name, replacing an older save of that name. Returns what went wrong, or "".
	## in_background: the file is written while the game goes on, and what goes wrong is told by the next save.
	finish_writing()
	var header := var_to_bytes({"version": VERSION, "country": state.countries[state.player].name, "date": state.calendar.text(),
		"people": state.population_of(state.player), "treasury": state.countries[state.player].treasury, "dev_tools": state.dev_tools_used,
		"game": GameVersion.number()})
	var world := var_to_bytes(pack(state))   ## A copy, so that the world may change while it is written.
	if not in_background:
		return _write_file(name, header, world)
	var before := _went_wrong
	_went_wrong = ""
	_writing = WorkerThreadPool.add_task(func() -> void: _went_wrong = _write_file(name, header, world), false, "Autosave")
	return before


static func _write_file(name: String, header: PackedByteArray, world: PackedByteArray) -> String:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var path := path_of(name)
	# Written beside the old save first, so that a crash or a full disk cannot ruin it.
	var file := FileAccess.open_compressed(path + ".new", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return "The game could not be saved: %s." % error_string(FileAccess.get_open_error())
	var complete := true
	for part: PackedByteArray in [header, world]:   ## What FileAccess.get_var reads: the length, and then the value.
		complete = file.store_32(part.size()) and file.store_buffer(part) and complete
	file.close()
	if not complete or DirAccess.rename_absolute(path + ".new", path) != OK:
		return "The game could not be saved. Is the disk full, or the file open elsewhere?"
	return ""


static func read(name: String, problems: Array[String]) -> GameState:
	## Returns null, and adds to problems, if the save cannot be used.
	finish_writing()
	var file := _open(name)
	var header := _header(file)
	if header.is_empty():
		problems.append("%s is missing or damaged." % name)
		return null
	if header.version != VERSION:
		problems.append("%s was made by a version of the game that this one cannot read." % name)
		return null
	var saved: Variant = file.get_var()
	if not saved is Dictionary:
		problems.append("%s is damaged." % name)
		return null
	var loader := DataLoader.new()
	var state := loader.new_game()
	if state == null:
		problems.append_array(loader.problems)
		return null
	var problem := unpack(saved, state)
	if problem != "":
		problems.append("%s does not fit the data folder any more: %s" % [name, problem])
		return null
	InstitutionMechanic.add_missing(state)
	return state


static func list() -> Array[Dictionary]:
	## Every save, newest first. Each: {name, saved_at, country, date, people, treasury}.
	finish_writing()
	var saves: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(FOLDER):
		return saves
	for file_name in DirAccess.get_files_at(FOLDER):
		if file_name.ends_with(ENDING):
			var name := file_name.trim_suffix(ENDING)
			var header := _header(_open(name))
			if not header.is_empty():
				header.name = name
				header.saved_at = FileAccess.get_modified_time(path_of(name))
				saves.append(header)
	saves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.saved_at > b.saved_at)
	return saves


static func exists(name: String) -> bool:
	return FileAccess.file_exists(path_of(name))


static func delete(name: String) -> void:
	DirAccess.remove_absolute(path_of(name))


static func autosave(state: GameState, in_background := false) -> String:
	## Keeps the last three. "Autosave 1" is the newest.
	finish_writing()
	for i: int in [2, 1]:
		if exists("Autosave %d" % i):
			DirAccess.rename_absolute(path_of("Autosave %d" % i), path_of("Autosave %d" % (i + 1)))
	return write(state, "Autosave 1", in_background)


static func path_of(name: String) -> String:
	return FOLDER + name.strip_edges().validate_filename() + ENDING


static func _open(name: String) -> FileAccess:
	return FileAccess.open_compressed(path_of(name), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)


static func _header(file: FileAccess) -> Dictionary:
	if file == null or file.get_length() == 0:
		return {}
	var header: Variant = file.get_var()
	return header if header is Dictionary and header.has("version") else {}


# --- The world as plain values ---

static func pack(state: GameState) -> Dictionary:
	var saved := {"clergy": true, "world": _values(state), "calendar": _values(state.calendar),
		"random": [state.rng.seed, state.rng.state], "cultures": _changed_cultures(state),
		"countries": {}, "markets": {}, "provinces": {}, "units": [], "revolts": []}
	for country: Country in state.countries.values():
		saved.countries[country.id] = {"country": _values(country), "provinces": country.provinces.map(func(province: Province) -> String: return province.id)}
		if not country.founding.is_empty() or country.proclaimed != "":   ## Its name is not the one in the data files.
			saved.countries[country.id].identity = {}
			for what: String in IDENTITY:
				saved.countries[country.id].identity[what] = country.get(what)
	for market: Market in state.markets.values():
		saved.markets[market.center] = {"market": _values(market), "provinces": market.provinces.map(func(province: Province) -> String: return province.id)}
	for province: Province in state.provinces.values():
		saved.provinces[province.id] = {"province": _values(province), "pops": province.pops.map(_values)}
	for unit: ArmyUnit in state.units.values():
		saved.units.append({"unit": _values(unit), "pop": _values(unit.pop)})
	for province: String in state.revolts:
		saved.revolts.append({"province": province, "revolt": _values(state.revolts[province])})
	return saved


static func unpack(saved: Dictionary, state: GameState) -> String:
	## Turns a new game into the saved one. Returns why it cannot, or "".
	if not saved.has("clergy"):   ## Saves from when the clergy were called the clerisy.
		saved = _with_clergy(saved)
	if not _same_keys(saved.provinces, state.provinces):
		return "the list of provinces has changed."
	if not saved.countries.has_all(state.countries.keys()):
		return "the list of countries has changed."
	for id: String in saved.countries:
		var identity: Dictionary = saved.countries[id].get("identity", {})
		if identity.is_empty():
			if not state.countries.has(id):
				return "the list of countries has changed."
			continue
		if not state.countries.has(id):   ## Made during play.
			state.countries[id] = Country.new()
			state.countries[id].id = id
		for what: String in identity:
			state.countries[id].set(what, identity[what])
	_restore(state, saved.world)
	_restore(state.calendar, saved.calendar)
	if not state.hospital.has("chest"):   ## Saves from before the hospital lent money.
		state.hospital.chest = float(state.debt_rules.hospital.coins)
		state.hospital.interest = 0.0
	state.rng.seed = saved.random[0]
	state.rng.state = saved.random[1]
	for culture: String in saved.cultures:
		state.cultures.get_or_add(culture, {}).merge(saved.cultures[culture], true)
		if not state.cultures[culture].has("genes"):
			return "the people \"%s\" is gone from cultures.json." % culture

	var older: Array[Province] = []   ## From before mines had owners of their own.
	for id: String in saved.provinces:
		var province: Province = state.provinces[id]
		var new_slots := province.slots
		_restore(province, saved.provinces[id].province)
		province.slots.merge(new_slots)   ## Job places added to provinces.json since.
		var from_before: bool = not saved.provinces[id].province.has("deep_shafts")   ## Mines belonged to the land.
		province.pops.clear()
		for values: Dictionary in saved.provinces[id].pops:
			province.pops.append(_restore(Pop.new(), values))
		if from_before:
			older.append(province)
	for id: String in saved.countries:
		var country: Country = state.countries[id]
		_restore(country, saved.countries[id].country)
		for estate: Dictionary in country.estates.values():
			estate.merge(EstateMechanic.new_estate())   ## Keys added since the save.
		country.credit.merge(DebtMechanic.new_credit())
		if not saved.countries[id].country.has("spending"):   ## Saves from before the sliders kept only a level of learning.
			SpendingMechanic.start(state, country, country.learning)
		for estate: String in country.estates:   ## Saves from when each estate lent by itself.
			if country.estates[estate].get("loan", 0.0) > 0.0:
				country.debts[estate] = country.debts.get(estate, 0.0) + country.estates[estate].loan
				country.estates[estate].erase("loan")
		for estate: String in state.estate_rules.estates:   ## So are estates.
			if not country.taxes.has(estate):
				country.taxes[estate] = country.tax_on("artisans")
		PoliticsMechanic.hold_to_custom(state, country)   ## Older saves know nothing of tribal societies.
		country.provinces.clear()
		for province: String in saved.countries[id].provinces:
			country.provinces.append(state.provinces[province])
	state.markets.clear()
	for id: String in saved.markets:
		var market := Market.new()
		market.setup(state.goods)
		_restore(market, saved.markets[id].market)
		for good: String in market.prices:
			if not state.goods.has(good):
				return "the good \"%s\" is gone from goods.json." % good
		var starting := Market.new()
		starting.setup(state.goods)
		for list: String in ["prices", "stock", "made", "demand", "sold", "exported", "imported", "spare"]:
			market.get(list).merge(starting.get(list))   ## Goods added to goods.json since.
		for province: String in saved.markets[id].provinces:
			market.provinces.append(state.provinces[province])
		state.markets[id] = market
	if not saved.world.has("records"):
		state.records = {}   ## Saves from before the ledger. It starts writing now.
	LivingScale.convert_records(state)
	if not saved.world.has("roads"):
		_join_old_roads(saved, state)
	state.units.clear()
	for entry: Dictionary in saved.units:
		var unit: ArmyUnit = _restore(ArmyUnit.new(), entry.unit)
		unit.pop = _restore(Pop.new(), entry.pop)
		state.units[unit.id] = unit
	state.sea_days.clear()
	state.revolts.clear()
	for entry: Dictionary in saved.revolts:
		state.revolts[entry.province] = _restore(Revolt.new(), entry.revolt)
		if entry.revolt.get("side", "") == "enslaved":   ## From before there were kinds of revolt.
			state.revolts[entry.province].kind = "slave"
	for province: Province in state.provinces.values():   ## Not saved, so that new names in the data files reach older saves.
		PlaceNames.give(state, province)
	_fill_in_faiths(state)
	if not older.is_empty():   ## So are the techs of metalworking.
		for tech: String in ["bronze_working", "ironworking", "shaft_mining", "blast_furnace"]:
			ResearchMechanic.start(state, tech)
	for province: Province in state.provinces.values():   ## Saves from before costly land works and built-up land.
		for kind: String in LandMechanic.MADE_LATER:
			province.land[kind] = province.land.get(kind, 0.0)
		if province in older:
			MineMechanic.from_old_save(state, province)
			FishingMechanic.from_old_save(state, province)
		MintMechanic.show_gold(province)   ## Gold found during play.
		WorksOwnerMechanic.fill_in(state, province)   ## Saves from before all works had owners.
	return _missing(state)


static func _with_clergy(value: Variant) -> Variant:
	## Puts the new word for the old one in every text and key. Lists and dictionaries are changed in place, so that
	## they keep their types and their order.
	match typeof(value):
		TYPE_STRING:
			return value.replace("clerisy", "clergy").replace("Clerisy", "Clergy") if value.containsn("clerisy") else value
		TYPE_STRING_NAME:
			return StringName(_with_clergy(String(value)))
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY:
			for i: int in value.size():
				value[i] = _with_clergy(value[i])
		TYPE_DICTIONARY:
			var names := {}   ## Old key -> new key. A key can be a list, as in Province.courtships.
			var renamed := false
			for key: Variant in value:
				value[key] = _with_clergy(value[key])
				names[key] = _with_clergy(key.duplicate() if key is Array else key)
				renamed = renamed or names[key] != key
			if renamed:
				var old: Dictionary = value.duplicate()
				value.clear()
				for key: Variant in old:
					value[names[key]] = old[key]
	return value


static func _fill_in_faiths(state: GameState) -> void:
	## Saves from before there were faiths, or from when faiths.json listed others.
	for province: Province in state.provinces.values():
		for pop in state.everyone_in(province):
			if not state.faith_rules.faiths.has(pop.faith):
				pop.faith = FaithMechanic.usual_of(state, pop.culture, province.owner, pop.id)


static func _join_old_roads(saved: Dictionary, state: GameState) -> void:
	## Saves from before roads ran between two provinces gave each province one road level. Neighbours that
	## both had one are joined, and every other road leads one step along the way to the capital.
	state.roads.clear()
	var old := {}
	for id: String in saved.provinces:
		old[id] = int(saved.provinces[id].province.get("road", 0))
	for country: Country in state.countries.values():
		if country.provinces.is_empty() or not state.provinces.has(country.capital):
			continue
		var days := Travel.days_from(state, state.provinces[country.capital])
		var new := {}   ## Kept apart, so that the first roads do not change the way for the rest.
		for province in country.provinces:
			var inward := ""
			var joined := false
			for id in province.neighbours:
				if state.provinces[id].owner != country.id:
					continue
				if inward == "" or days.get(id, INF) + Travel.step_days(state, id, province.id) < days.get(inward, INF) + Travel.step_days(state, inward, province.id):
					inward = id
				if mini(old[province.id], old[id]) > 0:
					joined = true
					new[Travel.road_key(province.id, id)] = [province.id, id, mini(old[province.id], old[id])]
			if inward != "" and old[province.id] > 0:
				var key := Travel.road_key(province.id, inward)
				if (not joined or province.id != country.capital) and (not new.has(key) or new[key][2] < old[province.id]):
					new[key] = [province.id, inward, old[province.id]]
			if province.public_work.get("kind", "") == "road" and not province.public_work.has("to"):
				if inward == "":
					province.public_work = {}
				else:
					province.public_work.to = inward
		for way: Array in new.values():
			PublicWorksMechanic.set_road(state, way[0], way[1], way[2])


static func _missing(state: GameState) -> String:
	## Says what living people still need that the data files no longer have.
	var pops: Array[Pop] = []
	for province: Province in state.provinces.values():
		pops.append_array(province.pops)
		for job: String in province.slots:
			if not state.jobs.has(job):
				return "the job \"%s\" is gone from jobs.json." % job
	for unit: ArmyUnit in state.units.values():
		pops.append(unit.pop)
		if not state.unit_types.has(unit.type):
			return "the unit \"%s\" is gone from units.json." % unit.type
	for pop in pops:
		if not state.cultures.has(pop.culture):
			return "the people \"%s\" is gone from cultures.json." % pop.culture
		if not state.classes.has(pop.pop_class):
			return "the class \"%s\" is gone from classes.json." % pop.pop_class
	return ""


static func _changed_cultures(state: GameState) -> Dictionary:
	## New peoples whole, and for the others only what has changed since the start.
	var starting := DataLoader.new()._section("cultures.json", "cultures")
	var result := {}
	for culture: String in state.cultures:
		var before: Dictionary = starting.get(culture, {})
		var changes := {}
		for key: String in state.cultures[culture]:
			if not before.has(key) or before[key] != state.cultures[culture][key]:
				changes[key] = state.cultures[culture][key]
		result[culture] = changes
	return result


static func _same_keys(a: Dictionary, b: Dictionary) -> bool:
	return a.size() == b.size() and a.has_all(b.keys())


static func _values(object: RefCounted) -> Dictionary:
	var result := {}
	for name in _names(object):
		result[name] = object.get(name)
	return result


static var _known_names := {}   ## Class -> names of what is saved. Looked up once, because there are thousands of pops.


static func _names(object: RefCounted) -> Array:
	var kind: String = object.get_script().get_global_name()
	if not _known_names.has(kind):
		var left_out: Array = FROM_DATA.get(kind, []) + BY_HAND.get(kind, [])
		var names := []
		for property in object.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not property.name in left_out:
				if property.type == TYPE_OBJECT:
					push_error("SaveGame cannot save %s.%s. Pack it by hand." % [kind, property.name])
				else:
					names.append(property.name)
		_known_names[kind] = names
	return _known_names[kind]


static func _restore(object: RefCounted, values: Dictionary) -> RefCounted:
	for name: String in _names(object):
		if not values.has(name):
			continue
		var value: Variant = values[name]
		var now: Variant = object.get(name)
		if now is Array and value is Array or now is Dictionary and value is Dictionary:
			var copy: Variant = now.duplicate()   ## Keeps the type of what is inside.
			copy.assign(value)
			object.set(name, copy)
		elif typeof(now) == typeof(value) or (typeof(now) in [TYPE_INT, TYPE_FLOAT] and typeof(value) in [TYPE_INT, TYPE_FLOAT]):
			object.set(name, value)
	return object
