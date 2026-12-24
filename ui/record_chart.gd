class_name RecordChart
extends Control
## A graph over time, as lines or as stacked bands. It only draws what it is given.
## Pointing at it reports the moment under the mouse, so that the table beneath can show the figures of that date.

signal pointed_at(moment: int)   ## Position in the lists, or -1 when the mouse has left.

const LEFT := 62.0
const RIGHT := 12.0
const TOP := 10.0
const BOTTOM := 22.0
const FONT_SIZE := 14

var series: Array[Dictionary] = []   ## Each: {name, color, values: PackedFloat32Array}. All equally long.
var dates: Array[String] = []        ## One for each moment, for the bottom edge.
var stacked := false
var from_zero := false               ## Whether the scale must start at nothing. Stacks always do.
var whole := 0.0                     ## Top of the scale, or 0 to fit the figures.
var write := func(value: float) -> String: return Style.number(value)   ## Turns a figure into text.
var _moment := -1
var _low := 0.0
var _high := 1.0
var _step := 1.0


func _init() -> void:
	custom_minimum_size = Vector2(0, 260)
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_exited.connect(_point.bind(-1))


func show_series(new_series: Array[Dictionary], new_dates: Array[String]) -> void:
	series = new_series
	dates = new_dates
	_moment = mini(_moment, dates.size() - 1)
	_fit_scale()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and dates.size() > 1:
		var share: float = (event.position.x - LEFT) / (size.x - LEFT - RIGHT)
		_point(clampi(roundi(share * (dates.size() - 1)), 0, dates.size() - 1))


func _point(moment: int) -> void:
	if moment != _moment:
		_moment = moment
		pointed_at.emit(moment)
		queue_redraw()


func _fit_scale() -> void:
	_low = INF
	_high = -INF
	for i in dates.size():
		var sum := 0.0
		for line in series:
			sum += line.values[i]
			if not stacked:
				_low = minf(_low, line.values[i])
				_high = maxf(_high, line.values[i])
		if stacked:
			_high = maxf(_high, sum)
	if stacked or from_zero or _low == INF:
		_low = 0.0
	if whole > 0.0:
		_high = whole
	if _high - _low < maxf(absf(_high) * 0.02, 0.0001):   ## Nearly flat. Do not blow up tiny changes.
		var room := maxf(absf(_high) * 0.02, 0.05)
		_high += room
		_low = maxf(0.0, _low - room)
	_step = _round_step((_high - _low) / 4.0)
	_low = floorf(_low / _step + 0.001) * _step
	_high = ceilf(_high / _step - 0.001) * _step


static func _round_step(rough: float) -> float:
	var ten := pow(10.0, floorf(log(rough) / log(10.0)))
	for nice: float in [1.0, 2.0, 2.5, 5.0]:
		if rough <= nice * ten:
			return nice * ten
	return 10.0 * ten


func _place(moment: int, value: float) -> Vector2:
	return Vector2(LEFT + (size.x - LEFT - RIGHT) * moment / maxf(dates.size() - 1, 1.0),
		size.y - BOTTOM - (size.y - TOP - BOTTOM) * (value - _low) / (_high - _low))


func _draw() -> void:
	draw_style_box(SkinBox.make("table", Vector2(12, 12), Vector2.ZERO), Rect2(Vector2.ZERO, size))
	if dates.size() < 2:
		return
	var font := get_theme_default_font()
	var value := _low
	while value <= _high + _step * 0.01:
		var y := _place(0, value).y
		draw_line(Vector2(LEFT, y), Vector2(size.x - RIGHT, y), Color(Style.LINE, 0.55 if value == _low else 0.18), 1.0)
		draw_string(font, Vector2(4, y + 5), write.call(value), HORIZONTAL_ALIGNMENT_RIGHT, LEFT - 11, FONT_SIZE, Style.QUIET)
		value += _step
	_draw_dates(font)
	if stacked:
		_draw_bands()
	else:
		for line in series:
			_draw_line(line)
	if _moment >= 0:
		var x := _place(_moment, _low).x
		draw_line(Vector2(x, TOP), Vector2(x, size.y - BOTTOM), Color(Style.LINE, 0.8), 1.0)
		if not stacked:
			for line in series:
				draw_circle(_place(_moment, line.values[_moment]), 5.0, Style.LINE, true, -1.0, true)
				draw_circle(_place(_moment, line.values[_moment]), 3.5, line.color, true, -1.0, true)


func _draw_dates(font: Font) -> void:
	var step := ceili((dates.size() - 1) / 5.0)
	for moment in range((dates.size() - 1) % step, dates.size(), step):   ## Evenly spaced, and always the latest.
		var width := font.get_string_size(dates[moment], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		var x := clampf(_place(moment, _low).x - width / 2.0, 4.0, size.x - width - 6.0)
		draw_string(font, Vector2(x, size.y - 6), dates[moment], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Style.QUIET)


func _draw_line(line: Dictionary) -> void:
	var points := PackedVector2Array()
	for i in dates.size():
		points.append(_place(i, line.values[i]))
	draw_polyline(points, Color(Style.LINE, 0.45), 4.0, true)   ## A thin dark edge, so that light colours stand out from the paper.
	draw_polyline(points, line.color, 2.5, true)


func _draw_bands() -> void:
	var below := PackedFloat32Array()
	below.resize(dates.size())
	for line in series:
		var top := PackedVector2Array()
		var bottom := PackedVector2Array()
		for i in dates.size():
			bottom.append(_place(i, below[i]))
			below[i] += line.values[i]
			top.append(_place(i, below[i]))
		var colors := PackedColorArray([line.color, line.color, line.color])
		for i in dates.size() - 1:   ## In triangles, because a band may be empty for a while.
			draw_primitive(PackedVector2Array([bottom[i], top[i], top[i + 1]]), colors, PackedVector2Array())
			draw_primitive(PackedVector2Array([bottom[i], top[i + 1], bottom[i + 1]]), colors, PackedVector2Array())
		draw_polyline(top, Color(Style.LINE, 0.7), 1.0, true)
