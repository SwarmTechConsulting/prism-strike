class_name ResultsScreen
extends CanvasLayer
## End of match: a victory, defeat or draw banner, the final score, the MVP on a
## turntable, both team tables, and play again, change hero or main menu.

signal play_again
signal change_hero
signal main_menu

var _root: Control


func _ready() -> void:
	layer = 6
	visible = false


## `outcome` is "victory", "defeat" or "draw" from the player's side.
func show_results(game: Node, outcome: String, mvp: Combatant) -> void:
	visible = true
	if _root:
		_root.queue_free()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiKit.theme()
	add_child(_root)

	var accent: Color = {"victory": UiKit.GOLD, "defeat": UiKit.RED, "draw": UiKit.QUIET}[outcome]
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.02, 0.1, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	UiKit.vertical_shade(_root, 0.2, 0.85)

	# banner
	var banner := Control.new()
	UiKit.anchor(banner, 0.5, 0.0, Vector2(0, 40))
	_root.add_child(banner)
	var stripe := ColorRect.new()
	stripe.color = Color(accent, 0.16)
	stripe.size = Vector2(1400, 120)
	stripe.position = Vector2(-700, 0)
	banner.add_child(stripe)
	var title := UiKit.label(banner, outcome.to_upper(), 104, accent, "display", HORIZONTAL_ALIGNMENT_CENTER)
	title.size = Vector2(1000, 120)
	title.position = Vector2(-500, 2)
	title.pivot_offset = Vector2(500, 60)
	var sub := UiKit.label(banner, "", 24, UiKit.PEARL, "display_semi", HORIZONTAL_ALIGNMENT_CENTER)
	sub.size = Vector2(1000, 30)
	sub.position = Vector2(-500, 128)
	sub.text = "BLUE  %d   —   %d  RED      ·      %d:%02d PLAYED      ·      %s" % [
		game.score.blue, game.score.red, int(game.elapsed) / 60, int(game.elapsed) % 60, game.mode.get("name", "").to_upper()]
	title.scale = Vector2(1.6, 1.6)
	title.modulate.a = 0.0
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(title, "scale", Vector2.ONE, 0.6)
	tw.tween_property(title, "modulate:a", 1.0, 0.3)
	stripe.scale = Vector2(0, 1)
	stripe.pivot_offset = Vector2(700, 60)
	tw.tween_property(stripe, "scale", Vector2.ONE, 0.5)
	UiKit.intro(sub, Vector2(0, 12), 0.35)

	# MVP on the left
	var mvp_box := Control.new()
	mvp_box.position = Vector2(60, 220)
	_root.add_child(mvp_box)
	var stage := HeroStage.new(Vector2i(380, 420))
	stage.spin = false
	mvp_box.add_child(stage)
	stage.show_hero(mvp.hero.get("id", ""), true)
	var mvp_label := UiKit.label(mvp_box, "MVP", 22, UiKit.GOLD, "display")
	mvp_label.position = Vector2(20, 0)
	var mvp_name := UiKit.label(mvp_box, mvp.display_name.to_upper(), 40, UiKit.PEARL, "display")
	mvp_name.position = Vector2(20, 420)
	var mvp_stats := UiKit.label(mvp_box, "%s  ·  %d ELIMS  ·  %d DMG" % [mvp.hero.get("callsign", ""), mvp.kills, int(mvp.damage_dealt)], 19, Color(mvp.hero.get("glow", "#ffffff")), "display_semi")
	mvp_stats.position = Vector2(22, 468)
	UiKit.intro(mvp_box, Vector2(-40, 0), 0.4)

	# team tables on the right
	var tables := VBoxContainer.new()
	tables.position = Vector2(500, 230)
	tables.add_theme_constant_override("separation", 18)
	_root.add_child(tables)
	for team in ["blue", "red"]:
		_team_table(tables, game, team, mvp)
	UiKit.intro(tables, Vector2(40, 0), 0.5)

	# buttons
	var row := HBoxContainer.new()
	UiKit.anchor(row, 1.0, 1.0, Vector2(-940, -100))
	row.add_theme_constant_override("separation", 14)
	_root.add_child(row)
	UiKit.button(row, "MAIN MENU", func(): main_menu.emit(), Vector2(230, 58), 20)
	UiKit.button(row, "CHANGE HERO", func(): change_hero.emit(), Vector2(260, 58), 20)
	UiKit.button(row, "PLAY AGAIN", func(): play_again.emit(), Vector2(300, 66), 28, true)
	UiKit.intro(row, Vector2(0, 30), 0.7)


func _team_table(parent: Node, game: Node, team: String, mvp: Combatant) -> void:
	var tcol: Color = UiKit.BLUE if team == "blue" else UiKit.RED
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel(UiKit.BG, tcol, 0.0, 16))
	panel.custom_minimum_size = Vector2(1000, 0)
	parent.add_child(panel)
	var col := UiKit.vbox(panel, 6)
	var head := UiKit.hbox(col, 0)
	var tl := UiKit.label(head, "%s TEAM  ·  %d" % [team.to_upper(), game.score[team]], 22, tcol.lightened(0.2), "display")
	tl.custom_minimum_size = Vector2(500, 0)
	for h in ["ELIMS", "DEATHS", "DAMAGE", "K/D"]:
		var l := UiKit.label(head, h, 15, UiKit.DIM, "display_semi", HORIZONTAL_ALIGNMENT_RIGHT)
		l.custom_minimum_size = Vector2(110, 0)
	var rows: Array = game.combatants.filter(func(c): return c.team == team)
	rows.sort_custom(func(a, b): return a.kills > b.kills or (a.kills == b.kills and a.damage_dealt > b.damage_dealt))
	for c in rows:
		var row := UiKit.hbox(col, 0)
		var you: bool = c == game.player
		var img := TextureRect.new()
		img.texture = UiKit.portrait(c.hero.get("id", ""))
		img.custom_minimum_size = Vector2(44, 44)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		row.add_child(img)
		UiKit.spacer(row, 0, 12)
		var nm := UiKit.label(row, c.display_name.to_upper() if not you or c.display_name.to_upper() == "YOU" else "%s  (YOU)" % c.display_name.to_upper(), 21, UiKit.GOLD if you else UiKit.PEARL, "display_semi")
		nm.custom_minimum_size = Vector2(260, 0)
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var hl2 := UiKit.label(row, c.hero.get("callsign", "") + ("   ★ MVP" if c == mvp else ""), 18, Color(c.hero.get("glow", "#ffffff")), "body_bold")
		hl2.custom_minimum_size = Vector2(184, 0)
		hl2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var kd := float(c.kills) / maxf(1.0, float(c.deaths))
		for v in [str(c.kills), str(c.deaths), str(int(c.damage_dealt)), "%.2f" % kd]:
			var l := UiKit.label(row, v, 22, UiKit.INK, "display_semi", HORIZONTAL_ALIGNMENT_RIGHT)
			l.custom_minimum_size = Vector2(110, 0)
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
