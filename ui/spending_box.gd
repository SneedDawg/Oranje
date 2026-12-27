class_name SpendingBox
extends VBoxContainer
## The sliders of the State tab: officials, soldiers' pay and learned people. Dragging one shows what the
## new setting would cost and change. It becomes an order once the player lets go.

signal order(action: Callable)

const NAMES := {"officials": "Officials", "soldiers": "Pay of soldiers and sailors", "learned": "Learned people the state pays"}

var state: GameState
var _sliders := {}   ## Kind -> HSlider.
var _titles := {}    ## Kind -> Label.
var _notes := {}     ## Kind -> Label.
var _dragged := ""   ## The kind whose slider the player holds.
var _refreshing := false   ## New ends can push a slider along. That is no order.
var _war_pay := CheckButton.new()


func _init() -> void:
	for kind in SpendingMechanic.KINDS:
		var title := Style.label("", Style.TEXT)
		var slider := HSlider.new()
		slider.scrollable = false   ## The wheel scrolls the page.
		MusicPanel.dress(slider)
		slider.drag_started.connect(func() -> void: _dragged = kind)
		slider.drag_ended.connect(func(_moved: bool) -> void:
			_dragged = ""
			_give_order(kind))
		slider.value_changed.connect(func(_value: float) -> void:
			if _refreshing:
				return
			_show(kind)
			if _dragged == "":
				_give_order(kind))
		var note := Style.wrapped("")
		_titles[kind] = title
		_sliders[kind] = slider
		_notes[kind] = note
		add_child(title)
		add_child(slider)
		add_child(note)
		if kind == "soldiers":
			_war_pay.text = "In a war, pay at least 100%"
			_war_pay.focus_mode = Control.FOCUS_NONE
			_war_pay.toggled.connect(func(on: bool) -> void:
				order.emit(func() -> String: return Commands.set_war_pay(state, state.player, on)))
			add_child(_war_pay)


func refresh() -> void:
	var country: Country = state.countries[state.player]
	_war_pay.set_pressed_no_signal(country.war_pay)
	_refreshing = true
	for kind in SpendingMechanic.KINDS:
		var slider: HSlider = _sliders[kind]
		slider.min_value = SpendingMechanic.least(state, kind)
		slider.max_value = SpendingMechanic.most(state, kind)
		slider.step = state.spending_rules[kind].get("slider_step", state.spending_rules.slider_step)
		if kind != _dragged:
			slider.set_value_no_signal(country.spending[kind])
		_show(kind)
	_refreshing = false
	for node: Control in [_titles.learned, _sliders.learned, _notes.learned]:
		node.visible = ClerisyMechanic.can_exist(state, country)


func _give_order(kind: String) -> void:
	var amount: float = _sliders[kind].value
	if absf(amount - state.countries[state.player].spending[kind]) > 0.001:
		order.emit.call_deferred(func() -> String: return Commands.set_spending(state, state.player, kind, amount))


func _show(kind: String) -> void:
	## From what the state spends now to what the slider says.
	var country: Country = state.countries[state.player]
	var now: float = country.spends[kind]
	var then: float = _sliders[kind].value
	_titles[kind].text = "%s: %s" % [NAMES[kind], "%d for each 1,000 people" % roundi(then) if kind == "learned" else "%d%%" % roundi(then * 100.0)]
	var lines := PackedStringArray()
	match kind:
		"officials":
			lines = _officials(country, now, then)
		"soldiers":
			lines = _soldiers(country, now, then)
		"learned":
			lines = _learned(country, now, then)
	if absf(then - now) > 0.001:
		var step: float = state.spending_rules[kind].get("monthly_step", state.spending_rules.monthly_step)
		lines.append("Reached in %d months." % ceili(absf(then - now) / step - 0.01))
	_notes[kind].text = "\n".join(lines)


func _officials(country: Country, now: float, then: float) -> PackedStringArray:
	var before := SpendingMechanic.with_officials(state, country, now)
	var after := before if is_equal_approx(now, then) else SpendingMechanic.with_officials(state, country, then)
	var lines := PackedStringArray([
		"Hold on every province %+d%%. Average control %s." % [roundi((SpendingMechanic.hold(state, then) - 1.0) * 100.0), _change(before.control * 100.0, after.control * 100.0, "%")],
		"Cost %s coins a month." % _change(before.cost, after.cost)])
	if before.tax >= 1.0:   ## Nothing is known before the first month ends.
		lines[1] += " Taxes %s." % _change(before.tax, after.tax)
	return lines


func _soldiers(country: Country, now: float, then: float) -> PackedStringArray:
	var pay := ArmyMechanic.wages(state, country)
	var lines := PackedStringArray(["Fighting strength %+d%%." % roundi((SpendingMechanic.fights(state, then) - 1.0) * 100.0)])
	if then < state.spending_rules.soldiers.replacements_from - 0.001:
		lines[0] += " Units get no replacements on less than %d%% pay." % roundi(state.spending_rules.soldiers.replacements_from * 100.0)
	lines.append("Cost %s coins a month." % _change(pay * now, pay * then) if pay > 0.0 else "You have no one under arms to pay.")
	return lines


func _learned(country: Country, now: float, then: float) -> PackedStringArray:
	var taught: float = (1.0 - state.research_rules.work[country.scholars].inquire) * LiteracyMechanic.readers_per_teacher(state, country) / 10.0
	return PackedStringArray([
		"Pays for up to %s people, who teach, do research and staff schools, courthouses and hospitals." % _change(ClerisyMechanic.state_posts(state, country, now), ClerisyMechanic.state_posts(state, country, then)),
		"People who learn to read because of them: up to %s." % _change(now * taught, then * taught, "%"),
		"Cost up to %s coins a month." % _change(SpendingMechanic.cost(state, country, "learned", now), SpendingMechanic.cost(state, country, "learned", then))])


static func _change(before: float, after: float, unit := "") -> String:
	## Such as "2,147 → 1,397", or one number where nothing changes.
	var a := Style.number(before) + unit
	var b := Style.number(after) + unit
	return a if a == b else "%s → %s" % [a, b]
