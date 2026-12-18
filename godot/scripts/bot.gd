class_name Bot
extends Combatant
## Navmesh bot with a small utility brain. Each think picks one state:
##   retreat  low health: run to a health pack or behind cover
##   cover    reloading or taking heavy fire: break line of sight, then re-peek
##   flank    fighters swing wide to reach a target that is out of their range
##   support  healers with no target stay close behind the most wounded ally
##   fight    hold the class range band and strafe (from the web prototype's bots.js)
##   push     no one in sight: play the objective (zone, core) or move to the nearest enemy
## In objective modes, bots that are fighting still drift onto the objective
## (game.rules.bot_goal) instead of holding wherever the fight started.
##
## Team play. Each bot weighs three jobs, in this order:
##   1. contest  the objective is being lost (rules.needs_contest): go and fight on it
##   2. protect  a teammate under PROTECT_HP is being shot at: turn on whoever threatens them
##               (healers move to that teammate instead, staying on the far side from the threat)
##   3. pursue   an enemy under PURSUE_HP is in sight and close: chase it down
## Target choice blends distance with the squad's shared focus target, which each team
## reviews every FOCUS_REVIEW seconds and only switches when another enemy is clearly
## better, so the squad converges on one target without flicking between targets.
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
const RETREAT_HP := 0.35
const PROTECT_HP := 0.45  # a teammate below this, with an enemy near, gets peeled for
const PURSUE_HP := 0.3  # an enemy below this, close and in sight, gets chased
const FOCUS_REVIEW := 1.5  # seconds between a team's focus reviews
const FOCUS_SWITCH := 0.75  # a new focus must score below 75% of the current one
const TARGET_STICK := 0.8  # a bot keeps its target unless another scores below 80% of it
const HEAVY_FIRE := 45.0  # damage taken in the last ~1.5 s that sends a bot to cover

var difficulty := "normal"
var agent: NavigationAgent3D
var target: Combatant
var brain := "push"
var _seen_t := 0.0
var _think_t := 0.0
var _strafe_t := 0.0
var _strafe_dir := 1.0
var _aim := Vector3.FORWARD
var _aim_offset := Vector3.ZERO
var _goal := Vector3.ZERO
var _stuck_t := 0.0
var _recent_damage := 0.0
var _last_hp := 0.0
var _cover_t := 0.0
var _flank_side := 1.0
var job := ""  # contest, protect, pursue or "" (the current team-play job, for debugging and tests)


func setup(p_game: Node, hero_id: String, p_team: String, p_name: String) -> void:
	super.setup(p_game, hero_id, p_team, p_name)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 1.0
	agent.target_desired_distance = 1.5
	agent.radius = 0.5
	agent.height = 1.8
	add_child(agent)
	_flank_side = 1.0 if randf() > 0.5 else -1.0
	_last_hp = hp


func aim_direction() -> Vector3:
	return _aim


func ult_aim_point() -> Vector3:
	if target:
		return target.global_position
	return super.ult_aim_point()


func _physics_process(delta: float) -> void:
	if not game or game.state != "playing":
		return
	tick_timers(delta)
	if not alive:
		_last_hp = max_hp
		return

	_recent_damage = maxf(0.0, _recent_damage - delta * 30.0)
	if hp < _last_hp:
		_recent_damage += _last_hp - hp
	_last_hp = hp

	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = randf_range(0.22, 0.38)
		_think()

	var wish := _steer(delta)
	move_with(wish, brain in ["retreat", "flank", "push"], false, false, delta)
	_aim_and_fire(delta)
	_face(delta)


