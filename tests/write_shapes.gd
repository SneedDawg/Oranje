extends SceneTree
## Writes down what the data check compares with. Run it after adding or removing a single setting in a data file,
## or after changing the size of a picture on purpose:
##   godot --headless --path . -s res://tests/write_shapes.gd
## simulation/rule_shapes.json lists every single setting. tests/picture_sizes.json lists the size of every picture.


func _init() -> void:
	var shapes := {}
	for file: String in DataShapes.RULE_FILES:
		shapes[file] = DataShapes.shape_of(JSON.parse_string(FileAccess.get_file_as_string(DataLoader.FOLDER + file)), DataShapes.RULE_FILES[file])
	_write(DataShapes.RULES, shapes)
	var sizes := {}
	for path in FileCheck.pictures():
		var size := FileCheck.size_of(path)
		sizes[path.trim_prefix("res://")] = [size.x, size.y]
	_write(FileCheck.SIZES, sizes)
	print("Listed the settings of %d files and the sizes of %d pictures." % [shapes.size(), sizes.size()])
	quit()


func _write(path: String, what: Dictionary) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(what, "\t", false) + "\n")
