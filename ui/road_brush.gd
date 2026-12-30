class_name RoadBrush
extends RefCounted
## Draws roads, streets, railways and bridges on the map as surfaces that lie on the ground. The map is seen from the front and
## above: a step along the ground to the right is a step to the right, a step away from the viewer goes AWAY. The stones and
## sleepers of a road lean as the houses do. The land itself is drawn from straight above, so a road that runs across the
## picture is only a little thinner than one that runs away from the viewer (ACROSS, AWAY_FROM). The surfaces are in map/roads.png, made by interface/cabinet/map/world/roads.js.

const AWAY := Vector2(0.5, -0.43)
const ACROSS := 0.66            ## How thick a road looks that runs across the picture, next to its width on the ground.
const AWAY_FROM := 0.86         ## The same for one that runs away from the viewer.
const SIZE := {"road4": 0.56, "road5": 0.42}   ## Of all widths, next to the pictures and the figures below. The others are drawn at USUAL.
const USUAL := 0.8
const INK := Color("2f2620")
## Kind -> half its width on the ground, width of the ink line, how strong the ink is, width of the verge, colour of the verge.
const LOOKS := {
	"path": [0.24, 0.0, 0.0, 0.2, Color("a9a873", 0.35)],
	"lane": [0.6, 0.1, 0.55, 0.22, Color("9d9562", 0.4)],
	"green": [2.7, 0.0, 0.0, 0.35, Color("a59f68", 0.45)],
	"road1": [0.52, 0.09, 0.45, 0.2, Color("a59f68", 0.45)],
	"road2": [0.7, 0.12, 0.85, 0.32, Color("5f6a3c", 0.55)],
	"street": [0.68, 0.12, 0.85, 0.16, Color("6d6c55", 0.5)],
	"plaza": [2.9, 0.12, 0.85, 0.12, Color("6d6c55", 0.5)],
	"road3": [0.9, 0.14, 0.95, 0.24, Color("5a5b3f", 0.55)],
	"road4": [0.88, 0.08, 0.6, 0.14, Color("8a8c78", 0.45)],
	"road5": [1.66, 0.08, 0.6, 0.14, Color("8a8c78", 0.45)],
}
const ORDER := ["path", "lane", "green", "road1", "road2", "street", "plaza", "road3", "road4", "road5"]   ## The last one lies on top.
const STONE := ["street", "road2", "road3", "road4", "road5"]   ## These cross water on stone bridges, the others on planks.
const SQUARES := ["green", "plaza"]
const MILE := 22.0             ## From one milestone of a highway to the next, in map units.
const ARCH := 2.6              ## From one pier of a stone bridge to the next.

const SOFT := 0.35              ## How far bands reach past their edge, in map units, so that there is room to smooth it.

static var _surfaces: Texture2D
static var _atlas: Dictionary