# ------------------------------------------------------------------ brain
func _think() -> void:
	if game.elapsed >= game.squad_focus_t.get(team, 0.0):
		update_squad_focus(game, team)
	var protect := _ally_in_danger()  # [ally, threat] or []
	var best := _pick_target(protect)
	var best_d := global_position.distance_to(best.global_position) if best else INF
	if best != target:
		_seen_t = 0.0
	target = best
	var cls: String = hero.get("className", "fighter")
	var band: Dictionary = RANGE_BAND.get(cls, RANGE_BAND.fighter)
	_cover_t = maxf(0.0, _cover_t - 0.3)
	var objective: Vector3 = game.rules.bot_goal(self) if game.rules else Vector3.INF
	var off_objective: bool = objective != Vector3.INF and global_position.distance_to(objective) > game.rules.hold_radius()
	var losing_objective: bool = objective != Vector3.INF and game.rules.needs_contest(team)
	# team-play job, in priority order: contest, protect, pursue
	job = ""
	if losing_objective:
		job = "contest"
	elif not protect.is_empty():
		job = "protect"
	elif target and target.hp < target.max_hp * PURSUE_HP and best_d < band.far + 10.0:
		job = "pursue"
		off_objective = false  # finish the kill, then go back to the objective

	if hp < max_hp * RETREAT_HP and buff_t <= 0.0 and aura_t <= 0.0:
		brain = "retreat"
		var pack: Vector3 = game.nearest_health_pack(global_position)
		_goal = pack if pack != Vector3.INF else _find_cover(target)
	elif target and (reload_t > 0.0 or _recent_damage > HEAVY_FIRE) and _cover_t <= 0.0:
		brain = "cover"
		_goal = _find_cover(target)
		_cover_t = 1.8
	elif brain == "cover" and _cover_t > 0.0:
		pass  # keep heading for the cover picked above until the timer runs out
	elif cls == "healer" and job == "protect":
		brain = "support"  # get to the teammate in trouble, keeping them between us and the threat
		_goal = _guard_goal(protect[0], protect[1])
	elif target and off_objective and best_d > band.near:
		brain = "fight"  # shoot on the move, but keep heading for the objective
		_goal = objective
	elif target and job == "pursue":
		brain = "fight"
		_goal = target.global_position if best_d > band.near else global_position
	elif target:
		if cls == "fighter" and best_d > band.far + 6.0:
			brain = "flank"
			var to_me := global_position - target.global_position
			to_me.y = 0
			var side := to_me.normalized().cross(Vector3.UP) * _flank_side
			_goal = target.global_position + side * minf(10.0, best_d * 0.5)
		else:
			brain = "fight"
			if best_d > band.far:
				_goal = target.global_position
			elif best_d < band.near and band.kite > 0.0:
				_goal = global_position + (global_position - target.global_position).normalized() * band.kite
			else:
				_goal = global_position
	elif objective != Vector3.INF:
		brain = "push"
		_goal = objective
	elif cls == "healer" and _support_goal() != Vector3.INF and not losing_objective:
		brain = "support"
		_goal = _support_goal()
	else:
		brain = "push"
		_goal = _push_goal()

	_try_ability(best_d)
	_try_ultimate(best_d)
	agent.target_position = _goal


func _push_goal() -> Vector3:
	var best_d := INF
	var goal := Vector3.ZERO
	for e in game.enemies_of(self):
		var d := global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			goal = e.global_position
	return goal


## Scores a visible enemy as a target: distance in metres, made smaller for the
## squad's focus, for low health, and for whoever threatens a teammate in trouble.
func _target_score(e: Combatant, protect: Array) -> float:
	var score := global_position.distance_to(e.global_position)
	var focus = game.squad_focus.get(team)
	if is_instance_valid(focus) and e == focus:
		score *= 0.6
	score *= lerpf(0.65, 1.0, clampf(e.hp / e.max_hp, 0.0, 1.0))
	if not protect.is_empty() and e == protect[1]:
		score *= 0.5
	return score


func _pick_target(protect: Array) -> Combatant:
	var best: Combatant = null
	var best_s := INF
	var keep_s := INF
	for e in game.enemies_of(self):
		var d := global_position.distance_to(e.global_position)
		if d >= 90.0 or not game.has_line_of_sight(aim_origin(), e.global_position + Vector3(0, 1.2, 0)):
			continue
		var sc := _target_score(e, protect)
		if e == target:
			keep_s = sc
		if sc < best_s:
			best_s = sc
			best = e
	# stickiness: don't drop a visible target for one only a little better
	if keep_s < INF and best != target and best_s > keep_s * TARGET_STICK:
		return target
	return best


