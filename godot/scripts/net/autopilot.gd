class_name Autopilot
extends RefCounted
## Drives a Player from code for the headless network test: walks the navmesh
## toward the nearest enemy, aims at whoever is visible, fires, and uses its
## ability and ultimate. It goes through the same inputs a person would, so the
## online client path (prediction, shot requests, ability requests) is exercised.

var p: Player
var agent: NavigationAgent3D
var _repath_t := 0.0
var _strafe_t := 0.0
var _strafe := 1.0
var _ability_t := 4.0


func _init(player: Player) -> void:
	p = player
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 1.0
	agent.target_desired_distance = 1.5
	agent.radius = 0.5
	agent.height = 1.8
	p.add_child(agent)


## Returns {wish: Vector3, fire, ability, ultimate: bool} and turns the player to aim.
func think(delta: float) -> Dictionary:
	var out := {"wish": Vector3.ZERO, "fire": false, "ability": false, "ultimate": false}
	var target: Combatant = null
	var visible: Combatant = null
	var best := INF
	for e in p.game.enemies_of(p):
		var d := p.global_position.distance_to(e.global_position)
		if d < best:
			best = d
			target = e
		if p.game.has_line_of_sight(p.aim_origin(), e.global_position + Vector3(0, 1.2, 0)):
			if visible == null or d < p.global_position.distance_to(visible.global_position):
				visible = e
	if target == null:
		return out

	_repath_t -= delta
	if _repath_t <= 0.0:
		_repath_t = 0.5
		agent.target_position = target.global_position
	var wish := Vector3.ZERO
	if visible == null or p.global_position.distance_to(visible.global_position) > 14.0:
		var next := agent.get_next_path_position()
		wish = next - p.global_position
	else:
		_strafe_t -= delta
		if _strafe_t <= 0.0:
			_strafe_t = randf_range(0.5, 1.2)
			_strafe = -_strafe
		wish = (visible.global_position - p.global_position).cross(Vector3.UP) * _strafe
	wish.y = 0.0
	out.wish = wish.normalized() if wish.length() > 0.1 else Vector3.ZERO

	var look_at: Vector3 = (visible if visible else target).global_position + Vector3(0, 1.1, 0)
	var to := look_at - p.aim_origin()
	var flat := Vector2(to.x, to.z)
	if flat.length() > 0.1:
		var want_yaw := atan2(-to.x, -to.z)
		p.rotation.y = lerp_angle(p.rotation.y, want_yaw, minf(1.0, delta * 10.0))
		p.pitch = lerpf(p.pitch, atan2(to.y, flat.length()), minf(1.0, delta * 10.0))
	if visible:
		var facing := p.aim_direction().dot(to.normalized())
		out.fire = facing > 0.97 and to.length() < float(p.weapon.get("range", 60)) * 0.9
		_ability_t -= delta
		if _ability_t <= 0.0 and to.length() < 14.0:
			_ability_t = 6.0
			out.ability = true
		out.ultimate = p.ult_charge >= 100.0 and to.length() < 20.0
	return out
