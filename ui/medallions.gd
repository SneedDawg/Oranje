class_name Medallions
extends GridContainer
## The buttons that open the tabs of a TabContainer. It makes one for every tab by itself.
## A tab called "Trade" gets the pictures trade_light.png and trade_ink.png in ui/skin/ledger/icons.
## After them come the buttons that move and hide the side panel. When the panel is hidden, only the pictures are left, in one column.

signal picked   ## The player pressed the medallion of a tab.
signal fold_wanted
signal move_wanted

const SIDE := 28
const COLUMNS := 5

var tabs: TabContainer
var _buttons: Array[Button] = []   ## One for each tab.
var _gaps: Array[Control] = []     ## Empty places that push the last two buttons to the end of their row.
var _move: Button
var _fold: Button
var _folded := false


func setup(container: TabContainer) -> void:
	tabs = container
	tabs.tabs_visible = false
	add_theme_constant_override("h_separation", 4)
	add_theme_constant_override("v_separation", 4)
	for i in tabs.get_tab_count():
		var button := _add_button(func() -> void:
			tabs.current_tab = i
			_show_open(i)
			picked.emit())
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_constant_override("h_separation", 5)
		_buttons.append(button)
	for i in posmod(-tabs.get_tab_count() - 2, COLUMNS):
		_gaps.append(Control.new())
		add_child(_gaps[i])
	_move = _add_button(func() -> void: move_wanted.emit())
	_fold = _add_button(func() -> void: fold_wanted.emit())
	tabs.tab_changed.connect(_show_open)


func arrange(folded: bool, on_left: bool) -> void:
	_folded = folded
	columns = 1 if folded else COLUMNS
	for gap in _gaps:
		gap.visible = not folded
	for i in _buttons.size():
		_buttons[i].text = "" if folded else tabs.get_tab_title(i)
		_buttons[i].tooltip_text = tabs.get_tab_title(i) if folded else ""
	_move.visible = not folded
	_move.text = "Move right" if on_left else "Move left"
	_move.tooltip_text = "Put this panel on the %s side of the map" % ("right" if on_left else "left")
	_fold.text = "Show" if folded else "Hide"
	_fold.tooltip_text = "Open the side panel (key P)" if folded else "Fold this panel to a narrow strip (key P)"
	move_child(_fold, 0 if folded else -1)
	_show_open(tabs.current_tab)


func _add_button(action: Callable) -> Button:
	var button := Style.small(Style.button("", action))
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.custom_minimum_size.y = SIDE + 6
	add_child(button)
	return button


func _show_open(tab: int) -> void:
	for i in _buttons.size():
		var open := i == tab and not _folded
		_buttons[i].set_pressed_no_signal(open)
		var picture := tabs.get_tab_title(i).to_lower() + ("_ink" if open else "_light")
		_buttons[i].icon = Style.sized("icons/" + picture, Vector2i(SIDE, SIDE)) if Style.art("icons/" + picture) != null else null
