class_name UiKit
extends RefCounted
## Shared look for every menu and the HUD: fonts, colours, the theme, and small
## builders for buttons, labels and panels. The style is PrismStrike's own:
## slanted pearl-and-violet panels, Oxanium headings, Rajdhani body text.

const INK := Color("f7f5ff")
const QUIET := Color("c9bff2")
const DIM := Color("8f84b8")
const VIOLET := Color("8b5cf6")
const CYAN := Color("67e8f9")
const GOLD := Color("ffd166")
const PEARL := Color("fbf9ff")
const BG := Color(0.07, 0.05, 0.15, 0.88)
const BG_SOFT := Color(0.12, 0.09, 0.24, 0.72)
const BLUE := Color("4f8bff")
const RED := Color("ff5c8a")
const GOOD := Color("a3e635")
const SKEW := 0.18  # the signature slant on buttons and panels

const ROLE_COLOR := {"fighter": Color("ff6a3d"), "mage": Color("8b5cf6"), "healer": Color("0fb98a")}
const ROLE_ICON := {"fighter": "◆", "mage": "✦", "healer": "✚"}

static var _theme: Theme
static var _fonts := {}


static func font(kind: String) -> Font:
	if not _fonts.has(kind):
		var path: String = {
			"display": "res://art/ui/fonts/oxanium-latin-700-normal.woff2",
			"display_semi": "res://art/ui/fonts/oxanium-latin-600-normal.woff2",
			"body": "res://art/ui/fonts/rajdhani-latin-600-normal.woff2",
			"body_bold": "res://art/ui/fonts/rajdhani-latin-700-normal.woff2",
			"body_light": "res://art/ui/fonts/rajdhani-latin-500-normal.woff2",
		}.get(kind, "")
		var f: Font = load(path) if path != "" and ResourceLoader.exists(path) else ThemeDB.fallback_font
		_fonts[kind] = f
	return _fonts[kind]


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font("body")
	t.default_font_size = 20
	t.set_color("font_color", "Label", INK)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.45))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 2)

	# buttons: slanted, pearl outline, violet fill on hover
	var normal := _box(Color(0.12, 0.09, 0.24, 0.78), Color(1, 1, 1, 0.16), 1)
	var hover := _box(Color(0.33, 0.22, 0.62, 0.92), CYAN, 2)
	var pressed := _box(Color(0.45, 0.30, 0.85, 0.95), PEARL, 2)
	var disabled := _box(Color(0.1, 0.08, 0.16, 0.5), Color(1, 1, 1, 0.06), 1)
	var focus := _box(Color(0, 0, 0, 0), CYAN, 2)
	focus.draw_center = false
	for s in [["normal", normal], ["hover", hover], ["pressed", pressed], ["disabled", disabled], ["focus", focus], ["hover_pressed", pressed]]:
		t.set_stylebox(s[0], "Button", s[1])
	t.set_font("font", "Button", font("display_semi"))
	t.set_font_size("font_size", "Button", 20)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", DIM)

	# sliders
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.14)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	track.set_corner_radius_all(2)
	var fill := track.duplicate()
	fill.bg_color = VIOLET.lightened(0.15)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _dot(18, PEARL))
	t.set_icon("grabber_highlight", "HSlider", _dot(20, CYAN))

	# check boxes and option buttons share the button look
	for type in ["OptionButton", "CheckButton", "CheckBox"]:
		for s in [["normal", normal], ["hover", hover], ["pressed", pressed], ["focus", focus], ["disabled", disabled]]:
			t.set_stylebox(s[0], type, s[1])
		t.set_font("font", type, font("body_bold"))
		t.set_font_size("font_size", type, 19)
	var popup := _box(Color(0.09, 0.07, 0.18, 0.98), VIOLET, 1, 0.0)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_font("font", "PopupMenu", font("body_bold"))
	t.set_font_size("font_size", "PopupMenu", 19)
	t.set_stylebox("hover", "PopupMenu", _box(Color(0.33, 0.22, 0.62, 0.95), Color(0, 0, 0, 0), 0, 0.0))

	var sb := StyleBoxEmpty.new()
	t.set_stylebox("panel", "ScrollContainer", sb)
	t.set_stylebox("panel", "TabContainer", _box(BG, Color(1, 1, 1, 0.08), 1, 0.0))
	_theme = t
	return t


