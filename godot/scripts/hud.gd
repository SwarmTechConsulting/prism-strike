class_name Hud
extends CanvasLayer
## Match HUD built in code: team score and clock, hero panel with segmented
## health and shield, ammo with reload bar, radial ability and ultimate meters,
## crosshair with hit and kill markers, damage arcs and flash, low-health
## vignette, kill feed, elimination banners, death and respawn overlay,
## round-start countdown, and the Tab scoreboard.

const SEGMENT_HP := 25.0

var game: Node
var _root: Control
var _match_nodes: Array[CanvasItem] = []

var _blue_score: Label
var _red_score: Label
var _clock: Label
var _mode_label: Label
var _objective: Label
var _marker: Control
var _marker_label: Label
var _blue_bar: ColorRect
var _red_bar: ColorRect

var _portrait: TextureRect
var _callsign: Label
var _hp_num: Label
var _hp_status: Label
var _hp_draw: Control

var _ammo: Label
var _ammo_max: Label
var _weapon: Label
var _reload_bar: ColorRect

var _meters: Control

var _crosshair: Control
var _flash: ColorRect
var _vignette: TextureRect
var _feed: VBoxContainer
var _banner: VBoxContainer
var _board: PanelContainer
var _board_grid: GridContainer
var _board_t := 0.0
var _hint: Label
var _death: Control
var _death_by: Label
var _death_hero: Label
var _death_timer: Label
var _death_bar: ColorRect
var _countdown: Label

var _hurt_dirs: Array = []  # [world position of attacker, time left, colour]
var _hurt_by := ""  # "BULWARK · BREACH SCATTERGUN": who hit you last and with what
var _hurt_by_color := Color.WHITE
var _hurt_by_t := 0.0
var _threats := {}  # kind -> [world position, time left]: drones, turrets, orbs and mines aimed at you
var _obj_badge: Control
var _obj_state := {}
var _hit_t := 0.0
var _hit_color := Color.WHITE
var _hit_max := 0.2
var _hit_size := 0.0
var _gap_shown := 6.0
var _flash_a := 0.0
var _ult_was_ready := false
var _streak := 0
var _streak_t := 0.0
var _shown_hp := 0.0


func build(p_game: Node) -> void:
	game = p_game
	layer = 2
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiKit.theme()
	add_child(_root)

	_vignette = TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.1, 0.25, 0.0))
	g.add_point(0.55, Color(1, 0.1, 0.25, 0.0))
	g.set_color(g.get_point_count() - 1, Color(0.8, 0.0, 0.15, 0.85))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 1.05)
	_vignette.texture = gt
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	_root.add_child(_vignette)

	_flash = ColorRect.new()
	_flash.color = Color(1, 0.2, 0.35, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash)

	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	_root.add_child(_crosshair)
	_match_nodes.append(_crosshair)

	_build_score()
	_build_hero_panel()
	_build_ammo()
	_build_meters()
	_build_feed()
	_build_banner()
	_build_board()
	_build_death()

	_hint = UiKit.label(_root, "", 18, UiKit.QUIET, "body_bold", HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.anchor(_hint, 0.5, 0.5, Vector2(-300, 60))
	_hint.custom_minimum_size = Vector2(600, 0)
	_match_nodes.append(_hint)

	_countdown = UiKit.label(_root, "", 160, UiKit.PEARL, "display", HORIZONTAL_ALIGNMENT_CENTER)
	_countdown.size = Vector2(800, 200)
	UiKit.anchor(_countdown, 0.5, 0.5, Vector2(-400, -230))
	_countdown.pivot_offset = Vector2(400, 100)
	_countdown.visible = false
	set_in_match(false)


# ------------------------------------------------------------------ layout
func _build_score() -> void:
	var top := Control.new()
	UiKit.anchor(top, 0.5, 0.0, Vector2(0, 18))
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top)
	_match_nodes.append(top)
	var blue := _score_box(top, UiKit.BLUE, Vector2(-230, 0))
	_blue_score = blue[0]
	_blue_bar = blue[1]
	var red := _score_box(top, UiKit.RED, Vector2(110, 0))
	_red_score = red[0]
	_red_bar = red[1]
	var mid := PanelContainer.new()
	mid.add_theme_stylebox_override("panel", UiKit.panel(UiKit.BG, Color(0, 0, 0, 0), 0.0, 6))
	mid.position = Vector2(-100, 0)
	mid.custom_minimum_size = Vector2(200, 64)
	top.add_child(mid)
	var mv := UiKit.vbox(mid, -4)
	_clock = UiKit.label(mv, "5:00", 34, UiKit.PEARL, "display", HORIZONTAL_ALIGNMENT_CENTER)
	_mode_label = UiKit.label(mv, "", 13, UiKit.QUIET, "display_semi", HORIZONTAL_ALIGNMENT_CENTER)
	# objective line (zone, core or round state) under the score
	_objective = UiKit.label(top, "", 18, UiKit.PEARL, "display_semi", HORIZONTAL_ALIGNMENT_CENTER)
	_objective.position = Vector2(-360, 84)
	_objective.custom_minimum_size = Vector2(720, 0)
	_objective.add_theme_constant_override("outline_size", 8)
	_objective.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.1, 0.85))
	# objective state badge between the scores: shape + colour + capture progress
	_obj_badge = Control.new()
	_obj_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_badge.position = Vector2(0, 132)
	_obj_badge.draw.connect(_draw_obj_badge)
	top.add_child(_obj_badge)
	# on-screen marker over the objective, clamped to the screen edge when it is off screen
	_marker = Control.new()
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.visible = false
	_root.add_child(_marker)
	_marker_label = UiKit.label(_marker, "◆", 26, UiKit.CYAN, "display", HORIZONTAL_ALIGNMENT_CENTER)
	_marker_label.position = Vector2(-60, -22)
	_marker_label.custom_minimum_size = Vector2(120, 0)
	_marker_label.add_theme_constant_override("outline_size", 8)
	_marker_label.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.1, 0.85))


