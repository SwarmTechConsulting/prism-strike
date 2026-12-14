class_name HeroStage
extends SubViewportContainer
## A hero on a turntable, rendered in its own little world for the hero select
## and results screens: rim lights in the hero's colours, a glowing floor ring,
## and the idle animation (or a wave when a hero is picked).

var _vp: SubViewport
var _pivot: Node3D
var _model: HeroModel
var _ring_mat: StandardMaterial3D
var _key: DirectionalLight3D
var _rim_a: OmniLight3D
var _rim_b: OmniLight3D
var _hero_id := ""
var spin := true
var _t := 0.0


func _init(px_size := Vector2i(640, 760)) -> void:
	stretch = true
	custom_minimum_size = Vector2(px_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.size = px_size
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b9a8ff")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)

	var cam := Camera3D.new()
	cam.fov = 30
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.25, 5.6), Vector3(0, 0.95, 0), Vector3.UP)

	_key = DirectionalLight3D.new()
	_key.light_energy = 1.4
	_key.light_color = Color("fff1e6")
	_key.rotation_degrees = Vector3(-30, 25, 0)
	_vp.add_child(_key)
	_rim_a = OmniLight3D.new()
	_rim_a.position = Vector3(-1.8, 2.2, -1.6)
	_rim_a.omni_range = 6.0
	_rim_a.light_energy = 3.0
	_vp.add_child(_rim_a)
	_rim_b = OmniLight3D.new()
	_rim_b.position = Vector3(1.8, 0.8, -1.4)
	_rim_b.omni_range = 6.0
	_rim_b.light_energy = 2.2
	_vp.add_child(_rim_b)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.78
	tm.outer_radius = 0.86
	tm.rings = 48
	ring.mesh = tm
	ring.scale = Vector3(1, 0.25, 1)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color("67e8f9") * 2.0
	ring.material_override = _ring_mat
	_vp.add_child(ring)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.82
	cm.bottom_radius = 0.82
	cm.height = 0.02
	disc.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(0.4, 0.3, 0.8, 0.35)
	disc.material_override = dm
	_vp.add_child(disc)

	_pivot = Node3D.new()
	_vp.add_child(_pivot)


func show_hero(hero_id: String, wave := false) -> void:
	if hero_id == _hero_id and not wave:
		return
	_hero_id = hero_id
	var h: Dictionary = HeroDB.get_hero(hero_id)
	var color := Color(h.get("color", "#ffffff"))
	var glow := Color(h.get("glow", "#ffffff"))
	_rim_a.light_color = color
	_rim_b.light_color = glow
	_ring_mat.albedo_color = Color(glow.r * 2.2, glow.g * 2.2, glow.b * 2.2)
	for c in _pivot.get_children():
		c.queue_free()
	_model = HeroModel.try_load(hero_id, float(h.get("model_yaw", 0.0)))
	if _model:
		_pivot.add_child(_model.root)
		_pivot.rotation.y = PI + 0.35  # HeroModel faces -Z; the camera looks from +Z
		if wave:
			_model.play_emote()
		_model.flash(glow, 0.7, 0.5)
	else:
		var cap := MeshInstance3D.new()
		var mesh := CapsuleMesh.new()
		cap.mesh = mesh
		cap.position.y = 1.0
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		cap.material_override = m
		_pivot.add_child(cap)
	_pivot.scale = Vector3.ONE * 0.85
	create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(_pivot, "scale", Vector3.ONE, 0.35)


func _process(delta: float) -> void:
	_t += delta
	if spin and _pivot:
		# a slow sway that keeps the hero facing the camera
		_pivot.rotation.y = PI + 0.35 + sin(_t * 0.5) * 0.45
	if _model:
		_model.play_for_speed(0.0, delta)
