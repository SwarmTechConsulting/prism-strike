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


# ------------------------------------------------------------------ weapon feel pass
## Short warm light around the player's gun when it fires (the flash itself is on the viewmodel).
static func flash_light(parent: Node, at: Vector3, color: Color, size: float) -> void:
	_light(parent, at, color.lightened(0.4), 1.2 + size * 1.2, 3.0 + size * 2.0, 0.06)


## Bullet tracer. A bright streak flies from the muzzle to the hit point at bullet
## speed while a faint line fades behind it. `style` comes from weapon_feel.json:
## width, life, length (streak metres), rail (a lingering spiral beam) and ember
## (a burning bolt with sparks).
static func tracer(parent: Node, from: Vector3, to: Vector3, color: Color, style: Dictionary) -> void:
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var dir := (to - from) / length
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	var width := float(style.get("width", 0.02))
	var life := float(style.get("life", 0.08))
	var hot := Color(color.lightened(0.5), 1.0)
	if style.get("rail", false):
		_rail_beam(parent, from, to, color, width, life)
		return
	# faint full-length line
	var line := _stretched_box(parent, from, to, width * 0.5, Color(color, 0.35))
	var lm: StandardMaterial3D = line.material_override
	var tw := line.create_tween()
	tw.tween_property(lm, "albedo_color:a", 0.0, life)
	tw.tween_callback(line.queue_free)
	# moving streak
	var streak_len := minf(float(style.get("length", 3.0)), length)
	var streak := _stretched_box(parent, from, from + dir * streak_len, width * (2.2 if style.get("ember", false) else 1.4), hot)
	var speed := 380.0 if not style.get("ember", false) else 160.0
	var travel := maxf(0.02, (length - streak_len) / speed)
	var tw2 := streak.create_tween()
	tw2.tween_property(streak, "global_position", to - dir * streak_len * 0.5, travel)
	tw2.tween_callback(streak.queue_free)
	if style.get("ember", false):
		var sparks := _particles(parent, (from + to) * 0.5, clampi(int(length * 0.6), 4, 30), 0.45, additive(), 0.07)
		sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		sparks.emission_box_extents = Vector3(0.05, 0.05, length * 0.5)
		sparks.basis = Basis.looking_at(dir, up)
		sparks.direction = Vector3.UP
		sparks.spread = 70.0
		sparks.initial_velocity_min = 0.4
		sparks.initial_velocity_max = 1.6
		sparks.gravity = Vector3(0, 1.2, 0)
		sparks.scale_amount_curve = _fade_curve(0.1)
		sparks.color_ramp = _color_ramp(Color(1, 0.9, 0.6), color)


static func _rail_beam(parent: Node, from: Vector3, to: Vector3, color: Color, width: float, life: float) -> void:
	var core := _stretched_box(parent, from, to, width, Color(1, 1, 1, 0.95))
	var halo := _stretched_box(parent, from, to, width * 3.5, Color(color, 0.5))
	for b: MeshInstance3D in [core, halo]:
		var m: StandardMaterial3D = b.material_override
		var tw: Tween = b.create_tween().set_parallel(true)
		tw.tween_property(b, "scale", Vector3(0.1, 0.1, 1.0), life).set_ease(Tween.EASE_IN)
		tw.tween_property(m, "albedo_color:a", 0.0, life)
		tw.chain().tween_callback(b.queue_free)
	# spiral of motes wound round the beam
	var length := from.distance_to(to)
	var dir := (to - from) / length
	var basis := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	var n := clampi(int(length * 2.0), 8, 160)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	var qm: StandardMaterial3D = additive().duplicate()
	qm.vertex_color_use_as_albedo = true
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = qm
	mm.mesh = q
	mm.instance_count = n
	for i in n:
		var t := float(i) / n
		var a := t * length * 2.4
		var off := basis * Vector3(cos(a) * 0.09, sin(a) * 0.09, 0.0)
		mm.set_instance_transform(i, Transform3D(Basis(), from + dir * t * length + off))
		mm.set_instance_color(i, Color(color.lightened(0.3), 0.9))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	var tw := mmi.create_tween()
	tw.tween_property(mmi, "transparency", 1.0, life * 1.6)
	tw.tween_callback(mmi.queue_free)
	_light(parent, from + dir * minf(length, 3.0), color, 3.0, 6.0, life * 0.5)


static func _stretched_box(parent: Node, from: Vector3, to: Vector3, width: float, color: Color) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r * 2.0, color.g * 2.0, color.b * 2.0, color.a)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, from.distance_to(to))
	var b := MeshInstance3D.new()
	b.mesh = bm
	b.material_override = m
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(b)
	var d := (to - from).normalized()
	b.look_at_from_position((from + to) * 0.5, to, Vector3.UP if absf(d.y) < 0.99 else Vector3.RIGHT)
	return b


static var _decal_albedo: Texture2D
static var _decal_emission: Texture2D


## A scorch-mark decal node, ready to be placed (game.gd keeps a pool of them).
static func make_decal() -> Decal:
	if _decal_albedo == null:
		_decal_albedo = _decal_texture(false)
		_decal_emission = _decal_texture(true)
	var d := Decal.new()
	d.texture_albedo = _decal_albedo
	d.texture_emission = _decal_emission
	d.size = Vector3(0.22, 0.2, 0.22)
	d.normal_fade = 0.4
	d.upper_fade = 0.05
	d.lower_fade = 0.05
	d.cull_mask = 1
	return d


static func place_decal(d: Decal, at: Vector3, normal: Vector3, color: Color) -> void:
	d.visible = true
	var up := normal.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	d.global_transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, randf() * TAU), at)
	var s := randf_range(0.8, 1.25)
	d.scale = Vector3(s, 1, s)
	d.emission_energy = 3.0
	d.modulate = Color(color.lightened(0.6), 1.0)
	if d.has_meta("tween"):
		var old: Tween = d.get_meta("tween")
		if old and old.is_valid():
			old.kill()
	var tw := d.create_tween()
	d.set_meta("tween", tw)
	tw.tween_property(d, "emission_energy", 0.0, 1.2).set_ease(Tween.EASE_OUT)
	tw.tween_property(d, "modulate:a", 0.0, 6.0).set_delay(8.0)


## Scorch (dark centre, soft edge) or its glowing hot rim.
static func _decal_texture(emissive: bool) -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 if emissive else 7
	for y in 64:
		for x in 64:
			var p := Vector2(x - 31.5, y - 31.5) / 31.5
			var r := p.length()
			var ang := atan2(p.y, p.x)
			var jag := 0.85 + 0.15 * sin(ang * 7.0 + 1.3) * sin(ang * 3.0)
			if emissive:
				var ring := clampf(1.0 - absf(r - 0.22 * jag) / 0.12, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, 1) * pow(ring, 2.0))
			else:
				var hole := 1.0 if r < 0.12 else 0.0
				var soot := clampf(1.0 - r / (0.9 * jag), 0.0, 1.0)
				var a := clampf(pow(soot, 1.4) * 0.85 + hole, 0.0, 1.0) * (0.85 + rng.randf() * 0.15)
				var v := 0.06 if r < 0.12 else 0.12
				img.set_pixel(x, y, Color(v, v * 0.95, v * 1.1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
