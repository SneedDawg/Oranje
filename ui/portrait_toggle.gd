class_name PortraitToggle
extends Button
## The small round button in the corner of a portrait. It swaps the man for the woman and back.

const SIDE := 24
const INK := Color("241a14")
const GILT := Color("d9b25f")
const BRIGHT := Color("fff0c0")

var woman := "Show a woman"     ## What the button offers while it shows a man.
var shows_woman := false:
	set(value):
		shows_woman = value
		tooltip_text = "Show a man" if value else woman
		queue_redraw()


static func add_to(picture: TextureRect, swap: Callable) -> PortraitToggle:
	## Puts a button in the lower right corner, inside the picture.
	var toggle := PortraitToggle.new()
	toggle.pressed.connect(swap)
	picture.add_child(toggle)
	picture.size_flags_vertical = Control.SIZE_SHRINK_BEGIN   ## A tall row must not stretch the face.
	toggle.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_KEEP_SIZE, 4)
	return toggle


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	size = custom_minimum_size
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	shows_woman = false


func _draw() -> void:
	## Drawn by hand, so that it never depends on a font having the signs.
	var middle := size / 2.0
	var line := BRIGHT if is_hovered() else GILT
	draw_circle(middle, SIDE / 2.0, line)
	draw_circle(middle, SIDE / 2.0 - 1.5, INK)
	if shows_woman:
		draw_arc(middle + Vector2(0, -3), 4.0, 0.0, TAU, 20, line, 1.8)
		draw_line(middle + Vector2(0, 1), middle + Vector2(0, 8.5), line, 1.8)
		draw_line(middle + Vector2(-3, 5), middle + Vector2(3, 5), line, 1.8)
	else:
		draw_arc(middle + Vector2(-2, 2), 4.0, 0.0, TAU, 20, line, 1.8)
		draw_line(middle + Vector2(1, -1), middle + Vector2(6, -6), line, 1.8)
		draw_line(middle + Vector2(2, -6), middle + Vector2(6.9, -6), line, 1.8)
		draw_line(middle + Vector2(6, -6.9), middle + Vector2(6, -2), line, 1.8)
