class_name Combatant
extends CharacterBody3D
## Shared body, movement, weapon, ability and ultimate logic for players and bots.
## Numbers come from the hero data (data/heroes.json), so tuning stays in one place.

signal died(victim: Combatant, killer: Combatant)

const GRAVITY := 22.0
const JUMP_SPEED := 8.4
const GROUND_ACCEL := 60.0
const AIR_ACCEL := 12.0
const FRICTION := 10.0
const SLIDE_FRICTION := 1.6
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.12
const SPRINT_MULT := 1.3
const CROUCH_MULT := 0.55
const SLIDE_BOOST := 1.25
const SLIDE_TIME := 0.75
const DASH_SPEED := 26.0
const DASH_TIME := 0.35  # 26 m/s for 0.35 s: Ram Plate covers the nine metres its description promises
const ULT_PER_DAMAGE := 0.38
const ULT_PER_HEAL := 0.27  # healing charges the ultimate a little slower than damage
const HEAD_HEIGHT := 1.45
const HEADSHOT_MULT := 1.5
const RESPAWN_TIME := 3.0
const EYE_HEIGHT := 1.6
const WORLD_MASK := 1
const SHOT_MASK := 1 | 2

var game: Node
var hero: Dictionary
var weapon: Dictionary
var feel: Dictionary  # data/weapon_feel.json: recoil, tracer, sound (looks and feel only)
var team := "blue"
var display_name := ""
var is_player := false
var net_id := -1  # slot id in online matches

var max_hp := 100.0
var hp := 100.0
var alive := true
var respawn_t := 0.0
var spawn_guard_t := 0.0

var ammo := 0
var reload_t := 0.0
var fire_cd := 0.0
var ability_cd := 0.0
var ult_charge := 0.0
var buff_t := 0.0  # Kinetic Overdrive: speed and damage buff
var shield := 0.0  # overshield from Aegis Bloom and the Cogstorm Turret, absorbed first
var slow_t := 0.0  # Snare Mine slow
var aura_t := 0.0  # Iron Hurricane
var _aura_tick := 0.0
var last_attacker_pos := Vector3.ZERO

var dash_t := 0.0
var dash_dir := Vector3.ZERO
var dash_hits: Array = []

var slide_t := 0.0
var coyote_t := 0.0
var jump_buffer_t := 0.0
var crouching := false
var _pad_cd := 0.0  # after a launch pad throw, so the same pad can't fire twice
var _pad_speed := 0.0  # flat speed of the current launch pad flight (0 when not in one)

var kills := 0
var deaths := 0
var damage_dealt := 0.0
# match stats for the match report (scripts/match_report.gd); counted on the host only
var damage_taken := 0.0
var healing_done := 0.0  # hero healing given to allies or self, not health packs
var damage_by := {"weapon": 0.0, "ability": 0.0, "ultimate": 0.0}  # damage dealt, split by source
var abilities_used := 0
var ultimates_used := 0
var headshot_kills := 0
var joined_at := 0.0  # game.elapsed when this combatant entered the match
var hub_id := ""  # linked web hub account, set by the Hub autoload; "" for bots and unlinked players
var last_hit_head := false  # was the most recent hit taken a headshot (for the kill feed)
var last_hit_source := "weapon"  # weapon, ability or ultimate: what the most recent hit taken came from
var ult_kills := 0  # kills where the killing blow came from this hero's ultimate
var ult_charge_times: Array[float] = []  # seconds each ultimate took to charge, for ult pacing
var _ult_charge_from := -1.0  # game.elapsed when the current charge started
var _capped_hits := {}  # Meteor Chorus cast id -> hits taken from it (per-target cap)

var _step_t := 0.0
var _was_on_floor := true
var _fall_speed := 0.0
var _life_id := 0  # bumps on every death and respawn, so stale death timers do nothing

