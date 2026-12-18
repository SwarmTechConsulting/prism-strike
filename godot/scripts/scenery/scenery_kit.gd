class_name SceneryKit
extends RefCounted
## Living scenery shared by the maps: puffy shrubs and trees that sway in the
## wind, grass in the planters, team banners rippling on the walls, animated
## holographic billboards and airships drifting round the skyline. All of it is
## looks only (no collision, except tree trunks), and none of it is built
## headless, so smoke tests and dedicated hosts stay fast.

const FOLIAGE := preload("res://scripts/scenery/foliage.gdshader")
const GRASS := preload("res://scripts/scenery/grass.gdshader")
const BANNER := preload("res://scripts/scenery/banner.gdshader")
const HOLO := preload("res://scripts/scenery/holo_screen.gdshader")
const CROWD := preload("res://scripts/scenery/crowd.gdshader")

## Leaf colours [root, tips, blossom, blossom amount, blossom glow].
const PALETTES := {
	"mint": [Color("2f7563"), Color("c2ffd8"), Color("fff2a8"), 0.1, 0.6],
	"teal": [Color("245a66"), Color("9ff0e4"), Color("e6fbff"), 0.08, 0.8],
	"blossom": [Color("a564b8"), Color("ffd9f1"), Color("ffffff"), 0.22, 0.5],
	"lilac": [Color("6f5bb8"), Color("e0d4ff"), Color("ffffff"), 0.18, 0.7],
}

static var enabled := DisplayServer.get_name() != "headless"
## Graphics preset (Settings.quality, 0 Low to 3 Ultra) the scenery is built for.
## Set by the game before it builds a map; laptops on Low or Medium get rounder-
## cut foliage, thinner grass and fewer shadow casters.
static var detail := 2
const PUFF_SEGMENTS := [[8, 5], [10, 6], [14, 8], [18, 10]]
const GRASS_DENSITY := [0.0, 0.3, 0.7, 1.0]
static var _mats := {}
static var _blade: ArrayMesh


static func foliage_material(palette: String, top_y: float, root_y := 0.0, sway := 0.05) -> ShaderMaterial:
	var key := "%s_%.2f_%.2f_%.3f" % [palette, top_y, root_y, sway]
	if _mats.has(key):
		return _mats[key]
	var p: Array = PALETTES.get(palette, PALETTES.mint)
	var m := ShaderMaterial.new()
	m.shader = FOLIAGE
	m.set_shader_parameter("base_color", p[0])
	m.set_shader_parameter("top_color", p[1])
	m.set_shader_parameter("bloom_color", p[2])
	m.set_shader_parameter("bloom_amount", p[3])
	m.set_shader_parameter("bloom_glow", p[4])
	m.set_shader_parameter("top_y", top_y)
	m.set_shader_parameter("root_y", root_y)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("fluff", clampf(top_y * 0.06, 0.06, 0.3))
	_mats[key] = m
	return m


## Puffs (squashed spheres) merged into one mesh, in local space with the root at y = 0.
static func _puffs(st: SurfaceTool, rng: RandomNumberGenerator, centre: Vector3, extent: Vector3, count: int, size: Vector2) -> void:
	var sphere := SphereMesh.new()
	sphere.radial_segments = PUFF_SEGMENTS[detail][0]
	sphere.rings = PUFF_SEGMENTS[detail][1]
	for i in count:
		var r := rng.randf_range(size.x, size.y) * 2.0  # SphereMesh is 1 m across
		var off := Vector3(rng.randf_range(-extent.x, extent.x), rng.randf_range(-extent.y, extent.y), rng.randf_range(-extent.z, extent.z))
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, r * rng.randf_range(0.75, 0.95), r))
		st.append_from(sphere, 0, Transform3D(basis, centre + off))


