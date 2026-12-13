extends Node3D
## Phase 0 match: one player (blue) with two bot allies against three red bots,
## Respawn Clash rules from data/modes.json. Also runs headless as an all-bot
## smoke test:  godot --headless --path godot -- --autotest --seconds=90

const BOT_NAMES := ["Vex", "Juno", "Halo", "Rook", "Pixel", "Tamsin", "Orbit", "Cobalt"]
const HEALTH_PACK_HEAL := 75.0
const HEALTH_PACK_RESPAWN := 15.0

var state := "select"  # select | playing | ended
var mode: Dictionary
var combatants: Array[Combatant] = []
var player: Player
var score := {"blue": 0, "red": 0}
var time_left := 0.0
var elapsed := 0.0
var ultimates_used := 0
var hud: Hud
var nav_region: NavigationRegion3D

var _autotest := false
var _autotest_seconds := 90.0
var _screenshot_path := ""
var _spectator: Camera3D
var _name_idx := 0


func _ready() -> void:
	randomize()
	mode = HeroDB.get_mode("tdm")
	for arg in OS.get_cmdline_user_args():
		if arg == "--autotest":
			_autotest = true
		elif arg.begins_with("--seconds="):
			_autotest_seconds = float(arg.get_slice("=", 1))
		elif arg.begins_with("--screenshot="):
			_screenshot_path = arg.get_slice("=", 1)

	_build_environment()
	nav_region = Arena.new().build(self)
	_build_health_packs()
	_spectator = Camera3D.new()
	_spectator.fov = 70
	add_child(_spectator)
	_spectator.look_at_from_position(Vector3(44, 34, 64), Vector3(0, 0, 4), Vector3.UP)
	_spectator.make_current()

	hud = Hud.new()
	add_child(hud)
	hud.build(self)
	hud.hero_chosen.connect(start_match)
	hud.restart_requested.connect(func(): get_tree().reload_current_scene())

	if _autotest or _screenshot_path != "":
		start_match("")


# ------------------------------------------------------------------ setup
func _build_environment() -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("6f5bb8")
	sky_mat.sky_horizon_color = Color("f1d4ec")
	sky_mat.ground_horizon_color = Color("e9d8f4")
	sky_mat.ground_bottom_color = Color("8d7cc4")
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.fog_enabled = true
	env.fog_light_color = Color("e8ddf7")
	env.fog_density = 0.0015
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffe6d6")
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-38, 35, 0)
	add_child(sun)


func _build_health_packs() -> void:
	for spot in Arena.HEALTH_SPOTS:
		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 2
		area.position = spot + Vector3(0, 0.6, 0)
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 1.2
		shape.shape = sphere
		area.add_child(shape)
		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.7, 0.7, 0.7)
		mesh.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("a3e635")
		m.emission_enabled = true
		m.emission = Color("a3e635")
		m.emission_energy_multiplier = 2.0
		mesh.material_override = m
		area.add_child(mesh)
		area.set_meta("ready", true)
		area.body_entered.connect(_on_health_pack.bind(area, mesh))
		add_child(area)


func start_match(hero_id: String) -> void:
	var blue_bots := ["prism", "bulwark"]
	if hero_id != "":
		player = Player.new()
		player.setup(self, hero_id, "blue", "You")
		_add_combatant(player)
		blue_bots = ["prism", "bulwark"] if hero_id == "bulwark" else ["bulwark", "prism"]
	else:
		blue_bots = ["bulwark", "prism", "bulwark"]
	for h in blue_bots:
		_add_bot(h, "blue")
	for h in ["prism", "bulwark", "prism"]:
		_add_bot(h, "red")
	for c in combatants:
		var at := spawn_point(c.team)
		c.respawn(at, (Vector3(0, at.y, 0) - at).normalized())
		c.spawn_guard_t = 0.0
	time_left = float(mode.get("duration", 300))
	state = "playing"
	hud.set_in_match(true)
	if player and not _autotest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _add_bot(hero_id: String, team: String) -> void:
	var b := Bot.new()
	b.setup(self, hero_id, team, BOT_NAMES[_name_idx % BOT_NAMES.size()])
	_name_idx += 1
	_add_combatant(b)


func _add_combatant(c: Combatant) -> void:
	add_child(c)
	combatants.append(c)
	c.died.connect(_on_died)


func spawn_point(team: String) -> Vector3:
	var base: Vector3 = Arena.SPAWNS[team]
	return base + Vector3(randf_range(-8, 8), 0.1, randf_range(-3, 3))


# ------------------------------------------------------------------ loop
func _physics_process(delta: float) -> void:
	if state != "playing":
		return
	elapsed += delta
	if mode.get("duration", 0) > 0:
		time_left = maxf(0.0, time_left - delta)
	for c in combatants:
		if not c.alive:
			c.respawn_t -= delta
			if c.respawn_t <= 0.0:
				var at := spawn_point(c.team)
				c.respawn(at, (Vector3(0, at.y, 0) - at).normalized())
		elif c.global_position.y < -20.0:
			c.die(null)

	var target := int(mode.get("target", 25))
	if score.blue >= target or score.red >= target or (mode.get("duration", 0) > 0 and time_left <= 0.0):
		_end_match()
	elif _autotest and elapsed >= _autotest_seconds:
		_end_match()

	if _screenshot_path != "" and elapsed > 6.0:
		_take_screenshot()