const ABILITY_SOUND := {"dash": "dash", "drone": "drone_deploy", "slam": "slam", "orb": "orb_launch", "healField": "heal_field", "mine": "mine_place"}
const ULT_SOUND := {"overdrive": "ult_overdrive", "beam": "ult_beam", "aura": "ult_aura", "barrage": "ult_barrage", "turret": "ult_turret", "teamHeal": "ult_team_heal"}

var visual: Node3D
var model: HeroModel  # real hero model, when art/heroes/<id>.glb exists
var _body_mesh: MeshInstance3D
var _shape: CollisionShape3D


func setup(p_game: Node, hero_id: String, p_team: String, p_name: String) -> void:
	game = p_game
	hero = HeroDB.get_hero(hero_id)
	weapon = hero.get("weapon", {})
	feel = HeroDB.get_feel(hero_id)
	team = p_team
	display_name = p_name
	max_hp = float(hero.get("hp", 150))
	hp = max_hp
	ammo = int(weapon.get("ammo", 6))
	collision_layer = 2
	collision_mask = WORLD_MASK
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(42)
	_build_body()


func _build_body() -> void:
	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.8
	_shape.shape = cap
	_shape.position.y = 0.9
	add_child(_shape)

	# Placeholder hero model: suit capsule, pearl chest plate, lit visor, team ring.
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	var suit_color := Color(hero.get("color", "#ffffff"))
	var glow := Color(hero.get("glow", "#ffffff"))
	_body_mesh = MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.45
	cm.height = 1.8
	_body_mesh.mesh = cm
	_body_mesh.position.y = 0.9
	var suit := StandardMaterial3D.new()
	suit.albedo_color = suit_color
	suit.roughness = 0.42
	suit.metallic = 0.15
	_body_mesh.material_override = suit
	visual.add_child(_body_mesh)

	var plate := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.7, 0.55, 0.25)
	plate.mesh = pm
	plate.position = Vector3(0, 1.2, -0.3)
	var pearl := StandardMaterial3D.new()
	pearl.albedo_color = Color("fbf9ff")
	pearl.roughness = 0.2
	pearl.metallic = 0.4
	plate.material_override = pearl
	visual.add_child(plate)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.5, 0.14, 0.12)
	visor.mesh = vm
	visor.position = Vector3(0, 1.58, -0.4)
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = glow
	vmat.emission_enabled = true
	vmat.emission = glow
	vmat.emission_energy_multiplier = 4.0
	visor.material_override = vmat
	visual.add_child(visor)

	# Team identity lives in a rim ring, so suit colours stay per hero.
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.68
	ring.mesh = tm
	ring.position.y = 0.05
	var rmat := StandardMaterial3D.new()
	var tc: Color = MapBase.TEAM_GLOW[team]
	rmat.albedo_color = tc
	rmat.emission_enabled = true
	rmat.emission = tc
	rmat.emission_energy_multiplier = 3.0
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = rmat
	visual.add_child(ring)

	# Real model from art/heroes/ replaces the capsule, plate and visor; the team ring stays.
	model = HeroModel.try_load(hero.get("id", ""), float(hero.get("model_yaw", 0.0)))
	if model:
		for n in [_body_mesh, plate, visor]:
			n.visible = false
		visual.add_child(model.root)
		model.set_team_rim(tc)
	_build_team_marker(tc)


## Overhead team marker: allies get their callsign in team blue (seen through walls,
## as in most team shooters), enemies a red chevron that walls do hide. Sized in
## screen space, so a hero far down a long lane still reads as friend or foe.
var _marker: Label3D


func _build_team_marker(tc: Color) -> void:
	if game == null or not game.fx_enabled:
		return
	_marker = Label3D.new()
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.fixed_size = true
	_marker.pixel_size = 0.0007
	_marker.font_size = 30
	_marker.outline_size = 9
	_marker.outline_modulate = Color(0.04, 0.02, 0.1, 0.8)
	_marker.position = Vector3(0, 2.35, 0)
	_marker.modulate = tc
	_marker.visible = false
	add_child(_marker)


