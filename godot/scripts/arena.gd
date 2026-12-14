class_name Arena
extends RefCounted
## Lumen Terrace: the first real PrismStrike map. A rooftop arena on a white
## megastructure at twilight, looking out over a neon city.
##
## Layout (blue spawns at +z, red at -z; the map mirrors across z = 0):
##   spawn rooms   roofed, three exits each (centre door, two side doors)
##   west skywalk  a raised bridge (3.5 m) the length of the map, ramps at both
##                 ends and a balcony with a ramp down into the centre
##   east hall     a roofed colonnade with windows onto the centre: close range
##   centre        control ring around a prism monolith, planters for cover
##   perches       a raised platform per side overlooking the centre lane
##
## Every collider sits under a NavigationRegion3D so bots get a baked navmesh.
## Scenery outside the playable deck (skyline, base, sky) has no collision.

const SPAWNS := {"blue": Vector3(0, 0, 54), "red": Vector3(0, 0, -54)}
const ZONE_RADIUS := 11.0
const HEALTH_SPOTS := [
	Vector3(39, 0, 0), Vector3(-38, 0, 0),
	Vector3(0, 0, 32), Vector3(0, 0, -32),
	Vector3(-30, 0, 18), Vector3(-30, 0, -18),
	Vector3(20, 0, 14), Vector3(20, 0, -14),
]
const TEAM_GLOW := {"blue": Color("4f8bff"), "red": Color("ff5c8a")}
const CYAN := Color("5ef0ff")
const VIOLET := Color("b07cff")
const MAGENTA := Color("ff6ad5")

const BRIDGE_X := -38.0
const BRIDGE_TOP := 3.5
const TEX := "res://art/arena/textures/"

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


## Sky, fog, post-processing and the low dusk sun for this map.
static func build_environment(root: Node3D) -> void:
	var env := Environment.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://art/arena/twilight_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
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
	env.fog_light_color = Color("c9b3e8")
	env.fog_density = 0.0022
	env.fog_aerial_perspective = 0.7
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	# Low warm sun from the south-west, so long shadows cross the lanes.
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffc2a8")
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 150.0
	sun.rotation_degrees = Vector3(-24, -125, 0)
	root.add_child(sun)
	# Cool fill from the opposite side keeps shadowed faces lavender, not grey.
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("9d8cff")
	fill.light_energy = 0.35
	fill.rotation_degrees = Vector3(-50, 60, 0)
	root.add_child(fill)


# ------------------------------------------------------------------ layout
func _build_layout() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(100, 1, 132), _mat("floor"))
	_perimeter()
	for side: int in [1, -1]:
		_spawn_room(side)
		_skywalk_end(side)
		_mid_ring(side)
		_perch(side)
		_colonnade_half(side)
	_skywalk()
	_centre()


func _perimeter() -> void:
	# Low pearl parapets topped with glass, so the city stays in view. The
	# collider is tall so nobody can climb out.
	for sx: int in [1, -1]:
		_wall_with_glass(Vector3(50.5 * sx, 0, 0), Vector3(1, 0, 132))
	for sz: int in [1, -1]:
		_wall_with_glass(Vector3(-37, 0, 66.5 * sz), Vector3(26, 0, 1))
		_wall_with_glass(Vector3(37, 0, 66.5 * sz), Vector3(26, 0, 1))


func _wall_with_glass(base: Vector3, footprint: Vector3) -> void:
	_collider(base + Vector3(0, 4, 0), Vector3(footprint.x, 8, footprint.z))
	_deco(base + Vector3(0, 0.55, 0), Vector3(footprint.x, 1.1, footprint.z), _mat("panel"))
	var thin := Vector3(minf(footprint.x, 0.12), 2.6, minf(footprint.z, 0.12))
	_deco(base + Vector3(0, 2.4, 0), thin, _mat("glass"))
	_deco(base + Vector3(0, 3.75, 0), Vector3(maxf(thin.x, 0.25), 0.12, maxf(thin.z, 0.25)), _mat("metal"))
	_trim(base + Vector3(0, 1.13, 0), Vector3(maxf(footprint.x, 0.2) + 0.02, 0.05, maxf(footprint.z, 0.2) + 0.02), VIOLET, 2.0)


