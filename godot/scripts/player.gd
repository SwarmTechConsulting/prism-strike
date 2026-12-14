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
var _kick := 0.0
var _recoil := 0.0  # vertical climb that recovers while not firing
var _yaw_kick := 0.0
var _killer: Combatant
var _death_t := 0.0
var autopilot: Autopilot  # set by headless tests; drives the same inputs a person would

## Recoil per weapon type: [vertical climb per shot, camera kick, sideways wobble]
const RECOIL := {
	"shotgun": [0.045, 0.06, 0.01],
	"sniper": [0.03, 0.05, 0.0],
	"auto": [0.008, 0.012, 0.006],
	"burst": [0.012, 0.015, 0.004],
}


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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if not alive:
			return
		var sens := MOUSE_SENS * Settings.sensitivity * (Settings.scoped_sensitivity if aiming and weapon.get("zoom", false) else 1.0)
		rotate_y(-event.relative.x * sens)
		var dy: float = event.relative.y * (-1.0 if Settings.invert_y else 1.0)
		pitch = clampf(pitch - dy * sens, -1.45, 1.45)


func aim_origin() -> Vector3:
	return camera.global_position


func aim_direction() -> Vector3:
	return -camera.global_transform.basis.z


func spread_mult() -> float:
	return 0.45 if aiming else 1.0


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
	var r: Array = RECOIL.get(weapon.get("type", "auto"), RECOIL.auto)
	var amt := 0.6 if aiming else 1.0
	_recoil += r[0] * amt
	_kick = r[1] * amt
	_yaw_kick = randf_range(-r[2], r[2]) * amt


func _update_camera(delta: float, wish: Vector3) -> void:
	if not Input.is_action_pressed("fire"):
		_recoil = move_toward(_recoil, 0.0, delta * 0.35)
	_recoil = minf(_recoil, 0.25)
	rotate_y(_yaw_kick)
	_yaw_kick = 0.0
	var target_eye := EYE_HEIGHT * (0.62 if crouching else 1.0)
	_eye_height = lerpf(_eye_height, target_eye, 1.0 - exp(-14.0 * delta))
	if is_on_floor() and wish != Vector3.ZERO and slide_t <= 0.0:
		_bob += delta * 9.0
	camera.position.y = _eye_height + sin(_bob) * 0.04
	_kick = move_toward(_kick, 0.0, delta * 0.5)
	camera.rotation.x = clampf(pitch + _recoil + _kick, -1.5, 1.5)
	var zoom: bool = aiming and weapon.get("zoom", false)
	var target_fov := ZOOM_FOV if zoom else (Settings.fov + (6.0 if slide_t > 0.0 or dash_t > 0.0 else 0.0))
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-16.0 * delta))


func die(killer: Combatant) -> void:
	_killer = killer
	_death_t = 0.0
	visual.visible = true  # see your own body fall from the death camera
	super.die(killer)
	game.hud.show_death(killer)


func respawn(at: Vector3, facing: Vector3) -> void:
	super.respawn(at, facing)
	visual.visible = false
	camera.position = Vector3(0, EYE_HEIGHT, 0)
	camera.rotation = Vector3.ZERO
	pitch = 0.0
	_recoil = 0.0
	aiming = false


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
