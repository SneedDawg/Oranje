class_name Style
extends RefCounted
## Shared look and small helpers for the interface.

## The look is a well-used government ledger: carved gold frames, wine damask, dark wood buttons and pale paper.
## The pictures are in ui/skin/ledger and are made by interface/ledger_skin.py from the approved painted pieces.
## Panels get it by themselves through the theme, as long as they are built from ordinary controls and the helpers here.
## Text is ink on paper. On cloth and wood (headings, bars, buttons) use the LIGHT colours.
##
## Everything is drawn on the screen's own pixels, without smoothing, so that letters and lines stay crisp.
## Pictures are therefore shrunk once to the size they have on this screen. See fit() and sized().

const BACKGROUND := Color("120d09")
const TEXT := Color("1f150c")
const QUIET := Color("483828")
const ACCENT := Color("6d1a3c")
const BAD := Color("8f2016")
const GOOD := Color("2f5722")
const LIGHT := Color("ece8df")
const LIGHT_QUIET := Color("c9c4ba")
const GOLD := Color("d9ab4a")
const LINE := Color("2a1b10")
const SHADOW := Color(0, 0, 0, 0.5)
const TITLE_SIZE := 22                ## Labels from this size on are set in bold.
const FOLDER := "res://ui/skin/ledger/"
const DETAIL := 3.0                   ## Pixels in the picture files for each unit of the interface.

static var scale := 4.0 / 3.0         ## Screen pixels for each unit of the interface. See set_scale().
static var _art := {}
static var _fitted := {}              ## picture -> ImageTexture
static var _sized_art := {}           ## [picture, side] -> ImageTexture
static var _text_font: Font
static var _title_font: Font


static func art(picture: String) -> Texture2D:
	## A picture from ui/skin/ledger by name, or null when there is none.
	if not _art.has(picture):
		var path := FOLDER + picture + ".png"
		_art[picture] = load(path) if ResourceLoader.exists(path) else null
	return _art[picture]


static func fit(picture: String) -> ImageTexture:
	## The same picture in screen pixels, or null when there is none.
	if not _fitted.has(picture):
		var texture := ImageTexture.new() if art(picture) != null else null
		_fitted[picture] = texture
		_shrink(texture, picture, Vector2i.ZERO)
	return _fitted[picture]


static func sized(picture: String, side: Vector2i) -> Texture2D:
	## The same picture, side units large.
	if art(picture) == null:   ## Godot has not imported the pictures yet.
		return PlaceholderTexture2D.new()
	var key := [picture, side]
	if not _sized_art.has(key):
		_sized_art[key] = ImageTexture.new()
		_shrink(_sized_art[key], picture, side)
	return _sized_art[key]


static func _shrink(texture: ImageTexture, picture: String, side: Vector2i) -> void:
	if texture == null:
		return
	var image := art(picture).get_image()
	var pixels := Vector2(side) * scale if side != Vector2i.ZERO else Vector2(image.get_size()) * scale / DETAIL
	image.resize(maxi(1, roundi(pixels.x)), maxi(1, roundi(pixels.y)), Image.INTERPOLATE_LANCZOS)
	texture.set_image(image)
	if side != Vector2i.ZERO:
		texture.set_size_override(side)


static func set_scale(value: float) -> bool:
	## Called when the window changes size. Returns whether anything has to be drawn again.
	if value <= 0.0 or is_equal_approx(value, scale):
		return false
	scale = value
	for picture: String in _fitted:
		_shrink(_fitted[picture], picture, Vector2i.ZERO)
	for key: Array in _sized_art:
		_shrink(_sized_art[key], key[0], key[1])
	return true


static func on_paper(color: Color) -> Color:
	## Darkens a colour until it can be read on paper.
	var result := color
	while result.get_luminance() > 0.24:
		result = result.darkened(0.06)
	return result


static func text_font() -> Font:
	if _text_font == null:
		_text_font = _set_type("ledger")
	return _text_font


static func title_font() -> Font:
	if _title_font == null:
		_title_font = _set_type("ledger_bold")
	return _title_font


