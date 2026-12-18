extends Node3D
## Match: one player (blue) with two bot allies against three red bots, on the
## map and mode picked in the menu (scripts/maps/, scripts/modes/, data/modes.json).
## Also runs headless as an all-bot smoke test:
##   godot --headless --path godot -- --autotest --seconds=90 [--map=neon_vault] [--mode=payload]
##
## Flow: menu (title, hero select, settings over a slow fly-by of the arena) ->
## countdown -> playing (Esc pauses) -> ended (results screen).
## Screenshot flags: --screenshot=out.png with --screen=title|match|select|settings|pause|results,
## --hero=<id> for an in-match shot, or --view=x,y,z,tx,ty,tz for a fixed map camera.
## --time=golden|dusk|night and --weather=0|1|2 pick the atmosphere for a shot.
##
## Online (scripts/net/): one player hosts and this node runs the real match on
## their machine; on clients it only mirrors the host. `authority` says which.
## Headless online test: tools/net_test.sh (a host and a client play a match).

## The host (or the solo player) emits this once per finished match with the
## MatchReport dictionary (docs/match-result-schema.md). Telemetry and the web
## hub both send it from here.
signal match_reported(report: Dictionary)

const BOT_NAMES := ["Vex", "Juno", "Halo", "Rook", "Pixel", "Tamsin", "Orbit", "Cobalt"]
const HEALTH_PACK_HEAL := 75.0
const HEALTH_PACK_RESPAWN := 15.0

var state := "menu"  # menu | countdown | playing | ended
var mode: Dictionary
var map_id := Maps.DEFAULT
var map: MapBase
var rules: ModeRules  # scoring and win rules for this match's mode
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
var net: NetMatch  # set for online matches
var authority := true  # false on an online client: the host decides damage, score and spawns
var lobby: LobbyPanel
var match_id := ""  # uuid, made by the host when the match starts
var started_at := ""  # ISO 8601 UTC
var departed: Array = []  # match report lines for combatants who left mid-match

var _autotest := false
var _autotest_seconds := 90.0
var _screenshot_path := ""
var _start_hero := ""
var _view := PackedFloat64Array()  # --view=x,y,z,tx,ty,tz: fixed camera for map screenshots
var _screen := ""  # --screen=title|select|settings|pause|results for UI screenshots
var _perf := false
var _perf_t := 0.0
var _perf_frames := 0
var _perf_worst := 0.0
var _shot_at := -1.0  # --shot-at=S: take the screenshot S seconds into the match (with --autotest and --view for objective shots)
var _shot_wait := 0.0
var _spectator: Camera3D
var _name_idx := 0
var _health_packs: Array[Area3D] = []
var _leave_after := 0.0  # --leave-after=S: a headless client drops out after S seconds (drop-out test)
var _net_time := 0.0
var _wait_players := 0  # --wait-players=N: a headless host starts once N players have joined
var _quitting := false
var _net_node: NetMatch
var _map_root: Node3D
var _decals: Array[Decal] = []
var squad_focus := {"blue": null, "red": null}  # shared bot focus target per team (see Bot.update_squad_focus)
var squad_focus_t := {"blue": 0.0, "red": 0.0}  # game.elapsed when each team's focus is next reviewed
var _warn_zones: Array = []  # [centre, radius, end time in seconds]: live ground warnings
var atmosphere: Atmosphere
var _lineup := {"blue": [], "red": []}  # --blue= / --red= hero picks for autotest balance sims
static var _cli_net_done := false  # --host / --join only apply to the first launch, not to scene reloads


func _ready() -> void:
	randomize()
	match_reported.connect(Hub.submit_match)
	Hub.changed.connect(_on_hub_changed)
	var want_map: String = Settings.map_id
	var want_mode: String = Settings.mode_id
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
		elif arg.begins_with("--leave-after="):
			_leave_after = float(arg.get_slice("=", 1))
		elif arg.begins_with("--wait-players="):
			_wait_players = int(arg.get_slice("=", 1))
		elif arg.begins_with("--shot-at="):
			_shot_at = float(arg.get_slice("=", 1))
		elif arg == "--perf":  # print frame timings once a second (performance checks)
			_perf = true
		elif arg.begins_with("--map="):
			want_map = arg.get_slice("=", 1)
		elif arg.begins_with("--mode="):
			want_mode = arg.get_slice("=", 1)
		elif arg.begins_with("--time="):  # screenshots: golden | dusk | night (not saved)
			Settings.time_of_day = maxi(0, Atmosphere.TIMES.find(arg.get_slice("=", 1)))
		elif arg.begins_with("--weather="):  # 0 clear, 1 ambient life, 2 rain (not saved)
			Settings.weather = clampi(int(arg.get_slice("=", 1)), 0, 2)
		elif arg.begins_with("--blue=") or arg.begins_with("--red="):
			# balance sims: --blue=prism --red=cinder,aegis fixes those heroes; open roles stay random
			_lineup[arg.get_slice("=", 0).trim_prefix("--")] = Array(arg.get_slice("=", 1).split(",", false))
	if not Maps.ids().has(want_map):
		want_map = Maps.DEFAULT
	mode = HeroDB.get_mode(want_mode)
	# a pick from the command line stands for this run (not saved), so the menus and a hosted lobby use it
	Settings.map_id = want_map
	Settings.mode_id = mode.get("id", "tdm")

	_spectator = Camera3D.new()
	_spectator.fov = 70
	add_child(_spectator)
	_spectator.make_current()
	load_map(want_map)
	if _view.size() == 6:
		_spectator.look_at_from_position(Vector3(_view[0], _view[1], _view[2]), Vector3(_view[3], _view[4], _view[5]), Vector3.UP)
	Settings.changed.connect(_apply_graphics)
	Settings.changed.connect(_sync_menu_choice)
	Net.lobby_changed.connect(_sync_menu_choice)

	hud = Hud.new()
	add_child(hud)
	hud.build(self)
	menu = MainMenu.new()
	add_child(menu)
	menu.play_requested.connect(_on_hero_chosen)
	pause_menu = PauseMenu.new()
	pause_menu.game = self
	add_child(pause_menu)
	pause_menu.leave_requested.connect(_leave_to_menu)
	results = ResultsScreen.new()
	add_child(results)
	results.play_again.connect(_on_restart)
	results.change_hero.connect(func():
		if Net.active:
			_on_restart()
		else:
			_reload("", "select"))
	results.main_menu.connect(_leave_to_menu)
	if _view.size() == 6:
		hud.visible = false
		menu.visible = false

	_net_node = NetMatch.new()
	_net_node.name = "NetMatch"  # same node path on every peer, so its RPCs line up
	add_child(_net_node)
	lobby = LobbyPanel.new()
	lobby.build(self)
	menu.attach_lobby(lobby)
	Net.match_starting.connect(start_net_match)
	if _view.size() == 6:
		lobby.visible = false

	if not _cli_net_done:
		_cli_net_done = true
		_apply_net_args()
	if Net.active:
		# online lobby: pick a hero and wait for the host to start
		if _start_hero != "" or _autotest:
			Net.set_hero(_start_hero if _start_hero != "" else HeroDB.PLAYABLE.pick_random())
		Audio.play_music("menu")
		menu.show_screen("select")
		return
	if _autotest:
		menu.visible = false
		start_match(_start_hero)  # --hero=<id> adds an autopilot player, else all bots
	elif _start_hero != "" or Settings.next_hero != "":
		var h := _start_hero if _start_hero != "" else Settings.next_hero
		Settings.next_hero = ""
		start_match(h)
	else:
		Audio.play_music("menu")
		if Settings.next_screen != "":
			menu.show_screen(Settings.next_screen)
			Settings.next_screen = ""
		elif _screen in ["select", "settings", "match"]:
			menu.show_screen(_screen)


