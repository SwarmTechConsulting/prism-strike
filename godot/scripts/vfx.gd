class_name Vfx
extends RefCounted
## One-shot visual effects built from CPU particles and simple meshes, so they
## run on every renderer and need no texture files: muzzle flashes, impact
## sparks, explosions, death shards, spawn shimmer, dash trails and heal motes.
## Every effect frees itself.

static var _glow_tex: Texture2D
static var _mats := {}


## Soft round dot used by every particle.
static func glow_texture() -> Texture2D:
	if _glow_tex:
		return _glow_tex
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.25, Color(1, 1, 1, 0.75))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 64
	gt.height = 64
	_glow_tex = gt
	return gt


## Additive billboard material that takes the particle's colour.
static func additive(soft := true) -> StandardMaterial3D:
	var key := "add_%s" % soft
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.no_depth_test = false
	if soft:
		m.albedo_texture = glow_texture()
	_mats[key] = m
	return m


static func smoke_material() -> StandardMaterial3D:
	if _mats.has("smoke"):
		return _mats.smoke
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = glow_texture()
	_mats.smoke = m
	return m


static func _particles(parent: Node, at: Vector3, amount: int, life: float, mat: Material, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	p.mesh = q
	p.position = at
	p.local_coords = false
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


static func _fade_curve(peak := 0.15) -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 0.2))
	c.add_point(Vector2(peak, 1.0))
	c.add_point(Vector2(1, 0))
	return c


static func _color_ramp(a: Color, b: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, Color(b, 0.0))
	return g


static func _light(parent: Node, at: Vector3, color: Color, energy: float, range_m: float, life: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.shadow_enabled = false
	l.position = at
	parent.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, life).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


# ------------------------------------------------------------------ weapons
static func muzzle_flash(parent: Node, at: Vector3, dir: Vector3, color: Color, big := false) -> void:
	var p := _particles(parent, at, 10 if big else 6, 0.09, additive(), 0.32 if big else 0.2)
	p.direction = dir
	p.spread = 18.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3.ZERO
	p.scale_amount_curve = _fade_curve(0.05)
	p.color_ramp = _color_ramp(Color(1, 0.97, 0.9), color.lightened(0.3))
	_light(parent, at, color.lightened(0.4), 2.5 if big else 1.4, 4.0, 0.07)


static func impact(parent: Node, at: Vector3, normal: Vector3, color: Color) -> void:
	var p := _particles(parent, at + normal * 0.05, 8, 0.35, additive(), 0.09)
	p.direction = normal
	p.spread = 55.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 8.0
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_curve = _fade_curve(0.05)
	p.color_ramp = _color_ramp(Color(1, 1, 0.92), color)
	var puff := _particles(parent, at + normal * 0.1, 3, 0.5, smoke_material(), 0.35)
	puff.direction = normal
	puff.spread = 30.0
	puff.initial_velocity_min = 0.4
	puff.initial_velocity_max = 1.0
	puff.gravity = Vector3(0, 0.6, 0)
	puff.scale_amount_curve = _fade_curve(0.3)
	puff.color_ramp = _color_ramp(Color(0.85, 0.8, 0.95, 0.35), Color(0.8, 0.75, 0.9))


## Sparks in the victim's colour when a shot lands on a hero.
static func body_hit(parent: Node, at: Vector3, color: Color, head: bool) -> void:
	var p := _particles(parent, at, 12 if head else 7, 0.3, additive(), 0.12 if head else 0.09)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -9, 0)
	p.scale_amount_curve = _fade_curve(0.05)
	p.color_ramp = _color_ramp(Color("ffd166") if head else Color(1, 1, 1), color)


# ------------------------------------------------------------------ abilities
static func explosion(parent: Node, at: Vector3, color: Color, radius: float) -> void:
	# white-hot core that swells and fades
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	core.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.lightened(0.5), 0.9)
	core.material_override = m
	core.position = at
	core.scale = Vector3.ONE * 0.3
	parent.add_child(core)
	var tw := core.create_tween().set_parallel(true).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(core, "scale", Vector3.ONE * radius * 0.55, 0.35)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(core.queue_free)

	var sparks := _particles(parent, at, 36, 0.8, additive(), 0.16)
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.initial_velocity_min = radius * 1.2
	sparks.initial_velocity_max = radius * 3.0
	sparks.gravity = Vector3(0, -12, 0)
	sparks.damping_min = 2.0
	sparks.damping_max = 4.0
	sparks.scale_amount_curve = _fade_curve(0.05)
	sparks.color_ramp = _color_ramp(Color(1, 0.95, 0.8), color)

	var smoke := _particles(parent, at, 14, 1.6, smoke_material(), radius * 0.7)
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = radius * 0.3
	smoke.direction = Vector3.UP
	smoke.spread = 70.0
	smoke.initial_velocity_min = 0.5
	smoke.initial_velocity_max = 2.0
	smoke.gravity = Vector3(0, 0.8, 0)
	smoke.damping_min = 0.8
	smoke.damping_max = 1.2
	smoke.scale_amount_curve = _fade_curve(0.25)
	smoke.color_ramp = _color_ramp(Color(color.darkened(0.3), 0.45), Color(0.35, 0.3, 0.45))
	_light(parent, at + Vector3(0, 0.5, 0), color.lightened(0.3), 6.0, radius * 2.5, 0.45)