func _score_box(parent: Control, color: Color, pos: Vector2) -> Array:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color, 0.82)
	sb.skew = Vector2(UiKit.SKEW, 0)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(4)
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.custom_minimum_size = Vector2(120, 64)
	parent.add_child(p)
	var l := UiKit.label(p, "0", 42, Color.WHITE, "display", HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.15)
	track.position = pos + Vector2(6, 70)
	track.size = Vector2(110, 5)
	parent.add_child(track)
	var bar := ColorRect.new()
	bar.color = color.lightened(0.3)
	bar.size = Vector2(0, 5)
	track.add_child(bar)
	return [l, bar]


func _build_hero_panel() -> void:
	var box := Control.new()
	UiKit.anchor(box, 0.0, 1.0, Vector2(40, -150))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	_match_nodes.append(box)
	var frame := Panel.new()
	frame.size = Vector2(104, 118)
	var fs := UiKit.panel(Color(0.08, 0.06, 0.18, 0.7), Color(0, 0, 0, 0), UiKit.SKEW * 0.5, 0)
	frame.add_theme_stylebox_override("panel", fs)
	box.add_child(frame)
	_portrait = TextureRect.new()
	_portrait.position = Vector2(8, 6)
	_portrait.size = Vector2(92, 106)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	box.add_child(_portrait)
	_callsign = UiKit.label(box, "", 24, UiKit.PEARL, "display")
	_callsign.position = Vector2(124, 0)
	_hp_num = UiKit.label(box, "", 46, UiKit.PEARL, "display")
	_hp_num.position = Vector2(122, 24)
	_hp_status = UiKit.label(box, "", 17, UiKit.CYAN, "display_semi")
	_hp_status.position = Vector2(250, 44)
	_hp_draw = Control.new()
	_hp_draw.position = Vector2(124, 88)
	_hp_draw.size = Vector2(340, 22)
	_hp_draw.draw.connect(_draw_health)
	box.add_child(_hp_draw)


func _build_ammo() -> void:
	var box := Control.new()
	UiKit.anchor(box, 1.0, 1.0, Vector2(-360, -150))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	_match_nodes.append(box)
	var row := HBoxContainer.new()
	row.position = Vector2(0, 10)
	row.size = Vector2(320, 70)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	_ammo = UiKit.label(row, "0", 62, UiKit.PEARL, "display", HORIZONTAL_ALIGNMENT_RIGHT)
	_ammo_max = UiKit.label(row, "/ 0", 26, UiKit.QUIET, "display_semi")
	_ammo_max.size_flags_vertical = Control.SIZE_SHRINK_END
	_weapon = UiKit.label(box, "", 18, UiKit.QUIET, "display_semi", HORIZONTAL_ALIGNMENT_RIGHT)
	_weapon.position = Vector2(0, 88)
	_weapon.size = Vector2(320, 24)
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.12)
	track.position = Vector2(80, 118)
	track.size = Vector2(240, 4)
	box.add_child(track)
	_reload_bar = ColorRect.new()
	_reload_bar.color = UiKit.CYAN
	_reload_bar.size = Vector2(0, 4)
	track.add_child(_reload_bar)


func _build_meters() -> void:
	_meters = Control.new()
	UiKit.anchor(_meters, 0.5, 1.0, Vector2(0, -78))
	_meters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meters.draw.connect(_draw_meters)
	_root.add_child(_meters)
	_match_nodes.append(_meters)


