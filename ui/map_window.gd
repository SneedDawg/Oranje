class_name MapWindow
extends PanelContainer
## A sheet of paper over the map with a title and a close button. Its content goes into body.

var state: GameState
var body := VBoxContainer.new()
var _heading := Style.label("", Style.TEXT, 22)


func _init() -> void:
	visible = false
	add_theme_stylebox_override("panel", Style.card())
	var column := VBoxContainer.new()
	add_child(column)
	var top := HBoxContainer.new()
	_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	_heading.clip_text = true
	top.add_child(_heading)
	var shut := Style.small(Style.button("Close", hide))
	shut.size_flags_vertical = SIZE_SHRINK_CENTER
	shut.tooltip_text = "Escape also closes it."
	top.add_child(shut)
	column.add_child(top)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(body)
