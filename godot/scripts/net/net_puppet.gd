class_name NetPuppet
extends Combatant
## A combatant this machine does not simulate.
##   On the host: a remote human. Its owner sends position and aim every tick;
##   the host checks them, runs its timers, and resolves its shots and abilities.
##   On a client: everyone else (bots and other humans), drawn from host
##   snapshots with ~100 ms of interpolation.

const MAX_STEP := 3.0  # metres one client state may move in a tick before it counts as a teleport
const BUFFER := 24

var peer_id := 0  # owning peer for humans, 0 for bots
var host_side := false  # true on the host (remote human), false on a client
var spawn_seq := 0  # host: client states from before the latest respawn or correction are ignored
var pitch := 0.0
var _aim_origin := Vector3.ZERO
var _aim_dir := Vector3.FORWARD
var _snaps: Array = []  # client: [tick, position, yaw]


func setup_puppet(p_game: Node, hero_id: String, p_team: String, p_name: String, p_peer: int, p_host_side: bool) -> void:
	setup(p_game, hero_id, p_team, p_name)
	peer_id = p_peer
	host_side = p_host_side
	is_player = p_peer != 0


func aim_origin() -> Vector3:
	return _aim_origin if _aim_origin != Vector3.ZERO else global_position + Vector3(0, EYE_HEIGHT, 0)


func aim_direction() -> Vector3:
	return _aim_dir


## Host: apply aim sent with a shot or ability. The origin may not stray far from the body.
func set_aim(origin: Vector3, dir: Vector3) -> void:
	var eye := global_position + Vector3(0, EYE_HEIGHT, 0)
	_aim_origin = origin if origin.distance_to(eye) < 2.5 else eye
	_aim_dir = dir.normalized() if dir.length() > 0.01 else _aim_dir


## Host: a state from the owning client. Returns false when it was rejected as a teleport.
func apply_client_state(pos: Vector3, yaw: float, p_pitch: float, vel: Vector3, p_crouch: bool) -> bool:
	if not alive:
		return true
	var limit := MAX_STEP + (DASH_SPEED * 0.05 if dash_t > 0.0 else 0.0)
	if pos.distance_to(global_position) > limit:
		return false
	global_position = pos
	rotation.y = yaw
	pitch = p_pitch
	velocity = vel
	crouching = p_crouch
	_aim_origin = pos + Vector3(0, EYE_HEIGHT * (0.62 if p_crouch else 1.0), 0)
	_aim_dir = Basis(Vector3.UP, yaw) * Vector3(0, sin(p_pitch), -cos(p_pitch))
	if model:
		model.play_for_speed(Vector2(vel.x, vel.z).length())
	return true


## Knockback lands on the owner's machine, which moves this body.
func add_impulse(v: Vector3) -> void:
	if host_side and game.net:
		game.net.send_impulse(self, v)


func _physics_process(delta: float) -> void:
	if not game or game.state != "playing":
		return
	if host_side:
		tick_timers(delta)
		if dash_t > 0.0:
			dash_t -= delta
			_dash_contacts()
	elif alive:
		_interpolate(delta)


# ------------------------------------------------------------------ client interpolation
func push_snapshot(tick: int, pos: Vector3, yaw: float) -> void:
	if not _snaps.is_empty() and tick <= _snaps[-1][0]:
		return
	_snaps.append([tick, pos, yaw])
	if _snaps.size() > BUFFER:
		_snaps.pop_front()


func clear_snapshots() -> void:
	_snaps.clear()


func _interpolate(delta: float) -> void:
	if _snaps.is_empty():
		return
	var rt: float = game.net.render_tick()
	var a: Array = _snaps[0]
	var b: Array = _snaps[-1]
	if rt <= a[0]:
		b = a
	elif rt < b[0]:
		for i in range(_snaps.size() - 1):
			if _snaps[i][0] <= rt and rt <= _snaps[i + 1][0]:
				a = _snaps[i]
				b = _snaps[i + 1]
				break
	var t := 0.0 if b[0] == a[0] else clampf((rt - a[0]) / float(b[0] - a[0]), 0.0, 1.0)
	var before := global_position
	global_position = (a[1] as Vector3).lerp(b[1], t)
	rotation.y = lerp_angle(a[2], b[2], t)
	velocity = (global_position - before) / maxf(delta, 0.001)
	if model:
		model.play_for_speed(Vector2(velocity.x, velocity.z).length())