## Called by the game each frame for the local view.
func update_team_marker(viewer: Combatant) -> void:
	if _marker == null:
		return
	if viewer == null or viewer == self or not alive or not visible:
		_marker.visible = false
		return
	_marker.visible = true
	if viewer.team == team:
		_marker.text = str(hero.get("callsign", display_name))
		_marker.no_depth_test = true
		_marker.font_size = 22
	else:
		_marker.text = "▼"
		_marker.no_depth_test = false
		_marker.font_size = 34


# ------------------------------------------------------------------ aim hooks
func aim_origin() -> Vector3:
	return global_position + Vector3(0, EYE_HEIGHT, 0)


func aim_direction() -> Vector3:
	return -global_transform.basis.z


func spread_mult() -> float:
	return 1.0


func flat_forward() -> Vector3:
	var d := aim_direction()
	d.y = 0
	return d.normalized() if d.length() > 0.01 else Vector3.FORWARD


# ------------------------------------------------------------------ timers
func tick_timers(delta: float) -> void:
	fire_cd = maxf(0.0, fire_cd - delta)
	ability_cd = maxf(0.0, ability_cd - delta)
	buff_t = maxf(0.0, buff_t - delta)
	slow_t = maxf(0.0, slow_t - delta)
	if aura_t > 0.0 and alive and game.authority:
		aura_t -= delta
		_aura_tick -= delta
		if _aura_tick <= 0.0:
			_aura_tick = 0.5
			game.area_damage(global_position, 7.0, 35.0, self, false)
			game.spawn_ring(global_position, Color(hero.get("color", "#ffffff")), 7.5)
	spawn_guard_t = maxf(0.0, spawn_guard_t - delta)
	if reload_t > 0.0:
		reload_t -= delta
		if reload_t <= 0.0:
			reload_t = 0.0
			ammo = int(weapon.get("ammo", 6))
			game.play_sfx_local("reload_end", global_position + Vector3(0, 1.2, 0), -6.0)


# ------------------------------------------------------------------ movement
## Shared movement: sprint, crouch-slide, coyote time, jump buffer, air control, mantle.
func move_with(wish: Vector3, want_sprint: bool, want_jump: bool, want_crouch: bool, delta: float) -> void:
	var on_floor := is_on_floor()
	coyote_t = COYOTE_TIME if on_floor else maxf(0.0, coyote_t - delta)
	jump_buffer_t = JUMP_BUFFER if want_jump else maxf(0.0, jump_buffer_t - delta)

	var base_speed := float(hero.get("speed", 6.0))
	var speed_mult := (1.35 if buff_t > 0.0 else 1.0) * (0.6 if slow_t > 0.0 else 1.0)
	var horizontal := Vector3(velocity.x, 0, velocity.z)

	if dash_t > 0.0:
		dash_t -= delta
		velocity.x = dash_dir.x * DASH_SPEED
		velocity.z = dash_dir.z * DASH_SPEED
		_dash_contacts()
	else:
		# start a slide when crouching out of a sprint
		if want_crouch and not crouching and on_floor and horizontal.length() > base_speed * 1.05:
			slide_t = SLIDE_TIME
			velocity.x *= SLIDE_BOOST
			velocity.z *= SLIDE_BOOST
			game.play_sfx_local("slide", global_position, -8.0)
		crouching = want_crouch
		if not want_crouch:
			slide_t = 0.0

		var target_speed := base_speed * speed_mult
		if want_sprint and not crouching:
			target_speed *= SPRINT_MULT
		elif crouching:
			target_speed *= CROUCH_MULT

		if slide_t > 0.0 and on_floor:
			slide_t -= delta
			horizontal = horizontal.move_toward(Vector3.ZERO, SLIDE_FRICTION * delta * horizontal.length())
		elif on_floor:
			var target := wish * target_speed
			if wish == Vector3.ZERO:
				horizontal = horizontal.move_toward(Vector3.ZERO, FRICTION * delta * maxf(horizontal.length(), 4.0))
			else:
				horizontal = horizontal.move_toward(target, GROUND_ACCEL * delta)
		elif _pad_speed > 0.0:
			# launch pad flight: players can steer a little (bots ride it straight), and
			# the speed stays the same so the arc still lands
			if is_player:
				horizontal += wish * AIR_ACCEL * 0.5 * delta
			horizontal = horizontal.normalized() * _pad_speed
		else:
			# air control: steer, but never accelerate past the current speed cap
			var cap := maxf(horizontal.length(), target_speed)
			horizontal += wish * AIR_ACCEL * delta
			horizontal = horizontal.limit_length(cap)
		velocity.x = horizontal.x
		velocity.z = horizontal.z

	_pad_cd = maxf(0.0, _pad_cd - delta)
	if on_floor and _pad_cd <= 0.3:
		_pad_speed = 0.0
	if on_floor and _pad_cd <= 0.0 and _check_launch_pads():
		on_floor = false

	if not on_floor:
		velocity.y -= GRAVITY * delta
		_fall_speed = maxf(_fall_speed, -velocity.y)
		_try_mantle(wish)

	if jump_buffer_t > 0.0 and coyote_t > 0.0:
		velocity.y = JUMP_SPEED
		jump_buffer_t = 0.0
		coyote_t = 0.0
		slide_t = 0.0
		game.play_sfx_local("jump", global_position, -8.0)

	move_and_slide()
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	if model:
		model.play_for_speed(flat_speed, delta)
	_footsteps(flat_speed, delta)


