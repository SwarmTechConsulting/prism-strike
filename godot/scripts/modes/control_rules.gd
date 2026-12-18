class_name ControlRules
extends ModeRules
## Prism Control (king of the hill). Stand in the zone alone to capture it; the
## owning team banks points every second while no enemy stands in the zone.
## Anyone from the other side in the zone stops the scoring (contested).

const CAPTURE_TIME := 4.0  # seconds for one hero to capture; extra heroes capture faster
const POINTS_PER_SECOND := 1.0
const DECAY := 0.25  # capture progress lost per second when the zone is empty

var owner_team := ""
var cap_team := ""
var cap_progress := 0.0  # 0..1 towards cap_team taking the zone
var contested := false
var held_seconds := {"blue": 0.0, "red": 0.0}
var captures := 0
var _points := {"blue": 0.0, "red": 0.0}
var _ring_mat: StandardMaterial3D
var _beam_mat: StandardMaterial3D
var _light: OmniLight3D
var _seen_owner := ""


func _build() -> void:
	respawn_time = 4.0
	var c := map.zone_center
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = map.zone_radius - 0.25
	torus.outer_radius = map.zone_radius + 0.25
	torus.rings = 96
	ring.mesh = torus
	ring.scale = Vector3(1, 0.25, 1)
	ring.position = c + Vector3(0, 0.06, 0)
	_ring_mat = _glow(Color.WHITE, 3.0)
	ring.material_override = _ring_mat
	add_child(ring)
	# a tall soft column of light so the zone reads from anywhere on the map
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = map.zone_radius
	cm.bottom_radius = map.zone_radius
	cm.height = 6.0
	cm.cap_top = false
	cm.cap_bottom = false
	beam.mesh = cm
	beam.position = c + Vector3(0, 3.0, 0)
	_beam_mat = _glow(Color.WHITE, 0.8, 0.07)
	_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = _beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	_light = OmniLight3D.new()
	_light.position = c + Vector3(0, 2.5, 0)
	_light.omni_range = map.zone_radius * 1.6
	_light.light_energy = 1.2
	add_child(_light)


func tick(delta: float) -> void:
	var c := map.zone_center
	var blue := alive_near(c, map.zone_radius, "blue")
	var red := alive_near(c, map.zone_radius, "red")
	contested = blue > 0 and red > 0
	var solo := "blue" if blue > 0 and red == 0 else ("red" if red > 0 and blue == 0 else "")
	if solo != "" and solo != owner_team:
		if cap_team != solo:
			cap_team = solo
			cap_progress = 0.0
		var n := blue if solo == "blue" else red
		cap_progress += delta / CAPTURE_TIME * (1.0 + 0.3 * (n - 1))
		if cap_progress >= 1.0:
			owner_team = solo
			cap_team = ""
			cap_progress = 0.0
			captures += 1
	elif solo == "" and not contested:
		cap_progress = maxf(0.0, cap_progress - DECAY * delta)
		if cap_progress <= 0.0:
			cap_team = ""
	if owner_team != "":
		var enemy := red if owner_team == "blue" else blue
		if enemy == 0:
			held_seconds[owner_team] += delta
			_points[owner_team] += POINTS_PER_SECOND * delta
			game.score[owner_team] = mini(int(mode.get("target", 100)), int(_points[owner_team]))


func _process(_delta: float) -> void:
	if game == null:
		return
	var col: Color = team_color(owner_team) if owner_team != "" else Color("e8e2ff")
	if contested:
		# contested: amber, flashing, so it never reads as either team's colour
		col = Color("ffd166") if fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.3 else Color("ff8a3d")
	_ring_mat.albedo_color = col
	_ring_mat.emission = col
	_beam_mat.albedo_color = Color(col, 0.07)
	_beam_mat.emission = col
	_light.light_color = col
	if owner_team != _seen_owner:
		_seen_owner = owner_team
		if owner_team != "" and game.state == "playing":
			var mine: bool = game.player != null and game.player.team == owner_team
			banner("ZONE CAPTURED" if mine else "ZONE LOST", "%s HOLDS THE PRISM" % owner_team.to_upper(), team_color(owner_team))
			game.play_ui("ult_ready" if mine else "hurt")


func on_kill(_killer: Combatant, _victim: Combatant) -> void:
	pass  # only the objective scores


func label() -> String:
	return "%s · FIRST TO %d" % [mode.get("name", "PRISM CONTROL").to_upper(), int(mode.get("target", 100))]


## HUD state. "state" is one of neutral, friendly, enemy, contested: the HUD draws a
## fixed shape for each (hollow ring, filled circle, triangle, crossed diamond), so
## control reads at a glance without relying on the team counts or colour alone.
## "progress" is the capture progress (0..1) and "capturing" the team doing it.
func status(my_team: String) -> Dictionary:
	var base := {"progress": cap_progress, "capturing": cap_team, "owner": owner_team}
	if contested:
		base.merge({"text": "ZONE CONTESTED · SCORING STOPPED", "color": Color("ffd166"), "state": "contested"})
	elif cap_team != "" and cap_progress > 0.01:
		var verb := "CAPTURING" if cap_team == my_team else "ENEMY CAPTURING"
		var st := "neutral" if owner_team == "" else ("friendly" if owner_team == my_team else "enemy")
		base.merge({"text": "%s  %d%%" % [verb, int(cap_progress * 100.0)], "color": team_color(cap_team), "state": st})
	elif owner_team == "":
		base.merge({"text": "NEUTRAL ZONE · STAND IN IT TO CAPTURE", "color": Color("e8e2ff"), "state": "neutral"})
	else:
		var mine := owner_team == my_team
		base.merge({"text": "YOUR TEAM HOLDS THE ZONE" if mine else "ENEMY HOLDS THE ZONE", "color": team_color(owner_team), "state": "friendly" if mine else "enemy"})
	return base


func marker() -> Vector3:
	return map.zone_center + Vector3(0, 3.5, 0)


func bot_goal(bot: Combatant) -> Vector3:
	return map.zone_center + spread_for(bot, map.zone_radius * 0.7)


func needs_contest(team: String) -> bool:
	return contested or (owner_team != "" and owner_team != team) or (cap_team != "" and cap_team != team and cap_progress > 0.05)


func hold_radius() -> float:
	return 2.5


func sync_state() -> Array:
	return [owner_team, cap_team, cap_progress, contested]


func apply_state(s: Array) -> void:
	if s.size() >= 4:
		owner_team = s[0]
		cap_team = s[1]
		cap_progress = s[2]
		contested = s[3]


func autotest_ok() -> bool:
	return captures > 0 and game.score.blue + game.score.red > 0


func autotest_report() -> String:
	return "captures=%d held_blue=%.0f held_red=%.0f owner=%s" % [captures, held_seconds.blue, held_seconds.red, owner_team]


func stats() -> Dictionary:
	return {"captures": captures, "held_blue": held_seconds.blue, "held_red": held_seconds.red}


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