## A shrub bed: puffs packed over a w x d area, `height` tall, root at `at`.
static func shrubs(parent: Node3D, at: Vector3, basis: Basis, w: float, d: float, height: float, palette: String, seed_value: int) -> MeshInstance3D:
	if not enabled:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# a continuous low mass of big puffs, then smaller ones heaped on top
	var r_base := clampf(minf(w, d) * 0.36, 0.4, 0.8)
	var n_base := maxi(1, ceili(w * d / (r_base * r_base * 2.2)))
	_puffs(st, rng, Vector3(0, height * 0.38, 0), Vector3(maxf(w * 0.5 - r_base * 0.8, 0.0), height * 0.05, maxf(d * 0.5 - r_base * 0.8, 0.0)), n_base, Vector2(r_base * 0.9, r_base * 1.1))
	var r_top := r_base * 0.6
	_puffs(st, rng, Vector3(0, height * 0.7, 0), Vector3(maxf(w * 0.5 - r_top * 1.4, 0.0), height * 0.1, maxf(d * 0.5 - r_top * 1.4, 0.0)), maxi(1, n_base), Vector2(r_top * 0.8, r_top * 1.2))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = foliage_material(palette, height * 1.1, 0.0, 0.04)
	# low beds: their shadows are barely visible but cost a pass per cascade
	if detail < 3:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(basis, at)
	parent.add_child(mi)
	return mi


static func _blade_mesh() -> ArrayMesh:
	if _blade:
		return _blade
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var segs := 3
	for i in segs + 1:
		var t := float(i) / segs
		var w := 0.035 * (1.0 - t * 0.9)
		var bend := t * t * 0.18
		for s in [-1.0, 1.0]:
			st.set_normal(Vector3(0, 0.3, 1).normalized())
			st.set_uv(Vector2(0.5 + s * 0.5, t))
			st.add_vertex(Vector3(s * w, t, bend))
	_blade = st.commit()
	return _blade


## Grass blades over a w x d bed (local x/z), `height` tall, root at `at`.
static func grass(parent: Node3D, at: Vector3, basis: Basis, w: float, d: float, height: float, seed_value: int, tips := Color("a6eea0"), roots := Color("14402f")) -> MultiMeshInstance3D:
	if not enabled or GRASS_DENSITY[detail] <= 0.0:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _blade_mesh()
	var count := clampi(int(w * d * 70.0 * GRASS_DENSITY[detail]), 10, 4000)
	mm.instance_count = count
	for i in count:
		var h := height * rng.randf_range(0.55, 1.15)
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25)).scaled(Vector3(1.0, h, 1.0))
		mm.set_instance_transform(i, Transform3D(b, Vector3(rng.randf_range(-w, w) * 0.5, 0, rng.randf_range(-d, d) * 0.5)))
		mm.set_instance_color(i, Color(rng.randf(), 0, 0))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	var key := "grass_%s_%s" % [tips.to_html(), roots.to_html()]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = GRASS
		m.set_shader_parameter("tip_color", tips)
		m.set_shader_parameter("root_color", roots)
		_mats[key] = m
	inst.material_override = _mats[key]
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.transform = Transform3D(basis, at)
	parent.add_child(inst)
	return inst