static func material() -> ShaderMaterial:
	## Bands without a picture say in UV how far a spot is from the edge, and the edge is smoothed over one dot of the screen
	## at every zoom.
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	float dot_size = length(vec2(dFdx(UV.y), dFdy(UV.y)));
	vec4 picture = texture(TEXTURE, UV) * tint;
	COLOR = UV.x < -5.0 ? vec4(tint.rgb, tint.a * clamp((-10.0 - UV.x - abs(UV.y)) / max(dot_size, 0.0001) + 0.5, 0.0, 1.0)) : picture;
}
"""
	var made := ShaderMaterial.new()
	made.shader = shader
	return made


static func across(along: Vector2, flat := false) -> Vector2:
	## The way to the side of a road, for half a width of one, when the road runs in this direction on the map.
	## flat: exactly as it would lie on the ground, for squares, which are places and not lines.
	var far := along.y / AWAY.y
	var side := along.x - far * AWAY.x
	var whole := sqrt(far * far + side * side)
	if whole == 0.0:
		return Vector2.ZERO
	var lean := Vector2(-far / whole, 0.0) + AWAY * (side / whole)
	if flat:
		return lean
	var ahead := along.normalized()
	return lean * lerpf(ACROSS, AWAY_FROM, absf(ahead.y)) / absf(ahead.cross(lean))


static func size(kind: String) -> float:
	return SIZE.get(kind, USUAL)


static func half(kind: String) -> float:
	return LOOKS[kind][0] * size(kind)


static func reach(step: Vector2) -> float:
	## How much of a surface a step on the map takes. Stones and sleepers lie a little closer on roads that run away from the viewer.
	return Vector2(step.x, step.y / AWAY_FROM).length()


static func draw_edges(node: Node2D, lines: Array) -> void:
	## The verge and the ink lines of all roads. They go below all surfaces, so that no line crosses a road where two of them meet.
	for line: Dictionary in lines:
		var look: Array = LOOKS[line.kind]
		_ribbon(node, line, (look[0] + look[3]) * size(line.kind), 0.05, look[4], look[4])
	for line: Dictionary in lines:   ## The shadows of bridges on the water.
		for bridge: PackedVector2Array in line.get("bridges", []):
			var shade := PackedVector2Array()
			for point in bridge:
				shade.append(point + Vector2(0.6, 1.0 if line.kind in STONE else 0.6))
			_ribbon(node, {"points": shade, "fade": [1.0, 1.0]}, half(line.kind), 0.0, Color("1d2b33", 0.35), Color("1d2b33", 0.35))
	for line: Dictionary in lines:
		var look: Array = LOOKS[line.kind]
		if look[1] > 0.0:
			_ribbon(node, line, half(line.kind), look[1], Color(INK, look[2] * 0.75), Color(INK, look[2]))


static func draw_surfaces(node: Node2D, lines: Array) -> void:
	for kind: String in ORDER:
		for line: Dictionary in lines:
			if line.kind == kind:
				_surface(node, line.points, kind, size(kind), line.get("fade", [0.0, 0.0]))
	for line: Dictionary in lines:
		for bridge: PackedVector2Array in line.get("bridges", []):
			_bridge(node, bridge, line.kind)
		if line.kind == "road3":
			_milestones(node, line.points)


static func _milestones(node: Node2D, points: PackedVector2Array) -> void:
	## They stand outside of towns. Highways are drawn from out in the country towards the town.
	var next := MILE / 2.0
	var last := MapWays.length(points) - MILE
	var done := 0.0
	for i in points.size() - 1:
		done += points[i].distance_to(points[i + 1])
		if done >= next and done < last:
			next += MILE
			var side := across(points[i + 1] - points[i]) * (half("road3") + 0.5)
			var foot := points[i] + (side if side.y < 0.0 else -side)
			_stroke(node, PackedVector2Array([foot + Vector2(0.1, 0), foot + Vector2(0.9, 0.13)]), 0.18, Color("1d2b1a", 0.3))
			_stroke(node, PackedVector2Array([foot + Vector2(0, 0.08), foot - Vector2(0, 0.78)]), 0.48, INK)
			_stroke(node, PackedVector2Array([foot, foot - Vector2(0, 0.7)]), 0.28, Color("e9e2cf"))


static func _sides(points: PackedVector2Array, flat := false) -> PackedVector2Array:
	var sides := PackedVector2Array()
	for i in points.size():
		sides.append(across(points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)], flat))
	return sides


static func _strip_of(count: int) -> PackedInt32Array:
	var corners := PackedInt32Array()
	for i in count - 1:
		corners.append_array([i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2])
	return corners


static func _faded(done: float, whole: float, fade: Array) -> float:
	var left := 1.0 if fade[0] <= 0.0 else clampf(done / fade[0], 0.0, 1.0)
	return left if fade[1] <= 0.0 else minf(left, clampf((whole - done) / fade[1], 0.0, 1.0))


static func _ribbon(node: Node2D, line: Dictionary, wide: float, more: float, light: Color, dark: Color) -> void:
	## A plain band. more: added on the picture and not on the ground, so that ink is as thick on a level road as on any other.
	## Light comes from the upper left, so the line on the side away from it is heavier.
	var points: PackedVector2Array = line.points
	if points.size() < 2:
		return
	var sides := _sides(points, line.get("kind", "") in SQUARES)
	var fade: Array = line.get("fade", [0.0, 0.0])
	var whole := MapWays.length(points)
	var corners := PackedVector2Array()
	var colors := PackedColorArray()
	var spots := PackedVector2Array()
	var done := 0.0
	for i in points.size():
		if i > 0:
			done += points[i].distance_to(points[i - 1])
		var seen := _faded(done, whole, fade)
		var pressure := 0.86 + 0.14 * sin(done * 1.7 + points[0].x) * sin(done * 0.6 + points[0].y)
		var ahead := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized().orthogonal()
		var edges := [Vector2.ZERO, Vector2.ZERO]
		for k in 2:
			var side := sides[i] * (1.0 if k == 0 else -1.0)
			var thin := ahead * signf(ahead.dot(side))
			edges[k] = side * wide + thin * more * (1.25 if thin.x + thin.y > 0.0 else 0.75) * pressure
		_soft_pair(points[i] + edges[0], points[i] + edges[1], corners, spots)
		for edge: Vector2 in edges:
			var color := dark if edge.x + edge.y > 0.0 else light
			colors.append(Color(color, color.a * seen))
	RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(), _strip_of(points.size()), corners, colors, spots)


static func _soft_pair(one: Vector2, two: Vector2, corners: PackedVector2Array, spots: PackedVector2Array) -> void:
	## Two corners of a band, moved a little outwards.
	var wide := one.distance_to(two) / 2.0
	var out := (one - two).normalized() * SOFT
	corners.append(one + out)
	corners.append(two - out)
	spots.append(Vector2(-10.0 - wide, wide + SOFT))
	spots.append(Vector2(-10.0 - wide, -wide - SOFT))


static func _stroke(node: Node2D, points: PackedVector2Array, width: float, color: Color) -> void:
	## A pen line, equally thick in every direction.
	if points.size() < 2:
		return
	var corners := PackedVector2Array()
	var spots := PackedVector2Array()
	for i in points.size():
		var side := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized().orthogonal() * width / 2.0
		_soft_pair(points[i] + side, points[i] - side, corners, spots)
	RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(), _strip_of(points.size()), corners, PackedColorArray([color]), spots)


static func _surface(node: Node2D, points: PackedVector2Array, name: String, scale: float, fade: Array) -> void:
	if _surfaces == null:
		_surfaces = load("res://map/roads.png")
		_atlas = JSON.parse_string(FileAccess.get_file_as_string("res://map/roads.json"))
	if points.size() < 2:
		return
	var strip: Array = _atlas.strips[name]   ## Top and height in dots, half width in map units.
	var high: float = _atlas.height
	var sides := _sides(points, name in SQUARES)
	var whole := MapWays.length(points)
	var corners := PackedVector2Array()
	var colors := PackedColorArray()
	var spots := PackedVector2Array()
	var along := fposmod(points[0].x * 0.37 + points[0].y * 0.73, 1.0)
	var done := 0.0
	for i in points.size():
		if i > 0:
			along += reach(points[i] - points[i - 1]) / scale / float(_atlas.length)
			done += points[i].distance_to(points[i - 1])
		var side := sides[i] * float(strip[2]) * scale
		corners.append(points[i] + side)
		corners.append(points[i] - side)
		spots.append(Vector2(along, strip[0] / high))
		spots.append(Vector2(along, (strip[0] + strip[1]) / high))
		var seen := Color(1, 1, 1, _faded(done, whole, fade))
		colors.append(seen)
		colors.append(seen)
	RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(), _strip_of(points.size()), corners, colors, spots, PackedInt32Array(), PackedFloat32Array(), _surfaces.get_rid())


static func _bridge(node: Node2D, points: PackedVector2Array, kind: String) -> void:
	## The side that faces the viewer, with arches or posts, then the way over it and its two walls.
	if points.size() < 2:
		return
	var wide := half(kind) + 0.1
	var stone := kind in STONE
	var deep := 0.95 if stone else 0.5
	var sides := _sides(points)
	var tilt := 0.0
	for side in sides:
		tilt += side.y
	var near := PackedVector2Array()   ## The edge towards the viewer, and the other one.
	var far := PackedVector2Array()
	for i in points.size():
		var side := sides[i] * wide * (1.0 if tilt >= 0.0 else -1.0)
		near.append(points[i] + side)
		far.append(points[i] - side)
	var whole := MapWays.length(near)
	if stone:
		_curtain(node, near, 0.0, func(_t: float) -> float: return deep, Color("a3967d"))
		if absf(near[-1].x - near[0].x) > 0.8:
			var arches := maxi(1, roundi(whole / ARCH))
			for i in arches:
				var piece := MapWays.part(near, whole * (i + 0.16) / arches, whole * (i + 0.84) / arches)
				_curtain(node, MapWays.smooth(piece, 0, 0.2), deep, func(t: float) -> float: return deep - (deep - 0.24) * sqrt(maxf(0.0, 1.0 - pow(2.0 * t - 1.0, 2.0))), Color("33454e"))
		_stroke(node, _lowered(near, deep), 0.12, INK)
		for end: Vector2 in [near[0], near[-1]]:
			_stroke(node, PackedVector2Array([end, end + Vector2(0, deep)]), 0.12, INK)
	else:
		var posts := maxi(2, roundi(whole / 1.1) + 1)
		for i in posts:
			var post := MapWays.part(near, 0.0, maxf(0.05, whole * i / (posts - 1.0)))
			if not post.is_empty():
				_stroke(node, PackedVector2Array([post[-1], post[-1] + Vector2(0, deep)]), 0.16, INK)
	_ribbon(node, {"points": points}, wide, 0.12, INK, INK)
	if stone:
		_surface(node, points, kind, size(kind), [0.0, 0.0])
		for wall: PackedVector2Array in [far, near]:
			_stroke(node, wall, 0.44, INK)
			_stroke(node, _lowered(wall, -0.05), 0.24, Color("e6dcc5"))
	else:
		_surface(node, points, "planks", wide / 0.8, [0.0, 0.0])


static func _lowered(line: PackedVector2Array, by: float) -> PackedVector2Array:
	return Transform2D(0.0, Vector2(0, by)) * line


static func _curtain(node: Node2D, line: PackedVector2Array, from: float, to: Callable, color: Color) -> void:
	## Hangs from a line: from: how far below it one edge is, to: part of the way along it -> how far below it the other is.
	if line.size() < 2:
		return
	var corners := PackedVector2Array()
	var spots := PackedVector2Array()
	for i in line.size():
		_soft_pair(line[i] + Vector2(0, from), line[i] + Vector2(0, to.call(float(i) / (line.size() - 1))), corners, spots)
	RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(), _strip_of(line.size()), corners, PackedColorArray([color]), spots)
