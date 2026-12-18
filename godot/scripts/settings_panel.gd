class_name SettingsPanel
extends Control
## Settings screen used by the main menu and the pause menu. Every change applies
## and saves at once (Settings.set_value), so there is no Apply button.

signal closed

const TABS := ["Controls", "Audio", "Video", "Gameplay"]

var _pages := {}
var _tab_buttons := {}
var _current := ""


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.08, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	UiKit.side_shade(self, true, 0.9)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 72 if side in ["left", "right"] else 56)
	add_child(margin)
	var col := UiKit.vbox(margin, 18)

	var head := UiKit.hbox(col, 18)
	UiKit.label(head, "SETTINGS", 54, UiKit.INK, "display")
	var sub := UiKit.label(head, "Changes save automatically", 20, UiKit.DIM, "body")
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var tabs := UiKit.hbox(col, 10)
	for t in TABS:
		_tab_buttons[t] = UiKit.button(tabs, t.to_upper(), _show.bind(t), Vector2(190, 46), 19)

	var body := UiKit.panel_container(col, UiKit.BG, UiKit.VIOLET, 28)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size = Vector2(980, 0)
	body.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(stack)
	for t in TABS:
		var scroll := ScrollContainer.new()
		scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var page := UiKit.vbox(scroll, 14)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stack.add_child(scroll)
		_pages[t] = scroll
		call("_build_" + t.to_lower(), page)

	var foot := UiKit.hbox(col, 14)
	UiKit.button(foot, "BACK", _close, Vector2(220, 52), 20, true)
	UiKit.button(foot, "RESET TO DEFAULTS", _reset, Vector2(300, 52), 18)
	_show("Controls")


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Audio.ui("ui_back")
	closed.emit()


func _reset() -> void:
	Settings.reset_to_defaults()
	for t in TABS:
		var page: Node = _pages[t].get_child(0)
		for c in page.get_children():
			c.queue_free()
		call("_build_" + t.to_lower(), page)


func _show(tab: String) -> void:
	_current = tab
	for t in TABS:
		_pages[t].visible = t == tab
		var b: Button = _tab_buttons[t]
		b.add_theme_color_override("font_color", UiKit.CYAN if t == tab else UiKit.INK)
		b.add_theme_stylebox_override("normal", b.get_theme_stylebox("hover") if t == tab else UiKit.theme().get_stylebox("normal", "Button"))


# ------------------------------------------------------------------ pages
func _build_controls(page: VBoxContainer) -> void:
	_section(page, "MOUSE")
	_slider(page, "Look sensitivity", "sensitivity", 0.1, 3.0, 0.05, func(v): return "%.2f" % v)
	_slider(page, "Scoped sensitivity", "scoped_sensitivity", 0.1, 1.0, 0.05, func(v): return "%d%%" % int(round(v * 100)))
	_toggle(page, "Invert vertical look", "invert_y")
	_section(page, "VIEW")
	_slider(page, "Field of view", "fov", 70.0, 110.0, 1.0, func(v): return "%d°" % int(v))
	_section(page, "KEYS")
	var keys := [
		["Move", "W A S D"], ["Sprint", "Shift"], ["Crouch / slide", "Ctrl or C"], ["Jump", "Space"],
		["Fire / aim", "Left / right mouse"], ["Reload", "R"], ["Ability", "E"], ["Ultimate", "Q"],
		["Scoreboard", "Tab"], ["Pause", "Esc"],
	]
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 6)
	page.add_child(grid)
	for k in keys:
		UiKit.label(grid, k[0], 19, UiKit.QUIET)
		UiKit.label(grid, k[1], 19, UiKit.INK, "body_bold")


func _build_audio(page: VBoxContainer) -> void:
	_section(page, "VOLUME")
	var pct := func(v): return "%d%%" % int(round(v * 100))
	_slider(page, "Master", "master_volume", 0.0, 1.0, 0.01, pct, "ui_click")
	_slider(page, "Music", "music_volume", 0.0, 1.0, 0.01, pct)
	_slider(page, "Effects", "sfx_volume", 0.0, 1.0, 0.01, pct, "hit")
	_slider(page, "Interface", "ui_volume", 0.0, 1.0, 0.01, pct, "ui_click")


