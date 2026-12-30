class_name MapWays
extends RefCounted
## How roads, railways and tracks run over the land, in map units. Worked out beforehand by tools/map/ways.py (map/ways.json):
## around mountains and fields, and over rivers where they are narrow.

static var _baked := {}


static func _all() -> Dictionary:
	if _baked.is_empty():
		_baked = JSON.parse_string(FileAccess.get_file_as_string("res://map/ways.json"))
	return _baked


static func between(from: Province, to: Province, level := 1) -> PackedVector2Array:
	## The road from one town to a neighbouring one. From level 4 it is a railway, which runs from station to station.
	var swapped := from.id > to.id
	var ends := [to.id, from.id] if swapped else [from.id, to.id]
	var line := _line("~".join(ends)) if level >= 4 else PackedVector2Array()
	if line.is_empty():
		line = _line("+".join(ends))
	if line.is_empty():
		line = _bend(MapView.lifted(from.center), MapView.lifted(to.center), hash(ends[0] + ends[1]) % 2 == 0)
	elif swapped:
		line.reverse()
	return line


static func known(one: String, two: String) -> bool:
	## Whether there is a good way over land.
	return _all().ways.has("+".join([one, two] if one < two else [two, one]))


static func out(province: String, to: String) -> PackedVector2Array:
	## From a town to its harbour ("wharf") or to one of the sites of places.json, by its number. Empty if there is no way.
	return _line(province + ">" + to)


static func station(province: String) -> Vector2:
	var spot: Array = _all().stations.get(province, [])
	return Vector2.INF if spot.is_empty() else Vector2(spot[0], spot[1])


static func _line(key: String) -> PackedVector2Array:
	var line := PackedVector2Array()
	var numbers: Array = _all().ways.get(key, [])   ## Tenths of a map unit: x, y, x, y.
	for i in range(0, numbers.size(), 2):
		line.append(Vector2(numbers[i], numbers[i + 1]) / 10.0)
	return line


static func _bend(a: Vector2, b: Vector2, left: bool) -> PackedVector2Array:
	var middle := (a + b) / 2.0 + (b - a).orthogonal() * (0.12 if left else -0.12)
	var line := PackedVector2Array()
	for i in 25:
		line.append(a.lerp(middle, i / 24.0).lerp(middle.lerp(b, i / 24.0), i / 24.0))
	return line


static func length(line: PackedVector2Array) -> float:
	var sum := 0.0
	for i in line.size() - 1:
		sum += line[i].distance_to(line[i + 1])
	return sum


static func part(line: PackedVector2Array, from: float, to: float) -> PackedVector2Array:
	## The stretch between two distances from the start of a line.
	var piece := PackedVector2Array()
	var done := 0.0
	for i in line.size() - 1:
		var step := line[i].distance_to(line[i + 1])
		if step > 0.0 and done + step > from and done < to:
			if piece.is_empty():
				piece.append(line[i].lerp(line[i + 1], maxf(0.0, (from - done) / step)))
			piece.append(line[i].lerp(line[i + 1], minf(1.0, (to - done) / step)))
		done += step
	return piece


static func smooth(line: PackedVector2Array, times: int, step := 0.6) -> PackedVector2Array:
	## Rounds the corners of a line. Its ends stay where they are.
	var count := maxi(2, roundi(length(line) / step))
	var even := PackedVector2Array()
	var whole := length(line)
	var i := 0
	var done := 0.0
	for k in count + 1:
		var goal := whole * k / count
		while i < line.size() - 2 and done + line[i].distance_to(line[i + 1]) < goal:
			done += line[i].distance_to(line[i + 1])
			i += 1
		var far := line[i].distance_to(line[i + 1])
		even.append(line[i].lerp(line[i + 1], clampf((goal - done) / far, 0.0, 1.0) if far > 0.0 else 0.0))
	for time in times:
		var before := even.duplicate()
		for k in range(1, even.size() - 1):
			even[k] = before[k] * 0.5 + (before[k - 1] + before[k + 1]) * 0.25
	return even
