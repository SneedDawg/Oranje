extends SceneTree
## Runs a new game by itself and saves its figures every year with TestLog:
##   godot --headless --path . -s res://tests/trial.gd -- --years=5 --name=usual --seed=7
## All three may be left out. A month takes 2 to 3 seconds.


func _init() -> void:
	var wanted := {"years": "5", "name": "usual", "seed": ""}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		if parts.size() != 2 or not wanted.has(parts[0]):
			print("Not understood: %s" % argument)
			quit(1)
			return
		wanted[parts[0]] = parts[1]
	var loader := DataLoader.new()
	var state := loader.new_game()
	if state == null:
		print("\n".join(loader.problems))
		quit(1)
		return
	if wanted.seed != "":
		state.rng.seed = int(wanted.seed)
	var simulation := Simulation.new(state)
	var record := TestLog.new(state, wanted.name)
	record.note()
	for year in int(wanted.years):
		simulation.advance_months(12)
		record.note()
		print(state.calendar.text())
	print(record.problem if record.problem != "" else "%s. Saved %s" % [GameVersion.text(), record.path("nations")])
	quit(0 if record.problem == "" else 1)
