extends Control
## The game window. Runs the clock, shows the state and passes the player's orders on.
## It never changes the game state itself: orders go through Commands, time through Simulation.

const DAYS_PER_SECOND := [2.0, 6.0, 15.0, 40.0, 120.0]
const WORK_PER_FRAME := [8000, 8000, 10000, 14000, 24000]   ## Microseconds of simulation in one frame, by speed. Little of it keeps the map smooth, much of it keeps the days running.
const AHEAD_PER_FRAME := 50000   ## The same while the dev tools run the world ahead.
const AUTOSAVE_MINUTES := 5.0  ## Of play. The save happens at the next turn of the month.
const QUICK_SAVE := "Quick save"

var state: GameState
var simulation: Simulation
var paused := true
var speed := 2
var _day_progress := 0.0

var _map := MapView.new()
var _tabs := TabContainer.new()
var _side := SidePanel.new()
var _province_panel := ProvincePanel.new()
var _market_panel := MarketPanel.new()
var _trade_panel := TradePanel.new()
var _state_panel := StatePanel.new()
var _laws_panel := LawsPanel.new()
var _estates := EstatesPanel.new()
var _learning := LearningPanel.new()
var _army_panel := ArmyPanel.new()
var _sea_panel := SeaPanel.new()
var _encyclopedia := EncyclopediaPanel.new()
var _nations := NationsPanel.new()
var _pop_window := PopWindow.new()
var _ledger := LedgerWindow.new()
var _battle_window := BattleWindow.new()
var _war_window := WarWindow.new()
var _troops := TroopsWindow.new()
var _techs := TechsWindow.new()
var _date := Style.label("", Style.LIGHT)
var _treasury := Style.label("", Style.LIGHT)
var _population := Style.label("", Style.LIGHT)
var _growth := PopulationChange.new()
var _pause: Button
var _modes := MapModes.new()
var _speed_buttons: Array[Button] = []
var _message := Style.label("", Style.LIGHT)
var _events := RichTextLabel.new()
var _listed: Array[Dictionary] = []   ## The news in the list, so that a click finds its place.
var _notices := Notices.new()
var _news_settings := NewsSettings.new()
var _alerts := AlertRow.new()
var _paused_by_notice := false
var _saves := SavePanel.new()
var _start: StartScreen      ## Only while no game is open.
var _help := HelpCard.new()
var _music_panel := MusicPanel.new()
var _dev := DevPanel.new()
var _builder := BuildDrawer.new()
var _build_button: Button
var _to_refresh: Array[Callable] = []   ## Parts of the window still to be redrawn after a month, one in each frame.
var _ahead := 0               ## Months still to run at full speed. See DevPanel.
var _order_done := false      ## The last order succeeded, although it answered with words.
var _was_paused := true       ## Before the list of saves was opened.
var _saved_at := 0            ## Milliseconds, when the game was last saved or loaded.
var _saved_date := ""
var _guided := ""             ## The nation this window was opened for. See NationMechanic.guide.
var _greeting := "Paused. Press Space to begin."


func _ready() -> void:
	_fit_screen()
	get_viewport().size_changed.connect(_fit_screen)
	theme = Style.make_theme()
	texture_filter = TEXTURE_FILTER_NEAREST   ## Letters and frames are drawn pixel for pixel. See Style.
	RenderingServer.set_default_clear_color(Style.BACKGROUND)
	if state == null:   ## A loaded game arrives with its state. See _load_game.
		_show_start()
	else:
		_open_game()


func _show_start() -> void:
	Music.player(get_tree())
	Sounds.player(get_tree())
	_start = StartScreen.new()
	add_child(_start)
	_start.new_wanted.connect(_new_game)
	_start.load_wanted.connect(func(name: String) -> void:
		var problems: Array[String] = []
		state = SaveGame.read(name, problems)
		if state == null:
			Sounds.play("refused")
			_start.tell(" ".join(problems))
			return
		_greeting = "Loaded \"%s\". Paused." % name
		_start.queue_free()
		_open_game())


func _new_game() -> void:
	var loader := DataLoader.new()
	state = loader.new_game()
	_start.queue_free()
	if state == null:
		_show_problems(loader.problems)
		return
	PopulationMechanic.tidy_pops(state)
	_open_game()
	_help.show_first_time()