## Reloads the scene, then starts a match with `hero` or opens the menu on `screen`.
func _reload(hero: String, screen := "") -> void:
	get_tree().paused = false
	Settings.next_hero = hero
	Settings.next_screen = screen
	get_tree().reload_current_scene()


func _apply_graphics() -> void:
	Settings.apply_graphics(get_viewport(), _env, _sun)
	if atmosphere and is_instance_valid(atmosphere):
		atmosphere.apply()
	if player and player.camera:
		player.camera.fov = Settings.fov


## --host[=port], --join=address[:port], --invite-host, --invite-join=CODE, --name=Name
func _apply_net_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--name="):
			Net.my_name = arg.get_slice("=", 1)
	for arg in OS.get_cmdline_user_args():
		if arg == "--host" or arg.begins_with("--host="):
			Net.host_game(int(arg.get_slice("=", 1)) if "=" in arg else Net.DEFAULT_PORT)
		elif arg == "--invite-host":
			Net.host_invite()
		elif arg.begins_with("--invite-join="):
			Net.join_invite(arg.get_slice("=", 1))
		elif arg.begins_with("--join="):
			var target := arg.get_slice("=", 1)
			Net.join_game(target.get_slice(":", 0), int(target.get_slice(":", 1)) if ":" in target else Net.DEFAULT_PORT)


## The player linked or unlinked the web hub: the match report should carry it.
func _on_hub_changed() -> void:
	if player:
		player.hub_id = Hub.linked_id()
	Net.send_hub_id()


func _on_hero_chosen(hero_id: String) -> void:
	if Net.active:
		Net.set_hero(hero_id)
	else:
		start_match(hero_id)


func _on_restart() -> void:
	if not Net.active:
		_reload(_player_hero)
	elif Net.is_host:
		Net.back_to_lobby()
	else:
		Net._set_status("Waiting for the host to start the next match…")


## Leave match or main menu: offline reloads to the title; online also leaves the session.
func _leave_to_menu() -> void:
	if Net.active:
		Net.leave()
	_reload("")


# ------------------------------------------------------------------ setup
## Builds a map (environment, geometry, navmesh, health packs), replacing the
## current one. The menus call this to preview a map behind the front end.
func load_map(id: String) -> void:
	if _map_root:
		remove_child(_map_root)
		_map_root.free()
	_health_packs.clear()
	for d in _decals:
		d.queue_free()
	_decals.clear()
	_env = null
	_sun = null
	map_id = id
	_map_root = Node3D.new()
	_map_root.name = "Map"
	add_child(_map_root)
	move_child(_map_root, 0)
	SceneryKit.detail = Settings.quality
	map = Maps.create(id)
	map.build_environment(_map_root)
	nav_region = map.build(_map_root)
	_build_health_packs()
	for n in _map_root.get_children():
		if n is WorldEnvironment:
			_env = n.environment
		elif n is DirectionalLight3D and n.shadow_enabled and _sun == null:
			_sun = n
	atmosphere = Atmosphere.new()
	atmosphere.setup(map, _map_root)
	_map_root.add_child(atmosphere)
	_spectator.look_at_from_position(map.overview[0], map.overview[1], Vector3.UP)
	_apply_graphics()


## True when the map's scenery was built for another graphics preset.
func _scenery_stale() -> bool:
	return SceneryKit.enabled and SceneryKit.detail != Settings.quality


func set_mode(id: String) -> void:
	mode = HeroDB.get_mode(id)


## Menu: show the map (and use the mode) that the next match will be played on.
## Online, that is the host's choice; offline, the player's.
func _sync_menu_choice() -> void:
	if state != "menu":
		return
	var want_map: String = Net.match_map if Net.active else Settings.map_id
	var want_mode: String = Net.match_mode if Net.active else Settings.mode_id
	if Maps.ids().has(want_map) and want_map != map_id:
		load_map(want_map)
	if HeroDB.modes.has(want_mode) and want_mode != mode.get("id", ""):
		set_mode(want_mode)


