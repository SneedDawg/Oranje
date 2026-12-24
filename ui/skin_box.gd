class_name SkinBox
extends StyleBox
## A painted frame, bar or button that fits whatever it decorates. The corners keep their size and the rest repeats.
## It is drawn pixel for pixel on the screen, from pictures that Style has already shrunk to the right size.

var picture := ""                ## A name in ui/skin/ledger.
var corner := Vector2(12, 12)    ## Size of the parts that never repeat, in interface units.
var grow := 0.0                  ## How far the picture reaches outside the control.


static func make(name: String, corner_size: Vector2, margin: Vector2) -> SkinBox:
	var box := SkinBox.new()
	box.picture = name
	box.corner = corner_size
	box.content_margin_left = margin.x
	box.content_margin_right = margin.x
	box.content_margin_top = margin.y
	box.content_margin_bottom = margin.y
	return box


func _draw(item: RID, rect: Rect2) -> void:
	var texture := Style.fit(picture)
	if texture == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var area := rect.grow(grow)
	area = Rect2((area.position * Style.scale).round(), (area.size * Style.scale).round())
	var edge := (corner * Style.scale).round().min((area.size / 2.0).floor())
	RenderingServer.canvas_item_add_set_transform(item, Transform2D(0.0, Vector2.ONE / Style.scale, 0.0, Vector2.ZERO))
	RenderingServer.canvas_item_add_nine_patch(item, area, Rect2(Vector2.ZERO, texture.get_size()), texture.get_rid(), edge, edge,
		RenderingServer.NINE_PATCH_TILE, RenderingServer.NINE_PATCH_TILE)
	RenderingServer.canvas_item_add_set_transform(item, Transform2D.IDENTITY)