func _build_feed() -> void:
	_feed = VBoxContainer.new()
	UiKit.anchor(_feed, 1.0, 0.0, Vector2(-500, 20))
	_feed.custom_minimum_size = Vector2(470, 0)
	_feed.add_theme_constant_override("separation", 6)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_feed)
	_match_nodes.append(_feed)


func _build_banner() -> void:
	_banner = VBoxContainer.new()
	UiKit.anchor(_banner, 0.5, 0.5, Vector2(-400, 110))
	_banner.custom_minimum_size = Vector2(800, 0)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_constant_override("separation", 0)
	_root.add_child(_banner)
	_match_nodes.append(_banner)


func _build_board() -> void:
	_board = PanelContainer.new()
	UiKit.anchor(_board, 0.5, 0.5, Vector2(-460, -260))
	_board.custom_minimum_size = Vector2(920, 0)
	_board.add_theme_stylebox_override("panel", UiKit.panel(UiKit.BG, UiKit.VIOLET, 0.0, 24))
	_root.add_child(_board)
	var col := UiKit.vbox(_board, 10)
	UiKit.label(col, "SCOREBOARD", 26, UiKit.PEARL, "display")
	_board_grid = GridContainer.new()
	_board_grid.columns = 6
	_board_grid.add_theme_constant_override("h_separation", 26)
	_board_grid.add_theme_constant_override("v_separation", 6)
	col.add_child(_board_grid)
	_board.visible = false


func _build_death() -> void:
	_death = Control.new()
	_death.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death.visible = false
	_root.add_child(_death)
	UiKit.vertical_shade(_death, 0.0, 0.6)
	var box := VBoxContainer.new()
	UiKit.anchor(box, 0.5, 1.0, Vector2(-300, -300))
	box.custom_minimum_size = Vector2(600, 0)
	box.add_theme_constant_override("separation", 2)
	_death.add_child(box)
	UiKit.label(box, "ELIMINATED BY", 18, UiKit.RED.lightened(0.2), "display_semi", HORIZONTAL_ALIGNMENT_CENTER)
	_death_by = UiKit.label(box, "", 48, UiKit.PEARL, "display", HORIZONTAL_ALIGNMENT_CENTER)
	_death_hero = UiKit.label(box, "", 18, UiKit.QUIET, "display_semi", HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.spacer(box, 16)
	_death_timer = UiKit.label(box, "", 20, UiKit.INK, "display_semi", HORIZONTAL_ALIGNMENT_CENTER)
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.15)
	track.custom_minimum_size = Vector2(600, 4)
	box.add_child(track)
	_death_bar = ColorRect.new()
	_death_bar.color = UiKit.CYAN
	_death_bar.size = Vector2(0, 4)
	track.add_child(_death_bar)


func set_in_match(on: bool) -> void:
	for n in _match_nodes:
		n.visible = on
	if not on:
		_board.visible = false
		if _marker:
			_marker.visible = false
		_death.visible = false
		_countdown.visible = false
	elif game and game.player:
		var h: Dictionary = game.player.hero
		_portrait.texture = UiKit.portrait(h.get("id", ""))
		_callsign.text = h.get("callsign", "")
		_callsign.add_theme_color_override("font_color", Color(h.get("glow", "#ffffff")))
		_weapon.text = h.get("weapon", {}).get("name", "").to_upper()
		_mode_label.text = game.rules.label() if game.rules else game.mode.get("name", "").to_upper()
		_shown_hp = game.player.hp