## Launch pads: standing on one throws you along its arc (the pad does the looks
## and sound). Returns true on take-off.
func _check_launch_pads() -> bool:
	if game == null or game.get("map") == null:
		return false
	for pad: LaunchPad in game.map.launch_pads:
		if is_instance_valid(pad) and pad.covers(global_position):
			velocity = pad.launch_from(global_position)
			slide_t = 0.0
			dash_t = 0.0
			coyote_t = 0.0
			jump_buffer_t = 0.0
			_fall_speed = 0.0
			_pad_cd = 0.6
			_pad_speed = Vector2(velocity.x, velocity.z).length()
			return true
	return false


## Footstep, landing and slide sounds. Bots make them too, so you can hear flanks.
func _footsteps(flat_speed: float, delta: float) -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor and _fall_speed > 6.0:
		game.play_sfx_local("land", global_position, -4.0 if _fall_speed > 12.0 else -9.0)
	if on_floor:
		_fall_speed = 0.0
	_was_on_floor = on_floor
	if not on_floor or flat_speed < 1.5 or slide_t > 0.0 or (crouching and slide_t <= 0.0):
		_step_t = minf(_step_t, 0.1)
		return
	_step_t -= delta * flat_speed / 6.0
	if _step_t <= 0.0:
		_step_t = 0.42
		game.play_sfx_local("footstep", global_position, -12.0 if not is_player else -16.0)


func _try_mantle(wish: Vector3) -> void:
	# Climb a ledge when airborne, pushing into a wall at chest height with space above it.
	if wish == Vector3.ZERO or velocity.y > 2.0:
		return
	var space := get_world_3d().direct_space_state
	var chest := global_position + Vector3(0, 1.0, 0)
	var q := PhysicsRayQueryParameters3D.create(chest, chest + wish * 0.8, WORLD_MASK)
	if space.intersect_ray(q).is_empty():
		return
	var head := global_position + Vector3(0, 2.2, 0)
	var q2 := PhysicsRayQueryParameters3D.create(head, head + wish * 0.8, WORLD_MASK)
	if space.intersect_ray(q2).is_empty():
		velocity.y = 6.5


# ------------------------------------------------------------------ weapon
func can_fire() -> bool:
	return alive and fire_cd <= 0.0 and reload_t <= 0.0 and ammo > 0 and dash_t <= 0.0


