extends Node3D
## Match: one player (blue) with two bot allies against three red bots,
## Respawn Clash rules from data/modes.json. Also runs headless as an all-bot
## smoke test:  godot --headless --path godot -- --autotest --seconds=90
##
## Flow: menu (title, hero select, settings over a slow fly-by of the arena) ->
## countdown -> playing (Esc pauses) -> ended (results screen).
## Screenshot flags: --screenshot=out.png with --screen=title|select|settings|pause|results,
## --hero=<id> for an in-match shot, or --view=x,y,z,tx,ty,tz for a fixed map camera.

const BOT_NAMES := ["Vex", "Juno", "Halo", "Rook", "Pixel", "Tamsin", "Orbit", "Cobalt"]
const HEALTH_PACK_HEAL := 75.0
const HEALTH_PACK_RESPAWN := 15.0

var state := "menu"  # menu | countdown | playing | ended
var mode: Dictionary
var combatants: Array[Combatant] = []
var player: Player
var score := {"blue": 0, "red": 0}
var time_left := 0.0
var elapsed := 0.0
var ultimates_used := 0
var hud: Hud
var menu: MainMenu
var pause_menu: PauseMenu
var results: ResultsScreen
var nav_region: NavigationRegion3D
var fx_enabled := DisplayServer.get_name() != "headless"
var _env: Environment
var _sun: DirectionalLight3D
var _orbit_t := 0.0
var _countdown_t := 0.0
var _player_hero := ""

var _autotest := false
var _autotest_seconds := 90.0
var _screenshot_path := ""
var _start_hero := ""
var _view := PackedFloat64Array()  # --view=x,y,z,tx,ty,tz: fixed camera for map screenshots
var _screen := ""  # --screen=title|select|settings|pause|results for UI screenshots
var _shot_wait := 0.0
var _spectator: Camera3D
var _name_idx := 0
var _health_packs: Array[Area3D] = []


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
		elif arg.begins_with("--hero="):
			_start_hero = arg.get_slice("=", 1)
		elif arg.begins_with("--view="):
			_view = arg.get_slice("=", 1).split_floats(",")
		elif arg.begins_with("--screen="):
			_screen = arg.get_slice("=", 1)

	_build_environment()
	nav_region = Arena.new().build(self)
	_build_health_packs()
	_spectator = Camera3D.new()
	_spectator.fov = 70
	add_child(_spectator)
	_spectator.look_at_from_position(Vector3(44, 34, 64), Vector3(0, 0, 4), Vector3.UP)
	_spectator.make_current()
	if _view.size() == 6:
		_spectator.look_at_from_position(Vector3(_view[0], _view[1], _view[2]), Vector3(_view[3], _view[4], _view[5]), Vector3.UP)

	for n in get_children():
		if n is WorldEnvironment:
			_env = n.environment
		elif n is DirectionalLight3D and n.shadow_enabled and _sun == null:
			_sun = n
	_apply_graphics()
	Settings.changed.connect(_apply_graphics)

	hud = Hud.new()
	add_child(hud)
	hud.build(self)
	menu = MainMenu.new()
	add_child(menu)
	menu.play_requested.connect(start_match)
	pause_menu = PauseMenu.new()
	pause_menu.game = self
	add_child(pause_menu)
	pause_menu.leave_requested.connect(func(): _reload(""))
	results = ResultsScreen.new()
	add_child(results)
	results.play_again.connect(func(): _reload(_player_hero))
	results.change_hero.connect(func(): _reload("", "select"))
	results.main_menu.connect(func(): _reload(""))
	if _view.size() == 6:
		hud.visible = false
		menu.visible = false

	if _autotest:
		menu.visible = false
		start_match("")
	elif _start_hero != "" or Settings.next_hero != "":
		var h := _start_hero if _start_hero != "" else Settings.next_hero
		Settings.next_hero = ""
		start_match(h)
	else:
		Audio.play_music("menu")
		if Settings.next_screen != "":
			menu.show_screen(Settings.next_screen)
			Settings.next_screen = ""
		elif _screen in ["select", "settings"]:
			menu.show_screen(_screen)