func _open_game() -> void:
	get_tree().auto_accept_quit = false   ## So that closing the window can save first.
	_saved_at = Time.get_ticks_msec()
	_saved_date = state.calendar.text()
	_guided = state.player
	simulation = Simulation.new(state)
	for panel in [_map, _province_panel, _market_panel, _trade_panel, _state_panel, _laws_panel, _estates, _learning, _army_panel, _sea_panel, _encyclopedia, _nations, _notices, _news_settings, _alerts, _pop_window, _ledger, _battle_window, _war_window, _troops, _techs, _dev, _builder]:
		panel.state = state
	_map.setup()
	_news_settings.setup()
	_notices.settings = _news_settings
	_alerts.settings = _news_settings
	_alerts.setup()
	_build_layout()
	_trade_panel.setup()
	_laws_panel.setup()
	_nations.setup()
	_connect_panels()
	if state.provinces.has(_map.selected_province):
		_select_province(_map.selected_province)
	else:
		var capital: String = state.countries[state.player].capital
		_select_province(capital if state.provinces.has(capital) else state.provinces.keys()[0])
		_map.look_at_province.call_deferred(_map.selected_province)
	_message.text = _greeting
	_refresh_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()


func _quit() -> void:
	_save_before_leaving()
	SaveGame.finish_writing()
	get_tree().quit()


func _save_before_leaving() -> void:
	if state != null and state.calendar.text() != _saved_date:
		_finish_month()
		SaveGame.autosave(state)


func _leave() -> void:
	## Back to the start screen, in a fresh window.
	_save_before_leaving()
	var next: Control = load("res://ui/main.tscn").instantiate()
	var tree := get_tree()
	tree.root.add_child(next)
	tree.current_scene = next
	queue_free()


func _process(delta: float) -> void:
	_map.show_time(state != null and not paused, clampf(_day_progress, 0.0, 1.0))
	if _ahead > 0:
		_go_ahead()
		return
	if state == null or paused and not simulation.is_busy() and _to_refresh.is_empty():
		return
	if not paused:
		_day_progress = min(_day_progress + delta * DAYS_PER_SECOND[speed], 5.0)
	# The monthly rules are a lot of work. Simulation gives each day a share of them, and a day may take several frames.
	var started := Time.get_ticks_usec()
	var days := 0
	var counting := not simulation.is_month_done()
	while Time.get_ticks_usec() - started < WORK_PER_FRAME[speed]:
		if simulation.is_busy():
			simulation.run_step()
			if simulation.is_month_done():
				break   ## Everything is shown anew before the world goes on.
		elif not paused and _day_progress >= 1.0:
			_day_progress -= 1.0
			days += 1
			simulation.begin_day()
		else:
			break
	if state.player != _guided:   ## The player goes on with another nation.
		_refresh_all()
		return
	if counting and simulation.is_month_done():
		if Time.get_ticks_msec() - _saved_at > AUTOSAVE_MINUTES * 60000.0:
			_note_saved(SaveGame.autosave(state, true), "Autosaved.")
		_to_refresh = [_refresh_top, _map.refresh, _refresh_panels, _refresh_windows, _alerts.refresh]
	if days > 0:
		_refresh_day()
	if not state.notices.is_empty():   ## News is told on its day.
		_show_news()
		_show_notices()
	elif not _to_refresh.is_empty():
		(_to_refresh.pop_front() as Callable).call()


func _unhandled_key_input(event: InputEvent) -> void:
	if state == null or not event.pressed or event.is_echo():
		return
	if event.keycode == KEY_F5:
		_save_game(QUICK_SAVE)
	elif event.keycode == KEY_F9:
		_load_game(QUICK_SAVE)
	elif event.keycode == KEY_F12 and not OS.has_feature("demo"):   ## Players of the demo get no test tools.
		if _dev.visible:
			_dev.hide()
		else:
			_dev.open()
	elif event.keycode == KEY_F1:
		_help.visible = not _help.visible
	elif event.keycode == KEY_ESCAPE and _saves.visible:
		_saves.close()
	elif _saves.visible:
		return
	elif event.keycode == KEY_ESCAPE and _help.visible:
		_help.hide()
	elif event.keycode == KEY_ESCAPE and _music_panel.visible:
		_music_panel.hide()
	elif event.keycode == KEY_ESCAPE and _builder.visible:
		_builder.close()
	elif event.keycode == KEY_ESCAPE:
		_pop_window.hide()
		_ledger.hide()
		_battle_window.hide()
		_war_window.hide()
		_troops.hide()
		_techs.hide()
		_modes.close()
		_mark_battles({})
	elif event.keycode == KEY_B:
		_toggle_builder()
	elif event.keycode == KEY_L:
		_toggle_ledger()
	elif event.keycode == KEY_T:
		if _techs.visible:
			_techs.hide()
		else:
			_open_techs()
	elif event.keycode == KEY_P:
		_side.fold(not _side.folded)
	elif event.keycode == KEY_G:
		_army_panel.merge()
	elif event.keycode == KEY_SPACE:
		if not (paused and _notices.visible):   ## A card is only closed with its own buttons.
			_set_paused(not paused)
	elif event.keycode >= KEY_1 and event.keycode <= KEY_5:
		_set_speed(event.keycode - KEY_1)


# --- Layout ---

func _fit_screen() -> void:
	if Style.set_scale(get_viewport().get_stretch_transform().get_scale().x):
		propagate_call("queue_redraw")