func start_reload() -> void:
	if reload_t > 0.0 or ammo >= int(weapon.get("ammo", 6)):
		return
	reload_t = float(weapon.get("reload", 1.5))
	game.play_sfx_local("reload_start", global_position + Vector3(0, 1.2, 0), -6.0)
	on_reload()


## Hook for the player's reload animation.
func on_reload() -> void:
	pass


## Where tracers leave the gun. The player overrides this with the viewmodel's muzzle.
func muzzle_point(origin: Vector3, dir: Vector3) -> Vector3:
	return origin + dir * 0.6 - Vector3(0, 0.15, 0)


func fire() -> void:
	if not can_fire():
		return
	var origin := aim_origin()
	var dir := aim_direction()
	var shot_seed := randi()
	if game.authority:
		resolve_shot(origin, dir, shot_seed, spread_mult())
	else:
		# Online client: draw the tracers now; the host repeats the shot with the same seed and deals the damage.
		resolve_shot(origin, dir, shot_seed, spread_mult(), -1, 0, false)
		game.net.send_fire(origin, dir, shot_seed, spread_mult())
	game.play_sfx(feel.get("sound", weapon.get("type", "auto")), origin, 0.0, true)
	game.muzzle_fx(self, muzzle_point(origin, dir) + dir * 0.1, dir, Color(hero.get("glow", "#ffffff")))
	if model:
		model.on_fired()
	on_fired()
	ammo -= 1
	fire_cd = float(weapon.get("cooldown", 0.5))
	if ammo <= 0:
		start_reload()


## Traces every pellet of one shot. The seed fixes the pellet spread, so host and client agree.
## With rewind_tick >= 0 (the host resolving a client's shot), enemies are tested where they
## stood at that host tick rather than where they are now: lag compensation.
func resolve_shot(origin: Vector3, dir: Vector3, shot_seed: int, spread_m: float, rewind_tick := -1, exclude_peer := 0, apply := true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = shot_seed
	var aim_basis := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	var spread := float(weapon.get("spread", 0.01)) * spread_m
	var weapon_range := float(weapon.get("range", 60))
	var pellets := int(weapon.get("pellets", 1))
	var base_damage := float(weapon.get("damage", 10)) * (1.5 if buff_t > 0.0 else 1.0)
	var space := get_world_3d().direct_space_state
	var tracer_color := Color(hero.get("glow", "#ffffff"))

	for i in pellets:
		var jitter := aim_basis.x * rng.randf_range(-spread, spread) + aim_basis.y * rng.randf_range(-spread, spread)
		var d := (dir + jitter).normalized()
		var to := origin + d * weapon_range
		var end := to
		var victim: Combatant = null
		var head := false
		if rewind_tick >= 0:
			var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, to, WORLD_MASK))
			var best := weapon_range if wall.is_empty() else origin.distance_to(wall.position)
			end = origin + d * best
			for e in game.enemies_of(self):
				var feet: Vector3 = game.net.position_at(e, rewind_tick)
				var t := _ray_capsule(origin, d, weapon_range, feet)
				if t >= 0.0 and t < best:
					best = t
					victim = e
					end = origin + d * t
					head = end.y - feet.y > HEAD_HEIGHT
		else:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, to, SHOT_MASK, [get_rid()]))
			if not hit.is_empty():
				end = hit.position
				var c = hit.collider
				if not (c is Combatant) and (i == 0 or pellets <= 3 or i % 2 == 0):
					game.impact_fx(end, hit.normal, tracer_color)
				if c is Combatant and c.alive and c.team != team:
					victim = c
					head = end.y - c.global_position.y > HEAD_HEIGHT
		if victim and apply:
			var dmg := base_damage * _falloff(origin.distance_to(end), weapon_range)
			if head:
				dmg *= HEADSHOT_MULT
			victim.take_damage(dmg, self, head, "weapon")
		if i == 0 or pellets <= 3:
			game.spawn_tracer(muzzle_point(origin, d), end, tracer_color, exclude_peer, feel.get("tracer", {}))