static func _set_type(file: String) -> Font:
	## The font files are imported without smoothing and with stems on whole pixels.
	var font := FontVariation.new()
	font.base_font = load("res://ui/fonts/%s.ttf" % file)
	font.spacing_space = 1
	var server := TextServerManager.get_primary_interface()
	# Figures of one height and width, so that columns line up.
	font.opentype_features = {server.name_to_tag("lnum"): 1, server.name_to_tag("tnum"): 1}
	return font


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = text_font()
	theme.default_font_size = 17
	theme.set_color("font_color", "Label", TEXT)
	theme.set_constant("line_spacing", "Label", -1)
	theme.set_type_variation("Heading", "Label")
	theme.set_stylebox("normal", "Heading", SkinBox.make("heading", Vector2(12, 12), Vector2(12, 4)))
	theme.set_font("font", "Heading", title_font())
	theme.set_stylebox("panel", "PanelContainer", SkinBox.make("box", Vector2(12, 12), Vector2(12, 9)))
	theme.set_stylebox("panel", "TabContainer", SkinBox.make("window", Vector2(22, 22), Vector2(20, 20)))
	var room := StyleBoxEmpty.new()   ## So that tables and picture frames at the edge are not cut off.
	room.set_content_margin_all(8)
	theme.set_stylebox("panel", "ScrollContainer", room)
	theme.set_constant("scrollbar_h_separation", "ScrollContainer", 8)
	_style_buttons(theme)
	_style_lists(theme)
	_style_windows(theme)
	theme.set_constant("separation", "VBoxContainer", 6)
	theme.set_constant("separation", "HBoxContainer", 10)
	theme.set_constant("h_separation", "HFlowContainer", 5)
	theme.set_constant("v_separation", "HFlowContainer", 5)
	theme.set_constant("h_separation", "GridContainer", 13)
	theme.set_constant("v_separation", "GridContainer", 3)
	return theme


static func _style_buttons(theme: Theme) -> void:
	var faces := {"normal": "button", "hover": "button_hover", "pressed": "button_on", "hover_pressed": "button_on", "disabled": "button_off"}
	for state: String in faces:
		theme.set_stylebox(state, "Button", SkinBox.make(faces[state], Vector2(12, 12), Vector2(13, 5)))
		for type: String in ["SmallButton", "SmallOption"]:
			theme.set_stylebox(state, type, SkinBox.make(faces[state], Vector2(12, 12), Vector2(10, 3)))
	theme.set_type_variation("SmallButton", "Button")
	theme.set_type_variation("SmallOption", "OptionButton")
	theme.set_font_size("font_size", "SmallButton", 15)
	theme.set_font_size("font_size", "SmallOption", 15)
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_font("font", "Button", title_font())
	theme.set_font_size("font_size", "Button", 16)
	for type: String in ["Button", "CheckBox", "CheckButton"]:
		var cloth := type == "Button"
		theme.set_color("font_color", type, LIGHT if cloth else TEXT)
		theme.set_color("font_hover_color", type, Color.WHITE if cloth else ACCENT)
		theme.set_color("font_pressed_color", type, TEXT)
		theme.set_color("font_hover_pressed_color", type, TEXT if cloth else ACCENT)
		theme.set_color("font_disabled_color", type, Color("4f4840"))
	for type: String in ["CheckBox", "CheckButton"]:
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var none := StyleBoxEmpty.new()
			none.set_content_margin_all(1)
			theme.set_stylebox(state, type, none)
	for state: String in ["checked", "unchecked"]:
		var on := "on" if state == "checked" else "off"
		for dim: String in ["", "_dim"]:
			var name := state + ("_disabled" if dim != "" else "")
			theme.set_icon(name, "CheckBox", sized("check_" + on + dim, Vector2i(20, 20)))
			theme.set_icon(name, "CheckButton", sized("switch_" + on + dim, Vector2i(38, 20)))