## Bulwark's Ram Plate and other dashes: a short stream of embers behind the body.
static func trail(parent: Node3D, color: Color, life: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = 40
	p.lifetime = 0.45
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	q.material = additive()
	p.mesh = q
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.35, 0.8, 0.35)
	p.position = Vector3(0, 1.0, 0)
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.6
	p.scale_amount_curve = _fade_curve(0.1)
	p.color_ramp = _color_ramp(color.lightened(0.4), color)
	parent.add_child(p)
	p.emitting = true
	parent.get_tree().create_timer(life).timeout.connect(func():
		if is_instance_valid(p):
			p.emitting = false
			p.get_tree().create_timer(0.6).timeout.connect(p.queue_free))


## Rising motes for heal fields and heals.
static func motes(parent: Node, at: Vector3, color: Color, radius: float, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(0.18, 0.18)
	q.material = additive()
	p.mesh = q
	p.position = at
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius
	p.emission_ring_inner_radius = 0.0
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 10.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.0
	p.gravity = Vector3.ZERO
	p.scale_amount_curve = _fade_curve(0.3)
	p.color_ramp = _color_ramp(color.lightened(0.4), color)
	parent.add_child(p)
	p.emitting = true
	if life > 0.0:
		p.get_tree().create_timer(life).timeout.connect(func():
			if is_instance_valid(p):
				p.emitting = false
				p.get_tree().create_timer(1.3).timeout.connect(p.queue_free))
	return p


## Prism shards that burst from a hero when they go down.
static func death_shards(parent: Node, at: Vector3, color: Color) -> void:
	var p := _particles(parent, at + Vector3(0, 1.0, 0), 26, 1.1, additive(false), 0.14)
	var pm := PrismMesh.new()
	pm.size = Vector3(0.14, 0.22, 0.06)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.material = mat
	p.mesh = pm
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.5
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -16, 0)
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.particle_flag_rotate_y = true
	p.scale_amount_curve = _fade_curve(0.05)
	p.color_ramp = _color_ramp(color.lightened(0.6), color)
	_light(parent, at + Vector3(0, 1, 0), color, 3.0, 5.0, 0.5)


## A column of light where a hero spawns in.
static func spawn_column(parent: Node, at: Vector3, color: Color) -> void:
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.7
	cm.bottom_radius = 0.7
	cm.height = 4.0
	cm.cap_top = false
	cm.cap_bottom = false
	col.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(color, 0.55)
	col.material_override = m
	col.position = at + Vector3(0, 2.0, 0)
	parent.add_child(col)
	var tw := col.create_tween().set_parallel(true)
	tw.tween_property(col, "scale", Vector3(0.1, 1.4, 0.1), 0.6).set_ease(Tween.EASE_IN)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.6)
	tw.chain().tween_callback(col.queue_free)
	motes(parent, at, color, 0.7, 16, 0.3)


## Starfall Lance: a fat glowing beam with a hot core and sparks along it.
static func beam(parent: Node, from: Vector3, to: Vector3, color: Color) -> void:
	var length := from.distance_to(to)
	if length < 0.1:
		return
	for layer in [[0.7, Color(color, 0.45)], [0.25, Color(1, 1, 1, 0.95)]]:
		var b := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = layer[0]
		cm.bottom_radius = layer[0]
		cm.height = length
		cm.radial_segments = 16
		b.mesh = cm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = layer[1]
		b.material_override = m
		parent.add_child(b)
		var mid := (from + to) * 0.5
		b.look_at_from_position(mid, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
		b.rotate_object_local(Vector3.RIGHT, PI / 2)
		var tw := b.create_tween().set_parallel(true)
		tw.tween_property(b, "scale", Vector3(0.05, 1, 0.05), 0.55).set_ease(Tween.EASE_IN)
		tw.tween_property(m, "albedo_color:a", 0.0, 0.55)
		tw.chain().tween_callback(b.queue_free)
	var p := _particles(parent, (from + to) * 0.5, 50, 0.7, additive(), 0.22)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	var dir := (to - from).normalized()
	p.emission_box_extents = Vector3(0.4, 0.4, length * 0.5)
	p.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 4.0
	p.gravity = Vector3.ZERO
	p.scale_amount_curve = _fade_curve(0.1)
	p.color_ramp = _color_ramp(Color(1, 1, 1), color)
	_light(parent, to, color, 5.0, 8.0, 0.5)


## Meteor or orb trail that follows a projectile node.
static func projectile_trail(parent: Node3D, color: Color, size: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = 24
	p.lifetime = 0.35
	var q := QuadMesh.new()
	q.size = Vector2(size * 1.6, size * 1.6)
	q.material = additive()
	p.mesh = q
	p.local_coords = false
	p.gravity = Vector3.ZERO
	p.initial_velocity_max = 0.5
	p.scale_amount_curve = _fade_curve(0.0)
	p.color_ramp = _color_ramp(color.lightened(0.5), color)
	parent.add_child(p)
	p.emitting = true
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = 1.5
	l.omni_range = 4.0
	parent.add_child(l)