## Distance along a ray to a body capsule standing at `feet` (radius 0.45, 1.8 tall), or -1 on a miss.
static func _ray_capsule(origin: Vector3, d: Vector3, length: float, feet: Vector3) -> float:
	var r := 0.45
	var pts := Geometry3D.get_closest_points_between_segments(origin, origin + d * length, feet + Vector3(0, r, 0), feet + Vector3(0, 1.8 - r, 0))
	var gap: float = (pts[0] as Vector3).distance_to(pts[1])
	if gap > r:
		return -1.0
	return maxf(0.0, (pts[0] - origin).dot(d) - sqrt(r * r - gap * gap))


## Adds ultimate charge, scaled by the hero's ultimate.chargeRate (1.0 unless a hero
## is tuned to charge faster or slower), and records how long each ultimate took.
func add_ult_charge(amount: float) -> void:
	if amount <= 0.0 or ult_charge >= 100.0:
		return
	if _ult_charge_from < 0.0:
		_ult_charge_from = joined_at
	ult_charge = minf(100.0, ult_charge + amount * float(hero.get("ultimate", {}).get("chargeRate", 1.0)))
	if ult_charge >= 100.0 and game:
		ult_charge_times.append(maxf(0.0, game.elapsed - _ult_charge_from))


## Area bursts with a per-target cap (Meteor Chorus): true while this target can still
## be hit by the group, and counts the hit.
func take_capped_hit(group: String, cap: int) -> bool:
	var n: int = _capped_hits.get(group, 0)
	if cap > 0 and n >= cap:
		return false
	if _capped_hits.size() > 16:
		_capped_hits.clear()  # old casts; ids are unique per cast
	_capped_hits[group] = n + 1
	return true


## Hook for the player's camera recoil.
func on_fired() -> void:
	pass


func _falloff(dist: float, weapon_range: float) -> float:
	# Snipers keep full damage. Other weapons fall to 50% between 35% and 100% of range.
	if weapon.get("type", "") == "sniper":
		return 1.0
	var start := weapon_range * 0.35
	if dist <= start:
		return 1.0
	return lerpf(1.0, 0.5, clampf((dist - start) / (weapon_range - start), 0.0, 1.0))


# ------------------------------------------------------------------ abilities
## Ability and ultimate numbers match the web prototype (engine.js and systems.js).
func use_ability() -> bool:
	if not game.authority:
		return game.net.request_ability(self, false)
	if not alive or ability_cd > 0.0:
		return false
	var color := Color(hero.get("color", "#ffffff"))
	match hero.get("ability", {}).get("kind", ""):
		"dash":  # Bulwark: Ram Plate
			dash_t = DASH_TIME
			dash_dir = flat_forward()
			dash_hits.clear()
			game.spawn_ring(global_position, color, 4.0)
			game.trail_fx(self, color, DASH_TIME + 0.15)
		"drone":  # Prism: Wisp Drone
			game.spawn_drone(self, flat_forward())
			game.spawn_ring(global_position, color, 4.0)
		"slam":  # Nova: Shockwave Palm, 45 damage in 7 m and a shove
			for e in game.enemies_of(self):
				var off: Vector3 = e.global_position - global_position
				if off.length() < 7.0 and game.has_line_of_sight(global_position + Vector3.UP, e.global_position + Vector3.UP):
					e.take_damage(45.0, self, false, "ability")
					off.y = 0
					e.add_impulse(off.normalized() * 14.0 + Vector3(0, 5.0, 0))
			game.spawn_ring(global_position, color, 9.0)
			game.burst_fx(global_position + Vector3(0, 0.3, 0), color, 6.0)
		"orb":  # Cinder: Seeker Orb, slow homing burst
			var orb_dmg := float(hero.get("ability", {}).get("damage", 55))
			game.spawn_projectile(self, aim_origin() + aim_direction(), aim_direction() * 30.0, orb_dmg, 4.5, true, 0.0)
		"healField":  # Aegis: Bloom Field, 12 per second for 5 s in 9 m
			game.spawn_heal_field(self, global_position)
		"mine":  # Gearwork: Snare Mine, 70 and a slow
			game.spawn_mine(self, global_position)
		_:
			return false
	ability_cd = float(hero.get("ability", {}).get("cooldown", 10))
	abilities_used += 1
	game.play_sfx(ABILITY_SOUND.get(hero.get("ability", {}).get("kind", ""), "ability"), global_position)
	return true