## Reloads the scene, then starts a match with `hero` or opens the menu on `screen`.
func _reload(hero: String, screen := "") -> void:
	get_tree().paused = false
	Settings.next_hero = hero
	Settings.next_screen = screen
	get_tree().reload_current_scene()


func _apply_graphics() -> void:
	Settings.apply_graphics(get_viewport(), _env, _sun)
	if player and player.camera:
		player.camera.fov = Settings.fov


# ------------------------------------------------------------------ setup
func _build_environment() -> void:
	Arena.build_environment(self)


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
		bm.size = Vector3(0.6, 0.6, 0.6)
		mesh.mesh = bm
		mesh.rotation = Vector3(0.6, 0, 0.6)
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
		_health_packs.append(area)


func start_match(hero_id: String) -> void:
	_player_hero = hero_id
	menu.visible = false
	# Role lock: each team fields one fighter, one mage and one healer.
	var blue_bots := _role_locked_roster(hero_id)
	if hero_id != "":
		player = Player.new()
		player.setup(self, hero_id, "blue", "You")
		_add_combatant(player)
	for h in blue_bots:
		_add_bot(h, "blue")
	for h in _role_locked_roster(""):
		_add_bot(h, "red")
	for c in combatants:
		var at := spawn_point(c.team)
		c.respawn(at, (Vector3(0, at.y, 0) - at).normalized())
		c.spawn_guard_t = 0.0
	time_left = float(mode.get("duration", 300))
	if _autotest:
		state = "playing"
	else:
		# 3, 2, 1, FIGHT: everyone is frozen in their spawn room until it ends
		state = "countdown"
		_countdown_t = 3.0
		hud.countdown(3)
		Audio.play_music("match")
	hud.set_in_match(true)
	if player and not _autotest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Picks a random hero for every role the team still needs.
func _role_locked_roster(taken_hero: String) -> Array[String]:
	var taken_class: String = HeroDB.get_hero(taken_hero).get("className", "") if taken_hero != "" else ""
	var roster: Array[String] = []
	for cls in ["fighter", "mage", "healer"]:
		if cls == taken_class:
			continue
		var options: Array = HeroDB.heroes.values().filter(func(h): return h.get("className", "") == cls)
		roster.append(options.pick_random().get("id", "bulwark"))
	return roster


func enemies_of(c: Combatant) -> Array[Combatant]:
	var out: Array[Combatant] = []
	for e in combatants:
		if e.alive and e.team != c.team:
			out.append(e)
	return out


func allies_of(c: Combatant) -> Array[Combatant]:
	var out: Array[Combatant] = []
	for e in combatants:
		if e.alive and e.team == c.team:
			out.append(e)
	return out


func _add_bot(hero_id: String, team: String) -> void:
	var b := Bot.new()
	b.setup(self, hero_id, team, BOT_NAMES[_name_idx % BOT_NAMES.size()])
	if not _autotest:
		b.difficulty = Settings.bot_difficulty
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
	if state == "countdown":
		var before := int(ceil(_countdown_t))
		_countdown_t -= delta
		if int(ceil(_countdown_t)) != before:
			hud.countdown(int(ceil(_countdown_t)))
		if _countdown_t <= 0.0:
			state = "playing"
		return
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

	if _screenshot_path != "" and _screen == "" and elapsed > 4.0:
		_take_screenshot()
	elif _screenshot_path != "" and _screen == "action" and elapsed >= _autotest_seconds:
		_take_screenshot()
	elif _screenshot_path != "" and _screen == "pause" and elapsed > 4.0:
		pause_menu.open()
		_screen = "pause_shot"
		# the tree is paused now, so this timer must run while paused
		get_tree().create_timer(1.0, true).timeout.connect(_take_screenshot)
	elif _screenshot_path != "" and _screen == "results" and elapsed >= _autotest_seconds:
		_end_match()


