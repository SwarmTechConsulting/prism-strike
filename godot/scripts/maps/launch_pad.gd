class_name LaunchPad
extends Node3D
## Launch pad: a glowing disc that throws anyone standing on it along a fixed arc
## to a landing spot (high ground, or across a gap). Movement is simulated by
## whoever owns the body (Combatant.move_with), so every peer gets the same arc
## with no extra netcode. This node only does the looks: the animated disc and
## updraft, and the whoosh and flash whenever someone takes off, which it spots
## on its own on every peer (bots, players and online puppets alike).

const RADIUS := 1.25  # take-off radius around the centre (flat), metres
const GRAVITY := 22.0  # must match Combatant.GRAVITY
const PAD_SHADER := preload("res://scripts/maps/launch_pad.gdshader")
const BEAM_SHADER := preload("res://scripts/maps/launch_beam.gdshader")

var launch := Vector3.ZERO  # take-off velocity from the centre
var landing := Vector3.ZERO
var apex := 2.5
var color := Color("5ef0ff")
var _face_mat: ShaderMaterial
var _beam_mat: ShaderMaterial
var _light: OmniLight3D
var _pulse := 0.0
var _last := {}  # combatant instance id -> engine time of its last take-off here
var _game: Node


## Take-off velocity that lands on `to`, peaking `apex` metres above the higher end.
static func velocity_for(from: Vector3, to: Vector3, apex: float) -> Vector3:
	var top := maxf(from.y, to.y) + apex
	var vy := sqrt(2.0 * GRAVITY * (top - from.y))
	var t := vy / GRAVITY + sqrt(2.0 * (top - to.y) / GRAVITY)
	return Vector3((to.x - from.x) / t, vy, (to.z - from.z) / t)


func setup(at: Vector3, to: Vector3, p_apex: float, p_color: Color, headless: bool) -> void:
	position = at
	landing = to
	color = p_color
	apex = p_apex
	launch = velocity_for(at, to, apex)
	name = "LaunchPad"
	if headless:
		return
	var flat := Vector3(to.x - at.x, 0, to.z - at.z)
	if flat.length() > 0.1:
		basis = Basis.looking_at(flat.normalized(), Vector3.UP)
	_build_visuals()


func _build_visuals() -> void:
	# metal collar, flush with the floor
	var collar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = RADIUS + 0.25
	cm.bottom_radius = RADIUS + 0.35
	cm.height = 0.06
	cm.radial_segments = 32
	collar.mesh = cm
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("3a3550")
	metal.metallic = 0.8
	metal.roughness = 0.35
	collar.material_override = metal
	collar.position.y = 0.03
	add_child(collar)
	# animated face
	var face := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * (RADIUS + 0.2) * 2.0
	face.mesh = pm
	_face_mat = ShaderMaterial.new()
	_face_mat.shader = PAD_SHADER
	_face_mat.set_shader_parameter("color", color)
	face.material_override = _face_mat
	face.position.y = 0.07
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(face)
	# updraft column
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = RADIUS * 0.75
	bm.bottom_radius = RADIUS * 0.95
	bm.height = 3.2
	bm.cap_top = false
	bm.cap_bottom = false
	bm.radial_segments = 24
	beam.mesh = bm
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = BEAM_SHADER
	_beam_mat.set_shader_parameter("color", color)
	beam.material_override = _beam_mat
	beam.position.y = 1.65
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	# rising motes
	var motes := CPUParticles3D.new()
	motes.amount = 24
	motes.lifetime = 1.4
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	motes.emission_ring_axis = Vector3.UP
	motes.emission_ring_radius = RADIUS * 0.8
	motes.emission_ring_inner_radius = 0.2
	motes.emission_ring_height = 0.05
	motes.direction = Vector3.UP
	motes.spread = 6.0
	motes.gravity = Vector3.ZERO
	motes.initial_velocity_min = 1.6
	motes.initial_velocity_max = 3.2
	motes.scale_amount_min = 0.5
	motes.scale_amount_max = 1.0
	var qm := QuadMesh.new()
	qm.size = Vector2(0.09, 0.09)
	var mm := Vfx.additive()
	mm.albedo_color = Color(color, 0.9)
	qm.material = mm
	motes.mesh = qm
	motes.color_ramp = _fade()
	motes.position.y = 0.1
	add_child(motes)
	_light = OmniLight3D.new()
	_light.light_color = color
	_light.light_energy = 0.9
	_light.omni_range = 4.5
	_light.position.y = 0.8
	_light.shadow_enabled = false
	add_child(_light)


static func _fade() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.add_point(0.15, Color(1, 1, 1, 1))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	return g


## Take-off velocity for a body standing at `feet` on the pad: aimed from where it
## actually stands, so the landing is the same wherever on the disc it stepped.
func launch_from(feet: Vector3) -> Vector3:
	return velocity_for(feet, landing, apex)


## Is a body standing on this pad (feet position)?
func covers(feet: Vector3) -> bool:
	var d := feet - global_position
	return absf(d.y) < 0.6 and Vector2(d.x, d.z).length() < RADIUS


func _physics_process(delta: float) -> void:
	if _face_mat == null:
		return
	if _pulse > 0.0:
		_pulse = maxf(0.0, _pulse - delta * 2.2)
		_face_mat.set_shader_parameter("pulse", _pulse)
		_beam_mat.set_shader_parameter("pulse", _pulse)
		_light.light_energy = 0.9 + _pulse * 4.0
	if _game == null:
		_game = get_tree().current_scene
	if _game == null or not ("combatants" in _game):
		return
	var now := Time.get_ticks_msec()
	for c: Combatant in _game.combatants:
		if not is_instance_valid(c) or not c.alive or c.velocity.y < launch.y * 0.6:
			continue
		var d := c.global_position - global_position
		if d.y < -0.3 or d.y > 2.0 or Vector2(d.x, d.z).length() > RADIUS + 0.8:
			continue
		var id := c.get_instance_id()
		if now - int(_last.get(id, -10000)) < 900:
			continue
		_last[id] = now
		_pulse = 1.0
		if _game.has_method("play_sfx_local"):
			_game.play_sfx_local("launch_pad", global_position + Vector3(0, 0.5, 0), -3.0 if c == _game.get("player") else -6.0)