func use_ultimate() -> bool:
	if not game.authority:
		return game.net.request_ability(self, true)
	if not alive or ult_charge < 100.0:
		return false
	var color := Color(hero.get("color", "#ffffff"))
	match hero.get("ultimate", {}).get("kind", ""):
		"overdrive":  # Bulwark: Kinetic Overdrive
			game.area_damage(global_position, 9.0, 60.0, self)
			buff_t = 8.0
			game.spawn_ring(global_position, color, 15.0)
			game.burst_fx(global_position + Vector3(0, 0.5, 0), color, 9.0)
			game.trail_fx(self, color, 8.0)
		"beam":  # Prism: Starfall Lance
			game.cast_beam(self, aim_origin(), aim_direction(), 220.0)
		"aura":  # Nova: Iron Hurricane, 35 every half second for 5 s
			aura_t = 5.0
			_aura_tick = 0.0
			game.aura_fx(self, color, 5.0)
		"barrage":  # Cinder: Meteor Chorus, ten meteors
			game.spawn_barrage(self, ult_aim_point(), 10, float(hero.get("ultimate", {}).get("damage", 70)))
		"turret":  # Gearwork: Cogstorm Turret, plus 40 shield to nearby allies
			game.spawn_turret(self, global_position + flat_forward() * 1.5)
			for a in game.allies_of(self):
				if a.global_position.distance_to(global_position) < 10.0:
					a.shield = maxf(a.shield, 40.0)
			game.spawn_ring(global_position, color, 10.0)
		"teamHeal":  # Aegis: Aegis Bloom, heal and overshield to every ally (numbers in the hero data)
			var ult: Dictionary = hero.get("ultimate", {})
			for a in game.allies_of(self):
				a.heal(float(ult.get("heal", 110.0)), self)
				a.shield = maxf(a.shield, float(ult.get("shield", 60.0)))
				game.spawn_ring(a.global_position, Color("22d3a8"), 4.0)
				game.heal_fx(a, Color("22d3a8"))
		_:
			return false
	ult_charge = 0.0
	_ult_charge_from = game.elapsed
	ultimates_used += 1
	game.ultimates_used += 1
	game.play_sfx(ULT_SOUND.get(hero.get("ultimate", {}).get("kind", ""), "ultimate"), global_position, 2.0)
	game.on_ultimate(self)
	return true