# ------------------------------------------------------------------ per frame
func update_hud(delta: float) -> void:
	_hit_t = maxf(0.0, _hit_t - delta)
	_streak_t = maxf(0.0, _streak_t - delta)
	if _streak_t <= 0.0:
		_streak = 0
	for d in _hurt_dirs:
		d[1] -= delta
	_hurt_dirs = _hurt_dirs.filter(func(d): return d[1] > 0.0)
	_hurt_by_t = maxf(0.0, _hurt_by_t - delta)
	for k in _threats.keys():
		_threats[k][1] -= delta
		if _threats[k][1] <= 0.0:
			_threats.erase(k)
	if game.player and game.player.alive and game.in_warning_zone(game.player.global_position):
		threat("METEOR", game.player.global_position)
	_flash_a = move_toward(_flash_a, 0.0, delta * 1.6)
	_flash.color.a = _flash_a
	_crosshair.queue_redraw()
	if game.state != "playing" and game.state != "countdown":
		return
	var m: Dictionary = game.mode
	var target := float(m.get("target", 25))
	_blue_score.text = str(game.score.blue)
	_red_score.text = str(game.score.red)
	_blue_bar.size.x = 110.0 * minf(1.0, game.score.blue / target)
	_red_bar.size.x = 110.0 * minf(1.0, game.score.red / target)
	var t := int(ceil(game.time_left))
	_clock.text = "%d:%02d" % [t / 60, t % 60]
	_clock.add_theme_color_override("font_color", UiKit.RED if t <= 30 else UiKit.PEARL)
	_update_objective()

	_board_t -= delta
	_board.visible = Input.is_action_pressed("scoreboard")
	if _board.visible and _board_t <= 0.0:
		_board_t = 0.25
		_fill_board()

	var p: Combatant = game.player
	if p == null:
		return
	_shown_hp = move_toward(_shown_hp, p.hp, delta * 220.0) if _shown_hp > p.hp else p.hp
	_hp_num.text = str(int(ceil(p.hp)))
	var status := []
	if p.shield > 0.0:
		status.append("+%d SHIELD" % int(ceil(p.shield)))
	if p.slow_t > 0.0:
		status.append("SLOWED")
	if p.buff_t > 0.0 or p.aura_t > 0.0:
		status.append("ULT ACTIVE")
	_hp_status.text = "   ".join(status)
	_hp_draw.queue_redraw()
	_vignette.modulate.a = lerpf(_vignette.modulate.a, clampf((0.4 - p.hp / p.max_hp) / 0.4, 0.0, 1.0) * 0.9 if p.alive else 0.0, 1.0 - exp(-6.0 * delta))

	var max_ammo := int(p.weapon.get("ammo", 6))
	_ammo.text = str(p.ammo)
	_ammo_max.text = "/ %d" % max_ammo
	_ammo.add_theme_color_override("font_color", UiKit.RED if p.ammo <= max(1, max_ammo / 4) else UiKit.PEARL)
	if p.reload_t > 0.0:
		_reload_bar.size.x = 240.0 * (1.0 - p.reload_t / float(p.weapon.get("reload", 1.5)))
		_weapon.text = "RELOADING"
	else:
		_reload_bar.size.x = 0.0
		_weapon.text = p.weapon.get("name", "").to_upper()
	_meters.queue_redraw()

	var ready := p.ult_charge >= 100.0
	if ready and not _ult_was_ready:
		banner("ULTIMATE READY", "PRESS Q", UiKit.GOLD)
		Audio.sfx2d("ult_ready", -2.0)
	_ult_was_ready = ready

	_death.visible = not p.alive and game.state == "playing"
	if _death.visible:
		var rt: float = game.rules.respawn_time if game.rules else Combatant.RESPAWN_TIME
		_death_timer.text = game.rules.death_text(p) if game.rules else "RESPAWNING IN %.1f" % maxf(0.0, p.respawn_t)
		_death_bar.size.x = 600.0 * (1.0 - clampf(p.respawn_t / rt, 0.0, 1.0)) if rt > 0.0 else 0.0
	_hint.text = "Click to capture the mouse  ·  Esc for menu" if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and p.alive else ""


func _update_objective() -> void:
	var my_team: String = game.player.team if game.player else "blue"
	var st: Dictionary = game.rules.status(my_team) if game.rules else {}
	_objective.text = st.get("text", "")
	_objective.add_theme_color_override("font_color", st.get("color", UiKit.PEARL))
	_obj_state = st
	_obj_badge.queue_redraw()
	var at: Vector3 = game.rules.marker() if game.rules else Vector3.INF
	var cam := get_viewport().get_camera_3d()
	_marker.visible = at != Vector3.INF and cam != null and game.state == "playing"
	if not _marker.visible:
		return
	var vp := get_viewport().get_visible_rect().size
	var behind := cam.is_position_behind(at)
	var pos := cam.unproject_position(at)
	if behind:
		pos = vp - pos  # mirror, so the marker points the right way round
	var margin := Vector2(60, 70)
	var clamped := pos.clamp(margin, vp - margin)
	if behind:
		clamped.y = vp.y - margin.y
	_marker.position = clamped
	var d := int(cam.global_position.distance_to(at))
	_marker_label.text = "%s\n%d M" % [{"friendly": "OURS", "enemy": "THEIRS", "contested": "CONTESTED"}.get(st.get("state", ""), "◆"), d]
	_marker_label.add_theme_color_override("font_color", st.get("color", UiKit.CYAN))
	_marker_label.add_theme_font_size_override("font_size", 20)


func _fill_board() -> void:
	for c in _board_grid.get_children():
		c.queue_free()
	for h in ["", "PLAYER", "HERO", "ELIMS", "DEATHS", "DAMAGE"]:
		UiKit.label(_board_grid, h, 15, UiKit.DIM, "display_semi")
	for team in ["blue", "red"]:
		for c in game.combatants:
			if c.team != team:
				continue
			var tc: Color = UiKit.BLUE if team == "blue" else UiKit.RED
			var dot := ColorRect.new()
			dot.color = tc
			dot.custom_minimum_size = Vector2(6, 26)
			_board_grid.add_child(dot)
			UiKit.label(_board_grid, c.display_name.to_upper() + ("" if c.alive else "  ✕"), 21, UiKit.GOLD if c == game.player else UiKit.PEARL, "display_semi").custom_minimum_size = Vector2(240, 0)
			UiKit.label(_board_grid, c.hero.get("callsign", ""), 19, Color(c.hero.get("glow", "#ffffff")), "body_bold").custom_minimum_size = Vector2(170, 0)
			for v in [c.kills, c.deaths, int(c.damage_dealt)]:
				UiKit.label(_board_grid, str(v), 21, UiKit.INK, "display_semi").custom_minimum_size = Vector2(90, 0)


