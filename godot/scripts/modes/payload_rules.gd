class_name PayloadRules
extends ModeRules
## Prism Escort: one prism core rides a track through the middle of the map.
## Heroes next to it push it towards the enemy gate (blue pushes to the red end,
## red to the blue end); more pushers move it faster, and an enemy beside it
## stops it. Deliver it to win, or be deeper in enemy ground at the clock.
##
## Score is how far the core is into enemy ground, 0 to 100, so the HUD bars
## show the push and the snapshot carries it.

const PUSH_RADIUS := 4.5
const SPEED := 1.3  # m/s with one pusher
const SPEED_PER_EXTRA := 0.25

var s := 0.0  # -1 (delivered to the blue gate) .. 0 (centre) .. 1 (delivered to the red gate)
var pusher := ""  # team pushing now, or ""
var contested := false
var push_seconds := {"blue": 0.0, "red": 0.0}
var furthest := {"blue": 0.0, "red": 0.0}
var _path := PackedVector3Array()
var _cum: Array[float] = []
var _len := 1.0
var _core: Node3D
var _gem: MeshInstance3D
var _gem_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _light: OmniLight3D
var _shown_s := 0.0


func _build() -> void:
	respawn_time = 5.0
	_path = map.payload_path()
	_cum = [0.0]
	for i in range(1, _path.size()):
		_cum.append(_cum[i - 1] + _path[i - 1].distance_to(_path[i]))
	_len = maxf(1.0, _cum[_cum.size() - 1])
	_build_track()
	_build_core()


func start() -> void:
	s = 0.0
	_shown_s = 0.0


## Point on the track at distance `d` from the blue end, and the direction of travel there.
func point_at(d: float) -> Array:
	d = clampf(d, 0.0, _len)
	for i in range(1, _path.size()):
		if d <= _cum[i] or i == _path.size() - 1:
			var seg := _cum[i] - _cum[i - 1]
			var t := (d - _cum[i - 1]) / seg if seg > 0.001 else 0.0
			var dir := (_path[i] - _path[i - 1]).normalized()
			return [_path[i - 1].lerp(_path[i], clampf(t, 0.0, 1.0)), dir]
	return [_path[0], Vector3.FORWARD]


func core_position() -> Vector3:
	return point_at(_len * 0.5 * (1.0 + s))[0]


func tick(delta: float) -> void:
	var at := core_position()
	var blue := alive_near(at, PUSH_RADIUS, "blue")
	var red := alive_near(at, PUSH_RADIUS, "red")
	contested = blue > 0 and red > 0
	pusher = "blue" if blue > 0 and red == 0 else ("red" if red > 0 and blue == 0 else "")
	if pusher != "":
		var n := blue if pusher == "blue" else red
		var v := (SPEED + SPEED_PER_EXTRA * (n - 1)) / (_len * 0.5)
		s = clampf(s + v * delta * (1.0 if pusher == "blue" else -1.0), -1.0, 1.0)
		push_seconds[pusher] += delta
	furthest.blue = maxf(furthest.blue, s)
	furthest.red = maxf(furthest.red, -s)
	game.score.blue = int(floor(maxf(0.0, s) * 100.0 + 0.001))
	game.score.red = int(floor(maxf(0.0, -s) * 100.0 + 0.001))


func _process(delta: float) -> void:
	if game == null or _core == null:
		return
	_shown_s = lerpf(_shown_s, s, 1.0 - exp(-6.0 * delta))
	if absf(_shown_s - s) > 0.2:
		_shown_s = s
	var pd: Array = point_at(_len * 0.5 * (1.0 + _shown_s))
	_core.position = pd[0]
	var col: Color = Color("ffd166") if contested else (team_color(pusher) if pusher != "" else Color("f3ecff"))
	_gem_mat.emission = col
	_gem_mat.albedo_color = col
	_ring_mat.emission = col
	_ring_mat.albedo_color = Color(col, 0.5)
	_light.light_color = col
	_gem.rotation.y += delta * (2.4 if pusher != "" else 0.6)
	_gem.position.y = 1.9 + sin(Time.get_ticks_msec() * 0.002) * 0.15


func on_kill(_killer: Combatant, _victim: Combatant) -> void:
	pass  # only the objective scores


func label() -> String:
	return "%s · PUSH THE CORE" % mode.get("name", "PRISM ESCORT").to_upper()


func status(my_team: String) -> Dictionary:
	if contested:
		return {"text": "CORE CONTESTED", "color": Color("ffd166"), "state": "contested"}
	var to_red := _len * 0.5 * (1.0 - s)
	var to_blue := _len * 0.5 * (1.0 + s)
	if pusher == "":
		return {"text": "CORE IDLE · STAND NEXT TO IT TO PUSH", "color": Color("e8e2ff"), "state": "neutral"}
	var metres: float = to_red if pusher == "blue" else to_blue
	var who := "YOUR TEAM PUSHING" if pusher == my_team else "ENEMY PUSHING"
	return {"text": "%s · %d M TO THE %s GATE" % [who, int(ceil(metres)), "RED" if pusher == "blue" else "BLUE"], "color": team_color(pusher),
		"state": "friendly" if pusher == my_team else "enemy"}


func marker() -> Vector3:
	return core_position() + Vector3(0, 3.4, 0)


