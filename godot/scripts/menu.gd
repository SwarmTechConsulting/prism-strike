class_name MainMenu
extends CanvasLayer
## Front end over the live arena: title screen, hero select and settings.
## Emits play_requested(hero_id) when a hero is locked in.

signal play_requested(hero_id: String)

const VERSION := "v0.5 preview"

var _root: Control
var _title: Control
var _select: Control
var _settings: SettingsPanel
var _feature_img: TextureRect
var _feature_name: Label
var _feature_quote: Label
var _feature_i := 0
var _feature_t := 0.0

# hero select
var _picked := ""
var _stage: HeroStage
var _cards := {}
var _info_role: Label
var _info_callsign: Label
var _info_name: Label
var _info_quote: Label
var _info_bars := {}
var _info_hp: Label
var _info_kit: VBoxContainer
var _diff_buttons := {}
var _lock_btn: Button


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiKit.theme()
	add_child(_root)
	_build_title()
	_build_select()
	_settings = SettingsPanel.new()
	_settings.visible = false
	_settings.closed.connect(func(): show_screen("title"))
	_root.add_child(_settings)
	show_screen("title")


func show_screen(screen: String) -> void:
	_title.visible = screen == "title"
	_select.visible = screen == "select"
	_settings.visible = screen == "settings"
	match screen:
		"title":
			for c in _title.get_meta("animated", []):
				UiKit.intro(c, Vector2(-50, 0), c.get_meta("delay", 0.0))
		"select":
			_pick(_picked if _picked != "" else HeroDB.PLAYABLE[0], false)
			_refresh_difficulty()
		"settings":
			UiKit.intro(_settings, Vector2(-30, 0))


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") and _select.visible:
		get_viewport().set_input_as_handled()
		Audio.ui("ui_back")
		show_screen("title")


func _process(delta: float) -> void:
	if not visible or not _title.visible:
		return
	_feature_t += delta
	if _feature_t > 5.5:
		_feature_t = 0.0
		_feature_i = (_feature_i + 1) % HeroDB.PLAYABLE.size()
		_show_feature(true)


# ------------------------------------------------------------------ title
func _build_title() -> void:
	_title = Control.new()
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_title)
	UiKit.side_shade(_title, true, 0.95)
	UiKit.vertical_shade(_title, 0.0, 0.55)
	var animated: Array = []

	var logo := Control.new()
	logo.position = Vector2(96, 92)
	_title.add_child(logo)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	logo.add_child(row)
	UiKit.label(row, "PRISM", 92, UiKit.PEARL, "display")
	UiKit.label(row, "STRIKE", 92, Color("a78bfa"), "display")
	var tag := UiKit.label(logo, "3 V 3   H E R O   A R E N A", 22, UiKit.CYAN, "display_semi")
	tag.position = Vector2(6, 112)
	var bar := ColorRect.new()
	bar.color = UiKit.CYAN
	bar.size = Vector2(120, 4)
	bar.position = Vector2(6, 150)
	logo.add_child(bar)
	logo.set_meta("delay", 0.0)
	animated.append(logo)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	buttons.position = Vector2(96, 330)
	_title.add_child(buttons)
	var play := UiKit.button(buttons, "PLAY", func(): show_screen("select"), Vector2(380, 76), 34, true)
	play.tooltip_text = "Respawn Clash on Lumen Terrace, 3v3 with bots"
	UiKit.label(buttons, "   RESPAWN CLASH  ·  LUMEN TERRACE  ·  VS BOTS", 17, UiKit.QUIET, "body_bold")
	UiKit.spacer(buttons, 6)
	UiKit.button(buttons, "HEROES", func(): show_screen("select"), Vector2(320, 56), 22)
	UiKit.button(buttons, "SETTINGS", func(): show_screen("settings"), Vector2(320, 56), 22)
	UiKit.button(buttons, "QUIT", func(): get_tree().quit(), Vector2(320, 56), 22)
	buttons.set_meta("delay", 0.12)
	animated.append(buttons)

	# featured hero card on the right
	var feature := Control.new()
	UiKit.anchor(feature, 1.0, 0.5, Vector2(-520, -300))
	_title.add_child(feature)
	var frame := Panel.new()
	frame.size = Vector2(420, 500)
	frame.add_theme_stylebox_override("panel", UiKit.panel(Color(0.1, 0.07, 0.22, 0.55), Color(0, 0, 0, 0), -0.08, 0))
	feature.add_child(frame)
	_feature_img = TextureRect.new()
	_feature_img.size = Vector2(380, 462)
	_feature_img.position = Vector2(20, 18)
	_feature_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_feature_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	feature.add_child(_feature_img)
	var name_bg := ColorRect.new()
	name_bg.color = Color(0.05, 0.03, 0.12, 0.8)
	name_bg.position = Vector2(20, 380)
	name_bg.size = Vector2(380, 100)
	feature.add_child(name_bg)
	_feature_name = UiKit.label(feature, "", 40, UiKit.PEARL, "display")
	_feature_name.position = Vector2(38, 382)
	_feature_quote = UiKit.label(feature, "", 17, UiKit.QUIET, "body")
	_feature_quote.position = Vector2(40, 430)
	_feature_quote.size = Vector2(350, 44)
	_feature_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var feat_tag := UiKit.label(feature, "FEATURED HERO", 15, UiKit.CYAN, "display_semi")
	feat_tag.position = Vector2(20, -28)
	feature.set_meta("delay", 0.25)
	animated.append(feature)
	_show_feature(false)

	# web hub account, bottom right (grows up and left from the corner)
	var hub := HubPanel.new()
	hub.anchor_left = 1.0
	hub.anchor_right = 1.0
	hub.anchor_top = 1.0
	hub.anchor_bottom = 1.0
	hub.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hub.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hub.offset_left = -100.0
	hub.offset_right = -100.0
	hub.offset_top = -36.0
	hub.offset_bottom = -36.0
	_title.add_child(hub)

	var foot := UiKit.label(_title, "", 16, UiKit.DIM, "body_bold")
	UiKit.anchor(foot, 0.0, 1.0, Vector2(96, -48))
	foot.text = _footer_text()
	Settings.changed.connect(func(): foot.text = _footer_text())
	_title.set_meta("animated", animated)