# ------------------------------------------------------------------ drawing
func _draw_health() -> void:
	var p: Combatant = game.player
	if p == null:
		return
	var c := _hp_draw
	var w := c.size.x
	var h := c.size.y
	var total := p.max_hp + p.shield
	var segs := int(ceil(total / SEGMENT_HP))
	var gap := 3.0
	var seg_w := (w - gap * (segs - 1)) / segs
	var low := p.hp / p.max_hp < 0.35
	for i in segs:
		var lo := i * SEGMENT_HP
		var x := i * (seg_w + gap)
		var r := Rect2(x, 0, seg_w, h)
		c.draw_rect(r, Color(1, 1, 1, 0.12))
		# delayed "chip" damage shows briefly in white
		var chip := clampf((_shown_hp - lo) / SEGMENT_HP, 0.0, 1.0)
		if chip > 0.0:
			c.draw_rect(Rect2(x, 0, seg_w * chip, h), Color(1, 1, 1, 0.75))
		var fill := clampf((p.hp - lo) / SEGMENT_HP, 0.0, 1.0)
		if fill > 0.0:
			c.draw_rect(Rect2(x, 0, seg_w * fill, h), Color("ff5c7a") if low else Color("f5f3ff"))
		var sh := clampf((p.hp + p.shield - lo) / SEGMENT_HP, 0.0, 1.0) - fill
		if sh > 0.0 and lo >= p.hp - SEGMENT_HP:
			c.draw_rect(Rect2(x + seg_w * fill, 0, seg_w * sh, h), UiKit.CYAN)
		c.draw_rect(Rect2(x, h - 3, seg_w, 3), Color(0, 0, 0, 0.25))


func _draw_meters() -> void:
	var p: Combatant = game.player
	if p == null:
		return
	var c := _meters
	var glow := Color(p.hero.get("glow", "#ffffff"))
	# ability, left of centre
	var ab: Dictionary = p.hero.get("ability", {})
	var cd := float(ab.get("cooldown", 10))
	var ab_ready := p.ability_cd <= 0.0
	_radial(c, Vector2(-120, 0), 34.0, 1.0 - p.ability_cd / cd if not ab_ready else 1.0, glow if ab_ready else UiKit.QUIET, "E", "" if ab_ready else str(int(ceil(p.ability_cd))))
	# ultimate, centre and bigger, pulsing when ready
	var charge := p.ult_charge / 100.0
	var pulse := 1.0 + (0.06 * sin(Time.get_ticks_msec() / 120.0) if charge >= 1.0 else 0.0)
	_radial(c, Vector2(0, -6), 46.0 * pulse, charge, UiKit.GOLD if charge >= 1.0 else glow, "Q", "%d%%" % int(p.ult_charge) if charge < 1.0 else "READY")
	# names under them
	var f := UiKit.font("display_semi")
	c.draw_string(f, Vector2(-190, 56), ab.get("name", "").to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 140, 13, UiKit.QUIET)
	c.draw_string(f, Vector2(-80, 62), p.hero.get("ultimate", {}).get("name", "").to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 160, 13, UiKit.GOLD if charge >= 1.0 else UiKit.QUIET)


func _radial(c: Control, at: Vector2, r: float, frac: float, color: Color, key: String, text: String) -> void:
	c.draw_circle(at, r, Color(0.06, 0.04, 0.14, 0.75))
	c.draw_arc(at, r - 3, 0, TAU, 48, Color(1, 1, 1, 0.12), 5.0, true)
	if frac > 0.0:
		c.draw_arc(at, r - 3, -PI / 2, -PI / 2 + TAU * clampf(frac, 0.0, 1.0), 48, color, 5.0, true)
	var f := UiKit.font("display")
	var fs := int(r * 0.62)
	c.draw_string(f, at + Vector2(-r, fs * 0.15), key if text == "" else text, HORIZONTAL_ALIGNMENT_CENTER, r * 2, fs if text == "" or text.length() <= 2 else int(fs * 0.62), color if text == "" else UiKit.PEARL)
	if text != "":
		c.draw_string(f, at + Vector2(-r, -r * 0.42), key, HORIZONTAL_ALIGNMENT_CENTER, r * 2, int(fs * 0.45), color)


