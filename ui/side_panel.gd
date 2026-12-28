class_name SidePanel
extends VBoxContainer
## The panel beside the map: the medallions and the page they open. The player can put it on either side of the map, or fold it
## to a narrow strip of medallions. That choice belongs to the player, not to a game, so it is kept in a file of its own.
## It lies in a row with the map, and moves within that row.

signal opened              ## The page can be seen again, so it should be brought up to date.
signal shifted(by: float)  ## The middle of the map is about to move this far to the right.

const FILE := "user://side_panel.cfg"
const WIDTH := 600.0

var folded := false
var on_left := false
var _tabs: TabContainer
var _shelf := PanelContainer.new()
var _medallions := Medallions.new()


func setup(tabs: TabContainer) -> void:
	## Call when the panel lies in its row and every tab has been added.
	var file := ConfigFile.new()
	file.load(FILE)   ## A missing file leaves the panel open on the right.
	folded = file.get_value("panel", "folded", false) == true
	on_left = file.get_value("panel", "on_left", false) == true
	add_theme_constant_override("separation", 0)
	_shelf.add_theme_stylebox_override("panel", SkinBox.make("wood", Vector2.ZERO, Vector2(6, 5)))
	add_child(_shelf)
	_shelf.add_child(_medallions)
	_tabs = tabs
	_tabs.custom_minimum_size.x = WIDTH
	_tabs.size_flags_vertical = SIZE_EXPAND_FILL
	_tabs.focus_mode = FOCUS_NONE
	add_child(_tabs)
	_medallions.setup(_tabs)
	_medallions.picked.connect(func() -> void: fold(false))
	_medallions.fold_wanted.connect(func() -> void: fold(not folded))
	_medallions.move_wanted.connect(func() -> void: _change(folded, not on_left))
	_arrange()


func fold(on: bool) -> void:
	if on != folded:
		_change(on, on_left)
		if not folded:
			opened.emit()


func _change(fold_it: bool, to_left: bool) -> void:
	var before := _push(size.x)
	folded = fold_it
	on_left = to_left
	_arrange()
	shifted.emit(_push(get_combined_minimum_size().x) - before)
	var file := ConfigFile.new()
	file.set_value("panel", "folded", folded)
	file.set_value("panel", "on_left", on_left)
	file.save(FILE)


func _push(width: float) -> float:
	## How far a panel of this width pushes the middle of the map to the right.
	return width / 2.0 if on_left else -width / 2.0


func _arrange() -> void:
	_tabs.visible = not folded
	_shelf.size_flags_vertical = SIZE_EXPAND_FILL if folded else SIZE_FILL
	_medallions.arrange(folded, on_left)
	get_parent().move_child(self, 0 if on_left else -1)
