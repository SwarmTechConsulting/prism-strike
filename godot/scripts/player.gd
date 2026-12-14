class_name Player
extends Combatant
## First-person player: mouse look, held fire, scope zoom for the rail, crouch camera,
## and a short third-person death camera that turns toward whoever got you.
## Sensitivity, field of view and invert come from Settings.

const ZOOM_FOV := 32.0
const MOUSE_SENS := 0.0022

var camera: Camera3D
var pitch := 0.0
var aiming := false
var _eye_height := EYE_HEIGHT
var _bob := 0.0
var viewmodel: Viewmodel
## Recoil from weapon_feel.json: each shot adds the next [up, right] step of the
## weapon's pattern to the aim; it settles back once the trigger is released.
var _recoil_pitch := 0.0
var _recoil_yaw := 0.0
var _shot_i := 0
var _since_shot := 9.0
var bloom := 0.0  # extra spread from sustained fire (player only; bots never bloom)
var _shake := 0.0
var _look_px := Vector2.ZERO
var _vm_on_floor := true
var _fall_v := 0.0
var _killer: Combatant
var _death_t := 0.0
var autopilot: Autopilot  # set by headless tests; drives the same inputs a person would



func setup(p_game: Node, hero_id: String, p_team: String, p_name: String) -> void:
	super.setup(p_game, hero_id, p_team, p_name)
	is_player = true
	visual.visible = false  # first-person: the body is for other players' eyes
	camera = Camera3D.new()
	camera.fov = Settings.fov
	camera.near = 0.05
	camera.position.y = EYE_HEIGHT
	add_child(camera)
	camera.make_current()
	if DisplayServer.get_name() != "headless":
		viewmodel = Viewmodel.new()
		viewmodel.setup(self, hero, feel)
		camera.add_child(viewmodel)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if not alive:
			return
		var sens := MOUSE_SENS * Settings.sensitivity * (Settings.scoped_sensitivity if aiming and weapon.get("zoom", false) else 1.0)
		_look_px += event.relative
		rotate_y(-event.relative.x * sens)
		var dy: float = event.relative.y * (-1.0 if Settings.invert_y else 1.0)
		pitch = clampf(pitch - dy * sens, -1.45, 1.45)


func aim_origin() -> Vector3:
	return camera.global_position


func aim_direction() -> Vector3:
	return -camera.global_transform.basis.z


## Player spread: tighter when aiming, wider while firing for a while (bloom), moving or airborne.
func spread_mult() -> float:
	var m := (0.45 if aiming else 1.0) * (1.0 + bloom)
	var flat := Vector2(velocity.x, velocity.z).length()
	if not is_on_floor():
		m *= float(feel.get("air_spread", 1.0))
	elif flat > 1.0:
		m *= lerpf(1.0, float(feel.get("move_spread", 1.0)), clampf(flat / float(hero.get("speed", 6.0)), 0.0, 1.0))
	return m


## Current cone half-width (direction offset), for the crosshair.
func current_spread() -> float:
	return float(weapon.get("spread", 0.01)) * spread_mult()


## Camera shake in "trauma" units (0 to 1); decays on its own.
func add_shake(amount: float) -> void:
	_shake = minf(1.0, _shake + amount)


func muzzle_point(origin: Vector3, dir: Vector3) -> Vector3:
	if viewmodel and viewmodel.visible:
		return viewmodel.muzzle_world(camera)
	return super.muzzle_point(origin, dir)


func on_reload() -> void:
	if viewmodel:
		viewmodel.on_reload(reload_t)


func _physics_process(delta: float) -> void:
	if not game or game.state != "playing":
		return
	tick_timers(delta)
	if not alive:
		_death_cam(delta)
		return

	if autopilot:
		var a := autopilot.think(delta)
		aiming = false
		move_with(a.wish, false, false, false, delta)
		if a.fire and can_fire():
			fire()
		elif ammo <= 0:
			start_reload()
		if a.ability:
			use_ability()
		if a.ultimate:
			use_ultimate()
		_update_camera(delta, a.wish)
		return

	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if captured else Vector2.ZERO
	var wish := (global_transform.basis * Vector3(input.x, 0, input.y))
	wish.y = 0
	wish = wish.normalized() if wish.length() > 0.01 else Vector3.ZERO
	aiming = captured and Input.is_action_pressed("aim")
	var sprint := captured and Input.is_action_pressed("sprint") and input.y < 0 and not aiming
	move_with(wish, sprint, captured and Input.is_action_just_pressed("jump"), captured and Input.is_action_pressed("crouch"), delta)

	if captured:
		if Input.is_action_pressed("fire") and can_fire():
			fire()
		if Input.is_action_just_pressed("reload"):
			start_reload()
		if Input.is_action_just_pressed("ability"):
			use_ability()
		if Input.is_action_just_pressed("ultimate"):
			use_ultimate()

	_update_camera(delta, wish)


