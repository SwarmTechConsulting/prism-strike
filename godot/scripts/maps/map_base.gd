class_name MapBase
extends RefCounted
## Shared base for every PrismStrike map: the navmesh region, the objective
## anchors each mode needs, and the building helpers (boxes, ramps, rails,
## planters, neon trim, curved slabs) and materials.
##
## Every map mirrors across z = 0: blue spawns at +z, red at -z. A map fills in
## the anchors in _init() and builds itself in _build_layout() and _build_scenery().
## Every collider sits under the NavigationRegion3D so bots get a baked navmesh;
## scenery outside the playable space has no collision.

const TEAM_GLOW := {"blue": Color("4f8bff"), "red": Color("ff5c8a")}
const CYAN := Color("5ef0ff")
const VIOLET := Color("b07cff")
const MAGENTA := Color("ff6ad5")
const TEX := "res://art/arena/textures/"

# ---- anchors every mode reads (set by each map in _init)
var id := ""
var display_name := ""
var spawns := {"blue": Vector3(0, 0, 54), "red": Vector3(0, 0, -54)}
var spawn_spread := Vector2(8, 3)  # random offset around the spawn point (x, z)
var health_spots: Array[Vector3] = []
## Prism Control zone (the hill). Bots hold it, the HUD tracks it.
var zone_center := Vector3.ZERO
var zone_radius := 10.0
## Prism Escort: the core's track from the map centre to the blue end. The red
## half is the mirror image, so the track is fair for both teams.
var payload_half: Array[Vector3] = []
## Menu fly-by: orbit radius, height and the point the camera looks at.
var fly_radius := 58.0
var fly_height := 22.0
var fly_target := Vector3(0, 2, 0)
## Fixed overview camera for screenshots: from, to.
var overview := [Vector3(60, 42, 78), Vector3(0, 0, 8)]

## Launch pads (LaunchPad nodes), checked by Combatant.move_with.
var launch_pads: Array[LaunchPad] = []

## Leaf palettes for planters and trees (SceneryKit.PALETTES).
var foliage := "mint"
var tree_foliage := "blossom"

var region: NavigationRegion3D
var _scenery: Node3D
var _mats := {}


func build(root: Node3D) -> NavigationRegion3D:
	region = NavigationRegion3D.new()
	region.name = "Arena"
	var nav := NavigationMesh.new()
	nav.agent_radius = 0.5
	nav.agent_height = 2.0
	nav.agent_max_climb = 0.5
	nav.agent_max_slope = 40.0
	nav.cell_size = 0.25
	nav.cell_height = 0.25
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	region.navigation_mesh = nav
	root.add_child(region)

	_scenery = Node3D.new()
	_scenery.name = "Scenery"
	root.add_child(_scenery)

	_build_layout()
	_build_scenery()
	region.bake_navigation_mesh(false)
	return region


## Sky, fog, post-processing and lights. Maps override this for their mood.
func build_environment(root: Node3D) -> void:
	twilight_environment(root, {})


func _build_layout() -> void:
	pass


func _build_scenery() -> void:
	pass


## The full escort track, blue end first and red end last.
func payload_path() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(payload_half.size() - 1, -1, -1):
		out.append(payload_half[i])
	for i in range(1, payload_half.size()):
		var p: Vector3 = payload_half[i]
		out.append(Vector3(p.x, p.y, -p.z))
	return out


# ------------------------------------------------------------------ environment
## The lavender dusk used by the outdoor maps. `o` overrides colours and angles.
func twilight_environment(root: Node3D, o: Dictionary) -> void:
	var env := Environment.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://art/arena/twilight_sky.gdshader")
	for k in o.get("sky", {}):
		sky_mat.set_shader_parameter(k, o.sky[k])
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = o.get("ambient", 0.6)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = o.get("exposure", 1.05)
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = o.get("fog", Color("c9b3e8"))
	env.fog_density = o.get("fog_density", 0.0022)
	env.fog_aerial_perspective = 0.7
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	# Low warm sun, so long shadows cross the lanes.
	var sun := DirectionalLight3D.new()
	sun.light_color = o.get("sun_color", Color("ffc2a8"))
	sun.light_energy = o.get("sun_energy", 1.5)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 150.0
	sun.rotation_degrees = o.get("sun_rot", Vector3(-24, -125, 0))
	root.add_child(sun)
	# Cool fill from the opposite side keeps shadowed faces lavender, not grey.
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("9d8cff")
	fill.light_energy = 0.35
	fill.rotation_degrees = o.get("fill_rot", Vector3(-50, 60, 0))
	root.add_child(fill)