## A stylised tree: a tapering trunk with two limbs and a puffy canopy. The
## trunk gets a collider (under `collider_parent`, so the navmesh routes round it).
static func tree(parent: Node3D, collider_parent: Node3D, at: Vector3, height: float, palette: String, seed_value: int, bark: Material) -> void:
	var trunk_r := height * 0.06
	if collider_parent:
		var body := StaticBody3D.new()
		body.collision_mask = 0
		body.position = at + Vector3(0, height * 0.3, 0)
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = trunk_r * 1.1
		cyl.height = height * 0.6
		shape.shape = cyl
		body.add_child(shape)
		collider_parent.add_child(body)
	if not enabled:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var root := Node3D.new()
	root.position = at
	root.rotation.y = rng.randf() * TAU
	parent.add_child(root)
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cyl_mesh := CylinderMesh.new()
	cyl_mesh.radial_segments = 10
	cyl_mesh.rings = 1
	cyl_mesh.top_radius = trunk_r * 0.6
	cyl_mesh.bottom_radius = trunk_r * 1.25
	cyl_mesh.height = height * 0.62
	wood.append_from(cyl_mesh, 0, Transform3D(Basis(Vector3(0, 0, 1), rng.randf_range(-0.06, 0.06)), Vector3(0, height * 0.31, 0)))
	var limb := CylinderMesh.new()
	limb.radial_segments = 8
	limb.rings = 1
	limb.top_radius = trunk_r * 0.3
	limb.bottom_radius = trunk_r * 0.6
	limb.height = height * 0.32
	for i in 2:
		var yaw := i * PI + rng.randf_range(-0.4, 0.4)
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), 0.7)
		wood.append_from(limb, 0, Transform3D(b, Vector3(0, height * 0.5, 0) + b.y * height * 0.14))
	wood.generate_normals()
	var trunk := MeshInstance3D.new()
	trunk.mesh = wood.commit()
	trunk.material_override = bark
	root.add_child(trunk)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown := height * 0.42
	_puffs(leaves, rng, Vector3(0, height * 0.74, 0), Vector3.ZERO, 1, Vector2(crown * 0.42, crown * 0.45))
	_puffs(leaves, rng, Vector3(0, height * 0.7, 0), Vector3(crown * 0.75, crown * 0.22, crown * 0.75), 12, Vector2(crown * 0.22, crown * 0.32))
	_puffs(leaves, rng, Vector3(0, height * 0.92, 0), Vector3(crown * 0.4, crown * 0.1, crown * 0.4), 4, Vector2(crown * 0.2, crown * 0.28))
	var canopy := MeshInstance3D.new()
	canopy.mesh = leaves.commit()
	canopy.material_override = foliage_material(palette, height * 1.05, height * 0.45, 0.025)
	root.add_child(canopy)


## A cloth banner hanging from a bar: `top` is the bar's centre, the cloth faces
## +Z of `basis` (turn it to face the room). Ripples in the wind.
static func banner(parent: Node3D, top: Vector3, basis: Basis, size: Vector2, color: Color, trim := Color("eef2ff"), flutter := 0.3) -> void:
	if not enabled:
		return
	var cloth := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.size = size
	pm.subdivide_width = 6
	pm.subdivide_depth = 14
	cloth.mesh = pm
	var key := "banner_%s_%s_%.2f" % [color.to_html(), trim.to_html(), flutter]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = BANNER
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("trim", trim)
		m.set_shader_parameter("flutter", flutter)
		_mats[key] = m
	cloth.material_override = _mats[key]
	cloth.transform = Transform3D(basis, top + basis * Vector3(0, -size.y * 0.5 - 0.08, 0.06))
	parent.add_child(cloth)
	var bar := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.05
	bm.bottom_radius = 0.05
	bm.height = size.x + 0.3
	bm.radial_segments = 8
	bar.mesh = bm
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("2c2840")
	metal.metallic = 0.8
	metal.roughness = 0.3
	bar.material_override = metal
	bar.transform = Transform3D(basis * Basis(Vector3(0, 0, 1), PI / 2.0), top + basis * Vector3(0, 0, 0.06))
	parent.add_child(bar)


## An animated holographic screen, `size` wide and tall, facing +Z of `basis`.
## style 0 = logo advert, 1 = equaliser stats, 2 = waves.
static func holo_screen(parent: Node3D, at: Vector3, basis: Basis, size: Vector2, style: int, color_a: Color, color_b: Color, seed_value := 0.0, energy := 2.2, alpha := 0.92) -> MeshInstance3D:
	if not enabled:
		return null
	var screen := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	screen.mesh = qm
	var m := ShaderMaterial.new()
	m.shader = HOLO
	m.set_shader_parameter("color_a", color_a)
	m.set_shader_parameter("color_b", color_b)
	m.set_shader_parameter("style", style)
	m.set_shader_parameter("seed", seed_value)
	m.set_shader_parameter("aspect", size.x / maxf(size.y, 0.01))
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("alpha", alpha)
	if alpha < 1.0:
		m.render_priority = 1
	screen.material_override = m
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.transform = Transform3D(basis, at)
	parent.add_child(screen)
	return screen