func _spawn_room(side: int) -> void:
	var team: String = "blue" if side == 1 else "red"
	var glow: Color = TEAM_GLOW[team]
	var zf := 46.0 * side
	# front wall with a 12 m centre door
	for sx: int in [1, -1]:
		_box(Vector3(15 * sx, 3, zf), Vector3(18, 6, 1), _mat("panel"))
		_trim(Vector3(6.1 * sx, 2, zf - 0.55 * side), Vector3(0.18, 4, 0.08), glow, 4.0)
	_box(Vector3(0, 5, zf), Vector3(12, 2, 1), _mat("panel"))
	_trim(Vector3(0, 3.95, zf - 0.55 * side), Vector3(12.2, 0.18, 0.08), glow, 4.0)
	# team band along the top of the front face
	_trim(Vector3(0, 5.8, zf - 0.55 * side), Vector3(48, 0.12, 0.08), glow, 3.0)
	# side walls with a 5 m door out to each flank
	for sx: int in [1, -1]:
		_box(Vector3(24.5 * sx, 3, 47.5 * side), Vector3(1, 6, 3), _mat("panel"))
		_box(Vector3(24.5 * sx, 3, 60.25 * side), Vector3(1, 6, 12.5), _mat("panel"))
		_box(Vector3(24.5 * sx, 5, 51.5 * side), Vector3(1, 2, 5), _mat("panel"))
		_trim(Vector3(24.5 * sx + 0.55 * sx, 3.95, 51.5 * side), Vector3(0.08, 0.18, 5.2), glow, 4.0)
	# back wall and roof
	_box(Vector3(0, 3, 66.5 * side), Vector3(48, 6, 1), _mat("panel"))
	_box(Vector3(0, 6.2, 56.25 * side), Vector3(50, 0.4, 21.5), _mat("panel"))
	for i in 3:
		_trim(Vector3(0, 5.97, (50.0 + i * 6.0) * side), Vector3(40, 0.06, 0.25), glow, 3.0)
	_trim(Vector3(0, 6.42, zf), Vector3(50, 0.06, 0.3), glow, 3.0)
	# floor emblem and a soft team light
	var emblem := MeshInstance3D.new()
	var hex := CylinderMesh.new()
	hex.top_radius = 5.0
	hex.bottom_radius = 5.0
	hex.height = 0.02
	hex.radial_segments = 6
	emblem.mesh = hex
	emblem.material_override = _glow_mat(glow, 0.8, 0.35)
	emblem.position = Vector3(0, 0.02, 56 * side)
	region.add_child(emblem)
	var light := OmniLight3D.new()
	light.light_color = glow
	light.light_energy = 1.6
	light.omni_range = 18.0
	light.position = Vector3(0, 5, 56 * side)
	region.add_child(light)
	# spawn threshold line and a low shield wall outside the centre door
	_trim(Vector3(0, 0.01, 44 * side), Vector3(30, 0.02, 0.2), glow, 2.5)
	_box(Vector3(0, 0.7, 40.5 * side), Vector3(8, 1.4, 1), _mat("panel"))
	_trim(Vector3(0, 1.43, 40.5 * side), Vector3(8.02, 0.05, 1.02), glow, 3.0)


func _skywalk() -> void:
	var x := BRIDGE_X
	var y := BRIDGE_TOP - 0.2
	_box(Vector3(x, y, 0), Vector3(7, 0.4, 56), _mat("hex"))
	# balcony over the centre with a ramp down to the control ring
	_box(Vector3(-32, y, 0), Vector3(5, 0.4, 8), _mat("hex"))
	_ramp(Vector3(-29.5, BRIDGE_TOP, 0), Vector3(1, 0, 0), 10.0, BRIDGE_TOP, 5.0)
	# supports, leaving a walkable lane underneath
	for z in [-24.0, -12.0, 12.0, 24.0]:
		_box(Vector3(x, (BRIDGE_TOP - 0.4) * 0.5, z), Vector3(1.4, BRIDGE_TOP - 0.4, 1.4), _mat("metal"))
	# outer glass rail the full length; inner rail with gaps to drop into the centre
	_rail(Vector3(x - 3.45, BRIDGE_TOP, 0), Vector3(0.1, 0, 56))
	for sz: int in [1, -1]:
		_rail(Vector3(x + 3.45, BRIDGE_TOP, 22 * sz), Vector3(0.1, 0, 12))
	# neon under both edges
	for sx: int in [1, -1]:
		_trim(Vector3(x + 3.52 * sx, BRIDGE_TOP - 0.42, 0), Vector3(0.06, 0.06, 56), CYAN, 4.0)
	_trim(Vector3(-29.45, BRIDGE_TOP - 0.42, 0), Vector3(0.06, 0.06, 8), CYAN, 4.0)


