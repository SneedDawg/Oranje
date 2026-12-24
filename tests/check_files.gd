extends SceneTree
## Checks the data files and pictures in a few seconds: godot --headless --path . -s res://tests/check_files.gd


func _init() -> void:
	var problems := FileCheck.run()
	for problem in problems:
		print(problem)
	print("The files are in order." if problems.is_empty() else "%d mistakes." % problems.size())
	quit(0 if problems.is_empty() else 1)