## A floating billboard far out in the city: a slim frame, a holo screen and a
## caption, facing `look_at` (usually the arena centre).
static func billboard(parent: Node3D, at: Vector3, look_at: Vector3, size: Vector2, style: int, color_a: Color, color_b: Color, caption: String, seed_value: float, frame_mat: Material) -> void:
	if not enabled:
		return
	var flat := Vector3(look_at.x - at.x, 0, look_at.z - at.z).normalized()
	var basis := Basis.looking_at(-flat, Vector3.UP)  # +Z faces the arena
	var frame := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x + 1.2, size.y + 1.2, 0.8)
	frame.mesh = bm
	frame.material_override = frame_mat
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.transform = Transform3D(basis, at)
	parent.add_child(frame)
	holo_screen(parent, at + basis.z * 0.45, basis, size, style, color_a, color_b, seed_value, 2.6, 1.0)
	if caption != "":
		var label := Label3D.new()
		label.text = caption
		label.font_size = 256
		label.pixel_size = size.y * 0.0009
		label.outline_size = 0
		label.modulate = Color(color_a.r * 3.0, color_a.g * 3.0, color_a.b * 3.0)
		label.shaded = false
		label.double_sided = false
		label.transform = Transform3D(basis, at + basis.z * 0.5 - basis.y * size.y * 0.34)
		parent.add_child(label)


## An airship that circles the arena slowly, with glowing screens on both flanks.
static func airship(parent: Node3D, radius: float, height: float, period: float, phase: float, length: float, hull_mat: Material, color_a: Color, color_b: Color, seed_value: float) -> void:
	if not enabled:
		return
	var pivot := Node3D.new()
	pivot.position = Vector3(0, height, 0)
	pivot.rotation.y = phase
	parent.add_child(pivot)
	var ship := Node3D.new()
	ship.position = Vector3(radius, 0, 0)
	pivot.add_child(ship)
	var hull := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = length * 0.16
	cm.height = length
	cm.radial_segments = 24
	cm.rings = 8
	hull.mesh = cm
	hull.rotation = Vector3(PI / 2.0, 0, 0)  # long axis along z: the direction of travel
	hull.material_override = hull_mat
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ship.add_child(hull)
	for s in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.3, length * 0.22, length * 0.16)
		fin.mesh = fm
		fin.material_override = hull_mat
		fin.position = Vector3(s * length * 0.1, length * 0.08, length * 0.42)
		fin.rotation.z = s * 0.5
		ship.add_child(fin)
		var basis := Basis(Vector3.UP, s * PI / 2.0)
		holo_screen(ship, Vector3(s * length * 0.165, -length * 0.02, 0), basis, Vector2(length * 0.55, length * 0.17), 2 if s > 0 else 0, color_a, color_b, seed_value + s, 2.4, 1.0)
	var lamp := OmniLight3D.new()
	lamp.light_color = color_a
	lamp.light_energy = 2.0
	lamp.omni_range = length * 0.8
	lamp.position = Vector3(0, -length * 0.25, 0)
	ship.add_child(lamp)
	var spin := pivot.create_tween().set_loops()
	spin.tween_property(pivot, "rotation:y", phase - TAU, period).from(phase)
	var bob := ship.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	bob.tween_property(ship, "position:y", 2.0, period * 0.11)
	bob.tween_property(ship, "position:y", -2.0, period * 0.11)


## Animated crowd material for MultiMesh fans in Neon Vault's stands.
static func crowd_material(color: Color, energy := 1.6) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CROWD
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("energy", energy)
	return m
