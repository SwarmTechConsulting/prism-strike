class_name Player
extends Combatant
## First-person player: mouse look, held fire, scope zoom for the rail, crouch camera.

const BASE_FOV := 85.0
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
	camera.fov = BASE_FOV
	camera.near = 0.05
	camera.position.y = EYE_HEIGHT
	add_child(camera)
	camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENS * (0.4 if aiming and weapon.get("zoom", false) else 1.0)
		rotate_y(-event.relative.x * sens)
		pitch = clampf(pitch - event.relative.y * sens, -1.45, 1.45)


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
	var target_fov := ZOOM_FOV if zoom else (BASE_FOV + (6.0 if slide_t > 0.0 or dash_t > 0.0 else 0.0))
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-16.0 * delta))