func _build_layout() -> void:
	var page := VBoxContainer.new()
	page.set_anchors_preset(PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 0)
	add_child(page)
	page.add_child(_make_top_bar())
	var over_everything := CenterContainer.new()
	over_everything.set_anchors_preset(PRESET_FULL_RECT)
	over_everything.mouse_filter = MOUSE_FILTER_IGNORE
	over_everything.add_child(_help)
	over_everything.add_child(_saves)
	var over_map := CenterContainer.new()
	over_map.set_anchors_preset(PRESET_FULL_RECT)
	over_map.offset_top = 50
	over_map.mouse_filter = MOUSE_FILTER_IGNORE
	over_map.add_child(_ledger)
	over_map.add_child(_pop_window)
	over_map.add_child(_war_window)
	over_map.add_child(_troops)
	add_child(over_map)
	var over_both := CenterContainer.new()   ## The tree of techs is wide and covers the side panel too.
	over_both.set_anchors_preset(PRESET_FULL_RECT)
	over_both.offset_top = 50
	over_both.mouse_filter = MOUSE_FILTER_IGNORE
	over_both.add_child(_techs)
	add_child(over_both)
	add_child(over_everything)
	_music_panel.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_music_panel.grow_horizontal = GROW_DIRECTION_BEGIN
	_music_panel.offset_right = -8
	_music_panel.offset_top = 58
	add_child(_music_panel)
	_music_panel.setup(Music.player(get_tree()))
	_music_panel.setup_sounds(Sounds.player(get_tree()))
	for window: Control in [_ledger, _pop_window, _war_window, _troops, _techs, _saves, _music_panel, _news_settings, _dev, _builder, _help, _modes.sheet]:
		Sounds.watch(window)
	Sounds.watch(_notices, "news")
	Sounds.watch(_battle_window, "battle")

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 0)
	page.add_child(middle)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	middle.add_child(left)
	_map.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(_map)
	var frame := Panel.new()
	frame.set_anchors_preset(PRESET_FULL_RECT)
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", SkinBox.make("picture", Vector2(9, 9), Vector2.ZERO))
	_map.add_child(frame)
	_map.add_child(_alerts)
	_map.add_child(_battle_window)
	_map.add_child(_dev)
	_dev.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE, PRESET_MODE_MINSIZE, 8)   ## As high as the map, whatever the window.
	_map.add_child(_builder)
	_builder.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE, PRESET_MODE_MINSIZE, 8)
	_map.add_child(_make_cards())
	_map.add_child(_modes.sheet)
	left.add_child(_make_bottom_bar())

	_tabs.add_child(Style.scroller(_province_panel, "Province"))
	_tabs.add_child(Style.scroller(_market_panel, "Market"))
	_tabs.add_child(Style.scroller(_trade_panel, "Trade"))
	_tabs.add_child(Style.scroller(_state_panel, "State"))
	_tabs.add_child(Style.scroller(_laws_panel, "Laws"))
	_tabs.add_child(Style.scroller(_estates, "Estates"))
	_tabs.add_child(Style.scroller(_learning, "Learning"))
	_tabs.add_child(Style.scroller(_army_panel, "Armies"))
	_tabs.add_child(Style.scroller(_sea_panel, "Seas"))
	_tabs.add_child(Style.scroller(_nations, "Nations"))
	_tabs.add_child(Style.scroller(_encyclopedia, "Encyclopedia"))
	_tabs.tab_changed.connect(func(_tab: int) -> void: _refresh_panels())
	middle.add_child(_side)
	_side.setup(_tabs)   ## After the last tab, because it makes one medallion for each.
	var keep_beside := func() -> void:   ## The windows over the map stay clear of the side panel.
		over_map.offset_left = _side.size.x if _side.on_left else 0.0
		over_map.offset_right = 0.0 if _side.on_left else -_side.size.x
	_side.resized.connect(keep_beside)
	_side.shifted.connect(func(by: float) -> void:
		_map.shift(by)
		keep_beside.call())
	_side.opened.connect(_refresh_panels)