## Where area ultimates land: the world point under the crosshair, at most 60 m away.
func ult_aim_point() -> Vector3:
	var origin := aim_origin()
	var q := PhysicsRayQueryParameters3D.create(origin, origin + aim_direction() * 60.0, WORLD_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		return hit.position
	var p: Vector3 = origin + aim_direction() * 25.0
	p.y = global_position.y
	return p


func _dash_contacts() -> void:
	for e in game.combatants:
		if e == self or not e.alive or e.team == team or dash_hits.has(e):
			continue
		if e.global_position.distance_to(global_position) < 2.3:
			dash_hits.append(e)
			e.take_damage(45.0, self, false, "ability")


# ------------------------------------------------------------------ health
## `source` is weapon, ability or ultimate, for the match report's damage split.
func take_damage(amount: float, attacker: Combatant, head: bool, source := "weapon") -> void:
	if not game.authority:
		return  # online clients only show damage; the host decides it
	if not alive or spawn_guard_t > 0.0:
		return
	if attacker:
		last_attacker_pos = attacker.global_position
	last_hit_head = head
	last_hit_source = source
	var absorbed := minf(shield, amount)
	shield -= absorbed
	var to_hp := amount - absorbed
	var dealt := absorbed + minf(to_hp, hp)
	hp -= to_hp
	damage_taken += dealt
	if attacker:
		attacker.damage_dealt += dealt
		attacker.damage_by[source] = attacker.damage_by.get(source, 0.0) + dealt
		if source != "ultimate":  # an ultimate's own damage never refills the ultimate
			attacker.add_ult_charge(dealt * ULT_PER_DAMAGE)
	var lethal := hp <= 0.0
	if model and not lethal:
		model.on_hit(dealt >= 30.0 or head)
	game.on_hit(attacker, self, dealt, head, lethal)
	if lethal:
		die(attacker)


func die(killer: Combatant) -> void:
	alive = false
	hp = 0.0
	deaths += 1
	if killer and killer != self and last_hit_head:
		killer.headshot_kills += 1
	if killer and killer != self and last_hit_source == "ultimate":
		killer.ult_kills += 1
	respawn_t = RESPAWN_TIME
	dash_t = 0.0
	_pad_speed = 0.0
	aura_t = 0.0
	buff_t = 0.0
	velocity = Vector3.ZERO
	_shape.set_deferred("disabled", true)
	_life_id += 1
	_death_visuals(_life_id)
	if game.net and game.authority:
		game.net.on_died(self, killer)
	died.emit(self, killer)


## Plays the death clip, then fades the body into prism shards. Bodies without a
## death clip shatter at once.
func _death_visuals(life: int) -> void:
	var color := Color(hero.get("glow", "#ffffff"))
	game.play_sfx_local("death", global_position + Vector3(0, 1, 0))
	if model == null or not game.fx_enabled:
		visible = false
		game.death_fx(global_position, color)
		return
	model.play_death()
	await get_tree().create_timer(1.1, false).timeout
	if life != _life_id or not is_inside_tree():
		return
	var tw := create_tween()
	tw.tween_method(model.set_dissolve, 0.0, 1.0, 0.35)
	await tw.finished
	if life != _life_id:
		return
	game.death_fx(global_position, color)
	visible = false


func respawn(at: Vector3, facing: Vector3) -> void:
	global_position = at
	look_at(at + facing, Vector3.UP)
	hp = max_hp
	ammo = int(weapon.get("ammo", 6))
	reload_t = 0.0
	fire_cd = 0.0
	buff_t = 0.0
	shield = 0.0
	slow_t = 0.0
	aura_t = 0.0
	velocity = Vector3.ZERO
	alive = true
	visible = true
	spawn_guard_t = 1.5
	_shape.set_deferred("disabled", false)
	_life_id += 1
	_was_on_floor = true
	_fall_speed = 0.0
	if model:
		model.reset_alive()
		model.flash(Color(hero.get("glow", "#ffffff")), 0.8, 0.6)
	game.spawn_fx(at, Color(MapBase.TEAM_GLOW[team]))
	if is_player and game.state == "playing":
		Audio.sfx2d("respawn", -4.0)
	if game.net and game.authority:
		game.net.on_respawn(self, at, facing)


## `healer` is the hero whose ability healed; null for health packs.
func heal(amount: float, healer: Combatant = null) -> void:
	if amount >= 20.0 and hp < max_hp and model:
		model.flash(Color("22d3a8"), 0.45, 0.4)
	if game.authority:
		var before := hp
		hp = minf(max_hp, hp + amount)
		if alive and is_instance_valid(healer):
			healer.healing_done += hp - before
			# healing charges the ultimate too, so healers aren't left on half the ult rate of everyone else
			healer.add_ult_charge((hp - before) * ULT_PER_HEAL)


## Knockback. Online, a remote human's body moves on its owner's machine (see NetPuppet).
func add_impulse(v: Vector3) -> void:
	velocity += v


## Dead without the death event: for joining a match where this combatant is already down.
func hide_dead(respawn_in: float) -> void:
	alive = false
	hp = 0.0
	respawn_t = respawn_in
	visible = false
	_shape.set_deferred("disabled", true)