func _build_video(page: VBoxContainer) -> void:
	_section(page, "DISPLAY")
	_choice(page, "Window mode", "window_mode", Settings.WINDOW_MODES)
	_toggle(page, "V-Sync", "vsync")
	var caps: Array = Settings.FPS_CAPS.map(func(f): return "Unlimited" if f == 0 else "%d FPS" % f)
	_choice(page, "Frame rate cap", "fps_cap", caps)
	_section(page, "GRAPHICS")
	_choice(page, "Quality preset", "quality", Settings.QUALITY_NAMES)
	_slider(page, "Render scale", "render_scale", 0.5, 1.0, 0.05, func(v): return "%d%%" % int(round(v * 100)))
	var gpu := Settings.gpu_summary()
	var rec: int = Settings.recommended_graphics().quality
	if gpu != "":
		UiKit.label(page, "Graphics: %s. Recommended preset: %s." % [gpu, Settings.QUALITY_NAMES[rec]], 17, UiKit.DIM).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiKit.label(page, "Low and Medium suit laptops: they turn off ambient occlusion, volumetric fog and reflections, thin out grass and simplify foliage (scenery changes apply when the next match starts). Render scale below 100% upscales with AMD FSR.", 17, UiKit.DIM).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_section(page, "ATMOSPHERE")
	_choice(page, "Time of day", "time_of_day", Atmosphere.TIME_NAMES)
	_choice(page, "Weather and ambient life", "weather", Atmosphere.WEATHER_NAMES)
	_toggle(page, "Volumetric fog (High and Ultra)", "volumetric_fog")
	_choice(page, "Bullet marks", "decals", ["Off", "Low", "High"])
	UiKit.label(page, "Time of day relights every map. Ambient life adds drifting petals, light motes, air traffic and stage lights; Rain soaks the outdoor maps. Clear turns these extras off for the most frames.", 17, UiKit.DIM).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_gameplay(page: VBoxContainer) -> void:
	_section(page, "BOTS")
	_choice(page, "Bot difficulty", "bot_difficulty", ["Easy", "Normal", "Hard"], Settings.DIFFICULTIES)
	_section(page, "HUD")
	_toggle(page, "Damage numbers", "damage_numbers")
	_choice(page, "Crosshair colour", "crosshair_color", Settings.CROSSHAIR_COLORS.keys(), Settings.CROSSHAIR_COLORS.keys())
	_slider(page, "Screen shake", "screen_shake", 0.0, 1.0, 0.05, func(v): return "%d%%" % int(round(v * 100)))
	_section(page, "PRIVACY")
	_toggle(page, "Share crash reports and match stats", "telemetry")
	UiKit.label(page, "Sends crash and error reports, plus anonymous per-hero match stats (hero, kills, damage, healing, win or loss) that we use to balance heroes. No names, chat or account details. Turn it off and nothing is sent.", 17, UiKit.DIM).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# ------------------------------------------------------------------ rows
func _section(page: Node, text: String) -> void:
	if page.get_child_count() > 0:
		UiKit.spacer(page, 6)
	UiKit.label(page, text, 18, UiKit.CYAN, "display_semi")


func _row(page: Node, text: String) -> HBoxContainer:
	var row := UiKit.hbox(page, 18)
	var l := UiKit.label(row, text, 22, UiKit.INK, "body_bold")
	l.custom_minimum_size = Vector2(300, 0)
	return row


func _slider(page: Node, text: String, key: String, lo: float, hi: float, step: float, fmt: Callable, preview := "") -> void:
	var row := _row(page, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = Settings.get(key)
	s.custom_minimum_size = Vector2(420, 28)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var val := UiKit.label(row, fmt.call(s.value), 22, UiKit.GOLD, "display_semi")
	val.custom_minimum_size = Vector2(90, 0)
	s.value_changed.connect(func(v):
		val.text = fmt.call(v)
		Settings.set_value(key, v))
	if preview != "":
		s.drag_ended.connect(func(_c): Audio.ui(preview) if preview.begins_with("ui_") else Audio.sfx2d(preview))


func _toggle(page: Node, text: String, key: String) -> void:
	var row := _row(page, text)
	var c := CheckButton.new()
	c.button_pressed = Settings.get(key)
	c.text = "On" if c.button_pressed else "Off"
	c.custom_minimum_size = Vector2(140, 40)
	row.add_child(c)
	c.toggled.connect(func(on):
		Audio.ui("ui_click")
		c.text = "On" if on else "Off"
		Settings.set_value(key, on))


## A dropdown. Stores the index, or values[index] when `values` is given.
func _choice(page: Node, text: String, key: String, labels: Array, values: Array = []) -> void:
	var row := _row(page, text)
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(300, 44)
	for l in labels:
		o.add_item(str(l))
	var cur = Settings.get(key)
	o.selected = values.find(cur) if not values.is_empty() else int(cur)
	row.add_child(o)
	o.item_selected.connect(func(i):
		Audio.ui("ui_click")
		Settings.set_value(key, values[i] if not values.is_empty() else i))