func _make_top_bar() -> Control:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.bar("bar_top"))
	var row := HBoxContainer.new()
	bar.add_child(row)
	for number: Label in [_date, _treasury, _population]:
		number.add_theme_font_override("font", Style.title_font())
		number.add_theme_font_size_override("font_size", 18)
	_date.custom_minimum_size.x = 160
	row.add_child(Style.plaque([Style.icon("date_light"), _date]))
	_pause = Style.button("Play", func() -> void: _set_paused(not paused))
	_pause.custom_minimum_size.x = 92
	_show_pause()
	row.add_child(_pause)
	for i in DAYS_PER_SECOND.size():
		var button := Style.button(["I", "II", "III", "IV", "V"][i], func() -> void: _set_speed(i))
		button.toggle_mode = true
		button.custom_minimum_size.x = 38
		button.button_pressed = i == speed
		button.tooltip_text = "Speed %d (key %d)" % [i + 1, i + 1]
		_speed_buttons.append(button)
		row.add_child(button)
	_treasury.custom_minimum_size.x = 105
	row.add_child(Style.plaque([Style.icon("treasury_light"), _treasury]))
	var people := Style.plaque([Style.icon("people_light"), _population, _growth])
	_growth.answer_for(people)
	row.add_child(people)
	var room := Control.new()
	room.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(room)
	_build_button = Style.button("Build", _toggle_builder)
	_build_button.toggle_mode = true
	_build_button.tooltip_text = "Place buildings and roads directly on the map (key B)"
	row.add_child(_build_button)
	var ledger := Style.button("Ledger", _toggle_ledger)
	ledger.tooltip_text = "Graphs and figures of your people (key L)"
	row.add_child(ledger)
	var help := Style.button("Help", func() -> void: _help.visible = not _help.visible)
	help.tooltip_text = "How to play (key F1)"
	row.add_child(help)
	var music := Style.button("", func() -> void: _music_panel.visible = not _music_panel.visible)
	music.icon = Style.sized("icons/music_light", Vector2i(22, 22))
	music.tooltip_text = "Music and sounds"
	row.add_child(music)
	var saves := Style.button("Save and load", _open_saves)
	saves.tooltip_text = "F5 saves quickly. F9 goes back to the quick save."
	row.add_child(saves)
	return bar


func _make_bottom_bar() -> Control:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.bar("bar_bottom"))
	var column := VBoxContainer.new()
	bar.add_child(column)
	_modes.setup(_map.mode)
	_modes.chosen.connect(_show_mode)
	column.add_child(_modes)
	var news_row := HBoxContainer.new()
	column.add_child(news_row)
	news_row.add_child(_message)
	_message.clip_text = true
	_message.size_flags_horizontal = SIZE_EXPAND_FILL
	var important := Style.button("Important news only", func() -> void: _news_settings.set_important_only(not _news_settings.important_only))
	Style.small(important)
	important.toggle_mode = true
	important.button_pressed = _news_settings.important_only
	news_row.add_child(important)
	news_row.add_child(Style.small(Style.button("Message settings", func() -> void: _news_settings.visible = not _news_settings.visible)))
	_events.bbcode_enabled = true
	_events.meta_underlined = false
	_events.meta_clicked.connect(_open_news)
	_events.custom_minimum_size.y = 96
	_events.scroll_following = true
	_events.focus_mode = FOCUS_NONE
	column.add_child(_events)
	return bar


func _make_cards() -> Control:
	## Notices and message settings lie over the top of the map. Clicks beside them still reach the map.
	## The settings lie over a notice, so that both fit.
	var pile := MarginContainer.new()
	pile.set_anchors_preset(PRESET_FULL_RECT)
	pile.add_theme_constant_override("margin_top", 16)
	pile.mouse_filter = MOUSE_FILTER_IGNORE
	for card: Control in [_notices, _news_settings]:
		card.size_flags_horizontal = SIZE_SHRINK_CENTER
		card.size_flags_vertical = SIZE_SHRINK_BEGIN
		pile.add_child(card)
	return pile


func _show_problems(problems: Array[String]) -> void:
	print("\n".join(problems))   ## The whole list, for the Output panel of Godot.
	var shown := "\n".join(problems.slice(0, 20))
	if problems.size() > 20:
		shown += "\n\nAnd %d more. Godot lists them all under Output." % (problems.size() - 20)
	var text := Style.wrapped("The game could not start because of mistakes in the data folder:\n\n" + shown, Style.LIGHT)
	text.set_anchors_preset(PRESET_FULL_RECT)
	text.offset_left = 40
	text.offset_top = 40
	text.offset_right = -40
	add_child(text)


# --- Player actions ---

