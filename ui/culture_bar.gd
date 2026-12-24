class_name CultureBar
extends Control
## A horizontal bar split by culture, or into any other shares, in a gilt rim.

var _rim := SkinBox.make("rim", Vector2(4, 4), Vector2.ZERO)
var parts: Array[Dictionary] = []   ## Each: {share, color}


func _init() -> void:
	custom_minimum_size = Vector2(0, 22)


func show_people(people: Dictionary, cultures: Dictionary) -> void:
	parts.clear()
	var total := 0.0
	for culture: String in people:
		total += people[culture]
	for culture: String in cultures:
		if people.get(culture, 0.0) > 0.0:
			parts.append({"share": people[culture] / total, "color": Color(cultures[culture].color)})
	queue_redraw()


func show_shares(shares: Array[Dictionary]) -> void:
	## Each: {share, color}. Together they should make 1.
	parts = shares
	queue_redraw()


func _draw() -> void:
	if parts.is_empty():
		return
	var x := 1.5
	for part in parts:
		var width: float = part.share * (size.x - 3.0)
		draw_rect(Rect2(x, 1.5, width, size.y - 3.0), part.color)
		x += width
	draw_style_box(_rim, Rect2(Vector2.ZERO, size))