## Creates the rules node for the current mode (before combatants spawn).
func _setup_rules() -> void:
	if rules:
		remove_child(rules)
		rules.free()
	rules = ModeRules.create(mode.get("id", "tdm"))
	add_child(rules)
	rules.setup(self, map, mode)


func _build_health_packs() -> void:
	for spot in map.health_spots:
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
		_map_root.add_child(area)
		_health_packs.append(area)


func start_match(hero_id: String) -> void:
	_player_hero = hero_id
	if _scenery_stale():
		load_map(map_id)  # graphics preset changed in the menu: rebuild the scenery for it
	_begin_report()
	menu.visible = false
	_setup_rules()
	# Role lock: each team fields one fighter, one mage and one healer.
	var blue_bots := _role_locked_roster(hero_id, "blue")
	if hero_id != "":
		player = Player.new()
		player.setup(self, hero_id, "blue", "You")
		player.hub_id = Hub.linked_id()
		_add_combatant(player)
	for h in blue_bots:
		_add_bot(h, "blue")
	for h in _role_locked_roster("", "red"):
		_add_bot(h, "red")
	for c in combatants:
		var at := spawn_point(c.team)
		c.respawn(at, (Vector3(0, at.y, 0) - at).normalized())
		c.spawn_guard_t = 0.0
	time_left = float(mode.get("duration", 300))
	rules.start()
	if _autotest:
		state = "playing"
		if player:
			player.autopilot = Autopilot.new(player)  # --autotest --hero=<id>: a player that plays itself
	else:
		# 3, 2, 1, FIGHT: everyone is frozen in their spawn room until it ends
		state = "countdown"
		_countdown_t = 3.0
		hud.countdown(3)
		Audio.play_music("match")
	hud.set_in_match(true)
	if player and not _autotest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _begin_report() -> void:
	match_id = MatchReport.uuid4()
	started_at = MatchReport.iso_now()
	departed.clear()


## Picks a random hero for every role the team still needs (or the --blue= / --red= pick for that role).
func _role_locked_roster(taken_hero: String, team: String) -> Array[String]:
	var taken_class: String = HeroDB.get_hero(taken_hero).get("className", "") if taken_hero != "" else ""
	var roster: Array[String] = []
	for cls in ["fighter", "mage", "healer"]:
		if cls == taken_class:
			continue
		var options: Array = HeroDB.heroes.values().filter(func(h): return h.get("className", "") == cls)
		var forced: Array = options.filter(func(h): return _lineup.get(team, []).has(h.get("id", "")))
		roster.append((forced if not forced.is_empty() else options).pick_random().get("id", "bulwark"))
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
	b.setup(self, hero_id, team, next_bot_name())
	if not _autotest:
		b.difficulty = Settings.bot_difficulty
	_add_combatant(b)


func next_bot_name() -> String:
	_name_idx += 1
	return BOT_NAMES[(_name_idx - 1) % BOT_NAMES.size()]


func _add_combatant(c: Combatant) -> void:
	c.joined_at = elapsed
	add_child(c)
	combatants.append(c)
	c.died.connect(_on_died)


func spawn_point(team: String) -> Vector3:
	var base: Vector3 = map.spawns[team]
	var sp := map.spawn_spread
	return base + Vector3(randf_range(-sp.x, sp.x), 0.1, randf_range(-sp.y, sp.y))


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
	if not authority:
		# online client: the host owns respawns, the clock and the end of the match
		_net_time += delta
		if _leave_after > 0.0 and _net_time >= _leave_after:
			_leave_early()
		elif _autotest and _net_time > _autotest_seconds + 60.0:
			push_error("No result from the host")
			_report_and_quit()
		return
	if mode.get("duration", 0) > 0:
		time_left = maxf(0.0, time_left - delta)
	for c in combatants:
		if not c.alive:
			if rules.can_respawn(c):
				c.respawn_t -= delta
				if c.respawn_t <= 0.0:
					var at := spawn_point(c.team)
					c.respawn(at, (Vector3(0, at.y, 0) - at).normalized())
		elif c.global_position.y < -20.0:
			c.die(null)
	rules.tick(delta)
	if _screenshot_path != "" and _shot_at >= 0.0 and elapsed >= _shot_at:
		_shot_at = -1.0
		_take_screenshot()
		return
	_check_end()

	if _screenshot_path != "" and _screen == "" and _shot_at < 0.0 and elapsed > 4.0:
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


## The one place the host (or an offline match) decides the match is over.
func _check_end() -> void:
	if state != "playing":
		return
	if rules.is_over():
		_end_match()
	elif _autotest and elapsed >= _autotest_seconds:
		_end_match()


func _process(delta: float) -> void:
	if _perf:
		_perf_tick(delta)
	hud.update_hud(delta)
	if fx_enabled:
		for c in combatants:
			c.update_team_marker(player if state == "playing" or state == "countdown" else null)
	if state == "menu" or state == "ended":
		_fly_by(delta)
	if _screenshot_path != "":
		_screenshot_tick(delta)


