class_name NetMatch
extends Node
## In-match networking. The host simulates everything (bots, damage, abilities,
## projectiles, score) and sends snapshots 30 times a second. Each client moves
## its own hero locally for instant response and sends its position and aim every
## tick; shots and abilities go to the host as requests. The host resolves a
## client's shots against where targets were on that client's screen (lag
## compensation, rewinding up to REWIND_MAX ticks), so hits feel fair at ~100 ms ping.

const SNAPSHOT_EVERY := 2  # physics ticks between snapshots (60 Hz / 2 = 30 Hz)
const INTERP_TICKS := 6.0  # clients draw others 100 ms in the past, between two snapshots
const HISTORY := 64  # ticks of position history kept for lag compensation
const REWIND_MAX := 30  # never rewind more than 500 ms
const FIRE_SLACK := 0.06  # seconds of cooldown jitter forgiven on remote shots

var game: Node
var tick := 0  # host: authoritative tick; client: newest host tick heard, advanced locally
var by_id := {}  # net id -> Combatant
var entities := {}  # entity id -> Node
var next_id := 0
var suppress := false  # true while building the match, so setup does not echo to clients
var local_seq := 0  # client: bumped by every respawn or correction from the host

# stats for the headless test and debugging
var snapshots_received := 0
var remote_shots := 0
var remote_abilities := 0
var entities_seen := 0
var corrections := 0
var late_joins := 0
var drops := 0
var final_result := {}

var _history := {}  # host: net id -> Array of [tick, position]
var _next_entity := 1
var _last_snap_tick := -1
var _event_tick := {}  # client: net id -> host tick of the latest death or respawn


func begin(p_game: Node) -> void:
	game = p_game
	process_physics_priority = 100  # after every combatant has moved this tick


func is_host() -> bool:
	return Net.is_host


func render_tick() -> float:
	return float(tick) - INTERP_TICKS


func peer_of(c: Combatant) -> int:
	if c is NetPuppet:
		return (c as NetPuppet).peer_id
	return Net.my_id() if c == game.player else 0


func _physics_process(_delta: float) -> void:
	if game == null or game.state != "playing" or not Net.active:
		return
	tick += 1
	if is_host():
		_record_history()
		if tick % SNAPSHOT_EVERY == 0:
			_send_snapshot()
	elif game.player:
		var p: Player = game.player
		_pstate.rpc_id(1, local_seq, p.global_position, p.rotation.y, p.pitch, p.velocity, p.crouching)


# ------------------------------------------------------------------ host: snapshots and history
func _record_history() -> void:
	for c in game.combatants:
		var h: Array = _history.get(c.net_id, [])
		h.append([tick, c.global_position])
		if h.size() > HISTORY:
			h.pop_front()
		_history[c.net_id] = h


## Where a combatant stood at a past host tick, for rewinding remote shots.
func position_at(c: Combatant, at_tick: int) -> Vector3:
	var h: Array = _history.get(c.net_id, [])
	for i in range(h.size() - 1, -1, -1):
		if h[i][0] <= at_tick:
			return h[i][1]
	return c.global_position


func _send_snapshot() -> void:
	if Net.via_invite:
		Net.invite.prune_closed()
	var rows := []
	for c in game.combatants:
		rows.append([c.net_id, c.global_position, c.rotation.y, c.hp, c.shield, c.alive, c.ult_charge,
			c.kills, c.deaths, int(c.damage_dealt), c.slow_t, c.buff_t, c.aura_t, c.respawn_t, c.spawn_guard_t])
	_snap.rpc(tick, game.score.blue, game.score.red, game.time_left, rows, game.rules.sync_state() if game.rules else [])


@rpc("authority", "call_remote", "unreliable_ordered")
func _snap(t: int, blue: int, red: int, time_left: float, rows: Array, objective: Array = []) -> void:
	if game == null or t <= _last_snap_tick:
		return
	_last_snap_tick = t
	snapshots_received += 1
	if abs(tick - t) > 8 or tick < t:
		tick = t
	game.score.blue = blue
	game.score.red = red
	game.time_left = time_left
	if game.rules:
		game.rules.apply_state(objective)
	for r in rows:
		var c: Combatant = by_id.get(r[0])
		if c == null:
			continue
		c.hp = r[3]
		c.shield = r[4]
		c.ult_charge = r[6]
		c.kills = r[7]
		c.deaths = r[8]
		c.damage_dealt = r[9]
		c.slow_t = r[10]
		c.buff_t = r[11]
		c.aura_t = r[12]
		c.respawn_t = r[13]
		c.spawn_guard_t = r[14]
		if t >= _event_tick.get(c.net_id, -1) and bool(r[5]) != c.alive:
			# missed a death or respawn event (late join): take the snapshot's word for it
			if r[5]:
				c.respawn(r[1], Vector3.FORWARD)
			else:
				c.hide_dead(r[13])
		if c is NetPuppet:
			(c as NetPuppet).push_snapshot(t, r[1], r[2])