func _process(delta: float) -> void:
	hud.update_hud(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and state == "playing" and player:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_accept") and state == "ended":
		get_tree().reload_current_scene()


# ------------------------------------------------------------------ combat events
func on_hit(attacker: Combatant, victim: Combatant, amount: float, head: bool, lethal: bool) -> void:
	if attacker and attacker == player:
		hud.hit_marker(head, lethal)
	if victim == player:
		hud.hurt(amount)


func _on_died(victim: Combatant, killer: Combatant) -> void:
	var weapon_name := "fall"
	if killer and killer != victim:
		killer.kills += 1
		weapon_name = killer.weapon.get("name", "")
		if killer.team != victim.team:
			score[killer.team] += 1
	hud.feed(killer.display_name if killer else "World", killer.team if killer else victim.team, victim.display_name, victim.team, weapon_name)


func has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Combatant.WORLD_MASK)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func area_damage(center: Vector3, radius: float, damage: float, owner_c: Combatant) -> void:
	for e in combatants:
		if not e.alive or e.team == owner_c.team:
			continue
		if e.global_position.distance_to(center) < radius and has_line_of_sight(center + Vector3(0, 1, 0), e.global_position + Vector3(0, 1, 0)):
			e.take_damage(damage, owner_c, false)


func cast_beam(owner_c: Combatant, origin: Vector3, dir: Vector3, damage: float) -> void:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 140.0, Combatant.WORLD_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = hit.position if not hit.is_empty() else origin + dir * 140.0
	var length := origin.distance_to(end)
	for e in combatants:
		if not e.alive or e.team == owner_c.team:
			continue
		var centre := e.global_position + Vector3(0, 1.0, 0)
		var t := (centre - origin).dot(dir)
		if t < 0.0 or t > length:
			continue
		if (origin + dir * t).distance_to(centre) < 2.4:
			e.take_damage(damage, owner_c, false)
	_spawn_line(origin - Vector3(0, 0.3, 0), end, Color(owner_c.hero.get("glow", "#ffffff")), 0.35, 0.5)


func spawn_drone(owner_c: Combatant, forward: Vector3) -> void:
	var d := WispDrone.new()
	add_child(d)
	d.setup(self, owner_c, owner_c.global_position + Vector3(0, 1.9, 0) + forward * 1.8)


func _on_health_pack(body: Node3D, area: Area3D, mesh: MeshInstance3D) -> void:
	if not (body is Combatant) or not area.get_meta("ready"):
		return
	var c := body as Combatant
	if not c.alive or c.hp >= c.max_hp:
		return
	c.heal(HEALTH_PACK_HEAL)
	area.set_meta("ready", false)
	mesh.visible = false
	get_tree().create_timer(HEALTH_PACK_RESPAWN).timeout.connect(func():
		area.set_meta("ready", true)
		mesh.visible = true)


# ------------------------------------------------------------------ effects
func spawn_tracer(from: Vector3, to: Vector3, color: Color) -> void:
	_spawn_line(from, to, color, 0.03, 0.12)


func spawn_ring(at: Vector3, color: Color, radius: float) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	ring.mesh = tm
	var m := _fx_material(color)
	ring.material_override = m
	ring.position = at + Vector3(0, 0.1, 0)
	add_child(ring)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(radius, 1, radius), 0.4)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_line(from: Vector3, to: Vector3, color: Color, width: float, life: float) -> void:
	var length := from.distance_to(to)
	if length < 0.05:
		return
	var line := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, length)
	line.mesh = bm
	var m := _fx_material(color)
	line.material_override = m
	add_child(line)
	line.look_at_from_position((from + to) * 0.5, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, life)
	tw.tween_callback(line.queue_free)


func _fx_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r * 2.0, color.g * 2.0, color.b * 2.0, 0.9)
	return m


# ------------------------------------------------------------------ end
func _end_match() -> void:
	state = "ended"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var winner := "draw"
	if score.blue != score.red:
		winner = "blue" if score.blue > score.red else "red"
	var mvp: Combatant = combatants[0]
	for c in combatants:
		if c.kills > mvp.kills or (c.kills == mvp.kills and c.damage_dealt > mvp.damage_dealt):
			mvp = c
	var head := "DRAW" if winner == "draw" else ("VICTORY" if winner == "blue" else "DEFEAT")
	var text := "%s\nBlue %d  ·  Red %d  ·  %d:%02d played\nMVP: %s (%s)\n\n%s" % [
		head, score.blue, score.red, int(elapsed) / 60, int(elapsed) % 60,
		mvp.display_name, mvp.hero.get("callsign", ""), hud.scoreboard_text(),
	]
	hud.show_results(text)
	if _autotest:
		_report_and_quit()


func _report_and_quit() -> void:
	var polys := nav_region.navigation_mesh.get_polygon_count()
	var total_kills := 0
	var total_damage := 0.0
	print("AUTOTEST nav_polygons=%d seconds=%.1f score_blue=%d score_red=%d ultimates=%d" % [polys, elapsed, score.blue, score.red, ultimates_used])
	for c in combatants:
		total_kills += c.kills
		total_damage += c.damage_dealt
		print("AUTOTEST %s team=%s hero=%s kills=%d deaths=%d damage=%d pos=%s" % [c.display_name, c.team, c.hero.get("id", ""), c.kills, c.deaths, int(c.damage_dealt), c.global_position.snapped(Vector3.ONE * 0.1)])
	var ok := polys > 0 and total_kills > 0 and total_damage > 0.0
	print("AUTOTEST result=%s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)


func _take_screenshot() -> void:
	var path := _screenshot_path
	_screenshot_path = ""
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("Saved screenshot to %s" % path)
	get_tree().quit(0)