## --perf: one line a second with frame rate, worst frame and where the time went.
func _perf_tick(delta: float) -> void:
	_perf_t += delta
	_perf_frames += 1
	_perf_worst = maxf(_perf_worst, delta)
	if _perf_t < 1.0:
		return
	var rs := RenderingServer
	print("PERF state=%s fps=%.1f worst=%.0fms process=%.1fms physics=%.1fms draws=%d objects=%d prims=%dk vram=%dMB (tex %dMB, buf %dMB) nodes=%d" % [
		state, _perf_frames / _perf_t, _perf_worst * 1000.0,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576,
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576,
		rs.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	_perf_t = 0.0
	_perf_frames = 0
	_perf_worst = 0.0


## Slow orbit over the arena behind the menus.
func _fly_by(delta: float) -> void:
	if _view.size() == 6:
		return
	_orbit_t += delta * 0.035
	var a := _orbit_t + 0.9
	var pos := Vector3(cos(a) * map.fly_radius, map.fly_height + sin(_orbit_t * 1.7) * map.fly_height * 0.18, sin(a) * map.fly_radius)
	_spectator.make_current()
	_spectator.look_at_from_position(pos, map.fly_target, Vector3.UP)


func _screenshot_tick(delta: float) -> void:
	if not (_screen in ["title", "select", "settings", "match", "results_shot"] or (_screen == "" and state == "menu")):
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
		local_hit_feedback(victim.global_position, amount, head, lethal)
	if victim == player:
		var info := hit_source_info(attacker, victim.last_hit_source)
		local_hurt_feedback(amount, attacker.global_position if attacker else victim.global_position, info[0], info[1], info[2])
	if net:
		net.on_hit(attacker, victim, amount, head, lethal)


func local_hit_feedback(victim_pos: Vector3, amount: float, head: bool, lethal: bool) -> void:
	hud.hit_marker(head, lethal, amount)
	if Settings.damage_numbers:
		_damage_number(victim_pos + Vector3(randf_range(-0.4, 0.4), 2.1, randf_range(-0.4, 0.4)), amount, head)
	play_ui("hit_kill" if lethal else ("hit_head" if head else "hit_body"))
	if player and player.viewmodel and lethal:
		player.add_shake(0.25)


func local_hurt_feedback(amount: float, from: Vector3, who := "", what := "", color := Color.WHITE) -> void:
	hud.hurt(amount, from, who, what, color)
	play_ui("hurt")


func _on_died(victim: Combatant, killer: Combatant) -> void:
	var weapon_name := "the drop"
	if authority and rules:
		victim.respawn_t = rules.respawn_time
	if killer and killer != victim:
		weapon_name = killer.weapon.get("name", "")
		if authority:  # online clients get kills and score from host snapshots
			killer.kills += 1
			if rules:
				rules.on_kill(killer, victim)
	hud.feed(killer if killer != victim else null, victim, weapon_name, victim.last_hit_head)
	if killer == player and victim != player:
		hud.elimination(victim, victim.last_hit_head)


## [callsign, weapon/ability/ultimate name, hero colour] for the "hit by" HUD line.
static func hit_source_info(attacker: Combatant, source: String) -> Array:
	if attacker == null or not is_instance_valid(attacker):
		return ["", "", Color.WHITE]
	var what := ""
	match source:
		"ability":
			what = attacker.hero.get("ability", {}).get("name", "")
		"ultimate":
			what = attacker.hero.get("ultimate", {}).get("name", "")
		_:
			what = attacker.weapon.get("name", "")
	return [str(attacker.hero.get("callsign", "")), what.to_upper(), Color(attacker.hero.get("glow", "#ffffff"))]


## Is this point inside a live ground warning (Meteor Chorus landing circles)?
func in_warning_zone(at: Vector3) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	_warn_zones = _warn_zones.filter(func(z): return z[2] > now)
	for z in _warn_zones:
		var off: Vector3 = at - z[0]
		if Vector2(off.x, off.z).length() < z[1] and absf(off.y) < 3.0:
			return true
	return false


func has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Combatant.WORLD_MASK)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func area_damage(center: Vector3, radius: float, damage: float, owner_c: Combatant, need_los := true, source := "ultimate") -> void:
	for e in enemies_of(owner_c):
		if e.global_position.distance_to(center) < radius and (not need_los or has_line_of_sight(center + Vector3(0, 1, 0), e.global_position + Vector3(0, 1, 0))):
			e.take_damage(damage, owner_c, false, source)


## Burst damage that drops to 70% at the edge, as in the web prototype. `slow` seconds of slow.
## With a `cap_group`, each enemy takes damage from at most `cap_hits` bursts of that group.
func explode(at: Vector3, radius: float, damage: float, owner_c: Combatant, slow := 0.0, source := "ability", cap_group := "", cap_hits := 0) -> void:
	for e in enemies_of(owner_c):
		var centre := e.global_position + Vector3(0, 0.9, 0)
		var d := centre.distance_to(at)
		if d <= radius and has_line_of_sight(at + Vector3(0, 0.3, 0), centre):
			if cap_group != "" and not e.take_capped_hit(cap_group, cap_hits):
				continue
			e.take_damage(damage * (1.0 - 0.3 * d / radius), owner_c, false, source)
			if slow > 0.0:
				e.slow_t = maxf(e.slow_t, slow)
	spawn_ring(Vector3(at.x, 0.0, at.z), Color(owner_c.hero.get("color", "#ffffff")), radius * 2.1)
	if fx_enabled:
		Vfx.explosion(self, at, Color(owner_c.hero.get("color", "#ffffff")), radius)
	if net and authority:
		net.fx("boom", [at, Color(owner_c.hero.get("color", "#ffffff")), radius])
	play_sfx("explosion", at, 0.0, true)


func spawn_projectile(owner_c: Combatant, at: Vector3, vel: Vector3, damage: float, radius: float, homing: bool, gravity: float, size := 0.3, source := "ability", cap_group := "", cap_hits := 0) -> void:
	var p := Projectile.new()
	p.source = source
	p.cap_group = cap_group
	p.cap_hits = cap_hits
	add_child(p)
	p.setup(self, owner_c, at, vel, damage, radius, homing, gravity, size)
	if net:
		net.register_entity(p, "proj", owner_c, [at, vel, damage, radius, homing, gravity, size])


## Meteor Chorus. Meteors land one after another, each landing spot glows on the
## ground before it hits (a red warning circle that fills as the meteor falls), and
## an enemy can be hit by at most METEOR_HITS_PER_TARGET meteors from one cast, so
## the ultimate zones an area instead of deleting whoever stands in it.
const METEOR_SCATTER := 6.5
const METEOR_RADIUS := 3.8
const METEOR_STAGGER := 0.14  # seconds between meteors
const METEOR_FALL_SPEED := 18.0  # starting fall speed; slower than before so the warning is readable
const METEOR_HITS_PER_TARGET := 2


func spawn_barrage(owner_c: Combatant, center: Vector3, count: int, damage: float) -> void:
	var space := get_world_3d().direct_space_state
	var cast_id := "meteor:%d:%d" % [owner_c.get_instance_id(), Time.get_ticks_msec()]
	var color := Color(owner_c.hero.get("color", "#ffffff"))
	for i in count:
		var target := center + Vector3(randf_range(-METEOR_SCATTER, METEOR_SCATTER), 0, randf_range(-METEOR_SCATTER, METEOR_SCATTER))
		# land on the floor under the scatter point, not in mid-air beside a ledge
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(target + Vector3.UP * 4.0, target + Vector3.DOWN * 12.0, Combatant.WORLD_MASK))
		if not floor_hit.is_empty():
			target = floor_hit.position
		# Meteors fall from under any roof above the landing point, so the ultimate works
		# indoors (Neon Vault's ceiling used to swallow every meteor) and under skywalks.
		var h := 30.0 + randf_range(0, 8)
		var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(target + Vector3.UP, target + Vector3.UP * (h + 1.0), Combatant.WORLD_MASK))
		if not roof.is_empty():
			h = maxf(3.0, roof.position.y - target.y - 1.0)
		# fall time for METEOR_FALL_SPEED down plus 16 m/s² gravity; the sideways drift lands on target
		var v0 := METEOR_FALL_SPEED
		var t := (-v0 + sqrt(v0 * v0 + 32.0 * h)) / 16.0
		var drift := Vector3(randf_range(-5, 5), 0, randf_range(-5, 5)) * (h / 34.0)
		var start := target + drift + Vector3(0, h, 0)
		var vel := Vector3(-drift.x / t, -v0, -drift.z / t)
		var delay := i * METEOR_STAGGER
		telegraph(target, METEOR_RADIUS, color, delay + t)
		_launch_meteor.call_deferred(owner_c, start, vel, damage, delay, cast_id)