func _connect_panels() -> void:
	_map.province_clicked.connect(func(id: String) -> void:
		Sounds.play("map")
		if _picking_land():
			_nations.clients.toggle(id)
			return
		_mark_battles({})
		_select_province(id)
		_turn_to(_province_panel))
	_map.tile_clicked.connect(func(tile: String) -> void:
		Sounds.play("map")
		_select_tile(tile)
		_turn_to(_sea_panel))
	_map.tile_right_clicked.connect(func(tile: String) -> void:
		if not _army_panel.chosen_units().is_empty():
			_sail_to(tile))
	_sea_panel.tile_chosen.connect(func(tile: String) -> void:
		_select_tile(tile)
		_map.look_at_tile(tile))
	_sea_panel.unit_chosen.connect(func(id: int) -> void:
		_select_unit(id)
		_open(_army_panel))
	_map.battle_clicked.connect(_open_battle)
	_map.unit_clicked.connect(func(id: int, add: bool) -> void:
		if BattleMechanic.in_battle(state, state.units[id]):
			_open_battle(state.units[id].province())
		else:
			Sounds.play("map")
		_select_unit(id, add)
		_turn_to(_army_panel))
	_map.units_boxed.connect(func(units: Array[int], add: bool) -> void:
		if _picking_land():
			return
		_select_units(units, add)
		if not units.is_empty():
			Sounds.play("map")
			_turn_to(_army_panel))
	_map.province_right_clicked.connect(func(id: String) -> void:
		if not _army_panel.chosen_units().is_empty():
			_move_units(id))
	_army_panel.unit_chosen.connect(_select_unit)
	_army_panel.units_chosen.connect(_select_units)
	_army_panel.troops_wanted.connect(func(type: String) -> void: _open_troops(state.player, type))
	_battle_window.troops_wanted.connect(_open_troops)
	_nations.country_chosen.connect(func(country: String) -> void:
		if not state.countries[country].provinces.is_empty():
			_map.look_at_province(state.countries[country].provinces[0].id))
	_nations.clients.land_changed.connect(func() -> void:
		_map.marked = _nations.clients.marked
		_map.refresh())
	_nations.clients.made.connect(func() -> void: _order_done = true)
	_nations.clients.place_wanted.connect(func(id: String) -> void: _map.look_at_province(id))
	_nations.history_wanted.connect(func(country: String) -> void:
		_encyclopedia.show_nation(country)
		_open(_encyclopedia))
	_province_panel.culture_chosen.connect(func(culture: String) -> void:
		_encyclopedia.show_people(culture)
		_open(_encyclopedia))
	_province_panel.pop_opened.connect(_open_pop)
	_province_panel.market_opened.connect(func(center: String) -> void:
		_market_panel.center = center
		_open(_market_panel)
		_market_panel.refresh())
	_market_panel.province_opened.connect(func(id: String) -> void:
		_select_province(id)
		_map.look_at_province(id)
		_province_panel.show_page("Trade")
		_open(_province_panel))
	_market_panel.place_chosen.connect(func(id: String) -> void:
		_map.look_at_province(id)
		_show_mode("Markets"))
	_province_panel.ledger_opened.connect(func(id: String) -> void: _open_ledger(state.provinces[id].owner, id))
	_state_panel.ledger_opened.connect(func() -> void: _open_ledger(state.player))
	_pop_window.culture_chosen.connect(_show_people)
	_ledger.works_opened.connect(func(id: String, site: String) -> void:
		_select_province(id)
		_map.look_at_province(id)
		_province_panel.show_works(site)
		_open(_province_panel))
	_encyclopedia.war_chosen.connect(_open_war)
	_nations.war_chosen.connect(_open_war)
	_war_window.place_chosen.connect(func(id: String) -> void:
		_war_window.hide()
		_show_place(id))
	_war_window.battles_wanted.connect(func(provinces: Dictionary) -> void:
		_war_window.hide()
		_mark_battles(provinces)
		_map.look_at_province(provinces.keys()[0]))
	_war_window.visibility_changed.connect(func() -> void:   ## Closing the record of a war that has just ended lets the game go on.
		if not _war_window.visible and _paused_by_notice and not _notices.visible:
			_set_paused(false))
	_laws_panel.province_chosen.connect(func(id: String) -> void:
		_select_province(id)
		_map.look_at_province(id)
		_open(_province_panel))
	_dev.order.connect(_use_dev_tool)
	_dev.run_wanted.connect(_run_ahead)
	_saves.save_wanted.connect(_save_game)
	_saves.load_wanted.connect(_load_game)
	_saves.leave_wanted.connect(_leave)
	_saves.quit_wanted.connect(_quit)
	_saves.closed.connect(func() -> void: _set_paused(_was_paused))
	_news_settings.changed.connect(_show_news)
	_notices.finished.connect(_on_notices_finished)
	_notices.province_chosen.connect(_show_place)
	_alerts.place_chosen.connect(_show_place)
	_alerts.page_wanted.connect(_open_alert)
	_learning.techs_wanted.connect(_open_techs)
	_learning.map_wanted.connect(func(institution: String) -> void:
		_map.institution = institution
		_show_mode("Institutions"))
	_state_panel.estates_opened.connect(func() -> void: _open(_estates))
	_notices.laws_chosen.connect(func(assembly: bool) -> void:
		_laws_panel.open_page("Assembly" if assembly else "Laws")
		_open(_laws_panel))
	_notices.nations_wanted.connect(func() -> void:
		_nations.selected = state.player
		_open(_nations))
	_notices.culture_chosen.connect(_show_people)
	_notices.nation_chosen.connect(func(country: String) -> void:
		_nations.selected = country
		_open(_nations))
	_notices.setting_chosen.connect(_news_settings.choose)
	_notices.event_answered.connect(func(choice: String) -> void:
		_give_order(func() -> String: return Commands.answer_event(state, state.player, choice)))
	_state_panel.event_opened.connect(func() -> void:
		_notices.add([EventMechanic.card(state, state.countries[state.player])] as Array[Dictionary]))
	for panel in [_province_panel, _market_panel, _trade_panel, _state_panel, _laws_panel, _estates, _learning, _army_panel, _nations, _builder, _techs]:
		panel.order.connect(_give_order)
	_builder.placement_changed.connect(_map.set_placement)
	_builder.place_wanted.connect(func(id: String) -> void: _map.look_at_province(id))
	_builder.closed.connect(func() -> void:
		if _build_button != null:
			_build_button.set_pressed_no_signal(false))
	_map.placement_clicked.connect(_builder.handle_map_click)
	_map.placement_cancelled.connect(_builder.close)