## The squad's shared focus: the enemy that most of the team can see, weighted
## towards low health and the objective. Kept until it dies, goes out of sight of
## the whole team, or another enemy scores clearly better.
static func update_squad_focus(g: Node, t: String) -> void:
	g.squad_focus_t[t] = g.elapsed + FOCUS_REVIEW
	var allies: Array = g.combatants.filter(func(c): return c.alive and c.team == t)
	if allies.is_empty():
		g.squad_focus[t] = null
		return
	var obj: Vector3 = g.rules.marker() if g.rules else Vector3.INF
	var best: Combatant = null
	var best_s := INF
	var cur_s := INF
	var cur_v = g.squad_focus.get(t)
	# the focus can be freed when a player drops out and a bot takes the slot
	var cur: Combatant = cur_v if is_instance_valid(cur_v) else null
	for e in g.combatants:
		if not e.alive or e.team == t:
			continue
		var seen := 0
		var dist := 0.0
		for a in allies:
			var d: float = a.global_position.distance_to(e.global_position)
			dist += d
			if d < 70.0 and g.has_line_of_sight(a.global_position + Vector3(0, 1.6, 0), e.global_position + Vector3(0, 1.2, 0)):
				seen += 1
		if seen == 0:
			continue
		var sc: float = dist / allies.size() / seen * lerpf(0.6, 1.0, clampf(e.hp / e.max_hp, 0.0, 1.0))
		if obj != Vector3.INF and e.global_position.distance_to(obj) < 12.0:
			sc *= 0.8
		if e == cur:
			cur_s = sc
		if sc < best_s:
			best_s = sc
			best = e
	if cur_s < INF and best != cur and best_s > cur_s * FOCUS_SWITCH:
		best = cur
	g.squad_focus[t] = best


## A teammate below PROTECT_HP with a visible enemy within 18 m of them: [ally, threat].
func _ally_in_danger() -> Array:
	var worst: Combatant = null
	var frac := PROTECT_HP
	for a in game.allies_of(self):
		if a == self or not a.alive:
			continue
		var f: float = a.hp / a.max_hp
		if f < frac and global_position.distance_to(a.global_position) < 30.0:
			worst = a
			frac = f
	if worst == null:
		return []
	var threat: Combatant = null
	var near := 18.0
	for e in game.enemies_of(self):
		var d: float = e.global_position.distance_to(worst.global_position)
		if d < near:
			threat = e
			near = d
	return [] if threat == null else [worst, threat]


## Healer stand-point for guarding a teammate: beside them, on the side away from the threat.
func _guard_goal(ally: Combatant, threat: Combatant) -> Vector3:
	var away := ally.global_position - threat.global_position
	away.y = 0
	if away.length() < 0.1:
		return ally.global_position
	return ally.global_position + away.normalized() * 3.0


## Healers trail the most wounded ally, or the nearest ally if no one is hurt.
func _support_goal() -> Vector3:
	var pick: Combatant = null
	var worst := 1.01
	var nearest := INF
	for a in game.allies_of(self):
		if a == self:
			continue
		var frac: float = a.hp / a.max_hp
		var d := global_position.distance_to(a.global_position)
		if frac < worst - 0.05 or (absf(frac - worst) <= 0.05 and d < nearest):
			pick = a
			worst = frac
			nearest = d
	if pick == null:
		return Vector3.INF
	var back := (global_position - pick.global_position)
	back.y = 0
	return pick.global_position + back.normalized() * 4.0 if back.length() > 0.1 else pick.global_position


## Nearest navmesh point, within 8 m, that the threat cannot see.
func _find_cover(threat: Combatant) -> Vector3:
	if threat == null:
		return global_position
	var map := get_world_3d().navigation_map
	var eye := threat.global_position + Vector3(0, 1.6, 0)
	var best := global_position
	var best_score := INF
	for r: float in [3.0, 5.5, 8.0]:
		for i in 12:
			var a := TAU * i / 12.0
			var cand := global_position + Vector3(cos(a), 0, sin(a)) * r
			var snap_pt := NavigationServer3D.map_get_closest_point(map, cand)
			if snap_pt.distance_to(cand) > 0.8:
				continue
			if game.has_line_of_sight(eye, snap_pt + Vector3(0, 1.2, 0)):
				continue
			# prefer close cover that doesn't run towards the threat
			var score: float = r + maxf(0.0, 12.0 - snap_pt.distance_to(threat.global_position))
			if score < best_score:
				best_score = score
				best = snap_pt
		if best_score < INF:
			break
	return best