func _draw_crosshair() -> void:
	var c := _crosshair
	if game.state != "playing" or (game.player and not game.player.alive):
		return
	var gap := 6.0
	var arm := 9.0
	var col := Settings.crosshair()
	var shadow := Color(0, 0, 0, 0.5)
	var pl: Player = game.player
	if pl and pl.camera:
		# the gap shows the real spread: it opens while firing, moving or jumping
		var px_per := (get_viewport().get_visible_rect().size.y * 0.5) / tan(deg_to_rad(pl.camera.fov) * 0.5)
		_gap_shown = lerpf(_gap_shown, clampf(4.0 + pl.current_spread() * px_per, 4.0, 90.0), 0.35)
		gap = _gap_shown
		if pl.aiming and pl.weapon.get("zoom", false) and pl.camera.fov < Settings.fov * 0.6:
			_draw_scope(c)
			return
	for seg in [[Vector2(-gap - arm, 0), Vector2(-gap, 0)], [Vector2(gap, 0), Vector2(gap + arm, 0)], [Vector2(0, -gap - arm), Vector2(0, -gap)], [Vector2(0, gap), Vector2(0, gap + arm)]]:
		c.draw_line(seg[0] + Vector2(1, 1), seg[1] + Vector2(1, 1), shadow, 2.0)
		c.draw_line(seg[0], seg[1], col, 2.0)
	c.draw_circle(Vector2.ZERO, 1.5, col)
	# damage direction: an arc around the crosshair pointing at each recent attacker
	var p: Combatant = game.player
	if p and p.alive:
		var fwd := -p.global_transform.basis.z
		for d in _hurt_dirs:
			var to: Vector3 = d[0] - p.global_position
			var ang := atan2(fwd.x * to.z - fwd.z * to.x, fwd.x * to.x + fwd.z * to.z)
			c.draw_arc(Vector2.ZERO, 110.0, ang - PI / 2 - 0.3, ang - PI / 2 + 0.3, 20, Color(1, 0.25, 0.4, d[1] * 0.9), 7.0, true)
			# a small tick in the attacker's hero colour on the outside of the arc
			var tip := Vector2(cos(ang - PI / 2), sin(ang - PI / 2))
			c.draw_line(tip * 118.0, tip * 132.0, Color(d[2] if d.size() > 2 else Color.WHITE, d[1]), 5.0, true)
		if _hurt_by_t > 0.0:
			var fb := UiKit.font("display_semi")
			var a := minf(1.0, _hurt_by_t * 2.0)
			c.draw_string_outline(fb, Vector2(-220, 168), _hurt_by, HORIZONTAL_ALIGNMENT_CENTER, 440, 17, 6, Color(0.04, 0.02, 0.1, 0.8 * a))
			c.draw_string(fb, Vector2(-220, 168), _hurt_by, HORIZONTAL_ALIGNMENT_CENTER, 440, 17, Color(_hurt_by_color, a))
		_draw_threats(c, p, fwd)
	_draw_hit_marker(c)


func _draw_hit_marker(c: Control) -> void:
	if _hit_t <= 0.0:
		return
	# pops out then settles; bigger for heavier hits, a red X for a kill
	var age := _hit_max - _hit_t
	var pop := 1.0 + 0.5 * exp(-age * 30.0)
	var s := (16.0 if _hit_color != Color.WHITE else 12.0 + _hit_size * 6.0) * pop
	var i := 5.0 + 2.0 * pop
	var a := minf(1.0, _hit_t * 6.0)
	var w := 4.0 if _hit_color == UiKit.RED else 3.0
	for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		c.draw_line(d * i + Vector2(1, 1), d * s + Vector2(1, 1), Color(0, 0, 0, 0.45 * a), w + 1.0, true)
		c.draw_line(d * i, d * s, Color(_hit_color, a), w, true)


## Longview Rail scope: dark ring, fine cross and a charge arc.
func _draw_scope(c: Control) -> void:
	var vp := get_viewport().get_visible_rect().size
	var r := vp.y * 0.42
	var dark := Color(0.02, 0.01, 0.05, 0.92)
	# mask outside the lens
	c.draw_arc(Vector2.ZERO, r + vp.x * 0.5, 0, TAU, 96, dark, vp.x, false)
	c.draw_arc(Vector2.ZERO, r, 0, TAU, 128, Color(0.7, 0.6, 1.0, 0.8), 3.0, true)
	var line := Color(1, 1, 1, 0.75)
	c.draw_line(Vector2(-r, 0), Vector2(-14, 0), line, 1.5)
	c.draw_line(Vector2(14, 0), Vector2(r, 0), line, 1.5)
	c.draw_line(Vector2(0, 14), Vector2(0, r), line, 1.5)
	c.draw_line(Vector2(0, -r), Vector2(0, -14), line, 1.0)
	for k in range(1, 5):
		c.draw_line(Vector2(-6, 30.0 * k), Vector2(6, 30.0 * k), line, 1.0)
	c.draw_circle(Vector2.ZERO, 2.0, Settings.crosshair())
	var p: Combatant = game.player
	var cd := float(p.weapon.get("cooldown", 1.0))
	var ready := 1.0 - clampf(p.fire_cd / maxf(cd, 0.01), 0.0, 1.0)
	c.draw_arc(Vector2.ZERO, r - 14.0, -PI / 2, -PI / 2 + TAU * ready, 64, Color(UiKit.CYAN, 0.8), 4.0, true)
	_draw_hit_marker(c)


