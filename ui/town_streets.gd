class_name TownStreets
extends RefCounted
## The streets of one town, joined into one network: a street before every row of houses, cross streets between them, and the
## roads from outside, which come in at the edge and run along the streets to the middle. For the eye only.

const BEFORE := 0.75           ## From the foot of a house to the middle of its street.
const FAR_APART := 10.0        ## Houses in one row with a wider gap between them don't share a street.
const END := 1.6               ## A street runs this far past its last house.

var middle: Vector2
var turn: float                ## Shifts the cross streets, so that no two towns are alike.
var sway: Callable             ## x -> how far a street lies lower there.
var is_dry: Callable
var square: bool
var hub := 0                   ## The point before the church.

var _net := AStar2D.new()
var _rows: Array[Dictionary] = []    ## {row, from, to, points: {along -> id}, group}
var _alongs := {}              ## Row -> how far along its houses stand.
var _links: Array = []         ## [id, id] of cross streets.
var _gates: Array = []         ## {id, stub: id of the street point it leads to or -1}
var _entered := {}             ## Ids at which a road comes in.
var _used: Array[Vector2]
var _large := 0


func lay(used: Array[Vector2], large: int) -> void:
	## used: the foot of every building. The first ones are large, and no road runs through them. Homes can move aside.
	_used = used
	_large = large
	var rows := {}
	for at in used:
		var row := roundi((middle.y + sway.call(at.x) - at.y) / MapObjects.ROW)
		var along := at.x - middle.x - row * MapObjects.ROW * MapObjects.SLANT
		rows[row] = rows.get(row, []) + [along]
	if square:
		rows[0] = rows.get(0, []) + [-3.8, 0.4, 4.2]
		if rows.has(-1):
			rows[-1] += [-0.6, 3.4]
	_alongs = rows
	for row: int in rows:
		_split(row, rows[row])
	for i in _rows.size():
		_rows[i].group = i
	for lower in _rows:
		for upper in _rows:
			if upper.row == lower.row + 1:
				_cross(lower, upper)
	_join_all()
	if square:
		for line in _rows:
			if line.row == 0 and line.from < 0.5 and line.to > 0.3:
				hub = _point(line, 0.6)
	if hub == 0:
		var least := INF
		for id in _net.get_point_ids():
			var far := _net.get_point_position(id).distance_to(middle)
			if far < least:
				least = far
				hub = id
	if square:   ## Over the open ground to the street on its other side.
		for line in _rows:
			if line.row == -1 and line.from < 1.0 and line.to > 1.0:
				_net.connect_points(hub, _point(line, 1.0))
	for line in _rows:
		var ends: Array = line.points.keys()
		ends.sort()
		for i in ends.size() - 1:
			_net.connect_points(line.points[ends[i]], line.points[ends[i + 1]])
	_find_gates()


func spot(row: int, along: float) -> Vector2:
	var x := middle.x + along + row * MapObjects.ROW * MapObjects.SLANT
	return Vector2(x, middle.y - row * MapObjects.ROW + BEFORE + sway.call(x))