## Bots stand just behind the core on their own side, spread out a little.
func bot_goal(bot: Combatant) -> Vector3:
	var d := _len * 0.5 * (1.0 + s) + (-2.5 if bot.team == "blue" else 2.5)
	var pd: Array = point_at(d)
	var side := (pd[1] as Vector3).cross(Vector3.UP)
	var off := float(absi(hash(bot.display_name)) % 5 - 2) * 0.9
	return (pd[0] as Vector3) + side * off


func needs_contest(team: String) -> bool:
	return contested or (pusher != "" and pusher != team)


func hold_radius() -> float:
	return 2.2


func sync_state() -> Array:
	return [s, pusher, contested]


func apply_state(st: Array) -> void:
	if st.size() >= 3:
		s = st[0]
		pusher = st[1]
		contested = st[2]


func autotest_ok() -> bool:
	return absf(s) > 0.05 or furthest.blue > 0.05 or furthest.red > 0.05


func autotest_report() -> String:
	return "core=%.2f furthest_blue=%.2f furthest_red=%.2f push_blue=%.0f push_red=%.0f track=%.0fm" % [s, furthest.blue, furthest.red, push_seconds.blue, push_seconds.red, _len]


func stats() -> Dictionary:
	return {"core": s, "furthest_blue": furthest.blue, "furthest_red": furthest.red, "push_blue": push_seconds.blue, "push_red": push_seconds.red}


# ------------------------------------------------------------------ visuals
func _build_track() -> void:
	# glowing rails along the track; the first half (blue end) in blue, the rest in red
	for i in range(1, _path.size()):
		var a := _path[i - 1]
		var b := _path[i]
		var mid := (a + b) * 0.5
		var col := team_color("blue" if (_cum[i - 1] + _cum[i]) * 0.5 < _len * 0.5 else "red")
		var length := a.distance_to(b)
		var dir := (b - a).normalized()
		var side := dir.cross(Vector3.UP)
		for k: int in [1, -1]:
			var rail := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.12, 0.05, length + 0.12)
			rail.mesh = bm
			rail.material_override = _glow(col, 2.2)
			add_child(rail)
			rail.look_at_from_position(mid + side * k * 0.9 + Vector3(0, 0.03, 0), b + side * k * 0.9 + Vector3(0, 0.03, 0), Vector3.UP)
		# chevrons pointing away from the centre, every 3 m
		var n := int(length / 3.0)
		for j in n:
			var p := a.lerp(b, (j + 0.5) / maxf(1.0, n))
			var chev := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(1.2, 0.03, 0.18)
			chev.mesh = cm
			chev.material_override = _glow(col, 1.2, 0.6)
			add_child(chev)
			chev.look_at_from_position(p + Vector3(0, 0.02, 0), p + side + Vector3(0, 0.02, 0), Vector3.UP)
	# a gate at each end
	for end in [[_path[0], "blue"], [_path[_path.size() - 1], "red"]]:
		var at: Vector3 = end[0]
		var col := team_color(end[1])
		for k: int in [1, -1]:
			var post := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.35, 4.5, 0.35)
			post.mesh = pm
			post.material_override = _glow(col, 3.0)
			post.position = at + Vector3(2.2 * k, 2.25, 0)
			add_child(post)
		var top := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(4.8, 0.35, 0.35)
		top.mesh = tm
		top.material_override = _glow(col, 3.0)
		top.position = at + Vector3(0, 4.5, 0)
		add_child(top)
		var pad := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 2.0
		cyl.bottom_radius = 2.0
		cyl.height = 0.03
		cyl.radial_segments = 6
		pad.mesh = cyl
		pad.material_override = _glow(col, 1.0, 0.35)
		pad.position = at + Vector3(0, 0.02, 0)
		add_child(pad)


func _build_core() -> void:
	_core = Node3D.new()
	_core.name = "Core"
	add_child(_core)
	# hover sled
	var sled := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 1.05
	sm.bottom_radius = 1.3
	sm.height = 0.5
	sm.radial_segments = 6
	sled.mesh = sm
	var white := StandardMaterial3D.new()
	white.albedo_color = Color("f4f0ff")
	white.metallic = 0.3
	white.roughness = 0.25
	sled.material_override = white
	sled.position = Vector3(0, 0.55, 0)
	_core.add_child(sled)
	_gem = MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 0.75
	gm.height = 2.2
	gm.radial_segments = 6
	gm.rings = 2
	_gem.mesh = gm
	_gem_mat = _glow(Color("f3ecff"), 4.0)
	_gem.material_override = _gem_mat
	_gem.position = Vector3(0, 1.9, 0)
	_core.add_child(_gem)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = PUSH_RADIUS - 0.08
	tm.outer_radius = PUSH_RADIUS + 0.08
	tm.rings = 64
	ring.mesh = tm
	ring.scale = Vector3(1, 0.3, 1)
	ring.position = Vector3(0, 0.06, 0)
	_ring_mat = _glow(Color("f3ecff"), 2.0, 0.5)
	ring.material_override = _ring_mat
	_core.add_child(ring)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 2.2, 0)
	_light.omni_range = 9.0
	_light.light_energy = 1.6
	_core.add_child(_light)


func _glow(color: Color, energy: float, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