func _launch_meteor(owner_c: Combatant, start: Vector3, vel: Vector3, damage: float, delay: float, cast_id: String) -> void:
	if delay > 0.0:
		await get_tree().create_timer(delay, false).timeout
	if state != "playing" or not is_instance_valid(owner_c):
		return
	spawn_projectile(owner_c, start, vel, damage, METEOR_RADIUS, false, 16.0, 0.45, "ultimate", cast_id, METEOR_HITS_PER_TARGET)


## A danger circle on the ground: outline at full size and a fill that grows until
## `life` runs out, so you can see where something lands and how long you have.
func telegraph(at: Vector3, radius: float, color: Color, life: float) -> void:
	if net and authority:
		net.fx("warn", [at, radius, color, life])
	_warn_zones.append([at, radius, Time.get_ticks_msec() / 1000.0 + life])
	if _headless:
		return
	var root := Node3D.new()
	root.position = at + Vector3(0, 0.08, 0)
	add_child(root)
	var warn := color.lerp(Color("ff3b5c"), 0.55)
	var edge := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius - 0.12
	tm.outer_radius = radius
	tm.rings = 48
	edge.mesh = tm
	edge.scale = Vector3(1, 0.2, 1)
	var em := _fx_material(warn)
	em.albedo_color.a = 0.95
	em.no_depth_test = false
	edge.material_override = em
	root.add_child(edge)
	var fill := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.02
	cm.radial_segments = 40
	fill.mesh = cm
	var fm := _fx_material(warn)
	fm.albedo_color.a = 0.28
	fill.material_override = fm
	fill.scale = Vector3(0.05, 1, 0.05)
	root.add_child(fill)
	var tw := create_tween()
	tw.tween_property(fill, "scale", Vector3(1, 1, 1), maxf(0.05, life))
	tw.tween_callback(root.queue_free)


func spawn_heal_field(owner_c: Combatant, at: Vector3) -> void:
	var f := HealField.new()
	add_child(f)
	f.setup(self, owner_c, at)
	if net:
		net.register_entity(f, "field", owner_c, [at])


func spawn_mine(owner_c: Combatant, at: Vector3) -> void:
	var m := SnareMine.new()
	add_child(m)
	m.setup(self, owner_c, at)
	if net:
		net.register_entity(m, "mine", owner_c, [at])


func spawn_turret(owner_c: Combatant, at: Vector3) -> void:
	var d := WispDrone.new()
	add_child(d)
	d.setup(self, owner_c, at + Vector3(0, 1.15, 0), true)
	if net:
		net.register_entity(d, "drone", owner_c, [at + Vector3(0, 1.15, 0), true])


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
			e.take_damage(damage, owner_c, false, "ultimate")
	var beam_color := Color(owner_c.hero.get("glow", "#ffffff"))
	play_fx("beam", [origin - Vector3(0, 0.3, 0) + dir * 0.8, end, beam_color])
	if net and authority:
		net.fx("beam", [origin - Vector3(0, 0.3, 0) + dir * 0.8, end, beam_color])


func spawn_drone(owner_c: Combatant, forward: Vector3) -> void:
	var d := WispDrone.new()
	add_child(d)
	var at := owner_c.global_position + Vector3(0, 1.9, 0) + forward * 1.8
	d.setup(self, owner_c, at)
	if net:
		net.register_entity(d, "drone", owner_c, [at, false])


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
	if not authority or not (body is Combatant) or not area.get_meta("ready"):
		return
	var c := body as Combatant
	if not c.alive or c.hp >= c.max_hp:
		return
	c.heal(HEALTH_PACK_HEAL)
	play_sfx("pickup", area.global_position, 2.0)
	if c == player:
		play_ui("heal")
	var index := _health_packs.find(area)
	set_pack_ready(index, false)
	get_tree().create_timer(HEALTH_PACK_RESPAWN).timeout.connect(func():
		if is_instance_valid(area):
			set_pack_ready(index, true))


