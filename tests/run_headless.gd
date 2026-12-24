extends SceneTree
## Command line version: godot --headless --path . -s res://tests/run_headless.gd


func _init() -> void:
	var suite := TestSuite.new()
	var passed := suite.run()
	for result in suite.results:
		print("%s  %s  %s" % ["PASS" if result.passed else "FAIL", result.name, result.detail])
	print("%d tests, %s" % [suite.results.size(), "all passed" if passed else "SOME FAILED"])
	quit(0 if passed else 1)