func _process(delta: float) -> void:
	hud.update_hud(delta)
	if state == "menu" or state == "ended":
		_fly_by(delta)
	if _screenshot_path != "":
		_screenshot_tick(delta)


## Slow orbit over the arena behind the menus.
func _fly_by(delta: float) -> void:
	if _view.size() == 6:
		return
	_orbit_t += delta * 0.035
	var a := _orbit_t + 0.9
	var pos := Vector3(cos(a) * 58.0, 22.0 + sin(_orbit_t * 1.7) * 4.0, sin(a) * 58.0)
	_spectator.make_current()
	_spectator.look_at_from_position(pos, Vector3(0, 2, 0), Vector3.UP)


func _screenshot_tick(delta: float) -> void:
	if not (_screen in ["title", "select", "settings", "results_shot"] or (_screen == "" and state == "menu")):
		return
	_shot_wait += delta
	if _shot_wait > (2.5 if _screen == "results_shot" else 1.5) and Engine.get_process_frames() > 30:
		_take_screenshot()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and (state == "playing" or state == "countdown") and player:
		get_viewport().set_input_as_handled()
		pause_menu.open()
	elif event is InputEventMouseButton and event.pressed and state == "playing" and player:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ combat events
func on_hit(attacker: Combatant, victim: Combatant, amount: float, head: bool, lethal: bool) -> void:
	if fx_enabled and amount > 0.5:
		Vfx.body_hit(self, victim.global_position + Vector3(0, 1.55 if head else 1.1, 0), Color(victim.hero.get("glow", "#ffffff")), head)
	if attacker and attacker == player:
		hud.hit_marker(head, lethal)
		if Settings.damage_numbers:
			_damage_number(victim.global_position + Vector3(randf_range(-0.4, 0.4), 2.1, randf_range(-0.4, 0.4)), amount, head)
		play_ui("kill" if lethal else ("headshot" if head else "hit"))
	if victim == player:
		hud.hurt(amount, attacker.global_position if attacker else victim.global_position)
		play_ui("hurt")


func _on_died(victim: Combatant, killer: Combatant) -> void:
	var weapon_name := "the drop"
	if killer and killer != victim:
		killer.kills += 1
		weapon_name = killer.weapon.get("name", "")
		if killer.team != victim.team:
			score[killer.team] += 1
	hud.feed(killer if killer != victim else null, victim, weapon_name, victim.last_hit_head)
	if killer == player and victim != player:
		hud.elimination(victim, victim.last_hit_head)


func has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Combatant.WORLD_MASK)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func area_damage(center: Vector3, radius: float, damage: float, owner_c: Combatant, need_los := true) -> void:
	for e in enemies_of(owner_c):
		if e.global_position.distance_to(center) < radius and (not need_los or has_line_of_sight(center + Vector3(0, 1, 0), e.global_position + Vector3(0, 1, 0))):
			e.take_damage(damage, owner_c, false)


## Burst damage that drops to 70% at the edge, as in the web prototype. `slow` seconds of slow.
func explode(at: Vector3, radius: float, damage: float, owner_c: Combatant, slow := 0.0) -> void:
	for e in enemies_of(owner_c):
		var centre := e.global_position + Vector3(0, 0.9, 0)
		var d := centre.distance_to(at)
		if d <= radius and has_line_of_sight(at + Vector3(0, 0.3, 0), centre):
			e.take_damage(damage * (1.0 - 0.3 * d / radius), owner_c, false)
			if slow > 0.0:
				e.slow_t = maxf(e.slow_t, slow)
	spawn_ring(Vector3(at.x, 0.0, at.z), Color(owner_c.hero.get("color", "#ffffff")), radius * 2.1)
	if fx_enabled:
		Vfx.explosion(self, at, Color(owner_c.hero.get("color", "#ffffff")), radius)
	play_sfx("explosion", at, 0.0, true)