func on_fired() -> void:
	var pattern: Array = feel.get("recoil", [[1.0, 0.0]])
	var loop := clampi(int(feel.get("loop", 1)), 1, pattern.size())
	var idx := _shot_i if _shot_i < pattern.size() else pattern.size() - loop + (_shot_i - pattern.size()) % loop
	var step: Array = pattern[idx]
	var amt := 0.6 if aiming else 1.0
	_recoil_pitch += deg_to_rad(float(step[0])) * amt * randf_range(0.92, 1.08)
	_recoil_yaw -= deg_to_rad(float(step[1])) * amt + deg_to_rad(randf_range(-0.08, 0.08))
	_recoil_pitch = minf(_recoil_pitch, deg_to_rad(14.0))
	_shot_i += 1
	_since_shot = 0.0
	bloom = minf(float(feel.get("bloom_max", 0.0)), bloom + float(feel.get("bloom_per_shot", 0.0)))
	add_shake(float(feel.get("shake", 0.1)) * (0.6 if aiming else 1.0))
	if viewmodel:
		viewmodel.on_fire(aiming)
	var max_ammo := int(weapon.get("ammo", 6))
	if ammo - 1 <= max(1, max_ammo / 4) and ammo - 1 > 0:
		Audio.sfx2d("low_ammo", -8.0, 1.0 + 0.04 * float(max(1, max_ammo / 4) - ammo))


func _update_camera(delta: float, wish: Vector3) -> void:
	var cd := float(weapon.get("cooldown", 0.3))
	_since_shot += delta
	if _since_shot > cd + 0.06:
		# trigger released: the aim settles back and the pattern starts again
		var k := 1.0 - exp(-float(feel.get("recover", 7.0)) * delta)
		_recoil_pitch = lerpf(_recoil_pitch, 0.0, k)
		_recoil_yaw = lerpf(_recoil_yaw, 0.0, k)
	if _since_shot > cd * 2.0 + 0.15:
		_shot_i = 0
	if _since_shot > cd + 0.05:
		bloom = move_toward(bloom, 0.0, delta * maxf(0.5, float(feel.get("bloom_max", 0.0)) * 2.5))
	_shake = move_toward(_shake, 0.0, delta * 1.8)
	var on_floor := is_on_floor()
	if on_floor and not _vm_on_floor and viewmodel:
		viewmodel.on_land(_fall_v)
	_fall_v = -velocity.y if not on_floor else 0.0
	_vm_on_floor = on_floor
	var target_eye := EYE_HEIGHT * (0.62 if crouching else 1.0)
	_eye_height = lerpf(_eye_height, target_eye, 1.0 - exp(-14.0 * delta))
	if is_on_floor() and wish != Vector3.ZERO and slide_t <= 0.0:
		_bob += delta * 9.0
	camera.position.y = _eye_height + sin(_bob) * 0.04
	var trauma := _shake * _shake * Settings.screen_shake
	var t := Time.get_ticks_msec() * 0.001
	camera.rotation.x = clampf(pitch + _recoil_pitch + sin(t * 47.0) * 0.006 * trauma, -1.5, 1.5)
	camera.rotation.y = _recoil_yaw + sin(t * 39.0 + 1.0) * 0.006 * trauma
	camera.rotation.z = sin(t * 31.0 + 2.0) * 0.02 * trauma
	var zoom: bool = aiming and weapon.get("zoom", false)
	var target_fov := ZOOM_FOV if zoom else (Settings.fov + (6.0 if slide_t > 0.0 or dash_t > 0.0 else 0.0))
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-16.0 * delta))
	if viewmodel:
		var flat := Vector2(velocity.x, velocity.z).length()
		var sprinting := flat > float(hero.get("speed", 6.0)) * 1.1 and on_floor and not aiming and slide_t <= 0.0
		viewmodel.update(delta, _look_px, flat, on_floor, sprinting, aiming, crouching, reload_t > 0.0, zoom and camera.fov < Settings.fov * 0.6)
	_look_px = Vector2.ZERO


func die(killer: Combatant) -> void:
	_killer = killer
	_death_t = 0.0
	visual.visible = true  # see your own body fall from the death camera
	if viewmodel:
		viewmodel.visible = false
	super.die(killer)
	game.hud.show_death(killer)


func respawn(at: Vector3, facing: Vector3) -> void:
	super.respawn(at, facing)
	visual.visible = false
	camera.position = Vector3(0, EYE_HEIGHT, 0)
	camera.rotation = Vector3.ZERO
	pitch = 0.0
	_recoil_pitch = 0.0
	_recoil_yaw = 0.0
	_shot_i = 0
	bloom = 0.0
	_shake = 0.0
	aiming = false
	if viewmodel:
		viewmodel.visible = true
		viewmodel.equip()


## Pulls the camera up and back over the body, then turns to the killer.
func _death_cam(delta: float) -> void:
	_death_t += delta
	var k := clampf(_death_t / 0.8, 0.0, 1.0)
	k = 1.0 - pow(1.0 - k, 3.0)
	var body := global_position + Vector3(0, 1.0, 0)
	var back := global_transform.basis.z
	var cam_pos := body + back * (4.5 * k) + Vector3(0, 0.6 + 2.6 * k, 0)
	var look_at_pos := body
	if _killer and is_instance_valid(_killer) and _killer.alive and _death_t > 0.9:
		var w := clampf((_death_t - 0.9) / 0.6, 0.0, 1.0)
		look_at_pos = body.lerp(_killer.global_position + Vector3(0, 1.2, 0), w * 0.8)
	camera.global_position = camera.global_position.lerp(cam_pos, 1.0 - exp(-10.0 * delta))
	if camera.global_position.distance_to(look_at_pos) > 0.1:
		camera.look_at(look_at_pos, Vector3.UP)
	camera.fov = lerpf(camera.fov, Settings.fov, 1.0 - exp(-8.0 * delta))