static func _style_lists(theme: Theme) -> void:
	theme.set_stylebox("panel", "Tree", SkinBox.make("table", Vector2(12, 12), Vector2(3, 3)))
	for state: String in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		theme.set_stylebox(state, "Tree", SkinBox.make("band", Vector2.ZERO, Vector2(5, 3)))
	for state: String in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		theme.set_stylebox(state, "Tree", SkinBox.make("row_on", Vector2.ZERO, Vector2.ZERO))
	theme.set_stylebox("hovered", "Tree", SkinBox.make("row_hover", Vector2.ZERO, Vector2.ZERO))
	for state: String in ["focus", "cursor", "cursor_unfocused"]:
		theme.set_stylebox(state, "Tree", StyleBoxEmpty.new())
	theme.set_font("title_button_font", "Tree", text_font())
	theme.set_font_size("title_button_font_size", "Tree", 16)
	theme.set_color("title_button_color", "Tree", LIGHT)
	theme.set_color("font_color", "Tree", TEXT)
	theme.set_color("font_selected_color", "Tree", LIGHT)
	theme.set_color("font_hovered_color", "Tree", TEXT)
	theme.set_color("font_hovered_selected_color", "Tree", LIGHT)
	theme.set_color("guide_color", "Tree", Color(LINE, 0.4))
	theme.set_constant("v_separation", "Tree", 3)
	theme.set_constant("inner_item_margin_left", "Tree", 4)
	for type: String in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", type, SkinBox.make("track", Vector2(4, 4), Vector2(6, 6)))
		theme.set_stylebox("grabber", type, SkinBox.make("grabber", Vector2(4, 4), Vector2(6, 6)))
		for state: String in ["grabber_highlight", "grabber_pressed"]:
			theme.set_stylebox(state, type, SkinBox.make("grabber_hover", Vector2(4, 4), Vector2(6, 6)))
	theme.set_stylebox("normal", "RichTextLabel", SkinBox.make("table", Vector2(12, 12), Vector2(11, 6)))
	theme.set_color("default_color", "RichTextLabel", TEXT)
	theme.set_stylebox("normal", "LineEdit", SkinBox.make("field", Vector2(12, 12), Vector2(12, 5)))
	theme.set_stylebox("read_only", "LineEdit", SkinBox.make("field", Vector2(12, 12), Vector2(12, 5)))
	theme.set_stylebox("focus", "LineEdit", StyleBoxEmpty.new())
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", Color(QUIET, 0.8))
	theme.set_color("caret_color", "LineEdit", ACCENT)
	theme.set_color("selection_color", "LineEdit", Color("c98f9f"))
	theme.set_stylebox("separator", "HSeparator", SkinBox.make("rule", Vector2(0, 2), Vector2(0, 3)))
	theme.set_constant("separation", "HSeparator", 16)
	var line := StyleBoxLine.new()
	line.vertical = true
	line.color = Color(GOLD, 0.5)
	line.thickness = 1
	theme.set_stylebox("separator", "VSeparator", line)
	theme.set_constant("separation", "VSeparator", 14)


static func _style_windows(theme: Theme) -> void:
	theme.set_stylebox("panel", "TooltipPanel", SkinBox.make("tip", Vector2(12, 12), Vector2(13, 9)))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	theme.set_stylebox("panel", "PopupMenu", SkinBox.make("tip", Vector2(12, 12), Vector2(12, 9)))
	theme.set_stylebox("hover", "PopupMenu", SkinBox.make("row_on", Vector2.ZERO, Vector2(4, 2)))
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_color("font_hover_color", "PopupMenu", LIGHT)
	theme.set_stylebox("panel", "AcceptDialog", SkinBox.make("tip", Vector2(12, 12), Vector2(14, 14)))
	for state: String in ["embedded_border", "embedded_unfocused_border"]:
		var border := StyleBoxFlat.new()
		border.bg_color = Color("4d1629")
		border.border_color = Color("8f7440")
		border.set_border_width_all(2)
		border.set_expand_margin_all(6)
		border.expand_margin_top = 32
		theme.set_stylebox(state, "Window", border)
	theme.set_font("title_font", "Window", title_font())
	theme.set_font_size("title_font_size", "Window", 18)
	theme.set_color("title_color", "Window", LIGHT)