func set_pack_ready(index: int, ready: bool) -> void:
	if index < 0 or index >= _health_packs.size():
		return
	var area := _health_packs[index]
	area.set_meta("ready", ready)
	for ch in area.get_children():
		if ch is MeshInstance3D:
			ch.visible = ready
	if net and authority and state == "playing":
		net.on_pack(index, ready)


# ------------------------------------------------------------------ effects
const MAX_VOICES := 32
var _voices := 0
var _headless := DisplayServer.get_name() == "headless"  # no audio device in CI or smoke tests


## Positional sound with a little pitch variation so repeats don't sound robotic.
## `loud` sounds (guns, explosions) carry further. Online, the host forwards it to clients.
func play_sfx(sound: String, at: Vector3, volume_db := 0.0, loud := false, exclude_peer := 0) -> void:
	if net and authority:
		net.fx("sfx", [sound, at, volume_db, loud], exclude_peer)
	play_sfx_local(sound, at, volume_db, loud)


## Same, but never sent to online clients (footsteps and other sounds each peer makes itself).
func play_sfx_local(sound: String, at: Vector3, volume_db := 0.0, loud := false) -> void:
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
	# gunshots carry a long, dark tail that reaches across the map
	var tail: String = Sfx.TAILS.get(sound, "")
	if tail != "" and _voices < MAX_VOICES:
		var t := AudioStreamPlayer3D.new()
		t.stream = Sfx.get_stream(tail)
		t.bus = "SFX"
		t.volume_db = volume_db - 4.0
		t.pitch_scale = p.pitch_scale
		t.unit_size = 40.0
		t.max_distance = 220.0
		t.attenuation_filter_cutoff_hz = 2500.0
		t.attenuation_filter_db = -18.0
		t.position = at
		add_child(t)
		_voices += 1
		t.finished.connect(func():
			_voices -= 1
			t.queue_free())
		t.play()


func play_ui(sound: String) -> void:
	Audio.sfx2d(sound, -3.0, randf_range(0.97, 1.03))


func _listener_distance(at: Vector3) -> float:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position.distance_to(at) if cam else 0.0


# ------------------------------------------------------------------ vfx hooks
func muzzle_fx(c: Combatant, at: Vector3, dir: Vector3, color: Color) -> void:
	if not fx_enabled:
		return
	var big: bool = c.weapon.get("type", "") in ["shotgun", "sniper"]
	if c == player and player.viewmodel and player.viewmodel.visible:
		# the viewmodel draws its own flash on the barrel; light the room around the player
		Vfx.flash_light(self, at, color, float(c.feel.get("flash", 1.0)))
	elif _listener_distance(at) < 70.0:
		Vfx.muzzle_flash(self, at, dir, color, big)


func impact_fx(at: Vector3, normal: Vector3, color: Color) -> void:
	if fx_enabled and _listener_distance(at) < 60.0:
		Vfx.impact(self, at, normal, color)
		_decal(at, normal, color)
		play_sfx_local("impact", at, -10.0)


## Scorch marks where shots land: a small pool, oldest reused first.
func _decal(at: Vector3, normal: Vector3, color: Color) -> void:
	if Settings.decals <= 0:
		return
	var cap: int = [0, 40, 120][clampi(Settings.decals, 0, 2)]
	var d: Decal
	if _decals.size() < cap:
		d = Vfx.make_decal()
		add_child(d)
	else:
		d = _decals.pop_front()
	_decals.append(d)
	Vfx.place_decal(d, at, normal, color)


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


func spawn_tracer(from: Vector3, to: Vector3, color: Color, exclude_peer := 0, style := {}) -> void:
	if net and authority:
		net.fx("tracer", [from, to, color, style], exclude_peer)
	_tracer_local(from, to, color, style)


func _tracer_local(from: Vector3, to: Vector3, color: Color, style: Dictionary) -> void:
	if _headless:
		return
	if fx_enabled:
		Vfx.tracer(self, from, to, color, style)
	else:
		_spawn_line(from, to, color, 0.03, 0.12)
	# a shot that passes close to your head whizzes by
	if player and player.alive and from.distance_to(player.global_position) > 3.0:
		var head := player.global_position + Vector3(0, Combatant.EYE_HEIGHT, 0)
		var pts := Geometry3D.get_closest_point_to_segment(head, from, to)
		if pts.distance_to(head) < 2.2 and to.distance_to(head) > 1.0:
			play_sfx_local("bullet_whiz", pts, -4.0)


func spawn_ring(at: Vector3, color: Color, radius: float) -> void:
	if net and authority:
		net.fx("ring", [at, color, radius])
	if _headless:
		return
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
	var winner := rules.winner() if rules else "draw"
	if combatants.is_empty():
		push_error("Match ended with no combatants")
		get_tree().quit(1)
		return
	var mvp: Combatant = combatants[0]
	for c in combatants:
		if c.kills > mvp.kills or (c.kills == mvp.kills and c.damage_dealt > mvp.damage_dealt):
			mvp = c
	if net and authority:
		net.on_end()
	if authority:
		var report := MatchReport.build(self)
		match_reported.emit(report)
		Telemetry.match_finished(report)
	if _autotest:
		_report_and_quit()
		return
	var my_team := player.team if player else "blue"
	var outcome := "draw" if winner == "draw" else ("victory" if winner == my_team else "defeat")
	hud.set_in_match(false)
	Audio.play_music("")
	Audio.ui(outcome if outcome != "draw" else "defeat")
	results.show_results(self, outcome, mvp)
	if _screen == "results":
		_screen = "results_shot"
		_shot_wait = 0.0


## Online client: the host's _end message arrived.
func end_match_from_host() -> void:
	if state == "playing":
		_end_match()