func _toggle_builder() -> void:
	if _builder.visible:
		_builder.close()
	else:
		_dev.hide()
		_builder.open()
		if _build_button != null:
			_build_button.set_pressed_no_signal(true)


func _show_mode(mode: String) -> void:
	_map.mode = mode
	_modes.show_mode(mode)
	_map.refresh()


func _picking_land() -> bool:
	return _nations.clients.picking and _tabs.get_current_tab_control() == _nations.get_parent()


func _open(panel: Control) -> void:
	## For buttons that lead to a page. It unfolds the side panel.
	_turn_to(panel)
	_side.fold(false)


func _turn_to(panel: Control) -> void:
	## For clicks on the map. A folded side panel stays folded, and shows this page when the player opens it.
	_tabs.current_tab = panel.get_parent().get_index()


func _open_troops(country: String, type: String) -> void:
	_ledger.hide()
	_war_window.hide()
	_pop_window.hide()
	_techs.hide()
	_troops.open(country, type)


func _open_techs() -> void:
	_ledger.hide()
	_war_window.hide()
	_pop_window.hide()
	_troops.hide()
	_techs.open()


func _open_pop(id: int) -> void:
	_techs.hide()
	_ledger.hide()
	_war_window.hide()
	_troops.hide()
	_pop_window.open(id)


func _open_battle(province: String) -> void:
	if _battle_window.visible:   ## Opening it plays the sound of a battle by itself.
		Sounds.play("map" if _battle_window.province == province else "battle")
	_battle_window.open(province, _map.middle_of(state.provinces[province]).x < _map.size.x / 2.0)


func _open_war(id: int) -> void:
	_pop_window.hide()
	_ledger.hide()
	_troops.hide()
	_techs.hide()
	_war_window.open(id)


func _mark_battles(provinces: Dictionary) -> void:
	if _map.marked != provinces and not _picking_land():
		_map.marked = provinces
		_map.refresh()


func _open_ledger(country: String, province := "") -> void:
	_pop_window.hide()
	_war_window.hide()
	_troops.hide()
	_techs.hide()
	_ledger.open(country, province)


func _toggle_ledger() -> void:
	if _ledger.visible:
		_ledger.hide()
	else:
		_open_ledger(state.player)


func _move_units(target: String) -> void:
	var units := _army_panel.chosen_units()
	_give_order(func() -> String:
		var problem := ""
		var known := {}
		var first: ArmyUnit = null   ## Of the soldiers who now have a way to go.
		var days := 0
		var sailing := false
		var soldiers := units.any(func(id: int) -> bool: return not NavyMechanic.is_ship(state, state.units[id]))
		for id in units:
			var unit: ArmyUnit = state.units[id]
			var ship := NavyMechanic.is_ship(state, unit)
			if ship and soldiers and Seas.port(state, target) == "":
				continue   ## The soldiers go inland and the ships stay.
			var answer := Commands.move_unit(state, state.player, id, target, known)
			if answer != "":
				problem = answer
			elif ship:
				sailing = true
			elif not unit.route.is_empty():
				first = unit if first == null else first
				days = maxi(days, MarchingMechanic.days_to_go(state, unit))
		if first != null or sailing:
			_set_out()
		if problem != "":
			return problem
		if first == null:
			return "Setting sail for %s." % state.provinces[target].name if sailing else ""
		return "%s will reach %s in about %d days." % ["The army" if units.size() > 1 else first.name, state.provinces[target].name, days])


func _sail_to(tile: String) -> void:
	var units := _army_panel.chosen_units()
	_give_order(func() -> String:
		var problem := ""
		var sailing := false
		var ships := units.filter(func(id: int) -> bool: return NavyMechanic.is_ship(state, state.units[id]))
		for id: int in units if ships.is_empty() else ships:   ## Soldiers chosen together with ships stay.
			var answer := Commands.sail(state, state.player, id, tile)
			if answer == "":
				sailing = true
			else:
				problem = answer
		if sailing:
			_set_out()
		if problem != "":
			return problem
		return "Setting sail for %s." % state.sea_tiles[tile].name)


func _set_out() -> void:
	_order_done = true
	Sounds.play("march")