func _skywalk_end(side: int) -> void:
	_ramp(Vector3(BRIDGE_X, BRIDGE_TOP, 28 * side), Vector3(0, 0, side), 10.0, BRIDGE_TOP, 7.0)


func _mid_ring(side: int) -> void:
	# planter hedge between the west lane and the centre, with a gap to cut through
	_planter(Vector3(-26, 0, 14 * side), Vector3(2, 1.2, 8))
	_planter(Vector3(-26, 0, 29 * side), Vector3(2, 1.2, 10))
	# centre-lane cover
	_box(Vector3(0, 0.65, 26 * side), Vector3(7, 1.3, 1), _mat("panel"))
	_trim(Vector3(0, 1.33, 26 * side), Vector3(7.02, 0.05, 1.02), CYAN, 2.5)
	_planter(Vector3(-12, 0, 20 * side), Vector3(3, 1.1, 3))
	_box(Vector3(-6, 0.8, 34 * side), Vector3(2, 1.6, 2), _mat("metal"))
	_box(Vector3(-4.2, 0.6, 34.6 * side), Vector3(1.4, 1.2, 1.4), _mat("metal"))
	_box(Vector3(5, 0.6, 16 * side), Vector3(2.2, 1.2, 2.2), _mat("metal"))
	_trim(Vector3(5, 1.22, 16 * side), Vector3(2.22, 0.04, 2.22), MAGENTA, 2.5)
	# east side of the centre, in front of the hall windows
	_planter(Vector3(22, 0, 24 * side), Vector3(3, 1.1, 2.4))


func _perch(side: int) -> void:
	# A 3 m platform overlooking the centre lane, reached by a ramp from the east.
	_box(Vector3(13, 1.5, 37 * side), Vector3(10, 3, 6), _mat("panel"))
	_trim(Vector3(13, 3.02, 34 * side - 0.02 * side), Vector3(10, 0.05, 0.1), VIOLET, 3.0)
	_rail(Vector3(13, 3, 34.1 * side), Vector3(10, 0, 0.1))
	_ramp(Vector3(18, 3, 37 * side), Vector3(1, 0, 0), 8.0, 3.0, 4.0)