# ------------------------------------------------------------------ client -> host: movement, shots, abilities
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _pstate(seq: int, pos: Vector3, yaw: float, pitch: float, vel: Vector3, crouch: bool) -> void:
	var c := _sender_puppet()
	if c == null or seq != c.spawn_seq:
		return
	if not c.apply_client_state(pos, yaw, pitch, vel, crouch):
		_correct(c)


func _correct(c: NetPuppet) -> void:
	corrections += 1
	c.spawn_seq += 1
	_teleport.rpc_id(c.peer_id, c.global_position, c.spawn_seq)


@rpc("authority", "call_remote", "reliable")
func _teleport(pos: Vector3, seq: int) -> void:
	local_seq = seq
	if game.player:
		game.player.global_position = pos
		game.player.velocity = Vector3.ZERO


## Client: a shot from the local hero. The host repeats it with the same pellet seed.
func send_fire(origin: Vector3, dir: Vector3, shot_seed: int, spread_m: float) -> void:
	_fire.rpc_id(1, origin, dir, shot_seed, spread_m, int(render_tick()))


@rpc("any_peer", "call_remote", "reliable")
func _fire(origin: Vector3, dir: Vector3, shot_seed: int, spread_m: float, at_tick: int) -> void:
	var c := _sender_puppet()
	if c == null or not c.alive or c.fire_cd > FIRE_SLACK:
		return
	remote_shots += 1
	c.set_aim(origin, dir)
	var rewind := clampi(at_tick, tick - REWIND_MAX, tick)
	c.resolve_shot(c.aim_origin(), c.aim_direction(), shot_seed, clampf(spread_m, 0.4, 1.0), rewind, c.peer_id)
	c.fire_cd = float(c.weapon.get("cooldown", 0.5))
	game.play_sfx(c.feel.get("sound", c.weapon.get("type", "auto")), c.aim_origin(), 0.0, true, c.peer_id)


## Client: E or Q pressed. Movement parts (the Ram Plate dash) are predicted here;
## everything that touches other players happens on the host.
func request_ability(p: Combatant, ult: bool) -> bool:
	if not p.alive:
		return false
	if ult:
		if p.ult_charge < 100.0:
			return false
		p.ult_charge = 0.0
	else:
		if p.ability_cd > 0.0:
			return false
		p.ability_cd = float(p.hero.get("ability", {}).get("cooldown", 10))
		if p.hero.get("ability", {}).get("kind", "") == "dash":
			p.dash_t = Combatant.DASH_TIME
			p.dash_dir = p.flat_forward()
	_ability.rpc_id(1, p.aim_origin(), p.aim_direction(), ult)
	return true


@rpc("any_peer", "call_remote", "reliable")
func _ability(origin: Vector3, dir: Vector3, ult: bool) -> void:
	var c := _sender_puppet()
	if c == null or not c.alive:
		return
	c.set_aim(origin, dir)
	remote_abilities += 1
	if ult:
		c.use_ultimate()
	else:
		if c.ability_cd < 0.4:
			c.ability_cd = 0.0  # forgive timer drift between the two machines
		c.use_ability()


func _sender_puppet() -> NetPuppet:
	if not is_host():
		return null
	var peer := multiplayer.get_remote_sender_id()
	for c in game.combatants:
		if c is NetPuppet and (c as NetPuppet).peer_id == peer:
			return c
	return null


# ------------------------------------------------------------------ host -> clients: events
func on_died(victim: Combatant, killer: Combatant) -> void:
	if not suppress:
		_died.rpc(victim.net_id, killer.net_id if killer else -1, tick)


@rpc("authority", "call_remote", "reliable")
func _died(victim_id: int, killer_id: int, t: int) -> void:
	var v: Combatant = by_id.get(victim_id)
	if v == null:
		return
	_event_tick[victim_id] = t
	if v.alive:
		v.die(by_id.get(killer_id))


func on_respawn(c: Combatant, at: Vector3, facing: Vector3) -> void:
	if suppress:
		return
	var seq := 0
	if c is NetPuppet and (c as NetPuppet).host_side:
		(c as NetPuppet).spawn_seq += 1
		seq = (c as NetPuppet).spawn_seq
	_respawn.rpc(c.net_id, at, facing, seq, tick)


@rpc("authority", "call_remote", "reliable")
func _respawn(id: int, at: Vector3, facing: Vector3, seq: int, t: int) -> void:
	var c: Combatant = by_id.get(id)
	if c == null:
		return
	_event_tick[id] = t
	if c == game.player:
		local_seq = seq
	if c is NetPuppet:
		(c as NetPuppet).clear_snapshots()
	c.respawn(at, facing)


func on_hit(attacker: Combatant, victim: Combatant, amount: float, head: bool, lethal: bool) -> void:
	if attacker is NetPuppet and (attacker as NetPuppet).host_side:
		_hit_confirm.rpc_id((attacker as NetPuppet).peer_id, victim.global_position, amount, head, lethal)
	if victim is NetPuppet and (victim as NetPuppet).host_side:
		var info: Array = game.hit_source_info(attacker, victim.last_hit_source)
		_hurt.rpc_id((victim as NetPuppet).peer_id, amount, attacker.global_position if attacker else victim.global_position, info[0], info[1], info[2])