func _report_and_quit() -> void:
	if _quitting:
		return
	_quitting = true
	var polys := nav_region.navigation_mesh.get_polygon_count()
	var total_kills := 0
	var total_damage := 0.0
	print("AUTOTEST map=%s mode=%s nav_polygons=%d seconds=%.1f score_blue=%d score_red=%d ultimates=%d" % [map_id, mode.get("id", ""), polys, elapsed, score.blue, score.red, ultimates_used])
	if rules and authority:
		print("AUTOTEST objective %s ok=%s" % [rules.autotest_report(), rules.autotest_ok()])
	for c in combatants:
		total_kills += c.kills
		total_damage += c.damage_dealt
		print("AUTOTEST %s team=%s hero=%s kills=%d deaths=%d damage=%d pos=%s" % [c.display_name, c.team, c.hero.get("id", ""), c.kills, c.deaths, int(c.damage_dealt), c.global_position.snapped(Vector3.ONE * 0.1)])
	var ok := polys > 0 and total_kills > 0 and total_damage > 0.0
	if rules and authority:
		ok = ok and rules.autotest_ok()
	if net:
		ok = _report_net() and ok
		await get_tree().create_timer(1.0).timeout  # let the last reliable messages reach the other side
	if Hub.state == "linked" and authority:  # the host or solo player uploads; clients do not
		await Hub.wait_for_uploads()
		print("AUTOTEST HUB linked_as=%s upload=%s" % [Hub.linked_id(), Hub.last_upload])
		ok = ok and Hub.last_upload == "ok"
	await Telemetry.wait_for_sends()
	print("AUTOTEST result=%s" % ("PASS" if ok else "FAIL"))
	Sfx.clear()
	Net.leave()
	get_tree().quit(0 if ok else 1)


## Drop-in/drop-out test: this client joined mid-match; check it got the match, then leave.
func _leave_early() -> void:
	if _quitting:
		return
	_quitting = true
	var ok := net.snapshots_received > 60 and player != null and combatants.size() == 6
	print("AUTOTEST NET late_client snapshots=%d combatants=%d hero=%s team=%s" % [net.snapshots_received, combatants.size(), player.hero.get("id", "") if player else "-", player.team if player else "-"])
	print("AUTOTEST result=%s" % ("PASS" if ok else "FAIL"))
	state = "ended"
	Net.leave()
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(0 if ok else 1)


## Extra checks for the online test. Each side checks what only it can see.
func _report_net() -> bool:
	var humans := combatants.filter(func(c): return c.is_player)
	print("AUTOTEST NET role=%s humans=%d snapshots=%d remote_shots=%d remote_abilities=%d entities_seen=%d corrections=%d late_joins=%d drops=%d" % [
		"host" if authority else "client", humans.size(), net.snapshots_received, net.remote_shots, net.remote_abilities, net.entities_seen, net.corrections, net.late_joins, net.drops])
	if authority:
		var remote := combatants.filter(func(c): return c is NetPuppet)
		var remote_damage := 0.0
		for c in remote:
			remote_damage += c.damage_dealt
		print("AUTOTEST NET remote_players=%d remote_damage=%d" % [remote.size(), int(remote_damage)])
		# a client joined, its shots reached the host, and lag-compensated hits landed
		return remote.size() >= 1 and net.remote_shots > 0 and remote_damage > 0.0
	print("AUTOTEST NET final_blue=%s final_red=%s my_damage=%d" % [net.final_result.get("blue", "?"), net.final_result.get("red", "?"), int(player.damage_dealt) if player else -1])
	# snapshots flowed, the host's result arrived, and the host credited this client's damage
	return net.snapshots_received > 100 and not net.final_result.is_empty() and player != null and player.damage_dealt > 0.0


# ------------------------------------------------------------------ online match
## Host: turns the lobby into a match config. Humans keep their team and hero;
## bots fill each team to three, covering the roles the humans left open.
func build_net_config(lobby_players: Dictionary) -> Dictionary:
	var slots := []
	for team in ["blue", "red"]:
		var peers: Array = lobby_players.keys().filter(func(p): return lobby_players[p].team == team)
		peers.sort()
		var classes: Array[String] = []
		for p in peers:
			var h: String = lobby_players[p].hero
			if h == "":
				h = _pick_hero_for(classes)
			classes.append(HeroDB.get_hero(h).get("className", ""))
			slots.append({"id": slots.size(), "team": team, "hero": h, "name": lobby_players[p].name, "peer": p})
		for i in Net.TEAM_SIZE - peers.size():
			var h := _pick_hero_for(classes)
			classes.append(HeroDB.get_hero(h).get("className", ""))
			slots.append({"id": slots.size(), "team": team, "hero": h, "name": next_bot_name(), "peer": 0})
	for slot in slots:
		slot.pos = spawn_point(slot.team)
		slot.alive = true
	return {"slots": slots, "blue": 0, "red": 0, "time_left": float(mode.get("duration", 300)), "elapsed": 0.0, "packs": [],
		"map": map_id, "mode": mode.get("id", "tdm")}


## A hero for the first role the team does not have yet, or any hero once all three are covered.
func _pick_hero_for(taken_classes: Array[String]) -> String:
	var options: Array = []
	for cls in ["fighter", "mage", "healer"]:
		if not taken_classes.has(cls):
			options = HeroDB.heroes.values().filter(func(h): return h.get("className", "") == cls)
			break
	if options.is_empty():
		options = HeroDB.heroes.values().filter(func(h): return HeroDB.PLAYABLE.has(h.get("id", "")))
	return options.pick_random().get("id", "bulwark")