func _colonnade_half(side: int) -> void:
	# Inner wall at x = 28 facing the centre: solid piers, two windows with a
	# chest-high sill and a full doorway. z ranges are for the blue half.
	var wx := 28.5
	for seg in [[0.0, 3.0], [9.0, 13.0], [17.0, 21.0]]:
		var z0: float = seg[0]
		var z1: float = seg[1]
		_box(Vector3(wx, 3, (z0 + z1) * 0.5 * side), Vector3(1, 6, z1 - z0), _mat("panel"))
	for win in [[3.0, 9.0], [21.0, 26.0]]:
		var z0: float = win[0]
		var z1: float = win[1]
		var zc: float = (z0 + z1) * 0.5 * side
		_box(Vector3(wx, 0.55, zc), Vector3(1, 1.1, z1 - z0), _mat("panel"))
		_box(Vector3(wx, 4.6, zc), Vector3(1, 2.8, z1 - z0), _mat("panel"))
		_trim(Vector3(wx, 1.12, zc), Vector3(1.02, 0.05, z1 - z0), MAGENTA, 3.0)
		_trim(Vector3(wx, 3.18, zc), Vector3(1.02, 0.05, z1 - z0), MAGENTA, 3.0)
	_box(Vector3(wx, 5, 15 * side), Vector3(1, 2, 4), _mat("panel"))
	_trim(Vector3(wx - 0.55, 3.95, 15 * side), Vector3(0.08, 0.15, 4), CYAN, 4.0)
	# roof and ceiling lights
	_box(Vector3(39.25, 6.2, 13 * side), Vector3(22.5, 0.4, 26), _mat("panel"))
	for x in [33.0, 39.0, 45.0]:
		_trim(Vector3(x, 5.97, 13 * side), Vector3(0.25, 0.06, 24), VIOLET if x == 39.0 else CYAN, 3.5)
	_trim(Vector3(39.25, 6.0, 26 * side), Vector3(22.5, 0.12, 0.12), MAGENTA, 4.0)
	var light := OmniLight3D.new()
	light.light_color = Color("c7a4ff")
	light.light_energy = 1.4
	light.omni_range = 15.0
	light.position = Vector3(39, 5.2, 13 * side)
	region.add_child(light)
	# pillars and cover inside the hall
	for z in [8.0, 20.0]:
		_box(Vector3(44, 3, z * side), Vector3(1.2, 6, 1.2), _mat("metal"))
	_box(Vector3(37, 0.6, 6 * side), Vector3(3, 1.2, 1.5), _mat("metal"))
	_trim(Vector3(37, 1.22, 6 * side), Vector3(3.02, 0.04, 1.52), CYAN, 2.5)
	_box(Vector3(35, 0.6, 18 * side), Vector3(2, 1.2, 2), _mat("metal"))
	_box(Vector3(46, 0.75, 14 * side), Vector3(2, 1.5, 3), _mat("panel"))


func _centre() -> void:
	# Prism monolith: a hexagonal column with a floating crystal, breaking the
	# spawn-to-spawn sightline.
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.position = Vector3(0, 3.5, 0)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.8
	cyl.height = 7.0
	shape.shape = cyl
	body.add_child(shape)
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.5
	cm.bottom_radius = 1.9
	cm.height = 7.0
	cm.radial_segments = 6
	col.mesh = cm
	col.material_override = _mat("panel")
	body.add_child(col)
	region.add_child(body)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		var strip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 6.4, 0.08)
		strip.mesh = bm
		strip.material_override = _glow_mat(CYAN, 3.0)
		strip.position = Vector3(cos(a) * 1.68, 3.5, sin(a) * 1.68)
		region.add_child(strip)

	var crystal := MeshInstance3D.new()
	var gem := SphereMesh.new()
	gem.radius = 1.1
	gem.height = 3.2
	gem.radial_segments = 6
	gem.rings = 2
	crystal.mesh = gem
	crystal.material_override = _glow_mat(Color("a8f4ff"), 4.0)
	crystal.position = Vector3(0, 9.2, 0)
	region.add_child(crystal)
	var spin := region.create_tween().set_loops()
	spin.tween_property(crystal, "rotation:y", TAU, 12.0).from(0.0)
	var glow := OmniLight3D.new()
	glow.light_color = CYAN
	glow.light_energy = 2.0
	glow.omni_range = 14.0
	glow.position = Vector3(0, 8.5, 0)
	region.add_child(glow)

	for p in [Vector2(7, 7), Vector2(-7, 7), Vector2(7, -7), Vector2(-7, -7)]:
		_planter(Vector3(p.x, 0, p.y), Vector3(2.6, 1.2, 2.6))
	_zone_ring()