# ------------------------------------------------------------------ shared scenery
## A neon city far below: box towers with lit windows and a few glowing spires.
func _skyline(seed_value: int, floor_y := -70.0, inner := 200.0, outer := 900.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	var count := 320
	mm.instance_count = count
	for i in count:
		var a := rng.randf() * TAU
		var r := rng.randf_range(inner, outer)
		var w := rng.randf_range(14.0, 36.0)
		var d := rng.randf_range(14.0, 36.0)
		# most roofs sit below the arena so the view opens over the city
		var h := rng.randf_range(20.0, 80.0) + (rng.randf() ** 4) * 170.0
		var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(w, h, d))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(a) * r, floor_y + h * 0.5, sin(a) * r)))
	var towers := MultiMeshInstance3D.new()
	towers.multimesh = mm
	towers.material_override = _mat("tower")
	towers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scenery.add_child(towers)

	for i in 10:
		var a := rng.randf() * TAU
		var r := rng.randf_range(inner * 1.6, outer * 7.0 / 9.0)
		var h := rng.randf_range(160.0, 260.0)
		var spire := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.6
		sm.bottom_radius = rng.randf_range(7.0, 12.0)
		sm.height = h
		sm.radial_segments = 12
		spire.mesh = sm
		spire.material_override = _mat("tower")
		spire.position = Vector3(cos(a) * r, floor_y + h * 0.5, sin(a) * r)
		spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_scenery.add_child(spire)
		var tip := MeshInstance3D.new()
		var tsm := SphereMesh.new()
		tsm.radius = 2.0
		tsm.height = 4.0
		tip.mesh = tsm
		tip.material_override = _glow_mat(MAGENTA if i % 2 else CYAN, 6.0)
		tip.position = spire.position + Vector3(0, h * 0.5, 0)
		_scenery.add_child(tip)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400, 2400)
	ground.mesh = pm
	ground.position = Vector3(0, floor_y, 0)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("3a3166")
	gm.roughness = 0.2
	gm.metallic = 0.4
	ground.material_override = gm
	_scenery.add_child(ground)


## A curved white stadium shell with a glowing seam and a soft dome.
func _stadium_shell(at: Vector3, r: float) -> void:
	var shell := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r * 0.55
	tm.outer_radius = r
	tm.rings = 64
	tm.ring_segments = 24
	shell.mesh = tm
	shell.scale = Vector3(1.0, 0.32, 0.8)
	shell.position = at
	shell.material_override = _mat("panel_far")
	_scenery.add_child(shell)
	var dome := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = r * 0.62
	dm.height = r * 0.62
	dome.mesh = dm
	dome.scale = Vector3(1.0, 0.7, 0.8)
	dome.position = at + Vector3(0, r * 0.05, 0)
	dome.material_override = _glow_mat(Color("d8c8ff"), 0.6, 0.5)
	_scenery.add_child(dome)
	var seam := MeshInstance3D.new()
	var sm := TorusMesh.new()
	sm.inner_radius = r * 0.995
	sm.outer_radius = r * 1.005
	sm.rings = 96
	seam.mesh = sm
	seam.scale = Vector3(1.0, 0.32, 0.8)
	seam.position = at + Vector3(0, r * 0.06, 0)
	seam.material_override = _glow_mat(CYAN, 5.0)
	_scenery.add_child(seam)


# ------------------------------------------------------------------ helpers
static func polar(r: float, deg: float, y := 0.0) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(cos(a) * r, y, sin(a) * r)