# ------------------------------------------------------------------ events
func hit_marker(head: bool, lethal: bool, amount := 10.0) -> void:
	_hit_t = 0.2 if not lethal else 0.4
	_hit_max = _hit_t
	_hit_size = clampf(amount / 40.0, 0.0, 1.0)
	_hit_color = UiKit.RED if lethal else (UiKit.GOLD if head else Color.WHITE)


## `who` and `what` name the attacker and the weapon or ability ("" when unknown).
func hurt(amount: float, from: Vector3, who := "", what := "", color := Color.WHITE) -> void:
	_flash_a = clampf(_flash_a + amount / 200.0, 0.0, 0.3)
	_hurt_dirs.append([from, 1.0, color])
	if who != "":
		_hurt_by = who if what == "" else "%s  ·  %s" % [who, what]
		_hurt_by_color = color
		_hurt_by_t = 1.6


## Something is aimed at the local player: call every frame while it lasts.
## kind: DRONE, TURRET, SEEKER ORB, MINE, METEOR.
func threat(kind: String, at: Vector3) -> void:
	_threats[kind] = [at, 0.2]


const THREAT_TEXT := {"DRONE": "DRONE LOCKED ON", "TURRET": "TURRET LOCKED ON", "SEEKER ORB": "SEEKER ORB HOMING", "MINE": "MINE NEARBY", "METEOR": "METEOR INCOMING · MOVE"}


func _draw_threats(c: Control, p: Combatant, fwd: Vector3) -> void:
	if _threats.is_empty():
		return
	var amber := Color("ffb347")
	var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() / 70.0)
	var lines: Array[String] = []
	for k in _threats:
		lines.append(THREAT_TEXT.get(k, k))
		if k == "METEOR":
			continue
		var to: Vector3 = _threats[k][0] - p.global_position
		var ang := atan2(fwd.x * to.z - fwd.z * to.x, fwd.x * to.x + fwd.z * to.z) - PI / 2
		var dir := Vector2(cos(ang), sin(ang))
		var side := Vector2(-dir.y, dir.x)
		var tip := dir * 150.0
		c.draw_colored_polygon(PackedVector2Array([tip + dir * 14.0, tip + side * 9.0, tip - side * 9.0]), Color(amber, pulse))
	var f := UiKit.font("display")
	var text := "⚠ " + "   ·   ".join(lines)
	c.draw_string_outline(f, Vector2(-300, -150), text, HORIZONTAL_ALIGNMENT_CENTER, 600, 20, 7, Color(0.04, 0.02, 0.1, 0.85))
	c.draw_string(f, Vector2(-300, -150), text, HORIZONTAL_ALIGNMENT_CENTER, 600, 20, Color(amber, pulse))


## Objective badge: one shape per state, so control reads without the text.
##   neutral: hollow ring   friendly: filled circle   enemy: filled triangle
##   contested: flashing amber crossed diamond. The outer arc is capture progress.
func _draw_obj_badge() -> void:
	var st := _obj_state
	if not st.has("state") or game.state != "playing":
		return
	var c := _obj_badge
	var col: Color = st.get("color", UiKit.PEARL)
	var r := 15.0
	c.draw_circle(Vector2.ZERO, r + 9.0, Color(0.06, 0.04, 0.14, 0.7))
	match st.state:
		"neutral":
			c.draw_arc(Vector2.ZERO, r * 0.75, 0, TAU, 32, Color("e8e2ff"), 3.5, true)
		"friendly":
			c.draw_circle(Vector2.ZERO, r * 0.8, col)
		"enemy":
			c.draw_colored_polygon(PackedVector2Array([Vector2(0, -r), Vector2(r * 0.95, r * 0.7), Vector2(-r * 0.95, r * 0.7)]), col)
		"contested":
			var on := fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.3
			var amber := Color("ffd166") if on else Color("ff8a3d")
			c.draw_colored_polygon(PackedVector2Array([Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)]), amber)
			c.draw_line(Vector2(-5, -5), Vector2(5, 5), Color(0.1, 0.05, 0.15), 3.0, true)
			c.draw_line(Vector2(-5, 5), Vector2(5, -5), Color(0.1, 0.05, 0.15), 3.0, true)
	var prog: float = st.get("progress", 0.0)
	if prog > 0.01 and st.get("capturing", "") != "":
		var cc: Color = UiKit.BLUE if st.capturing == "blue" else UiKit.RED
		c.draw_arc(Vector2.ZERO, r + 6.0, -PI / 2, -PI / 2 + TAU * prog, 40, cc, 4.0, true)