func _give_order(action: Callable) -> void:
	## An order answers with the reason when it was refused, and usually with nothing when it was carried out.
	_order_done = false
	_message.text = action.call()
	if _message.text != "" and not _order_done:
		Sounds.play("refused")
	_refresh_all()


func _select_tile(tile: String) -> void:
	_map.selected_tile = tile
	_sea_panel.tile = tile
	_sea_panel.refresh()
	_map.refresh()


func _select_province(id: String) -> void:
	_map.selected_tile = ""
	_map.selected_province = id
	_province_panel.show_province(id)
	_dev.choose_place(id)
	if state.provinces[id].owner != "":
		_nations.selected = state.provinces[id].owner
	_map.refresh()


func _select_unit(id: int, add := false) -> void:
	_select_units([id] as Array[int], add)


func _select_units(ids: Array[int], add := false) -> void:
	## Stacks are always chosen whole. add: keeps those already chosen. A single unit or stack that was already chosen is then left out.
	var whole: Array[int] = []
	for id in ids:
		if state.units.has(id) and not id in whole:
			whole.append_array(ArmyMechanic.stack_of(state, state.units[id]))
	if add:
		var before := _map.selected_units.filter(func(id: int) -> bool: return state.units.has(id))
		if ids.size() == 1 and ids[0] in before:
			whole.assign(before.filter(func(id: int) -> bool: return not id in whole))
		else:
			before.append_array(whole.filter(func(id: int) -> bool: return not id in before))
			whole.assign(before)
	_map.selected_units = whole
	_army_panel.selection = whole
	_army_panel.refresh()
	_map.refresh_units()


func _set_paused(value: bool) -> void:
	paused = value
	_paused_by_notice = false
	_show_pause()
	_message.text = "Paused." if paused else ""


func _show_pause() -> void:
	_pause.text = "Play" if paused else "Pause"
	_pause.icon = Style.sized("icons/play" if paused else "icons/pause", Vector2i(18, 18))


func _set_speed(value: int) -> void:
	speed = value
	for i in _speed_buttons.size():
		_speed_buttons[i].set_pressed_no_signal(i == speed)


# --- Dev tools ---

func _use_dev_tool(action: Callable) -> void:
	_finish_month()   ## No rule should see the world change halfway through its month.
	state.dev_tools_used = true
	_give_order(func() -> String:
		var answer: String = action.call()
		_order_done = true
		return answer)
	_dev.tell(_message.text)
	_dev.refresh()


func _run_ahead(months: int) -> void:
	if months > 0:
		_set_paused(true)
		_ahead = months
	elif _ahead > 0:
		_finish_month()
		_stop_ahead()


func _go_ahead() -> void:
	var started := Time.get_ticks_usec()
	while _ahead > 0 and Time.get_ticks_usec() - started < AHEAD_PER_FRAME:
		if simulation.is_busy():
			simulation.run_step()
		else:
			simulation.begin_day()
			if state.calendar.day == 1:
				_ahead -= 1
				if _ahead == 0:
					simulation.finish_month()
	_date.text = state.calendar.text()
	_dev.tell("%s. %d months to go." % [state.calendar.text(), _ahead])
	if _ahead == 0:
		_stop_ahead()


func _stop_ahead() -> void:
	_ahead = 0
	state.notices.clear()   ## Years of cards. The news list still has them.
	_refresh_all()
	_message.text = "Ran ahead to %s. Paused." % state.calendar.text()
	_dev.tell(_message.text)
	_dev.refresh()


# --- Saving and loading ---

func _open_saves() -> void:
	if _saves.visible:
		_saves.close()
		return
	_was_paused = paused
	_set_paused(true)
	_saves.open("%s %s" % [state.countries[state.player].map_name.capitalize(), state.calendar.text()])


func _save_game(name: String) -> void:
	_finish_month()
	_note_saved(SaveGame.write(state, name), "Saved as \"%s\"." % name.strip_edges())
	if _saves.visible:
		_saves.refresh()


func _note_saved(problem: String, text: String) -> void:
	_saved_at = Time.get_ticks_msec()   ## Also after a failure, so that it does not try again every month.
	if problem == "":
		_saved_date = state.calendar.text()
	else:
		Sounds.play("refused")
	_message.text = text if problem == "" else problem
	_saves.tell(_message.text)


func _load_game(name: String) -> void:
	## Opens a fresh window on the loaded world, so that nothing of the old game stays behind.
	var problems: Array[String] = []
	var loaded: GameState = null
	if SaveGame.exists(name):
		loaded = SaveGame.read(name, problems)
	else:
		problems.append("There is no save called \"%s\" yet." % name)
	if loaded == null:
		Sounds.play("refused")
		_message.text = " ".join(problems)
		_saves.tell(_message.text)
		return
	_open_window(loaded, "Loaded \"%s\". Paused." % name)