func streets() -> Array:
	## [points, fade at its start, fade at its end] of every street. Ask for it after the roads have come in.
	var lines := []   ## [points, id at the start, id at the end]
	var crossed := {}   ## Ids that a street runs through.
	for line in _rows:
		var points := PackedVector2Array()
		var count := maxi(2, ceili((line.to - line.from) / 0.8))
		for i in count + 1:
			points.append(spot(line.row, lerpf(line.from, line.to, float(i) / count)))
		var ends: Array = line.points.keys()
		ends.sort()
		lines.append([points, line.points[ends[0]], line.points[ends[-1]]])
		for i in range(1, ends.size() - 1):
			crossed[line.points[ends[i]]] = true
	for link: Array in _links:
		lines.append([PackedVector2Array([_net.get_point_position(link[0]), _net.get_point_position(link[1])]), link[0], link[1]])
	for id in _net.get_point_ids():   ## What meets end to end becomes one street, so that it can go round the corner.
		while true:
			var here := []   ## [line, whether it starts here]
			for line: Array in lines:
				for side: int in [1, 2]:
					if line[side] == id:
						here.append([line, side == 1])
			if here.size() < 2 or (crossed.has(id) and here.size() != 2):
				break
			var best := []
			var most := -2.0 if here.size() == 2 and not crossed.has(id) else 0.6
			for i in here.size():
				for k in range(i + 1, here.size()):
					if here[i][0] == here[k][0]:
						continue
					var straight := -_leaving(here[i]).dot(_leaving(here[k]))
					if straight > most:
						most = straight
						best = [here[i], here[k]]
			if best.is_empty():
				break
			var one: Array = best[0][0]
			var two: Array = best[1][0]
			var first: PackedVector2Array = one[0].duplicate()
			var second: PackedVector2Array = two[0].duplicate()
			if best[0][1]:
				first.reverse()
			if not best[1][1]:
				second.reverse()
			first.append_array(second.slice(1))
			lines.erase(one)
			lines.erase(two)
			lines.append([first, one[2] if best[0][1] else one[1], two[2] if best[1][1] else two[1]])
	return lines.map(func(line: Array) -> Array: return [MapWays.smooth(line[0], 5), 0.0 if _open(line[1]) else 1.4, 0.0 if _open(line[2]) else 1.4])


static func _leaving(end: Array) -> Vector2:
	var points: PackedVector2Array = end[0][0]
	return (points[1] - points[0] if end[1] else points[-2] - points[-1]).normalized()


func bring_in(way: PackedVector2Array, to_hub: bool) -> PackedVector2Array:
	## Takes a way that leads out of the middle of town and returns it from its far end to the edge of town, on to the best
	## street there and, for a road, along the streets to the middle.
	var line := way.duplicate()
	line.reverse()
	var stop := line.size() - 1
	for i in line.size():
		if _used.any(func(at: Vector2) -> bool: return Vector2(line[i].x - at.x, (line[i].y - at.y + 0.6) * 1.6).length() < 3.6):
			stop = i
			break
	stop = maxi(stop - 1, 0)
	var from := line[stop]
	var best := {}
	var least := INF
	for gate: Dictionary in _gates:
		var at := _net.get_point_position(gate.id)
		var cost := Vector2(at.x - from.x, (at.y - from.y) * 1.7).length()
		if cost > least:
			continue
		var steps := maxi(1, ceili(from.distance_to(at) / 0.8))
		for k in steps:
			var point := from.lerp(at, float(k) / steps)
			if not is_dry.call(point):
				cost += 4.0
			for i in _used.size():
				var house := _used[i]
				if absf(house.x + 0.3 - point.x) < (2.6 if i < _large else 1.4) and point.y - house.y < 0.35 and house.y - point.y < 1.9:
					cost += 6.0 if i < _large else 1.2
					break
		cost += 0.3 * _length_to_hub(gate.id)
		if cost < least:
			least = cost
			best = gate
	if best.is_empty():
		return line
	var gate_at := _net.get_point_position(best.id)
	var shortest := INF
	var edge := stop
	for i in range(edge, maxi(edge - 14, -1), -1):   ## It turns off early enough not to run back.
		var far := 1.3 * line[i].distance_to(gate_at) - MapWays.length(line.slice(i, edge + 1))
		if far < shortest:
			shortest = far
			stop = i
	var points := line.slice(0, stop + 1)
	var bent := maxi(points.size() - 3, 0)
	var last := points.slice(bent)
	last.append(_net.get_point_position(best.id))
	_entered[best.id] = true
	var start: int = best.id
	if best.stub >= 0:
		start = best.stub
		last.append(_net.get_point_position(start))
	if to_hub:
		var route := _net.get_id_path(start, hub)
		for i in range(1, route.size()):
			last.append(_net.get_point_position(route[i]))
	points = points.slice(0, bent)
	points.append_array(MapWays.smooth(last, 5 if to_hub else 3))
	return points