## Host: the match as it stands, for a player joining mid-match.
func current_net_config() -> Dictionary:
	var slots := []
	for c in combatants:
		slots.append({"id": c.net_id, "team": c.team, "hero": c.hero.get("id", ""), "name": c.display_name,
			"peer": net.peer_of(c), "pos": c.global_position, "alive": c.alive})
	var packs := []
	for a in _health_packs:
		packs.append(a.get_meta("ready"))
	return {"slots": slots, "blue": score.blue, "red": score.red, "time_left": time_left, "elapsed": elapsed, "packs": packs,
		"map": map_id, "mode": mode.get("id", "tdm"), "rules": rules.sync_state() if rules else []}


## Every peer: build the match the host described.
func start_net_match(config: Dictionary) -> void:
	if state == "playing":
		return
	net = _net_node
	authority = Net.is_host
	var cfg_map: String = config.get("map", Maps.DEFAULT)
	if cfg_map != map_id or _scenery_stale():
		load_map(cfg_map)
	set_mode(config.get("mode", "tdm"))
	_setup_rules()
	net.begin(self)
	net.suppress = true
	for slot in config.slots:
		var c := _spawn_slot(slot)
		if not slot.get("alive", true):
			c.hide_dead(Combatant.RESPAWN_TIME)
		net.next_id = maxi(net.next_id, int(slot.id) + 1)
	net.suppress = false
	score = {"blue": int(config.blue), "red": int(config.red)}
	time_left = float(config.time_left)
	elapsed = float(config.elapsed)
	if elapsed <= 0.0:
		rules.start()
		time_left = float(config.time_left) if mode.get("duration", 0) > 0 else time_left
	rules.apply_state(config.get("rules", []))
	if authority:
		_begin_report()
		for c in combatants:
			c.joined_at = elapsed
	var packs: Array = config.get("packs", [])
	for i in packs.size():
		set_pack_ready(i, packs[i])
	state = "playing"  # online matches skip the countdown: peers join at different moments
	menu.visible = false
	Audio.play_music("match")
	hud.set_in_match(true)
	lobby.visible = false
	if player and _autotest:
		player.autopilot = Autopilot.new(player)
	elif player:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _spawn_slot(slot: Dictionary) -> Combatant:
	var c: Combatant
	var peer := int(slot.peer)
	if peer == Net.my_id():
		player = Player.new()
		c = player
		c.setup(self, slot.hero, slot.team, slot.name)
	elif peer == 0 and authority:
		c = Bot.new()
		c.setup(self, slot.hero, slot.team, slot.name)
	else:
		var np := NetPuppet.new()
		np.setup_puppet(self, slot.hero, slot.team, slot.name, peer, authority)
		c = np
	c.net_id = int(slot.id)
	if peer != 0:  # humans: the host credits their web hub careers in the match report
		c.hub_id = Hub.linked_id() if peer == Net.my_id() else str(Net.hub_ids.get(peer, ""))
	_add_combatant(c)
	net.by_id[c.net_id] = c
	var at: Vector3 = slot.get("pos", spawn_point(c.team))
	c.respawn(at, (Vector3(0, at.y, 0) - at).normalized())
	c.spawn_guard_t = 0.0
	return c


## Swaps one combatant for another in the same slot (drop-in and drop-out).
func replace_combatant(old: Combatant, slot: Dictionary) -> Combatant:
	var at := old.global_position
	var was_alive := old.alive
	var respawn_in := old.respawn_t
	if authority and state == "playing":
		departed.append(MatchReport.player_line(self, old, old.net_id, false, true))
	combatants.erase(old)
	net.by_id.erase(old.net_id)
	if old == player:
		player = null
	old.queue_free()
	net.suppress = true
	slot.pos = at
	var c := _spawn_slot(slot)
	net.suppress = false
	if not was_alive:
		c.hide_dead(respawn_in)
	# drones, mines and projectiles keep working for whoever holds the slot now
	for n in get_children():
		if n is Bot and n.target == old:
			n.target = null
		elif "owner_c" in n and n.owner_c == old:
			n.owner_c = c
		if n is WispDrone and n.locked == old:
			n.locked = null
	for t in squad_focus:
		if squad_focus[t] == old:
			squad_focus[t] = null
	return c


## Online client: a visual-only copy of a host entity (projectile, drone, mine, heal field).
func spawn_entity_puppet(kind: String, owner_c: Combatant, args: Array) -> Node:
	var n: Node
	match kind:
		"proj":
			var p := Projectile.new()
			p.puppet = true
			add_child(p)
			p.setup(self, owner_c, args[0], args[1], args[2], args[3], args[4], args[5], args[6])
			n = p
		"drone":
			var d := WispDrone.new()
			d.puppet = true
			add_child(d)
			d.setup(self, owner_c, args[0], args[1])
			n = d
		"mine":
			var m := SnareMine.new()
			m.puppet = true
			add_child(m)
			m.setup(self, owner_c, args[0])
			n = m
		"field":
			var f := HealField.new()
			f.puppet = true
			add_child(f)
			f.setup(self, owner_c, args[0])
			n = f
	return n


## Online client: a cosmetic event from the host.
func play_fx(kind: String, args: Array) -> void:
	match kind:
		"line":
			if not _headless:
				_spawn_line(args[0], args[1], args[2], args[3], args[4])
		"tracer":
			_tracer_local(args[0], args[1], args[2], args[3] if args.size() > 3 else {})
		"ring":
			spawn_ring(args[0], args[1], args[2])
		"sfx":
			play_sfx_local(args[0], args[1], args[2] if args.size() > 2 else 0.0, args[3] if args.size() > 3 else false)
		"beam":
			if fx_enabled:
				Vfx.beam(self, args[0], args[1], args[2])
			elif not _headless:
				_spawn_line(args[0], args[1], args[2], 0.35, 0.5)
		"boom":
			if fx_enabled:
				Vfx.explosion(self, args[0], args[1], args[2])
		"warn":
			telegraph(args[0], args[1], args[2], args[3])


func _take_screenshot() -> void:
	var path := _screenshot_path
	_screenshot_path = ""
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("Saved screenshot to %s" % path)
	get_tree().quit(0)