func _open_window(world: GameState, greeting: String, at := "") -> void:
	## at: the province to show, instead of what this window shows.
	var next: Control = load("res://ui/main.tscn").instantiate()
	next.state = world
	next.speed = speed
	next._greeting = greeting
	next._map.keep_view(_map)
	if at != "":
		next._map.selected_province = at
		next._map.look_at_province.call_deferred(at)
	var tree := get_tree()
	tree.root.add_child(next)
	next._tabs.current_tab = _tabs.current_tab
	if _dev.visible:
		next._dev.open(_dev.page)
	tree.current_scene = next
	queue_free()


func _finish_month() -> void:
	## A month can only be saved whole.
	if not simulation.is_month_done():
		simulation.finish_month()
		_refresh_all()


# --- News ---

func _show_news() -> void:
	_listed.assign(state.countries[state.player].events.filter(_news_settings.lists).slice(-60))
	var lines: Array[String] = []
	for i in _listed.size():
		var event := _listed[i]
		var line := "%s: %s" % [event.date, event.text.replace("[", "[lb]")]
		if event.get("province", "") != "" or event.get("culture", "") != "" or event.has("war"):
			line = "[url=%d]%s[/url]" % [i, line]
		var kind: Dictionary = state.news.get(event.get("kind", ""), state.news.routine)
		lines.append("[color=#%s]%s[/color]" % [Style.on_paper(Color(kind.color)).to_html(false), line])
	_events.text = "\n".join(lines)


func _show_notices() -> void:
	## Takes the news that has come in since last time and shows what the player asked to be told of.
	var fresh: Array[Dictionary] = []
	var stop := false
	var ended := 0   ## A war of the player that has just ended. Its record is shown instead of a card.
	for event in state.notices:
		var setting := _news_settings.setting(event.kind)
		if setting in ["pause", "show"]:
			if event.kind == "peace" and event.has("war") and not WarRecordMechanic.is_quiet(WarRecordMechanic.find(state, event.war)):
				ended = event.war
			else:
				fresh.append(event)
			stop = stop or setting == "pause"
	state.notices.clear()
	if fresh.is_empty() and ended == 0:
		return
	if stop and not paused:
		_set_paused(true)
		_paused_by_notice = true
		_message.text = "Paused by the news. Close the card to continue."
	_notices.stopped_game = _paused_by_notice
	if not fresh.is_empty():
		_notices.add(fresh)
	if ended != 0:
		_open_war(ended)


func _on_notices_finished(stay_paused: bool) -> void:
	if _paused_by_notice and (stay_paused or not _war_window.visible):   ## Otherwise the record of the war is still to be read.
		_set_paused(stay_paused)


func _open_alert(kind: String, item: Dictionary) -> void:
	## Where the player can do something about it.
	if kind == "answer" and item.key.begins_with("event"):
		_state_panel.event_opened.emit()
	elif kind in ["answer", "vote"]:
		_laws_panel.open_page("Assembly" if kind == "vote" else "Laws")
		_open(_laws_panel)
	elif kind == "research":
		_open_techs()
	else:
		_open(_state_panel)


func _open_news(meta: Variant) -> void:
	var event := _listed[int(meta)]
	if event.has("war"):
		_open_war(event.war)
	elif event.province != "":
		_show_place(event.province)
	else:
		_show_people(event.culture)


func _show_place(province: String) -> void:
	_select_province(province)
	_map.look_at_province(province)
	_turn_to(_province_panel)


func _show_people(culture: String) -> void:
	_encyclopedia.show_people(culture)
	_open(_encyclopedia)


# --- Display ---

func _refresh_day() -> void:
	_date.text = state.calendar.text()
	if not state.units.is_empty():
		_map.refresh_units()
	_battle_window.refresh()
	_alerts.refresh_day()


func _refresh_all() -> void:
	if state.player != _guided:   ## Another nation has other panels, so everything is built afresh.
		_guided = state.player
		simulation.finish_month()
		_open_window(state, "You now guide %s. Paused." % state.countries[state.player].name, state.countries[state.player].capital)
		return
	_to_refresh.clear()
	_refresh_day()
	_refresh_top()
	_map.refresh()
	_refresh_panels()
	_refresh_windows()
	_alerts.refresh()
	_show_news()
	_show_notices()


func _refresh_top() -> void:
	_treasury.text = "%s coins" % Style.number(state.countries[state.player].treasury)
	_population.text = "%s people" % Style.number(state.population_of(state.player))
	_growth.show_change(state.countries[state.player])
	_show_news()


func _refresh_panels() -> void:
	## Only the panel on show.
	if _side.folded:
		return
	_tabs.get_current_tab_control().get_child(0).refresh()


func _refresh_windows() -> void:
	_pop_window.refresh()
	_ledger.refresh()
	_war_window.refresh()
	_troops.refresh()
	_techs.refresh()
	if _builder.visible:
		_builder.refresh()