## Kill feed row. Rows the player is part of get a gold edge.
func feed(killer: Combatant, victim: Combatant, weapon_name: String, head: bool) -> void:
	var involved: bool = game.player != null and (killer == game.player or victim == game.player)
	var row := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.04, 0.14, 0.78)
	sb.skew = Vector2(UiKit.SKEW, 0)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	if involved:
		sb.border_color = UiKit.GOLD
		sb.set_border_width_all(2)
	row.add_theme_stylebox_override("panel", sb)
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	var h := UiKit.hbox(row, 10)
	if killer and killer != victim:
		var kc: Color = UiKit.BLUE if killer.team == "blue" else UiKit.RED
		UiKit.label(h, killer.display_name.to_upper(), 19, kc.lightened(0.25), "display_semi")
		UiKit.label(h, "[%s]" % killer.hero.get("callsign", ""), 14, Color(killer.hero.get("glow", "#ffffff")), "body_bold").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var chip := UiKit.label(h, "%s%s" % ["◎ " if head else "", weapon_name.to_upper()], 14, UiKit.GOLD if head else UiKit.QUIET, "body_bold")
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var vc: Color = UiKit.BLUE if victim.team == "blue" else UiKit.RED
	UiKit.label(h, victim.display_name.to_upper(), 19, vc.lightened(0.25), "display_semi")
	_feed.add_child(row)
	row.modulate.a = 0.0
	var tw := row.create_tween()
	tw.tween_property(row, "modulate:a", 1.0, 0.15)
	tw.tween_interval(6.0)
	tw.tween_property(row, "modulate:a", 0.0, 0.4)
	tw.tween_callback(row.queue_free)
	while _feed.get_child_count() > 6:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()


## The player got an elimination: name banner and multi-kill callouts.
func elimination(victim: Combatant, head: bool) -> void:
	_streak = _streak + 1 if _streak_t > 0.0 else 1
	_streak_t = 4.0
	var callout: String = ["", "", "DOUBLE ELIM", "TRIPLE ELIM", "QUAD ELIM"][_streak] if _streak <= 4 else "UNSTOPPABLE"
	if callout != "":
		Audio.sfx2d("streak", -3.0)
	banner("ELIMINATED  " + victim.display_name.to_upper(), callout if callout != "" else ("HEADSHOT" if head else ""), UiKit.RED if callout == "" else UiKit.GOLD)


func banner(text: String, sub: String, color: Color) -> void:
	for c in _banner.get_children():
		c.queue_free()
	var l := UiKit.label(_banner, text, 30, color, "display", HORIZONTAL_ALIGNMENT_CENTER)
	l.pivot_offset = Vector2(400, 20)
	if sub != "":
		UiKit.label(_banner, sub, 18, UiKit.PEARL, "display_semi", HORIZONTAL_ALIGNMENT_CENTER)
	_banner.modulate.a = 1.0
	l.scale = Vector2(1.35, 1.35)
	var tw := _banner.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.6)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.4)


func show_death(killer: Combatant) -> void:
	if killer and killer != game.player:
		_death_by.text = killer.display_name.to_upper()
		_death_by.add_theme_color_override("font_color", (UiKit.BLUE if killer.team == "blue" else UiKit.RED).lightened(0.3))
		_death_hero.text = "%s  ·  %s" % [killer.hero.get("callsign", ""), killer.weapon.get("name", "").to_upper()]
	else:
		_death_by.text = "THE DROP"
		_death_hero.text = "WATCH YOUR STEP"
	_streak = 0


## Round start: 3, 2, 1, FIGHT.
func countdown(n: int) -> void:
	_countdown.visible = true
	_countdown.text = str(n) if n > 0 else "FIGHT"
	_countdown.add_theme_color_override("font_color", UiKit.GOLD if n <= 0 else UiKit.PEARL)
	_countdown.scale = Vector2(1.6, 1.6)
	_countdown.modulate.a = 1.0
	var tw := _countdown.create_tween().set_parallel(true)
	tw.tween_property(_countdown, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(_countdown, "modulate:a", 0.0, 0.3).set_delay(0.65)
	if n <= 0:
		tw.chain().tween_callback(func(): _countdown.visible = false)
	Audio.ui("countdown_go" if n <= 0 else "countdown")