static func bar(picture: String) -> StyleBox:
	## A bar with a gilt edge: "bar_top" is damask, "bar_bottom" is wood.
	var top := picture == "bar_top"
	var box := SkinBox.make(picture, Vector2(0, 6), Vector2(12, 6))
	box.content_margin_bottom = 11 if top else 6
	box.content_margin_top = 6 if top else 11
	return box


static func plaque(content: Array[Control]) -> PanelContainer:
	## A dark wooden box for figures in a bar.
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", SkinBox.make("well", Vector2(12, 12), Vector2(12, 4)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for part in content:
		row.add_child(part)
	return box


static func card() -> StyleBox:
	## A framed sheet of paper for notices over the map.
	return SkinBox.make("card", Vector2(22, 22), Vector2(34, 30))


static func seal(node: Button) -> Button:
	## Marks a button that commits the state to something: a law, a war, a treaty, a claim.
	node.icon = sized("seal", Vector2i(34, 34))
	node.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	node.add_theme_constant_override("h_separation", 8)
	Sounds.set_sound(node, "confirm")
	return node


static func icon(picture: String, side := 30) -> TextureRect:
	## One of the engraved pictures in ui/skin/ledger/icons. The ones that end in _light are for cloth and wood.
	var node := TextureRect.new()
	node.texture = sized("icons/" + picture, Vector2i(side, side))
	node.custom_minimum_size = Vector2(side, side)
	node.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	return node


static func ledger(grid: GridContainer, heading_row := true, figures_from := 1) -> GridContainer:
	## Turns a grid into a ruled table: a dark outer line, a heading row, thin columns and fainter rows.
	## Columns from figures_from on hold figures, which line up on the right.
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 13)
	grid.add_theme_constant_override("v_separation", 5)
	grid.child_entered_tree.connect(func(cell: Node) -> void:
		var column := cell.get_index() % grid.columns
		if column == 0 and cell is Control:
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if cell is Label:
			var room := StyleBoxEmpty.new()
			room.content_margin_left = 5 if column == 0 else 0
			room.content_margin_right = 5 if column == grid.columns - 1 else 0
			cell.add_theme_stylebox_override("normal", room)
			if heading_row and cell.get_index() < grid.columns:
				cell.add_theme_color_override("font_color", LIGHT)
			if column >= figures_from:
				cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT)
	grid.draw.connect(_draw_ledger.bind(grid, heading_row))
	grid.sort_children.connect(grid.queue_redraw)
	return grid


static func _draw_ledger(grid: GridContainer, heading_row: bool) -> void:
	var cells: Array[Control] = []
	for cell: Control in grid.get_children():
		if cell.visible:
			cells.append(cell)
	if cells.is_empty():
		return
	var page := Rect2(Vector2.ZERO, grid.size).grow_individual(2, 4, 2, 4)
	grid.draw_style_box(SkinBox.make("table", Vector2(12, 12), Vector2.ZERO), page)
	var gap := grid.get_theme_constant("v_separation") / 2.0
	var top := page.position.y
	for i in range(grid.columns, cells.size(), grid.columns):
		var y := cells[i].position.y - gap
		for j in range(i, mini(i + grid.columns, cells.size())):
			y = minf(y, cells[j].position.y - gap)
		if i == grid.columns and heading_row:
			grid.draw_style_box(SkinBox.make("band", Vector2.ZERO, Vector2.ZERO), Rect2(page.position + Vector2(3, 3), Vector2(page.size.x - 6, y - top - 3)))
		grid.draw_line(Vector2(page.position.x + 2, y), Vector2(page.end.x - 2, y), Color(LINE, 0.4), 1.0)
	for column in range(1, mini(grid.columns, cells.size())):
		var x := cells[column].position.x - grid.get_theme_constant("h_separation") / 2.0
		grid.draw_line(Vector2(x, top + 2), Vector2(x, page.end.y - 2), Color(LINE, 0.55), 1.0)