@rpc("authority", "call_remote", "reliable")
func _hit_confirm(at: Vector3, amount: float, head: bool, lethal: bool) -> void:
	game.local_hit_feedback(at, amount, head, lethal)


@rpc("authority", "call_remote", "reliable")
func _hurt(amount: float, from: Vector3, who: String, what: String, color: Color) -> void:
	game.local_hurt_feedback(amount, from, who, what, color)


func send_impulse(c: NetPuppet, v: Vector3) -> void:
	_impulse.rpc_id(c.peer_id, v)


@rpc("authority", "call_remote", "reliable")
func _impulse(v: Vector3) -> void:
	if game.player:
		game.player.velocity += v


func on_pack(index: int, ready: bool) -> void:
	_pack.rpc(index, ready)


@rpc("authority", "call_remote", "reliable")
func _pack(index: int, ready: bool) -> void:
	game.set_pack_ready(index, ready)


func on_end() -> void:
	_end.rpc(game.score.blue, game.score.red, game.elapsed)


@rpc("authority", "call_remote", "reliable")
func _end(blue: int, red: int, elapsed: float) -> void:
	game.score.blue = blue
	game.score.red = red
	game.elapsed = elapsed
	final_result = {"blue": blue, "red": red}
	game.end_match_from_host()


# ------------------------------------------------------------------ effects
## Cosmetic events go to every client except `exclude` (the shooter, who drew it already).
func fx(kind: String, args: Array, exclude := 0) -> void:
	if Net.via_invite:
		Net.invite.prune_closed()
	for peer in multiplayer.get_peers():
		if peer != exclude:
			_fx.rpc_id(peer, kind, args)


@rpc("authority", "call_remote", "unreliable")
func _fx(kind: String, args: Array) -> void:
	if game:
		game.play_fx(kind, args)


func register_entity(node: Node, kind: String, owner_c: Combatant, args: Array) -> void:
	var eid := _next_entity
	_next_entity += 1
	entities[eid] = node
	_spawn_entity.rpc(eid, kind, owner_c.net_id, args)
	node.tree_exiting.connect(func():
		entities.erase(eid)
		if game and game.state == "playing" and is_inside_tree() and Net.active:
			_despawn.rpc(eid))


@rpc("authority", "call_remote", "reliable")
func _spawn_entity(eid: int, kind: String, owner_id: int, args: Array) -> void:
	var owner_c: Combatant = by_id.get(owner_id)
	if owner_c == null or game.state != "playing":
		return
	var node: Node = game.spawn_entity_puppet(kind, owner_c, args)
	if node:
		entities_seen += 1
		entities[eid] = node


@rpc("authority", "call_remote", "reliable")
func _despawn(eid: int) -> void:
	var node = entities.get(eid)  # untyped: a client copy may already have freed itself
	entities.erase(eid)
	if is_instance_valid(node):
		node.queue_free()


# ------------------------------------------------------------------ drop in, drop out
## Host: a player joined mid-match. They take over a bot's slot (hero included),
## preferring the team the lobby put them on.
func host_late_join(peer: int) -> void:
	var info: Dictionary = Net.players[peer]
	var bot := _bot_on(info.team)
	if bot == null:
		info.team = "red" if info.team == "blue" else "blue"
		bot = _bot_on(info.team)
	if bot == null:
		return
	var slot := {"id": next_id, "team": bot.team, "hero": bot.hero.get("id", ""), "name": info.name, "peer": peer}
	next_id += 1
	var old_id: int = bot.net_id
	var c: Combatant = game.replace_combatant(bot, slot)
	late_joins += 1
	for p in multiplayer.get_peers():
		if p != peer:
			_replace.rpc_id(p, old_id, slot, c.global_position, c.alive)
	Net._begin.rpc_id(peer, game.current_net_config())


## Host: a player left mid-match. A bot takes their hero and keeps playing.
func host_player_left(peer: int) -> void:
	for c in game.combatants:
		if c is NetPuppet and (c as NetPuppet).peer_id == peer:
			var slot := {"id": next_id, "team": c.team, "hero": c.hero.get("id", ""), "name": game.next_bot_name(), "peer": 0}
			next_id += 1
			var old_id: int = c.net_id
			var nc: Combatant = game.replace_combatant(c, slot)
			drops += 1
			_replace.rpc(old_id, slot, nc.global_position, nc.alive)
			return


@rpc("authority", "call_remote", "reliable")
func _replace(old_id: int, slot: Dictionary, pos: Vector3, alive: bool) -> void:
	var old: Combatant = by_id.get(old_id)
	if old == null:
		return
	var c: Combatant = game.replace_combatant(old, slot)
	c.global_position = pos
	if not alive:
		c.hide_dead(Combatant.RESPAWN_TIME)


func _bot_on(team: String) -> Combatant:
	for c in game.combatants:
		if c.team == team and c is Bot:
			return c
	return null
