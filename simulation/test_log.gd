class_name TestLog
extends RefCounted
## Writes the figures of a test game to two CSV files, marked with the version of the game, to compare versions.
## It changes nothing in the world.
##   ..._nations.csv: one row for each nation each time note() is called
##   ..._prices.csv: one row for each good in each market
##
## In a trial script:
##   var record := TestLog.new(state, "dear grain")   # What the trial is about.
##   record.note()                                    # At the start, and again after each game year.
## Every game gets files of its own, so trials that run at the same time never write to the same one.

const SHARED := "/mnt/project-files/"   ## Where Claude's threads keep the project's files.
const OWN := "user://test-runs/"

var state: GameState
var name: String
var folder: String
var problem := ""        ## What went wrong with the last writing, or "".
var _started := Time.get_datetime_string_from_system(true)
var _nations: Array[PackedStringArray] = []
var _prices: Array[PackedStringArray] = []


func _init(game_state: GameState, about: String, to := "") -> void:
	state = game_state
	name = about
	folder = to
	if folder == "":
		folder = SHARED + "test-runs/" if DirAccess.dir_exists_absolute(SHARED) else OWN
	_nations.append(PackedStringArray(_marks().keys() + _nation_row(state.countries[state.player]).keys()))
	_prices.append(PackedStringArray(_marks().keys() + ["market", "owner", "good", "price", "base_price", "stock", "made", "wanted"]))


func path(what: String) -> String:
	## Sorts by version, then by time. The last part keeps two games started in the same second apart.
	var title := "%s_%s_%s_%d_%s.csv" % [GameVersion.number(), _started.replace(":", "").replace("T", "-"), name.replace(" ", "-"), OS.get_process_id(), what]
	return folder.path_join(title.validate_filename())


func note() -> void:
	## Writes down the world as it is now.
	var marks := _marks().values()
	for country: Country in state.countries.values():
		if not country.provinces.is_empty():
			_nations.append(_as_text(marks + _nation_row(country).values()))
	for market: Market in state.markets.values():
		var center: Province = state.provinces[market.center]
		for good: String in market.prices:
			_prices.append(_as_text(marks + [market.center, center.owner, good, market.prices[good], state.goods[good].base_price,
				market.stock.get(good, 0.0), market.made.get(good, 0.0), market.demand.get(good, 0.0)]))
	# The whole file each time, so that a trial that is stopped early still leaves its years.
	problem = ""
	DirAccess.make_dir_recursive_absolute(folder)
	_write("nations", _nations)
	_write("prices", _prices)
	if problem != "":
		push_warning(problem)


func _marks() -> Dictionary:
	## What every row begins with.
	return {"version": GameVersion.number(), "commit": GameVersion.commit(), "run_at_utc": _started, "test": name, "seed": state.rng.seed,
		"dev_tools": "yes" if state.dev_tools_used else "no", "year": state.calendar.year, "month": state.calendar.month}


func _nation_row(country: Country) -> Dictionary:
	var people := 0.0
	var anger := 0.0
	var by_class := {}
	var living := {}
	for province in country.provinces:
		for pop in province.pops:
			people += pop.size
			anger += pop.militancy * pop.size
			by_class[pop.pop_class] = by_class.get(pop.pop_class, 0.0) + pop.size
			living[pop.pop_class] = living.get(pop.pop_class, 0.0) + LivingScale.of_pop(state, pop) * pop.size
	var row := {"nation": country.id, "player": "yes" if country.id == state.player else "no", "provinces": country.provinces.size(),
		"people": people, "treasury": country.treasury, "debt": DebtMechanic.owed(country), "literacy": maxf(country.literacy, 0.0),
		"militancy": anger / maxf(people, 1.0)}
	for pop_class: String in state.classes:
		row[pop_class + "_people"] = by_class.get(pop_class, 0.0)
		row[pop_class + "_living"] = living[pop_class] / by_class[pop_class] if by_class.get(pop_class, 0.0) > 0.0 else ""   ## Empty: nobody of that class.
	return row


func _as_text(values: Array) -> PackedStringArray:
	return PackedStringArray(values.map(func(value: Variant) -> String: return String.num(value, 3) if value is float else str(value)))


func _write(what: String, rows: Array[PackedStringArray]) -> void:
	var file := FileAccess.open(path(what), FileAccess.WRITE)
	if file == null:
		problem = "The figures could not be saved: %s." % error_string(FileAccess.get_open_error())
		return
	for row in rows:
		file.store_csv_line(row)
