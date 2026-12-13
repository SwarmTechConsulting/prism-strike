class_name Hud
extends CanvasLayer
## Match HUD built in code: score and clock, health, ammo, ability and ultimate meters,
## crosshair with hit and kill markers, damage flash, kill feed, scoreboard,
## hero select and results screens.

signal hero_chosen(hero_id: String)
signal restart_requested

const INK := Color("f5f3ff")
const QUIET := Color("c4b5fd")
const PANEL := Color(0.10, 0.07, 0.20, 0.82)
const BLUE := Color("4f8bff")
const RED := Color("ff5c8a")
const HEAD := Color("ffd166")
const KILL := Color("ff3d81")

var game: Node
var _score: Label
var _clock: Label
var _hero_label: Label
var _hp_bar: ProgressBar
var _hp_text: Label
var _ammo: Label
var _ability: Label
var _ult: Label
var _crosshair: Control
var _flash: ColorRect
var _feed: VBoxContainer
var _board: PanelContainer
var _board_text: Label
var _select: Control
var _results: Control
var _results_text: Label
var _hint: Label

var _hurt_dirs: Array = []  # [world position of attacker, time left]
var _hit_t := 0.0
var _hit_color := Color.WHITE
var _flash_a := 0.0


func build(p_game: Node) -> void:
	game = p_game
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_flash = ColorRect.new()
	_flash.color = Color(1, 0.2, 0.35, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_flash)

	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	root.add_child(_crosshair)

	# top centre: score and clock
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-160, 16)
	top.custom_minimum_size = Vector2(320, 0)
	root.add_child(top)
	_score = _label(top, "", 30, INK)
	_clock = _label(top, "", 18, QUIET)

	# bottom left: hero, health
	var bl := VBoxContainer.new()
	bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl.position = Vector2(32, -120)
	bl.custom_minimum_size = Vector2(320, 0)
	root.add_child(bl)
	_hero_label = _label(bl, "", 20, INK, HORIZONTAL_ALIGNMENT_LEFT)
	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(320, 18)
	_hp_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("a3e635")
	_hp_bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.15)
	_hp_bar.add_theme_stylebox_override("background", bg)
	bl.add_child(_hp_bar)
	_hp_text = _label(bl, "", 16, INK, HORIZONTAL_ALIGNMENT_LEFT)

	# bottom right: ammo, ability, ultimate
	var br := VBoxContainer.new()
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.position = Vector2(-352, -130)
	br.custom_minimum_size = Vector2(320, 0)
	root.add_child(br)
	_ammo = _label(br, "", 30, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_ability = _label(br, "", 16, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_ult = _label(br, "", 16, INK, HORIZONTAL_ALIGNMENT_RIGHT)

	# top right: kill feed
	_feed = VBoxContainer.new()
	_feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-372, 20)
	_feed.custom_minimum_size = Vector2(340, 0)
	root.add_child(_feed)

	_hint = _label(root, "", 15, QUIET)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position = Vector2(-300, -36)
	_hint.custom_minimum_size = Vector2(600, 0)

	_board = _panel(root, Vector2(560, 340))
	_board_text = _label(_board, "", 16, INK, HORIZONTAL_ALIGNMENT_LEFT)
	_board.visible = false

	_build_select(root)
	_build_results(root)
	set_in_match(false)


func _build_select(root: Control) -> void:
	_select = _panel(root, Vector2(1080, 640))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_select.add_child(box)
	_label(box, "PRISMSTRIKE  ·  GREYBOX", 26, INK)
	_label(box, "Pick a hero. You join blue with two bots against three red bots, one hero per role on each team.", 16, QUIET)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	box.add_child(grid)
	for id in HeroDB.PLAYABLE:
		var h: Dictionary = HeroDB.get_hero(id)
		var cls: Dictionary = HeroDB.classes.get(h.get("className", ""), {})
		var b := Button.new()
		b.custom_minimum_size = Vector2(330, 200)
		b.text = "%s  ·  %s\n%s\n\n%s\nE  %s\nQ  %s" % [
			h.get("callsign", id), cls.get("name", ""), h.get("name", ""), h.get("weapon", {}).get("name", ""),
			h.get("ability", {}).get("name", ""), h.get("ultimate", {}).get("name", ""),
		]
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(h.get("color", "#888888")).darkened(0.55)
		sb.border_color = Color(h.get("glow", "#ffffff"))
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(10)
		b.add_theme_stylebox_override("normal", sb)
		var sbh := sb.duplicate()
		sbh.bg_color = Color(h.get("color", "#888888")).darkened(0.3)
		b.add_theme_stylebox_override("hover", sbh)
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(func(): hero_chosen.emit(id))
		grid.add_child(b)
	_label(box, "WASD move · Shift sprint · Ctrl/C crouch or slide · Space jump · LMB fire · RMB aim · R reload · E ability · Q ultimate · Tab scores · Esc release mouse", 13, QUIET)


func _build_results(root: Control) -> void:
	_results = _panel(root, Vector2(620, 380))
	var box := VBoxContainer.new()
	_results.add_child(box)
	_results_text = _label(box, "", 18, INK, HORIZONTAL_ALIGNMENT_LEFT)
	var again := Button.new()
	again.text = "Play again"
	again.custom_minimum_size = Vector2(200, 44)
	again.pressed.connect(func(): restart_requested.emit())
	box.add_child(again)
	_results.visible = false


func set_in_match(on: bool) -> void:
	for n in [_score, _clock, _hero_label, _hp_bar, _hp_text, _ammo, _ability, _ult, _crosshair, _feed, _hint]:
		n.visible = on
	_select.visible = not on and not _results.visible


func show_results(text: String) -> void:
	set_in_match(false)
	_results_text.text = text
	_results.visible = true
	_select.visible = false


# ------------------------------------------------------------------ per frame
func update_hud(delta: float) -> void:
	_hit_t = maxf(0.0, _hit_t - delta)
	for d in _hurt_dirs:
		d[1] -= delta
	_hurt_dirs = _hurt_dirs.filter(func(d): return d[1] > 0.0)
	_flash_a = move_toward(_flash_a, 0.0, delta * 1.6)
	_flash.color.a = _flash_a
	_crosshair.queue_redraw()
	if game.state != "playing":
		return
	var p: Combatant = game.player
	var m: Dictionary = game.mode
	_score.text = "BLUE  %d   ·   %d  RED" % [game.score.blue, game.score.red]
	var t := int(ceil(game.time_left))
	_clock.text = "%s  ·  first to %d  ·  %d:%02d" % [m.get("name", ""), int(m.get("target", 25)), t / 60, t % 60]
	_hp_bar.visible = p != null
	if p == null:
		_hero_label.text = "SPECTATING"
		return
	_hero_label.text = "%s  ·  %s" % [p.hero.get("callsign", ""), p.weapon.get("name", "")]
	_hp_bar.max_value = p.max_hp
	_hp_bar.value = p.hp
	var status := ""
	if p.shield > 0.0:
		status += "   +%d shield" % int(ceil(p.shield))
	if p.slow_t > 0.0:
		status += "   SLOWED"
	if p.buff_t > 0.0 or p.aura_t > 0.0:
		status += "   ULT ACTIVE"
	_hp_text.text = ("%d / %d" % [int(ceil(p.hp)), int(p.max_hp)] + status) if p.alive else "Respawning in %.1f" % p.respawn_t
	if p.reload_t > 0.0:
		_ammo.text = "Reloading…"
	else:
		_ammo.text = "%d / %d" % [p.ammo, int(p.weapon.get("ammo", 6))]
	var ab: Dictionary = p.hero.get("ability", {})
	_ability.text = "E  %s  %s" % [ab.get("name", ""), "READY" if p.ability_cd <= 0.0 else "%.0fs" % ceil(p.ability_cd)]
	var ul: Dictionary = p.hero.get("ultimate", {})
	_ult.text = "Q  %s  %s" % [ul.get("name", ""), "READY" if p.ult_charge >= 100.0 else "%d%%" % int(p.ult_charge)]
	_ult.add_theme_color_override("font_color", HEAD if p.ult_charge >= 100.0 else INK)
	_hint.text = "Click to capture the mouse" if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED else ""
	_board.visible = Input.is_action_pressed("scoreboard")
	if _board.visible:
		_board_text.text = scoreboard_text()


func scoreboard_text() -> String:
	var lines := ["%-14s %-10s %5s %5s %7s" % ["NAME", "HERO", "K", "D", "DMG"]]
	for team in ["blue", "red"]:
		lines.append("— %s —" % team.to_upper())
		for c in game.combatants:
			if c.team == team:
				lines.append("%-14s %-10s %5d %5d %7d" % [c.display_name, c.hero.get("callsign", ""), c.kills, c.deaths, int(c.damage_dealt)])
	return "\n".join(lines)


# ------------------------------------------------------------------ events
func hit_marker(head: bool, lethal: bool) -> void:
	_hit_t = 0.18 if not lethal else 0.35
	_hit_color = KILL if lethal else (HEAD if head else Color.WHITE)


func hurt(amount: float, from: Vector3) -> void:
	_flash_a = clampf(_flash_a + amount / 160.0, 0.0, 0.35)
	_hurt_dirs.append([from, 1.0])


func feed(killer: String, killer_team: String, victim: String, victim_team: String, weapon_name: String) -> void:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", 15)
	l.text = "%s  [%s]  %s" % [killer, weapon_name, victim]
	l.add_theme_color_override("font_color", BLUE if killer_team == "blue" else RED)
	_feed.add_child(l)
	while _feed.get_child_count() > 5:
		_feed.get_child(0).queue_free()
		_feed.remove_child(_feed.get_child(0))
	get_tree().create_timer(5.0).timeout.connect(func():
		if is_instance_valid(l):
			l.queue_free())


func _draw_crosshair() -> void:
	var c := _crosshair
	var gap := 6.0
	var arm := 9.0
	var col := Color(1, 1, 1, 0.9)
	c.draw_line(Vector2(-gap - arm, 0), Vector2(-gap, 0), col, 2.0)
	c.draw_line(Vector2(gap, 0), Vector2(gap + arm, 0), col, 2.0)
	c.draw_line(Vector2(0, -gap - arm), Vector2(0, -gap), col, 2.0)
	c.draw_line(Vector2(0, gap), Vector2(0, gap + arm), col, 2.0)
	# damage direction: an arc around the crosshair pointing at each recent attacker
	var p: Combatant = game.player
	if p and p.alive:
		var fwd := -p.global_transform.basis.z
		for d in _hurt_dirs:
			var to: Vector3 = d[0] - p.global_position
			var ang := atan2(fwd.x * to.z - fwd.z * to.x, fwd.x * to.x + fwd.z * to.z)
			c.draw_arc(Vector2.ZERO, 90.0, ang - PI / 2 - 0.35, ang - PI / 2 + 0.35, 16, Color(1, 0.25, 0.4, d[1]), 5.0)
	if _hit_t > 0.0:
		var s := 14.0
		var i := 6.0
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			c.draw_line(d * i, d * s, _hit_color, 3.0)


# ------------------------------------------------------------------ helpers
func _label(parent: Node, text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if size <= 16 else TextServer.AUTOWRAP_OFF
	parent.add_child(l)
	return l


func _panel(root: Control, size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = size
	p.position = -size / 2.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.border_color = Color("a78bfa")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(24)
	p.add_theme_stylebox_override("panel", sb)
	root.add_child(p)
	return p
