class_name Bot
extends Combatant
## Navmesh bot. Behaviour follows the web prototype's bots.js: range bands per class,
## strafing, focus on the nearest visible enemy, abilities and ultimates on cue.
## Difficulty changes reaction time and aim error only, never health or damage.

const RANGE_BAND := {
	"fighter": {"near": 5.0, "far": 11.0, "kite": 0.0},
	"mage": {"near": 15.0, "far": 26.0, "kite": 9.0},
	"healer": {"near": 10.0, "far": 18.0, "kite": 7.0},
}
const DIFFICULTY := {
	"easy": {"reaction": 0.55, "aim_error": 0.09, "turn_rate": 4.0},
	"normal": {"reaction": 0.32, "aim_error": 0.05, "turn_rate": 7.0},
	"hard": {"reaction": 0.18, "aim_error": 0.025, "turn_rate": 11.0},
}

var difficulty := "normal"
var agent: NavigationAgent3D
var target: Combatant
var _seen_t := 0.0  # how long the current target has been in view
var _think_t := 0.0
var _strafe_t := 0.0
var _strafe_dir := 1.0
var _aim := Vector3.FORWARD
var _aim_offset := Vector3.ZERO
var _goal := Vector3.ZERO
var _stuck_t := 0.0


func setup(p_game: Node, hero_id: String, p_team: String, p_name: String) -> void:
	super.setup(p_game, hero_id, p_team, p_name)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 1.0
	agent.target_desired_distance = 1.5
	agent.radius = 0.5
	agent.height = 1.8
	add_child(agent)


func aim_direction() -> Vector3:
	return _aim


func _physics_process(delta: float) -> void:
	if not game or game.state != "playing":
		return
	tick_timers(delta)
	if not alive:
		return

	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = randf_range(0.22, 0.38)
		_think()

	var wish := _steer(delta)
	move_with(wish, target == null, false, false, delta)
	_aim_and_fire(delta)
	_face(delta)


func _think() -> void:
	var best: Combatant = null
	var best_d := INF
	for e in game.combatants:
		if not e.alive or e.team == team:
			continue
		var d := global_position.distance_to(e.global_position)
		if d < best_d and d < 90.0 and game.has_line_of_sight(aim_origin(), e.global_position + Vector3(0, 1.2, 0)):
			best = e
			best_d = d
	if best != target:
		_seen_t = 0.0
	target = best

	if target:
		var band: Dictionary = RANGE_BAND.get(hero.get("className", "fighter"), RANGE_BAND.fighter)
		if best_d > band.far:
			_goal = target.global_position
		elif best_d < band.near and band.kite > 0.0:
			_goal = global_position + (global_position - target.global_position).normalized() * band.kite
		else:
			_goal = global_position
		_try_ability(best_d)
		_try_ultimate(best_d)
	else:
		_goal = _patrol_goal()
	agent.target_position = _goal


func _patrol_goal() -> Vector3:
	# No one in sight: push to the nearest enemy, or hold the centre if none are alive.
	var best_d := INF
	var goal := Vector3.ZERO
	for e in game.combatants:
		if e.alive and e.team != team:
			var d := global_position.distance_to(e.global_position)
			if d < best_d:
				best_d = d
				goal = e.global_position
	return goal


func _steer(delta: float) -> Vector3:
	var wish := Vector3.ZERO
	if not agent.is_navigation_finished():
		var next := agent.get_next_path_position()
		wish = next - global_position
		wish.y = 0
		wish = wish.normalized() if wish.length() > 0.05 else Vector3.ZERO
	if target:
		_strafe_t -= delta
		if _strafe_t <= 0.0:
			_strafe_t = randf_range(0.9, 2.2)
			if randf() > 0.3:
				_strafe_dir *= -1.0
		var to_t := target.global_position - global_position
		to_t.y = 0
		var side := to_t.normalized().cross(Vector3.UP) * _strafe_dir
		wish = (wish + side * 0.8).normalized()

	# unstick: if we want to move but are not moving, hop
	if wish != Vector3.ZERO and Vector3(velocity.x, 0, velocity.z).length() < 0.5 and is_on_floor():
		_stuck_t += delta
		if _stuck_t > 0.6:
			velocity.y = JUMP_SPEED
			_stuck_t = 0.0
			_strafe_dir *= -1.0
	else:
		_stuck_t = 0.0
	return wish


func _aim_and_fire(delta: float) -> void:
	var cfg: Dictionary = DIFFICULTY[difficulty]
	if target == null or not target.alive:
		var fwd := Vector3(velocity.x, 0, velocity.z)
		if fwd.length() > 0.5:
			_aim = _aim.slerp(fwd.normalized(), clampf(cfg.turn_rate * delta, 0.0, 1.0)).normalized()
		return
	_seen_t += delta
	var aim_point := target.global_position + Vector3(0, 1.1, 0) + _aim_offset
	var desired := (aim_point - aim_origin()).normalized()
	_aim = _aim.slerp(desired, clampf(cfg.turn_rate * delta, 0.0, 1.0)).normalized()

	var dist := global_position.distance_to(target.global_position)
	var on_target := _aim.angle_to(desired) < 0.08
	if _seen_t >= cfg.reaction and on_target and dist < float(weapon.get("range", 60)) * 0.85 and can_fire():
		fire()
		# re-roll the aim error after each shot, scaled by distance
		var err: float = cfg.aim_error * clampf(dist, 4.0, 60.0)
		_aim_offset = Vector3(randf_range(-err, err), randf_range(-err, err) * 0.6, randf_range(-err, err))
	if ammo <= 0:
		start_reload()


func _face(delta: float) -> void:
	var flat := Vector3(_aim.x, 0, _aim.z)
	if flat.length() > 0.01:
		var target_yaw := atan2(-flat.x, -flat.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(10.0 * delta, 0.0, 1.0))


func _try_ability(dist: float) -> void:
	if ability_cd > 0.0:
		return
	match hero.get("ability", {}).get("kind", ""):
		"dash":
			if dist > 4.0 and dist < 10.0 and _aim.angle_to(target.global_position - global_position) < 0.4:
				use_ability()
		"drone":
			if dist < 34.0:
				use_ability()


func _try_ultimate(dist: float) -> void:
	if ult_charge < 100.0:
		return
	match hero.get("ultimate", {}).get("kind", ""):
		"overdrive":
			var near := 0
			for e in game.combatants:
				if e.alive and e.team != team and e.global_position.distance_to(global_position) < 9.0:
					near += 1
			if near >= 1:
				use_ultimate()
		"beam":
			if _seen_t > 0.6 and dist < 100.0:
				use_ultimate()