# ------------------------------------------------------------------ movement and aim
func _steer(delta: float) -> Vector3:
	var wish := Vector3.ZERO
	if not agent.is_navigation_finished():
		var next := agent.get_next_path_position()
		wish = next - global_position
		wish.y = 0
		wish = wish.normalized() if wish.length() > 0.05 else Vector3.ZERO
	if target and brain == "fight":
		_strafe_t -= delta
		if _strafe_t <= 0.0:
			_strafe_t = randf_range(0.9, 2.2)
			if randf() > 0.3:
				_strafe_dir *= -1.0
		var to_t := target.global_position - global_position
		to_t.y = 0
		var side := to_t.normalized().cross(Vector3.UP) * _strafe_dir
		wish = (wish + side * 0.8).normalized()

	# unstick: if we want to move but are not moving, hop and change strafe side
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
		if ammo < int(weapon.get("ammo", 6)):
			start_reload()  # reload while nobody is in sight
		return
	_seen_t += delta
	var aim_point := target.global_position + Vector3(0, 1.1, 0) + _aim_offset
	var desired := (aim_point - aim_origin()).normalized()
	_aim = _aim.slerp(desired, clampf(cfg.turn_rate * delta, 0.0, 1.0)).normalized()

	var dist := global_position.distance_to(target.global_position)
	var on_target := _aim.angle_to(desired) < 0.08
	if _seen_t >= cfg.reaction and on_target and dist < float(weapon.get("range", 60)) * 0.85 and can_fire():
		fire()
		var err: float = cfg.aim_error * clampf(dist, 4.0, 60.0)
		_aim_offset = Vector3(randf_range(-err, err), randf_range(-err, err) * 0.6, randf_range(-err, err))
	if ammo <= 0:
		start_reload()


func _face(delta: float) -> void:
	var flat := Vector3(_aim.x, 0, _aim.z)
	if flat.length() > 0.01:
		var target_yaw := atan2(-flat.x, -flat.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(10.0 * delta, 0.0, 1.0))


# ------------------------------------------------------------------ abilities
func _try_ability(dist: float) -> void:
	if ability_cd > 0.0:
		return
	match hero.get("ability", {}).get("kind", ""):
		"dash":
			if target and dist > 4.0 and dist < 10.0 and _aim.angle_to(target.global_position - global_position) < 0.4:
				use_ability()
		"drone":
			if target and dist < 34.0:
				use_ability()
		"slam":
			if target and dist < 6.0:
				use_ability()
		"orb":
			if target and dist < 30.0 and _seen_t > 0.3:
				use_ability()
		"healField":
			for a in game.allies_of(self):
				if a.global_position.distance_to(global_position) < 8.0 and a.hp < a.max_hp * 0.7:
					use_ability()
					return
		"mine":
			if (target and dist < 14.0) or brain == "retreat":
				use_ability()


func _try_ultimate(dist: float) -> void:
	if ult_charge < 100.0:
		return
	match hero.get("ultimate", {}).get("kind", ""):
		"overdrive":
			if target and dist < 9.0:
				use_ultimate()
		"aura":
			if target and dist < 6.0:
				use_ultimate()
		"beam", "barrage":
			if target and _seen_t > 0.6 and dist < 60.0:
				use_ultimate()
		"turret":
			if target and dist < 25.0:
				use_ultimate()
		"teamHeal":
			var hurt := 0
			for a in game.allies_of(self):
				if a.hp < a.max_hp * 0.5:
					hurt += 1
			if hurt >= 2 or (hp < max_hp * 0.35 and target):
				use_ultimate()