func _box(center: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> StaticBody3D:
	return _body(Transform3D(Basis.from_euler(rot), center), size, mat)


## A box turned to face along the ring at angle `deg` (its z axis runs tangentially).
func _box_on_ring(r: float, deg: float, y: float, size: Vector3, mat: Material) -> StaticBody3D:
	return _box(polar(r, deg, y), size, mat, Vector3(0, -deg_to_rad(deg), 0))


func _body(xform: Transform3D, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.transform = xform
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	if mat:
		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mesh.mesh = bm
		mesh.material_override = mat
		body.add_child(mesh)
	region.add_child(body)
	return body


## An invisible wall.
func _collider(center: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	_body(Transform3D(Basis.from_euler(rot), center), size, null)


## A mesh with no collision.
func _deco(center: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat
	mesh.position = center
	mesh.rotation = rot
	region.add_child(mesh)
	return mesh


## A solid upright cylinder (pillar, column, stage), with collision.
func _cylinder(center: Vector3, radius: float, height: float, mat: Material, sides := 24, top_radius := -1.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.position = center
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	shape.shape = cyl
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = sides
	mesh.mesh = cm
	mesh.material_override = mat
	body.add_child(mesh)
	region.add_child(body)
	return body


## A slab that climbs from the floor to `rise` at `top_edge`; its foot lies
## `length` metres away along `dir` (horizontal). `base` lifts the foot.
func _ramp(top_edge: Vector3, dir: Vector3, length: float, rise: float, width: float, mat: Material = null, edge := CYAN, base := 0.0) -> void:
	var top_line := Vector3(top_edge.x, base + rise, top_edge.z)
	var foot := top_line + dir * length - Vector3(0, rise, 0)
	var basis := Basis.looking_at(foot - top_line, Vector3.UP)
	var slab_len := top_line.distance_to(foot)
	var centre := (top_line + foot) * 0.5 - basis.y * 0.15
	_body(Transform3D(basis, centre), Vector3(width, 0.3, slab_len), mat if mat else _mat("tread"))
	var side := dir.cross(Vector3.UP).normalized()
	for s: int in [1, -1]:
		var strip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, 0.08, slab_len)
		strip.mesh = bm
		strip.material_override = _glow_mat(edge, 3.0)
		strip.transform = Transform3D(basis, centre + side * s * (width * 0.5 + 0.02) + basis.y * 0.05)
		region.add_child(strip)


## A launch pad at `at` that throws bodies along an arc peaking `apex` metres
## above the higher end, landing on `to`. A one-way navigation link lets bots
## path through it.
func _launch_pad(at: Vector3, to: Vector3, apex := 2.5, color := CYAN) -> LaunchPad:
	var pad := LaunchPad.new()
	pad.setup(at, to, apex, color, DisplayServer.get_name() == "headless")
	region.add_child(pad)
	launch_pads.append(pad)
	var link := NavigationLink3D.new()
	link.bidirectional = false
	link.start_position = at
	link.end_position = to
	region.add_child(link)
	return pad


## Waist-high glass railing with a metal cap, standing on `base`.
func _rail(base: Vector3, footprint: Vector3, rot := Vector3.ZERO) -> void:
	var size := Vector3(maxf(footprint.x, 0.1), 1.0, maxf(footprint.z, 0.1))
	_body(Transform3D(Basis.from_euler(rot), base + Vector3(0, 0.5, 0)), size, _mat("glass"))
	_deco(base + Vector3(0, 1.03, 0), Vector3(size.x + 0.08, 0.07, size.z + 0.08), _mat("metal"), rot)


## Planter box with a lawn and puffy shrubs that sway in the wind: cover about
## chest height. The collider covers the shrubs too, so cover is honest.
func _planter(at: Vector3, size: Vector3, rot_y := 0.0) -> void:
	var box_h := size.y * 0.7
	var rot := Vector3(0, rot_y, 0)
	_box(Vector3(at.x, at.y + box_h * 0.5, at.z), Vector3(size.x, box_h, size.z), _mat("panel"), rot)
	_trim(Vector3(at.x, at.y + box_h + 0.01, at.z), Vector3(size.x + 0.02, 0.03, size.z + 0.02), VIOLET, 2.0, rot)
	_collider(Vector3(at.x, at.y + box_h + (size.y - box_h) * 0.5, at.z), Vector3(size.x - 0.3, size.y - box_h, size.z - 0.3), rot)
	var basis := Basis.from_euler(rot)
	var seed_value := int(at.x * 31.0 + at.z * 17.0 + at.y * 7.0)
	if not SceneryKit.enabled:
		return
	# lawn inset into the top of the box, then grass and shrubs on it
	var lawn := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(size.x - 0.16, 0.04, size.z - 0.16)
	lawn.mesh = lm
	lawn.material_override = _mat("soil")
	lawn.transform = Transform3D(basis, at + Vector3(0, box_h + 0.01, 0))
	region.add_child(lawn)
	var top := at + Vector3(0, box_h + 0.02, 0)
	SceneryKit.grass(region, top, basis, size.x - 0.25, size.z - 0.25, 0.32, seed_value)
	SceneryKit.shrubs(region, top, basis, size.x - 0.2, size.z - 0.2, size.y - box_h + 0.35, foliage, seed_value)


## A tree in a round planter, with a trunk collider (canopies sit above head height).
func _tree(at: Vector3, height: float, palette := "") -> void:
	_cylinder(at + Vector3(0, 0.3, 0), 1.3, 0.6, _mat("panel"), 24)
	_floor_ring(at + Vector3(0, 0.61, 0), 1.3, VIOLET, 2.0, 0.05)
	if SceneryKit.enabled:
		var soil := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.2
		cm.bottom_radius = 1.2
		cm.height = 0.04
		soil.mesh = cm
		soil.material_override = _mat("soil")
		soil.position = at + Vector3(0, 0.6, 0)
		region.add_child(soil)
		SceneryKit.grass(region, at + Vector3(0, 0.61, 0), Basis(), 1.6, 1.6, 0.3, int(at.x * 13.0 + at.z * 7.0))
	SceneryKit.tree(_scenery, region, at + Vector3(0, 0.6, 0), height, palette if palette != "" else tree_foliage, int(at.x * 11.0 - at.z * 5.0), _mat("bark"))


func _scenery_trim(center: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = _glow_mat(color, 3.0)
	mesh.position = center
	_scenery.add_child(mesh)


func _trim(center: Vector3, size: Vector3, color: Color, energy: float, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = _glow_mat(color, energy)
	mesh.position = center
	mesh.rotation = rot
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	region.add_child(mesh)
	return mesh


func _light(at: Vector3, color: Color, energy: float, reach: float, parent: Node3D = null) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.position = at
	(parent if parent else region).add_child(light)
	return light


## A flat glowing ring on the floor (zone edges, emblems).
func _floor_ring(at: Vector3, radius: float, color: Color, energy: float, width := 0.3) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - width * 0.5
	torus.outer_radius = radius + width * 0.5
	torus.rings = 96
	ring.mesh = torus
	ring.scale = Vector3(1, 0.2, 1)
	ring.position = at + Vector3(0, 0.03, 0)
	var m := _glow_mat(color, energy)
	ring.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	region.add_child(ring)


## A curved slab: the part of a thick ring between radii `r_in`..`r_out` and
## angles `from_deg`..`to_deg` (0 = +x, 90 = +z), spanning y0..y1. Floors, curved
## walls, balconies and parapets are all this shape. Collision is a trimesh.
func _arc(center: Vector3, r_in: float, r_out: float, from_deg: float, to_deg: float, y0: float, y1: float,
		mat: Material, collide := true, parent: Node3D = null) -> MeshInstance3D:
	var span := absf(to_deg - from_deg)
	var segs := maxi(2, int(ceil(span / 4.0)))
	var full := span >= 359.9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	for i in segs:
		var a0 := deg_to_rad(lerpf(from_deg, to_deg, float(i) / segs))
		var a1 := deg_to_rad(lerpf(from_deg, to_deg, float(i + 1) / segs))
		var c0 := Vector3(cos(a0), 0, sin(a0))
		var c1 := Vector3(cos(a1), 0, sin(a1))
		var ti0 := c0 * r_in + up * y1
		var to0 := c0 * r_out + up * y1
		var ti1 := c1 * r_in + up * y1
		var to1 := c1 * r_out + up * y1
		var bi0 := c0 * r_in + up * y0
		var bo0 := c0 * r_out + up * y0
		var bi1 := c1 * r_in + up * y0
		var bo1 := c1 * r_out + up * y0
		_quad(st, [ti0, ti1, to1, to0], [up, up, up, up])  # top
		_quad(st, [bo0, bo1, bi1, bi0], [-up, -up, -up, -up])  # bottom
		_quad(st, [to0, to1, bo1, bo0], [c0, c1, c1, c0])  # outer face
		if r_in > 0.01:
			_quad(st, [ti1, ti0, bi0, bi1], [-c1, -c0, -c0, -c1])  # inner face
		var dir := signf(to_deg - from_deg)
		if not full and i == 0:
			var n0 := -c0.cross(up) * dir
			_quad(st, [to0, bo0, bi0, ti0], [n0, n0, n0, n0])  # start cap
		if not full and i == segs - 1:
			var n1 := c1.cross(up) * dir
			_quad(st, [ti1, bi1, bo1, to1], [n1, n1, n1, n1])  # end cap
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = center
	if collide:
		var body := StaticBody3D.new()
		body.collision_mask = 0
		body.position = center
		var shape := CollisionShape3D.new()
		shape.shape = mesh.create_trimesh_shape()
		body.add_child(shape)
		mi.position = Vector3.ZERO
		body.add_child(mi)
		(parent if parent else region).add_child(body)
	else:
		(parent if parent else region).add_child(mi)
	return mi


## Two triangles with the given vertex normals, wound so each faces its normal
## (Godot draws clockwise triangles as front faces).
func _quad(st: SurfaceTool, v: Array, n: Array) -> void:
	for tri in [[0, 1, 2], [0, 2, 3]]:
		var a: Vector3 = v[tri[0]]
		var b: Vector3 = v[tri[1]]
		var c: Vector3 = v[tri[2]]
		var face: Vector3 = n[tri[0]] + n[tri[1]] + n[tri[2]]
		var order: Array = tri if (b - a).cross(c - a).dot(face) <= 0.0 else [tri[0], tri[2], tri[1]]
		for k in order:
			st.set_normal(n[k])
			st.add_vertex(v[k])


## A thin glowing arc (neon trim along a curve).
func _arc_trim(center: Vector3, r: float, from_deg: float, to_deg: float, y: float, color: Color, energy: float, thick := 0.08) -> void:
	var mi := _arc(center, r - thick * 0.5, r + thick * 0.5, from_deg, to_deg, y - thick * 0.5, y + thick * 0.5, _glow_mat(color, energy), false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _glow_mat(color: Color, energy: float, alpha := 1.0) -> StandardMaterial3D:
	var key := "glow_%s_%s_%s" % [color.to_html(), energy, alpha]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[key] = m
	return m


func _textured(m: StandardMaterial3D, name: String, metres: float) -> void:
	# CC0 PBR sets from art/materials/ when present (tools/materials/fetch_cc0.py),
	# else the generated textures. World-space triplanar mapping either way, so
	# panels line up across neighbouring pieces.
	if MaterialLibrary.apply(m, name, metres, true, name == "metal"):
		return
	m.albedo_texture = load(TEX + name + "_albedo.png")
	m.normal_enabled = true
	m.normal_texture = load(TEX + name + "_normal.png")
	m.roughness_texture = load(TEX + name + "_rough.png")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func _mat(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	match kind:
		"floor":
			_textured(m, "floor", 12.0)
			m.albedo_color = Color("ebe8f2")
		"panel":
			_textured(m, "panel", 9.0)
			m.albedo_color = Color("fbf8ff")
			m.metallic = 0.1
			m.clearcoat_enabled = true
			m.clearcoat = 0.5
		"panel_far":
			# the megastructure below and around the decks: formwork concrete, washed pearl
			if MaterialLibrary.has("concrete"):
				_textured(m, "concrete", 7.0)
				m.albedo_color = Color("f1ecfb")
			else:
				m.albedo_color = Color("ece6fb")
				m.roughness = 0.3
			m.metallic = 0.15
		"tread":
			if MaterialLibrary.has("tread"):
				MaterialLibrary.apply(m, "tread", 1.6, true, true)
				m.albedo_color = Color("dcd4f2")
			else:
				_textured(m, "hex", 2.0)
				m.albedo_color = Color("e4ddf7")
		"dark_tread":
			if MaterialLibrary.has("tread"):
				MaterialLibrary.apply(m, "tread", 1.4, true, true)
				m.albedo_color = Color("4a4270")
			else:
				_textured(m, "hex", 2.0)
				m.albedo_color = Color("4a4270")
				m.metallic = 0.4
		"marble":
			if MaterialLibrary.has("marble"):
				MaterialLibrary.apply(m, "marble", 5.0)
				m.albedo_color = Color("f6f2ff")
				m.clearcoat_enabled = true
				m.clearcoat = 0.6
			else:
				_textured(m, "hex", 2.0)
				m.albedo_color = Color("e4ddf7")
		"soil":
			if MaterialLibrary.has("grass"):
				MaterialLibrary.apply(m, "grass", 1.5)
				m.albedo_color = Color("b9d8c0")
			else:
				m.albedo_color = Color("2f5a46")
			m.roughness = 0.95
		"bark":
			if MaterialLibrary.has("bark"):
				MaterialLibrary.apply(m, "bark", 1.2, false)
				m.albedo_color = Color("ece4f4")
			else:
				m.albedo_color = Color("d9d0e6")
		"metal":
			_textured(m, "metal", 4.0)
			m.metallic = 0.55
		"hex":
			_textured(m, "hex", 2.0)
			m.albedo_color = Color("e4ddf7")
		"glass":
			m.albedo_color = Color(0.78, 0.74, 1.0, 0.22)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.metallic = 0.4
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.emission_enabled = true
			m.emission = Color("b9a6ff")
			m.emission_energy_multiplier = 0.15
		"tower":
			m.albedo_color = Color("8a82b8")
			m.roughness = 0.3
			m.metallic = 0.5
			m.emission_enabled = true
			m.emission_texture = load(TEX + "windows_emission.png")
			m.emission_energy_multiplier = 2.5
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE / 48.0
		# indoor neon set (Neon Vault)
		"dark_floor":
			if MaterialLibrary.has("terrazzo"):
				_textured(m, "terrazzo", 3.0)
				m.albedo_color = Color("8a80b8")
			else:
				_textured(m, "floor", 3.0)
				m.albedo_color = Color("47406a")
			m.roughness = 0.9
			m.metallic = 0.3
		"dark_panel":
			_textured(m, "panel", 9.0)
			m.albedo_color = Color("524a7a")
			m.metallic = 0.35
			m.clearcoat_enabled = true
			m.clearcoat = 0.6
		"graphite":
			_textured(m, "metal", 3.0)
			m.albedo_color = Color("5a5478")
			m.metallic = 0.7
		"dark_hex":
			_textured(m, "hex", 2.0)
			m.albedo_color = Color("4a4270")
			m.metallic = 0.4
		"stage":
			if MaterialLibrary.has("marble_dark"):
				MaterialLibrary.apply(m, "marble_dark", 4.0)
				m.albedo_color = Color("b4a8e8")
				m.metallic = 0.2
				m.clearcoat_enabled = true
				m.clearcoat = 0.8
			else:
				_textured(m, "hex", 1.5)
				m.albedo_color = Color("8f86c4")
				m.metallic = 0.5
			m.emission_enabled = true
			m.emission = Color("6a4cff")
			m.emission_energy_multiplier = 0.25
		"ceiling":
			m.albedo_color = Color("141024")
			m.roughness = 0.9
		"crowd_blue":
			m.albedo_color = TEAM_GLOW.blue
			m.emission_enabled = true
			m.emission = TEAM_GLOW.blue
			m.emission_energy_multiplier = 1.6
		"crowd_red":
			m.albedo_color = TEAM_GLOW.red
			m.emission_enabled = true
			m.emission = TEAM_GLOW.red
			m.emission_energy_multiplier = 1.6
	_mats[kind] = m
	return m