func branch(way: PackedVector2Array, others: Array) -> PackedVector2Array:
	## Lets a way that leads out into the country start at one of the others, which end in town. Empty if none is near.
	var best := PackedVector2Array()
	var least := INF
	for other: PackedVector2Array in others:
		var left := MapWays.length(other)
		for i in range(0, other.size() - 1):
			left -= other[i].distance_to(other[i + 1])
			for k in range(0, mini(way.size(), 9), 2):
				var far := other[i].distance_to(way[k])
				var cost := far + left * 0.3 + k * 0.4
				if far > 9.0 or cost >= least:
					continue
				for part: float in [0.25, 0.5, 0.75]:
					var point := other[i].lerp(way[k], part)
					if _used.any(func(house: Vector2) -> bool: return absf(house.x + 0.3 - point.x) < 1.4 and point.y - house.y < 0.35 and house.y - point.y < 1.9):
						cost += 4.0
				if cost < least:
					least = cost
					best = PackedVector2Array([other[i]]) + way.slice(k)
	return best if best.is_empty() else MapWays.smooth(best.slice(0, 7), 4) + best.slice(7)


func until_met(way: PackedVector2Array, others: Array) -> PackedVector2Array:
	## Ends a way into town where it comes upon one of the others.
	for i in way.size():
		for other: PackedVector2Array in others:
			for k in other.size() - 1:
				var at := Geometry2D.get_closest_point_to_segment(way[i], other[k], other[k + 1])
				if at.distance_squared_to(way[i]) < 0.5:
					return way.slice(0, i) + PackedVector2Array([at]) if i > 0 else PackedVector2Array()
	return way


func _split(row: int, alongs: Array) -> void:
	alongs.sort()
	var from: float = alongs[0]
	for i in alongs.size():
		var last := i == alongs.size() - 1
		var wet := false
		if not last:
			var steps := ceili(alongs[i + 1] - alongs[i])
			for k in steps:
				wet = wet or not is_dry.call(spot(row, lerpf(alongs[i], alongs[i + 1], float(k) / steps)))
		if last or wet or alongs[i + 1] - alongs[i] > FAR_APART:
			var line := {"row": row, "from": from - END, "to": alongs[i] + END, "points": {}, "group": 0}
			while line.from < from and not is_dry.call(spot(row, line.from)):
				line.from += 0.4
			while line.to > alongs[i] and not is_dry.call(spot(row, line.to)):
				line.to -= 0.4
			_rows.append(line)
			_point(line, line.from)
			_point(line, line.to)
			if not last:
				from = alongs[i + 1]


func _point(line: Dictionary, along: float) -> int:
	for known: float in line.points:
		if absf(known - along) < 0.4:
			return line.points[known]
	var id := _net.get_point_count() + 1
	_net.add_point(id, spot(line.row, along))
	line.points[along] = id
	line.from = minf(line.from, along)
	line.to = maxf(line.to, along)
	return id


func _columns(from: float, to: float) -> Array:
	var block := (MapObjects.BLOCK + 1) * MapObjects.FRONT
	var first := ceili((from - turn + 2.0 * MapObjects.FRONT) / block)
	return range(first, floori((to - turn + 2.0 * MapObjects.FRONT) / block) + 1).map(func(k: int) -> float: return k * block - 2.0 * MapObjects.FRONT + turn)


func _cross(lower: Dictionary, upper: Dictionary) -> void:
	for along: float in _columns(maxf(lower.from, upper.from) - 1.6, minf(lower.to, upper.to) + 1.6):
		if square and lower.row == -1 and along > -4.6 and along < 5.0:
			continue
		var a := spot(lower.row, along)
		var b := spot(upper.row, along)
		if is_dry.call(a) and is_dry.call(b) and is_dry.call((a + b) / 2.0) and is_dry.call(a.lerp(b, 0.25)) and is_dry.call(a.lerp(b, 0.75)):
			_link(lower, along, upper, along)


func _link(one: Dictionary, along: float, two: Dictionary, over: float) -> void:
	var ids := [_point(one, along), _point(two, over)]
	_net.connect_points(ids[0], ids[1])
	_links.append(ids)
	var gone: int = two.group
	for line in _rows:
		if line.group == gone:
			line.group = one.group