static func rule_columns(list: Tree) -> Tree:
	## Draws lines between the columns of a list, over its rows.
	var lines := Control.new()
	lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(lines)
	lines.draw.connect(func() -> void:
		var x := 3.0
		for column in list.columns - 1:
			x += list.get_column_width(column)
			lines.draw_line(Vector2(x, 3), Vector2(x, lines.size.y - 3), Color(LINE, 0.55), 1.0))
	list.draw.connect(lines.queue_redraw)
	return list


static func label(text: String, color := TEXT, font_size := 0) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_color_override("font_color", color)
	if font_size > 0:
		node.add_theme_font_size_override("font_size", font_size)
	if font_size >= TITLE_SIZE:
		node.add_theme_font_override("font", title_font())
		node.add_theme_font_size_override("font_size", font_size + 4)
	return node


static func heading(text: String) -> Label:
	## A band of damask with the title of what follows.
	var node := label(text, LIGHT, 18)
	node.theme_type_variation = "Heading"
	return node


static func wrapped(text: String, color := QUIET) -> Label:
	var node := label(text, color)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return node


static func button(text: String, action: Callable) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	node.pressed.connect(action)
	return node


static func small(node: Button) -> Button:
	## For rows of many buttons.
	node.theme_type_variation = "SmallOption" if node is OptionButton else "SmallButton"
	return node


static func portrait(side: int) -> TextureRect:
	## A frame for a pop portrait. Crisp at full size, smooth when shown smaller.
	var node := TextureRect.new()
	node.custom_minimum_size = Vector2(side, side)
	node.size_flags_vertical = Control.SIZE_SHRINK_BEGIN   ## Never stretched by tall text beside it.
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if side % Portraits.SIZE == 0 else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return _framed(node)


static func painting(size: Vector2) -> TextureRect:
	## A frame for a painted scene.
	var node := TextureRect.new()
	node.custom_minimum_size = size
	node.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return _framed(node)


static func _framed(node: TextureRect) -> TextureRect:
	## The frame reaches a little outside the picture.
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var box := SkinBox.make("picture", Vector2(9, 9), Vector2.ZERO)
	box.grow = 2
	frame.add_theme_stylebox_override("panel", box)
	node.add_child(frame)
	return node


static func number(value: float) -> String:
	## 12345 becomes 12,345.
	var digits := str(absi(roundi(value)))
	var result := ""
	while digits.length() > 3:
		result = "," + digits.right(3) + result
		digits = digits.left(digits.length() - 3)
	return ("-" if roundi(value) < 0 else "") + digits + result


static func share(part: float, whole: float) -> String:
	## A percentage. Small shares keep a decimal, so that they do not read as nothing.
	var percent := 100.0 * part / maxf(whole, 1.0)
	return "%.1f%%" % percent if percent < 10.0 and percent > 0.0 else "%d%%" % roundi(percent)


static func signed(value: float, decimals := 0) -> String:
	## A change: +12, -3 or 0.
	var step := pow(0.1, decimals)
	if absf(value) < step * 0.5:
		return "0"
	if decimals == 0:
		return ("+" if value > 0.0 else "") + number(value)
	return "%+.*f" % [decimals, value]


static func swatch(color: Color, text: String) -> HBoxContainer:
	## A small square of colour with its meaning, for bars and graphs.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var square := Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = LINE
	box.set_border_width_all(1)
	square.add_theme_stylebox_override("panel", box)
	square.custom_minimum_size = Vector2(13, 13)
	square.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	square.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer(1))
	row.add_child(square)
	row.add_child(label(text))
	return row


static func spacer(width: float) -> Control:
	var node := Control.new()
	node.custom_minimum_size.x = width
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func scroller(content: Control, title: String) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	return scroll


static func anger_color(value: float) -> Color:
	return BAD if value >= 6.0 else (ACCENT if value >= 4.0 else TEXT)


static func living_color(value: float) -> Color:
	## value: points of LivingScale. Destitute is bad, middling and better is good.
	return BAD if value < 5.0 else (GOOD if value >= 15.0 else TEXT)