func spawn_projectile(owner_c: Combatant, at: Vector3, vel: Vector3, damage: float, radius: float, homing: bool, gravity: float, size := 0.3) -> void:
	var p := Projectile.new()
	add_child(p)
	p.setup(self, owner_c, at, vel, damage, radius, homing, gravity, size)


func spawn_barrage(owner_c: Combatant, center: Vector3, count: int, damage: float) -> void:
	for i in count:
		var target := center + Vector3(randf_range(-9, 9), 0, randf_range(-9, 9))
		var start := target + Vector3(randf_range(-5, 5), 30.0 + randf_range(0, 8), randf_range(-5, 5))
		var vel := Vector3(target.x - start.x, -30.0, target.z - start.z)
		spawn_projectile(owner_c, start, vel, damage, 4.6, false, 16.0, 0.45)


func spawn_heal_field(owner_c: Combatant, at: Vector3) -> void:
	var f := HealField.new()
	add_child(f)
	f.setup(self, owner_c, at)


func spawn_mine(owner_c: Combatant, at: Vector3) -> void:
	var m := SnareMine.new()
	add_child(m)
	m.setup(self, owner_c, at)


func spawn_turret(owner_c: Combatant, at: Vector3) -> void:
	var d := WispDrone.new()
	add_child(d)
	d.setup(self, owner_c, at + Vector3(0, 1.15, 0), true)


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
	if fx_enabled:
		Vfx.beam(self, origin - Vector3(0, 0.3, 0) + dir * 0.8, end, Color(owner_c.hero.get("glow", "#ffffff")))
	else:
		_spawn_line(origin - Vector3(0, 0.3, 0), end, Color(owner_c.hero.get("glow", "#ffffff")), 0.35, 0.5)


func spawn_drone(owner_c: Combatant, forward: Vector3) -> void:
	var d := WispDrone.new()
	add_child(d)
	d.setup(self, owner_c, owner_c.global_position + Vector3(0, 1.9, 0) + forward * 1.8)


