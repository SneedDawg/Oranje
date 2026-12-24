class_name Notices
extends PanelContainer
## Shows great events one at a time on a card over the map.

signal finished(stay_paused: bool)        ## The last card was closed.
signal province_chosen(province: String)
signal culture_chosen(culture: String)
signal laws_chosen(assembly: bool)
signal moment_answered(choice: String)

var state: GameState
var stopped_game := false   ## Whether the game is paused because of these cards.
var _waiting: Array[Dictionary] = []   ## The first is the one on show.
var _title := Style.label("", Style.ACCENT, 24)
var _count := Style.label("", Style.QUIET, 13)
var _date := Style.label("", Style.QUIET, 13)
var _face := Style.portrait(Portraits.SIZE)
var _text := Style.wrapped("", Style.TEXT)
var _more := Style.wrapped("")
var _choices := HBoxContainer.new()   ## The answers to a hard choice, each with what it changes.
var _deadline := Style.wrapped("")
var _place := Style.button("Show on the map", func() -> void: province_chosen.emit(_waiting[0].province))
var _laws := Style.button("Open Laws", func() -> void: laws_chosen.emit(_waiting[0].kind.begins_with("assembly")))
var _people := Style.button("About this people", func() -> void: culture_chosen.emit(_waiting[0].culture))
var _stay := Style.button("Stay paused", _stay_paused)
var _next := Style.button("Continue", next)


func _init() -> void:
	visible = false
	custom_minimum_size.x = 540
	_face.size_flags_vertical = SIZE_SHRINK_BEGIN
	var column := VBoxContainer.new()
	add_child(column)
	var top := HBoxContainer.new()
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(_title)
	top.add_child(_count)
	column.add_child(top)
	column.add_child(_date)
	var middle := HBoxContainer.new()
	middle.add_child(_face)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("font_size", 18)
	words.add_child(_text)
	words.add_child(_more)
	middle.add_child(words)
	column.add_child(middle)
	column.add_child(_choices)
	column.add_child(_deadline)
	var buttons := HFlowContainer.new()
	for button: Button in [_place, _laws, _people, _stay, _next]:
		buttons.add_child(button)
	column.add_child(buttons)


func add(events: Array[Dictionary]) -> void:
	_waiting.append_array(events)
	_show_first()


func next() -> void:
	_waiting.pop_front()
	_show_first()
	if _waiting.is_empty():
		finished.emit(false)


func _stay_paused() -> void:
	clear()
	finished.emit(true)


func clear() -> void:
	_waiting.clear()
	hide()


func _show_first() -> void:
	visible = not _waiting.is_empty()
	if not visible:
		return
	var event := _waiting[0]
	var kind: Dictionary = state.news[event.kind]
	_title.text = kind.title
	_title.add_theme_color_override("font_color", Style.on_paper(Color(kind.color)))
	add_theme_stylebox_override("panel", Style.card())
	_count.text = "1 of %d" % _waiting.size() if _waiting.size() > 1 else ""
	_date.text = event.date
	_text.text = event.text
	_more.text = _details(event)
	_more.visible = _more.text != ""
	var known: bool = state.cultures.has(event.culture)
	_face.visible = known
	if known:
		_face.texture = Portraits.of_culture(state, event.culture)
	_people.visible = known
	_place.visible = event.province != ""
	_laws.visible = event.kind in ["rising", "petition", "ultimatum", "freedom", "assembly", "assembly_vote"]
	_laws.text = "Open the assembly" if event.kind.begins_with("assembly") else "Open Laws"
	_stay.visible = stopped_game and _waiting.size() == 1
	_next.text = "Next" if _waiting.size() > 1 else "Continue"
	_show_choices(event)
	reset_size.call_deferred()


func _show_choices(event: Dictionary) -> void:
	Style.clear(_choices)
	var country: Country = state.countries[state.player]
	_choices.visible = event.kind == "moment" and not country.moment.is_empty()
	_deadline.visible = _choices.visible
	custom_minimum_size.x = clampf(get_parent_control().size.x - 8.0, 540.0, 860.0) if _choices.visible else 540.0   ## The map can be narrow.
	_face.custom_minimum_size = Vector2.ONE * (Portraits.SIZE * 0.55 if _choices.visible else float(Portraits.SIZE))
	if not _choices.visible:
		return
	_title.text = MomentMechanic.title(state, country, country.moment)
	_stay.visible = false
	_next.text = "Decide later"
	for choice: String in MomentMechanic.choices(state, country):
		var problem := MomentMechanic.problem_with(state, country, choice)
		var button := Style.button(MomentMechanic.label(state, country, country.moment, choice), _choose.bind(choice))
		button.disabled = problem != ""
		button.tooltip_text = problem
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var side := VBoxContainer.new()
		side.add_theme_constant_override("separation", 1)
		side.size_flags_horizontal = SIZE_EXPAND_FILL
		side.add_child(button)
		for line in MomentMechanic.effect_lines(state, country, country.moment, choice):
			var words := Style.wrapped(line, Style.TEXT)
			words.add_theme_font_size_override("font_size", 16)
			side.add_child(words)
		_choices.add_child(side)
	_deadline.text = "You can also decide later in the State tab. Without an answer within %d months, the choice is: %s." % [
		int(state.moments.rules.answer_within_months) - PoliticsMechanic.months(state) + int(country.moment.month),
		MomentMechanic.label(state, country, country.moment, state.moments.moments[country.moment.id].otherwise)]


func _choose(choice: String) -> void:
	_waiting.pop_front()
	moment_answered.emit(choice)   ## This can bring more cards.
	_show_first()
	if _waiting.is_empty():
		finished.emit(false)


func _details(event: Dictionary) -> String:
	if event.kind == "people" and state.cultures.has(event.culture):
		return state.cultures[event.culture].get("origins", "")
	if event.kind == "rising" and state.revolts.has(event.province):
		var sides := RevoltMechanic.strength(state, state.provinces[event.province])
		return "Strength of the rebels: %s. Against them: %s. You can send soldiers, or offer terms in the Laws tab." \
			% [Style.number(sides.rebels), Style.number(sides.defenders)]
	return ""