# ------------------------------------------------------------------ scenery
func _build_scenery() -> void:
	# The deck sits on a white slab over a tapered pedestal that drops away below
	# the parapets, with a glowing seam around the rim.
	var skirt := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(103, 3, 135)
	skirt.mesh = sb
	skirt.position = Vector3(0, -2.5, 0)
	skirt.material_override = _mat("panel")
	_scenery.add_child(skirt)
	_scenery_trim(Vector3(0, -1.2, 67.55), Vector3(103, 0.12, 0.1), VIOLET)
	_scenery_trim(Vector3(0, -1.2, -67.55), Vector3(103, 0.12, 0.1), VIOLET)
	_scenery_trim(Vector3(51.55, -1.2, 0), Vector3(0.1, 0.12, 135), VIOLET)
	_scenery_trim(Vector3(-51.55, -1.2, 0), Vector3(0.1, 0.12, 135), VIOLET)
	var base := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 50.0
	bc.bottom_radius = 26.0
	bc.height = 60.0
	bc.radial_segments = 64
	base.mesh = bc
	base.scale = Vector3(1.0, 1.0, 1.3)
	base.position = Vector3(0, -34.0, 0)
	base.material_override = _mat("panel_far")
	_scenery.add_child(base)
	for i in 3:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		var rr := 49.0 - i * 7.0
		tm.inner_radius = rr - 0.3
		tm.outer_radius = rr + 0.3
		tm.rings = 128
		ring.mesh = tm
		ring.scale = Vector3(1.0, 0.5, 1.3)
		ring.position = Vector3(0, -5.0 - i * 13.5, 0)
		ring.material_override = _glow_mat(CYAN if i == 1 else VIOLET, 3.0)
		_scenery.add_child(ring)

	# City floor far below.
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400, 2400)
	ground.mesh = pm
	ground.position = Vector3(0, -70, 0)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("3a3166")
	gm.roughness = 0.2
	gm.metallic = 0.4
	ground.material_override = gm
	_scenery.add_child(ground)

	_skyline()
	_landmarks()


func _skyline() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	var count := 320
	mm.instance_count = count
	for i in count:
		var a := rng.randf() * TAU
		var r := rng.randf_range(200.0, 900.0)
		var w := rng.randf_range(14.0, 36.0)
		var d := rng.randf_range(14.0, 36.0)
		# most roofs sit below the arena so the view opens over the city
		var h := rng.randf_range(20.0, 80.0) + (rng.randf() ** 4) * 170.0
		var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(w, h, d))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(a) * r, -70.0 + h * 0.5, sin(a) * r)))
	var towers := MultiMeshInstance3D.new()
	towers.multimesh = mm
	towers.material_override = _mat("tower")
	towers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scenery.add_child(towers)

	# Thin spires with glowing tips, the tallest landmarks on the skyline.
	for i in 10:
		var a := rng.randf() * TAU
		var r := rng.randf_range(320.0, 700.0)
		var h := rng.randf_range(160.0, 260.0)
		var spire := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.6
		sm.bottom_radius = rng.randf_range(7.0, 12.0)
		sm.height = h
		sm.radial_segments = 12
		spire.mesh = sm
		spire.material_override = _mat("tower")
		spire.position = Vector3(cos(a) * r, -70.0 + h * 0.5, sin(a) * r)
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


