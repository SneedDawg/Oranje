extends Control
## Open run_tests.tscn in Godot and press F6 to see the results on screen.


func _ready() -> void:
	var output := RichTextLabel.new()
	output.set_anchors_preset(Control.PRESET_FULL_RECT)
	output.offset_left = 24
	output.offset_top = 24
	output.bbcode_enabled = true
	output.text = "Running tests..."
	add_child(output)
	await get_tree().process_frame
	await get_tree().process_frame
	var suite := TestSuite.new()
	var passed := suite.run()
	var lines: Array[String] = []
	lines.append("[font_size=24]%d tests, %s[/font_size]\n" % [suite.results.size(), "all passed" if passed else "some failed"])
	for result in suite.results:
		var color := "#7fc97f" if result.passed else "#ff7f7f"
		lines.append("[color=%s]%s[/color]  %s  %s" % [color, "PASS" if result.passed else "FAIL", result.name, result.detail])
	output.text = "\n".join(lines)