func _footer_text() -> String:
	var t := "%s  ·  %s  ·  Bots: %s" % [VERSION, OS.get_name(), Settings.bot_difficulty.capitalize()]
	if Telemetry.has_endpoints():
		t += "  ·  Crash reports and match stats: %s (Settings > Gameplay)" % ("on" if Telemetry.sharing_allowed() else "off")
	return t


func _show_feature(fade: bool) -> void:
	var id: String = HeroDB.PLAYABLE[_feature_i]
	var h: Dictionary = HeroDB.get_hero(id)
	var apply := func():
		_feature_img.texture = UiKit.portrait(id)
		_feature_name.text = h.get("callsign", id)
		_feature_name.add_theme_color_override("font_color", Color(h.get("glow", "#ffffff")))
		_feature_quote.text = "“%s”" % h.get("quote", "")
	if not fade:
		apply.call()
		return
	var tw := create_tween()
	for n in [_feature_img, _feature_name, _feature_quote]:
		tw.parallel().tween_property(n, "modulate:a", 0.0, 0.25)
	tw.tween_callback(apply)
	for n in [_feature_img, _feature_name, _feature_quote]:
		tw.parallel().tween_property(n, "modulate:a", 1.0, 0.35)


# ------------------------------------------------------------------ hero select
func _build_select() -> void:
	_select = Control.new()
	_select.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_select)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.12, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_select.add_child(dim)
	UiKit.vertical_shade(_select, 0.55, 0.92)

	var head := Control.new()
	head.position = Vector2(72, 44)
	_select.add_child(head)
	UiKit.label(head, "CHOOSE YOUR HERO", 52, UiKit.PEARL, "display")
	var sub := UiKit.label(head, "RESPAWN CLASH  ·  LUMEN TERRACE  ·  FIRST TO 25  ·  ONE OF EACH ROLE PER TEAM", 18, UiKit.CYAN, "display_semi")
	sub.position = Vector2(4, 66)

	_stage = HeroStage.new(Vector2i(520, 560))
	_stage.position = Vector2(330, 110)
	_select.add_child(_stage)

	# info panel, right
	var info := PanelContainer.new()
	UiKit.anchor(info, 1.0, 0.0, Vector2(-640, 120))
	info.custom_minimum_size = Vector2(580, 0)
	info.add_theme_stylebox_override("panel", UiKit.panel(UiKit.BG, UiKit.VIOLET, 0.0, 26))
	_select.add_child(info)
	var col := UiKit.vbox(info, 6)
	_info_role = UiKit.label(col, "", 18, UiKit.CYAN, "display_semi")
	_info_callsign = UiKit.label(col, "", 64, UiKit.PEARL, "display")
	_info_name = UiKit.label(col, "", 22, UiKit.QUIET, "body_bold")
	_info_quote = UiKit.label(col, "", 19, UiKit.INK, "body")
	_info_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_quote.custom_minimum_size = Vector2(520, 0)
	UiKit.spacer(col, 6)
	var stats := UiKit.hbox(col, 18)
	for s in ["impact", "mobility", "support"]:
		var box := UiKit.vbox(stats, 4)
		UiKit.label(box, s.to_upper(), 15, UiKit.DIM, "display_semi")
		var pips := UiKit.hbox(box, 3)
		var arr: Array = []
		for i in 10:
			var r := ColorRect.new()
			r.custom_minimum_size = Vector2(13, 8)
			pips.add_child(r)
			arr.append(r)
		_info_bars[s] = arr
	_info_hp = UiKit.label(col, "", 18, UiKit.QUIET, "body_bold")
	UiKit.spacer(col, 4)
	_info_kit = UiKit.vbox(col, 8)

	# roster, bottom
	var roster := HBoxContainer.new()
	UiKit.anchor(roster, 0.0, 1.0, Vector2(72, -236))
	roster.add_theme_constant_override("separation", 26)
	_select.add_child(roster)
	for role in ["fighter", "mage", "healer"]:
		var group := UiKit.vbox(roster, 6)
		var rl := UiKit.label(group, "%s  %s" % [UiKit.ROLE_ICON[role], role.to_upper()], 17, UiKit.ROLE_COLOR[role].lightened(0.25), "display_semi")
		rl.custom_minimum_size = Vector2(0, 22)
		var cards := UiKit.hbox(group, 10)
		for id in HeroDB.PLAYABLE:
			if HeroDB.get_hero(id).get("className", "") == role:
				_cards[id] = _hero_card(cards, id)

	# back (top right), bot difficulty and lock in (bottom right)
	var back := UiKit.button(_select, "‹  BACK", func(): show_screen("title"), Vector2(170, 50), 19)
	UiKit.anchor(back, 1.0, 0.0, Vector2(-240, 50))
	var right := VBoxContainer.new()
	UiKit.anchor(right, 1.0, 1.0, Vector2(-520, -206))
	right.add_theme_constant_override("separation", 12)
	_select.add_child(right)
	UiKit.label(right, "BOT DIFFICULTY", 16, UiKit.DIM, "display_semi")
	var diffs := UiKit.hbox(right, 10)
	for d in Settings.DIFFICULTIES:
		_diff_buttons[d] = UiKit.button(diffs, d.to_upper(), func():
			Settings.set_value("bot_difficulty", d)
			_refresh_difficulty(), Vector2(140, 48), 17)
	_lock_btn = UiKit.button(right, "LOCK IN", _lock_in, Vector2(440, 72), 32, true)
	_lock_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER


## Puts the online panel (host, join, LAN list, lobby) in the empty column left of
## the hero preview. The panel shows and hides itself.
func attach_lobby(panel: Control) -> void:
	_select.add_child(panel)
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.offset_left = 72.0
	panel.offset_right = 72.0 + panel.custom_minimum_size.x
	panel.offset_top = 160.0
	if panel.has_method("_refresh"):
		panel.call("_refresh")  # it built itself before it was in the tree


func _hero_card(parent: Node, id: String) -> Button:
	var h: Dictionary = HeroDB.get_hero(id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(148, 176)
	b.clip_contents = true
	b.focus_mode = Control.FOCUS_ALL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(h.get("color", "#888888")).darkened(0.6)
	sb.border_color = Color(1, 1, 1, 0.15)
	sb.set_border_width_all(2)
	sb.skew = Vector2(UiKit.SKEW * 0.6, 0)
	sb.set_corner_radius_all(3)
	b.add_theme_stylebox_override("normal", sb)
	var sbh := sb.duplicate()
	sbh.border_color = Color(h.get("glow", "#ffffff"))
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var img := TextureRect.new()
	img.texture = UiKit.portrait(id)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	img.offset_left = 4
	img.offset_top = 4
	img.offset_right = -4
	img.offset_bottom = -4
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(img)
	var band := ColorRect.new()
	band.color = Color(0.05, 0.03, 0.12, 0.82)
	band.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	band.offset_top = -34
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(band)
	var l := UiKit.label(band, h.get("callsign", id), 19, UiKit.PEARL, "display", HORIZONTAL_ALIGNMENT_CENTER)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.mouse_entered.connect(func(): Audio.ui("ui_hover", -6.0))
	b.pressed.connect(func(): _pick(id, true))
	parent.add_child(b)
	return b


func _pick(id: String, by_click: bool) -> void:
	var changed := id != _picked
	_picked = id
	var h: Dictionary = HeroDB.get_hero(id)
	var cls: Dictionary = HeroDB.classes.get(h.get("className", ""), {})
	var color := Color(h.get("color", "#ffffff"))
	var glow := Color(h.get("glow", "#ffffff"))
	if by_click:
		Audio.ui("ui_select_hero")
	_stage.show_hero(id, by_click)
	_info_role.text = "%s  %s  ·  %s" % [UiKit.ROLE_ICON.get(h.get("className", ""), ""), cls.get("name", "").to_upper(), cls.get("tagline", "").to_upper()]
	_info_role.add_theme_color_override("font_color", UiKit.ROLE_COLOR.get(h.get("className", ""), UiKit.CYAN).lightened(0.3))
	_info_callsign.text = h.get("callsign", id)
	_info_callsign.add_theme_color_override("font_color", glow)
	_info_name.text = "%s  ·  %s" % [h.get("name", ""), h.get("home", "")]
	_info_quote.text = "“%s”" % h.get("quote", "")
	var st: Dictionary = h.get("stats", {})
	for s in _info_bars:
		var n := int(st.get(s, 0))
		for i in 10:
			_info_bars[s][i].color = color.lightened(0.15) if i < n else Color(1, 1, 1, 0.12)
	_info_hp.text = "%d HEALTH  ·  %.1f M/S" % [int(h.get("hp", 150)), float(h.get("speed", 6))]
	for c in _info_kit.get_children():
		c.queue_free()
	_kit_row("LMB", h.get("weapon", {}), glow)
	_kit_row("E", h.get("ability", {}), glow)
	_kit_row("Q", h.get("ultimate", {}), UiKit.GOLD)
	for cid in _cards:
		var card: Button = _cards[cid]
		var sel: bool = cid == id
		var sb: StyleBoxFlat = card.get_theme_stylebox("normal").duplicate()
		sb.border_color = Color(HeroDB.get_hero(cid).get("glow", "#ffffff")) if sel else Color(1, 1, 1, 0.15)
		sb.set_border_width_all(4 if sel else 2)
		card.add_theme_stylebox_override("normal", sb)
		card.pivot_offset = card.size / 2.0
		card.create_tween().tween_property(card, "scale", Vector2.ONE * (1.08 if sel else 1.0), 0.15)
	if changed and by_click:
		for n in [_info_callsign, _info_quote]:
			UiKit.intro(n, Vector2(20, 0), 0.0, 0.25)


func _kit_row(key: String, item: Dictionary, accent: Color) -> void:
	var row := UiKit.hbox(_info_kit, 12)
	var k := PanelContainer.new()
	var ks := StyleBoxFlat.new()
	ks.bg_color = Color(accent, 0.18)
	ks.border_color = accent
	ks.set_border_width_all(1)
	ks.set_corner_radius_all(3)
	ks.set_content_margin_all(4)
	k.add_theme_stylebox_override("panel", ks)
	k.custom_minimum_size = Vector2(52, 0)
	row.add_child(k)
	UiKit.label(k, key, 16, accent, "display", HORIZONTAL_ALIGNMENT_CENTER)
	var col := UiKit.vbox(row, 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.label(col, item.get("name", "").to_upper(), 19, UiKit.PEARL, "display_semi")
	var d := UiKit.label(col, item.get("detail", ""), 17, UiKit.QUIET, "body")
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(440, 0)


func _refresh_difficulty() -> void:
	for d in _diff_buttons:
		var b: Button = _diff_buttons[d]
		var on: bool = d == Settings.bot_difficulty
		b.add_theme_color_override("font_color", UiKit.GOLD if on else UiKit.DIM)
		b.add_theme_stylebox_override("normal", UiKit.theme().get_stylebox("hover" if on else "normal", "Button"))


func _lock_in() -> void:
	if _picked == "":
		return
	Audio.ui("ui_select_hero")
	_lock_btn.disabled = true
	_stage.show_hero(_picked, true)
	var flash := ColorRect.new()
	flash.color = Color(Color(HeroDB.get_hero(_picked).get("glow", "#ffffff")), 0.0)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 0.35, 0.12)
	tw.tween_property(flash, "color:a", 0.0, 0.5)
	tw.tween_interval(0.2)
	tw.tween_callback(func():
		flash.queue_free()
		_lock_btn.disabled = false
		play_requested.emit(_picked))