static func _box(bg: Color, border: Color, width: int, skew := SKEW) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.skew = Vector2(skew, 0)
	s.set_corner_radius_all(3)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.anti_aliasing = true
	return s


static func _dot(size: int, color: Color) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) / 2.0 - Vector2(0.5, 0.5)
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(c)
			var a := clampf(size / 2.0 - 1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(color, a))
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ builders
static func label(parent: Node, text: String, size: int, color := INK, kind := "body", align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if parent:
		parent.add_child(l)
	return l


## A slanted panel. `accent` draws a bright stripe down the left edge.
static func panel(bg := BG, accent := Color(0, 0, 0, 0), skew := 0.0, margin := 24) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.skew = Vector2(skew, 0)
	s.set_corner_radius_all(4)
	s.set_content_margin_all(margin)
	s.border_color = Color(1, 1, 1, 0.1)
	s.set_border_width_all(1)
	if accent.a > 0.0:
		s.border_color = accent
		s.border_width_left = 4
	s.anti_aliasing = true
	return s


static func panel_container(parent: Node, bg := BG, accent := Color(0, 0, 0, 0), margin := 24) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel(bg, accent, 0.0, margin))
	if parent:
		parent.add_child(p)
	return p


## A menu button with hover and click sounds and a small slide on hover.
static func button(parent: Node, text: String, on_press: Callable, size := Vector2(300, 54), font_size := 22, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_ALL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT if size.x >= 260 else HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", font_size)
	if primary:
		b.add_theme_stylebox_override("normal", _box(Color("7c3aed").darkened(0.1), CYAN, 2))
		b.add_theme_stylebox_override("hover", _box(Color("8b5cf6").lightened(0.1), PEARL, 2))
		b.add_theme_font_override("font", font("display"))
	b.mouse_entered.connect(func():
		Audio.ui("ui_hover", -6.0)
		b.pivot_offset = b.size / 2.0
		b.create_tween().tween_property(b, "scale", Vector2(1.03, 1.03), 0.08))
	b.mouse_exited.connect(func(): b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.1))
	b.pressed.connect(func():
		Audio.ui("ui_confirm" if primary else "ui_click")
		on_press.call())
	if parent:
		parent.add_child(b)
	return b


## Full-screen gradient, dark on the left, for menus over the live arena.
static func side_shade(parent: Control, from_left := true, strength := 0.92) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.05, 0.03, 0.12, strength))
	g.set_color(1, Color(0.05, 0.03, 0.12, 0.0))
	g.add_point(0.45, Color(0.05, 0.03, 0.12, strength * 0.7))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0) if from_left else Vector2(1, 0)
	gt.fill_to = Vector2(1, 0) if from_left else Vector2(0, 0)
	gt.width = 256
	gt.height = 4
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr


static func vertical_shade(parent: Control, top_alpha: float, bottom_alpha: float) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.05, 0.03, 0.12, top_alpha))
	g.set_color(1, Color(0.05, 0.03, 0.12, bottom_alpha))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr


static func portrait(hero_id: String) -> Texture2D:
	var p := "res://art/ui/portraits/%s.png" % hero_id
	return load(p) if ResourceLoader.exists(p) else null


## Fades a control in. Free-floating controls also slide in from `offset`;
## children of containers only fade, since the container owns their position.
static func intro(c: CanvasItem, offset := Vector2(-40, 0), delay := 0.0, time := 0.35) -> void:
	c.modulate.a = 0.0
	var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, time).set_delay(delay)
	if c is Control and not (c.get_parent() is Container):
		var ctl := c as Control
		var end_pos := ctl.position
		ctl.position = end_pos + offset
		tw.tween_property(ctl, "position", end_pos, time).set_delay(delay)


## Pins a control's top-left corner at `offset` from an anchor point given as a
## fraction of the parent (0.5, 1 is bottom centre). It grows right and down.
static func anchor(c: Control, ax: float, ay: float, offset: Vector2) -> void:
	var size := c.size
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.grow_horizontal = Control.GROW_DIRECTION_END
	c.grow_vertical = Control.GROW_DIRECTION_END
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + size.x
	c.offset_bottom = offset.y + size.y


static func spacer(parent: Node, h := 12.0, w := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	parent.add_child(c)
	return c


static func hbox(parent: Node, sep := 12) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	parent.add_child(b)
	return b


static func vbox(parent: Node, sep := 12) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	parent.add_child(b)
	return b