## The nearest health pack that is ready, or Vector3.INF if none are.
func nearest_health_pack(from: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	for a in _health_packs:
		if a.get_meta("ready"):
			var d := from.distance_to(a.global_position)
			if d < best_d:
				best_d = d
				best = Vector3(a.global_position.x, 0.0, a.global_position.z)
	return best


func _on_health_pack(body: Node3D, area: Area3D, mesh: MeshInstance3D) -> void:
	if not (body is Combatant) or not area.get_meta("ready"):
		return
	var c := body as Combatant
	if not c.alive or c.hp >= c.max_hp:
		return
	c.heal(HEALTH_PACK_HEAL)
	play_sfx("pickup", area.global_position, 2.0)
	if c == player:
		play_ui("heal")
	area.set_meta("ready", false)
	mesh.visible = false
	get_tree().create_timer(HEALTH_PACK_RESPAWN).timeout.connect(func():
		area.set_meta("ready", true)
		mesh.visible = true)


# ------------------------------------------------------------------ effects
const MAX_VOICES := 24
var _voices := 0
var _headless := DisplayServer.get_name() == "headless"  # no audio device in CI or smoke tests


## Positional sound with a little pitch variation so repeats don't sound robotic.
## `loud` sounds (guns, explosions) carry further.
func play_sfx(sound: String, at: Vector3, volume_db := 0.0, loud := false) -> void:
	if _voices >= MAX_VOICES or _headless:
		return
	if not loud and _listener_distance(at) > 45.0:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = Sfx.get_stream(sound)
	p.bus = "SFX"
	p.volume_db = volume_db
	p.pitch_scale = randf_range(0.94, 1.06)
	p.unit_size = 14.0 if loud else 8.0
	p.max_distance = 140.0 if loud else 50.0
	p.attenuation_filter_cutoff_hz = 9000.0
	p.attenuation_filter_db = -12.0
	p.position = at
	add_child(p)
	_voices += 1
	p.finished.connect(func():
		_voices -= 1
		p.queue_free())
	p.play()


func play_ui(sound: String) -> void:
	Audio.sfx2d(sound, -3.0, randf_range(0.97, 1.03))


func _listener_distance(at: Vector3) -> float:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position.distance_to(at) if cam else 0.0


# ------------------------------------------------------------------ vfx hooks
func muzzle_fx(c: Combatant, at: Vector3, dir: Vector3, color: Color) -> void:
	if fx_enabled and (c == player or _listener_distance(at) < 70.0):
		Vfx.muzzle_flash(self, at, dir, color, c.weapon.get("type", "") in ["shotgun", "sniper"])


func impact_fx(at: Vector3, normal: Vector3, color: Color) -> void:
	if fx_enabled and _listener_distance(at) < 60.0:
		Vfx.impact(self, at, normal, color)
		play_sfx("impact", at, -10.0)


func trail_fx(c: Combatant, color: Color, life: float) -> void:
	if fx_enabled:
		Vfx.trail(c, color, life)


func burst_fx(at: Vector3, color: Color, radius: float) -> void:
	if fx_enabled:
		Vfx.explosion(self, at, color, radius * 0.6)


func aura_fx(c: Combatant, color: Color, life: float) -> void:
	if fx_enabled:
		var m := Vfx.motes(c, Vector3(0, 0.2, 0), color, 3.5, 80, life)
		m.local_coords = true


func heal_fx(c: Combatant, color: Color) -> void:
	if fx_enabled:
		Vfx.motes(c, Vector3(0, 0.1, 0), color, 0.6, 24, 0.6)


func death_fx(at: Vector3, color: Color) -> void:
	if fx_enabled:
		Vfx.death_shards(self, at, color)


func spawn_fx(at: Vector3, color: Color) -> void:
	if fx_enabled and state != "menu":
		Vfx.spawn_column(self, at, color)


func on_ultimate(c: Combatant) -> void:
	if c == player:
		hud.banner(c.hero.get("ultimate", {}).get("name", "").to_upper(), "", UiKit.GOLD)
	elif c.team == "red" and player and c.global_position.distance_to(player.global_position) < 40.0:
		hud.banner("ENEMY " + c.hero.get("callsign", "") + " ULTIMATE", c.hero.get("ultimate", {}).get("name", "").to_upper(), UiKit.RED)


func _damage_number(at: Vector3, amount: float, head: bool) -> void:
	var l := Label3D.new()
	l.text = str(int(round(amount)))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0009
	l.font_size = 40 if head else 30
	l.outline_size = 8
	l.modulate = Color("ffd166") if head else Color.WHITE
	l.position = at
	add_child(l)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", at.y + 0.9, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tw.chain().tween_callback(l.queue_free)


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
	if combatants.is_empty():
		push_error("Match ended with no combatants")
		get_tree().quit(1)
		return
	var mvp: Combatant = combatants[0]
	for c in combatants:
		if c.kills > mvp.kills or (c.kills == mvp.kills and c.damage_dealt > mvp.damage_dealt):
			mvp = c
	if _autotest:
		_report_and_quit()
		return
	var outcome := "draw" if winner == "draw" else ("victory" if winner == "blue" else "defeat")
	hud.set_in_match(false)
	Audio.play_music("")
	Audio.ui(outcome if outcome != "draw" else "defeat")
	results.show_results(self, outcome, mvp)
	if _screen == "results":
		_screen = "results_shot"
		_shot_wait = 0.0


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
	Sfx.clear()
	get_tree().quit(0 if ok else 1)


func _take_screenshot() -> void:
	var path := _screenshot_path
	_screenshot_path = ""
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("Saved screenshot to %s" % path)
	get_tree().quit(0)