func _landmarks() -> void:
	# Two curved white stadium shells with glowing seams, echoing the arena.
	for spec in [[Vector3(-300, -40, -260), 120.0], [Vector3(340, -50, 200), 95.0]]:
		var at: Vector3 = spec[0]
		var r: float = spec[1]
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
func _box(center: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> StaticBody3D:
	return _body(Transform3D(Basis.from_euler(rot), center), size, mat)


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
func _collider(center: Vector3, size: Vector3) -> void:
	_body(Transform3D(Basis.IDENTITY, center), size, null)


## A mesh with no collision.
func _deco(center: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat
	mesh.position = center
	region.add_child(mesh)


## A slab that climbs from the floor to `rise` at `top_edge`; its foot lies
## `length` metres away along `dir` (horizontal).
func _ramp(top_edge: Vector3, dir: Vector3, length: float, rise: float, width: float) -> void:
	var top_line := Vector3(top_edge.x, rise, top_edge.z)
	var foot := top_line + dir * length - Vector3(0, rise, 0)
	var basis := Basis.looking_at(foot - top_line, Vector3.UP)
	var slab_len := top_line.distance_to(foot)
	var centre := (top_line + foot) * 0.5 - basis.y * 0.15
	_body(Transform3D(basis, centre), Vector3(width, 0.3, slab_len), _mat("hex"))
	var side := dir.cross(Vector3.UP).normalized()
	for s: int in [1, -1]:
		var edge := Transform3D(basis, centre + side * s * (width * 0.5 + 0.02) + basis.y * 0.05)
		var strip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, 0.08, slab_len)
		strip.mesh = bm
		strip.material_override = _glow_mat(CYAN, 3.0)
		strip.transform = edge
		region.add_child(strip)


## Waist-high glass railing with a metal cap, standing on `base`.
func _rail(base: Vector3, footprint: Vector3) -> void:
	var size := Vector3(maxf(footprint.x, 0.1), 1.0, maxf(footprint.z, 0.1))
	_body(Transform3D(Basis.IDENTITY, base + Vector3(0, 0.5, 0)), size, _mat("glass"))
	_deco(base + Vector3(0, 1.03, 0), Vector3(size.x + 0.08, 0.07, size.z + 0.08), _mat("metal"))


## Pearl planter box with low-poly shrubs: cover about chest height.
func _planter(at: Vector3, size: Vector3) -> void:
	var box_h := size.y * 0.7
	_box(Vector3(at.x, box_h * 0.5, at.z), Vector3(size.x, box_h, size.z), _mat("panel"))
	_trim(Vector3(at.x, box_h + 0.01, at.z), Vector3(size.x + 0.02, 0.03, size.z + 0.02), VIOLET, 2.0)
	# Shrubs add the remaining height to the collider so cover is honest.
	_collider(Vector3(at.x, box_h + (size.y - box_h) * 0.5, at.z), Vector3(size.x - 0.3, size.y - box_h, size.z - 0.3))
	var n := maxi(1, int(size.x * size.z / 3.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 31.0 + at.z * 17.0)
	for i in n:
		var bush := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := rng.randf_range(0.45, 0.7)
		sm.radius = r
		sm.height = r * 1.6
		sm.radial_segments = 7
		sm.rings = 4
		bush.mesh = sm
		bush.material_override = _mat("leaf_a" if i % 2 == 0 else "leaf_b")
		bush.position = Vector3(
			at.x + rng.randf_range(-size.x * 0.5 + r, size.x * 0.5 - r),
			box_h + r * 0.5,
			at.z + rng.randf_range(-size.z * 0.5 + r, size.z * 0.5 - r))
		region.add_child(bush)


func _scenery_trim(center: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = _glow_mat(color, 3.0)
	mesh.position = center
	_scenery.add_child(mesh)


func _trim(center: Vector3, size: Vector3, color: Color, energy: float) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = _glow_mat(color, energy)
	mesh.position = center
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	region.add_child(mesh)


func _zone_ring() -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = ZONE_RADIUS - 0.15
	torus.outer_radius = ZONE_RADIUS + 0.15
	torus.rings = 96
	ring.mesh = torus
	ring.scale = Vector3(1, 0.2, 1)
	ring.position = Vector3(0, 0.03, 0)
	var m := _glow_mat(Color("67e8f9"), 2.5)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = m
	region.add_child(ring)
	# faint hexagonal floor inlay inside the ring
	var inlay := MeshInstance3D.new()
	var hex := CylinderMesh.new()
	hex.top_radius = ZONE_RADIUS - 0.6
	hex.bottom_radius = ZONE_RADIUS - 0.6
	hex.height = 0.02
	hex.radial_segments = 6
	inlay.mesh = hex
	inlay.material_override = _glow_mat(Color("67e8f9"), 0.5, 0.12)
	inlay.position = Vector3(0, 0.015, 0)
	region.add_child(inlay)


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
	# World-space triplanar mapping, so panels line up across neighbouring boxes.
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
			_textured(m, "floor", 4.0)
			m.albedo_color = Color("ebe8f2")
		"panel":
			_textured(m, "panel", 4.0)
			m.albedo_color = Color("fbf8ff")
			m.metallic = 0.1
			m.clearcoat_enabled = true
			m.clearcoat = 0.5
		"panel_far":
			m.albedo_color = Color("ece6fb")
			m.roughness = 0.3
			m.metallic = 0.15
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
		"leaf_a":
			m.albedo_color = Color("4fb98a")
			m.roughness = 0.8
		"leaf_b":
			m.albedo_color = Color("7fd6a6")
			m.roughness = 0.8
	_mats[kind] = m
	return m