func _join_all() -> void:
	## Streets that no cross street reached are joined to the nearest one, over a stream if need be.
	for time in _rows.size():
		var best := []
		var least := INF
		for i in _rows.size():
			for k in range(i + 1, _rows.size()):
				var one := _rows[i]
				var two := _rows[k]
				if one.group == two.group or absi(one.row - two.row) > 4:
					continue
				var low := one if one.row < two.row else two
				var from := maxf(one.from, two.from)
				var to := minf(one.to, two.to)
				var tries: Array = one.points.keys() + two.points.keys().map(func(at: float) -> float: return clampf(at, one.from, one.to)) + [one.from, one.to, clampf(two.from, one.from, one.to), clampf(two.to, one.from, one.to)]
				for i_try in maxi(0, floori((to - from) / 1.2)):
					tries.append(from + 0.6 + i_try * 1.2)
				for along: float in tries:
					var over := clampf(along, two.from, two.to)
					var a := spot(one.row, along)
					var b := spot(two.row, over)
					var far := Vector2(a.x - b.x, (a.y - b.y) * 1.7).length()
					if far > 13.0:
						continue
					if _links.any(func(link: Array) -> bool: return one.points.get(along) in link or two.points.get(over) in link):
						far -= 2.5   ## Straight on from another cross street.
					for end: float in [absf(along - one.from), absf(along - one.to), absf(over - two.from), absf(over - two.to)]:
						far += 1.5 if end < 0.4 else 0.0   ## Better in the middle of a street than round its end.
					far += absf(along) * 0.12
					if far >= least:
						continue
					for part: float in [0.2, 0.4, 0.6, 0.8]:
						if not is_dry.call(a.lerp(b, part)):
							far += 5.0
					for at_row in range(low.row, maxi(one.row, two.row)):   ## Between the houses of the lower street, if there is a gap.
						for at: float in _alongs.get(at_row, []):
							if absf(at + 0.4 - along) < 1.9:
								far += 3.0
					if far < least:
						least = far
						best = [one, along, two, over]
		if best.is_empty():
			return
		_link(best[0], best[1], best[2], best[3])


func _find_gates() -> void:
	## Where a road from outside can come in: at both ends of every street, and where a cross street would lead on.
	for line in _rows:
		for id: int in [_point(line, line.from), _point(line, line.to)]:
			_gates.append({"id": id, "stub": -1})
		var row: int = line.row
		var above := _rows.filter(func(other: Dictionary) -> bool: return other.row == row + 1)
		var below := _rows.filter(func(other: Dictionary) -> bool: return other.row == row - 1)
		var open := func(others: Array, along: float) -> bool: return not others.any(func(other: Dictionary) -> bool: return along > other.from - 1.0 and along < other.to + 1.0)
		for i in range(1, floori((line.to - line.from) / 3.0)):   ## Or between two houses.
			var along: float = line.from + i * 3.0
			if open.call(above, along) or open.call(below, along):
				_gates.append({"id": _on(line, along), "stub": -1})
		for along: float in _columns(line.from + 1.0, line.to - 1.0):
			if open.call(below, along):
				_gates.append({"id": _on(line, along), "stub": -1})
			if open.call(above, along):
				var base := _on(line, along)
				var top := _net.get_point_count() + 1
				_net.add_point(top, spot(row, along) + Vector2(MapObjects.SLANT, -1.0) * 2.9)
				_net.connect_points(top, base)
				_gates.append({"id": top, "stub": base})


func _on(line: Dictionary, along: float) -> int:
	## A point on a street whose points are connected already.
	var before := _net.get_point_count()
	var id := _point(line, along)
	if _net.get_point_count() > before:
		var ends: Array = line.points.keys()
		ends.sort()
		var place := ends.find(along)
		for next: int in [place - 1, place + 1]:
			if next >= 0 and next < ends.size():
				_net.connect_points(id, line.points[ends[next]])
	return id


func _length_to_hub(id: int) -> float:
	var route := _net.get_point_path(id, hub)
	return 60.0 if route.is_empty() else MapWays.length(route)


func _open(id: int) -> bool:
	## Whether something leads on from the end of a street.
	return _entered.has(id) or _net.get_point_connections(id).size() > 1
