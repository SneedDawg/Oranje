class_name Medallions
extends GridContainer
## The buttons that open the tabs of a TabContainer. It makes one for every tab by itself.
## A tab called "Trade" gets the pictures trade_light.png and trade_ink.png in ui/skin/ledger/icons.

const SIDE := 28

var tabs: TabContainer


func setup(container: TabContainer) -> void:
	tabs = container
	tabs.tabs_visible = false
	columns = 5
	add_theme_constant_override("h_separation", 4)
	add_theme_constant_override("v_separation", 4)
	for i in tabs.get_tab_count():
		var button := Style.button(tabs.get_tab_title(i), func() -> void: tabs.current_tab = i)
		Style.small(button)
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.y = SIDE + 6
		button.add_theme_constant_override("h_separation", 5)
		add_child(button)
	tabs.tab_changed.connect(_show_open)
	_show_open(tabs.current_tab)


func _show_open(tab: int) -> void:
	for i in get_child_count():
		var button: Button = get_child(i)
		button.set_pressed_no_signal(i == tab)
		var picture := button.text.to_lower() + ("_ink" if i == tab else "_light")
		button.icon = Style.sized("icons/" + picture, Vector2i(SIDE, SIDE)) if Style.art("icons/" + picture) != null else null
