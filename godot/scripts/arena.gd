class_name Arena
extends RefCounted
## Greybox arena for the Phase 0 slice. Same footprint as the web prototype:
## spawns at z = +/-54, a control zone at the centre, three lanes, a perch per side.
## Everything sits under a NavigationRegion3D so bots get a baked navmesh.

const SPAWNS := {"blue": Vector3(0, 0, 54), "red": Vector3(0, 0, -54)}
const ZONE_RADIUS := 11.0
const HEALTH_SPOTS := [
	Vector3(-19, 0, 19), Vector3(19, 0, 19), Vector3(-19, 0, -19), Vector3(19, 0, -19),
	Vector3(0, 0, 30), Vector3(0, 0, -30), Vector3(-38, 0, 0), Vector3(38, 0, 0),
]
const TEAM_GLOW := {"blue": Color("4f8bff"), "red": Color("ff5c8a")}

var region: NavigationRegion3D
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

	_build_layout()
	region.bake_navigation_mesh(false)
	return region


# ------------------------------------------------------------------ layout
func _build_layout() -> void:
	# deck
	_box(Vector3(0, -0.5, 0), Vector3(100, 1, 132), _mat("deck"))
	# outer walls
	_box(Vector3(0, 3, 66.5), Vector3(100, 6, 1), _mat("pearl"))
	_box(Vector3(0, 3, -66.5), Vector3(100, 6, 1), _mat("pearl"))
	_box(Vector3(50.5, 3, 0), Vector3(1, 6, 132), _mat("pearl"))
	_box(Vector3(-50.5, 3, 0), Vector3(1, 6, 132), _mat("pearl"))

	for side: int in [1, -1]:
		var team: String = "blue" if side == 1 else "red"
		var z := 46.0 * side
		# spawn gate: a wall with three exits (left lane, centre, right lane)
		_box(Vector3(-20, 2, z), Vector3(16, 4, 1), _mat("pearl"))
		_box(Vector3(20, 2, z), Vector3(16, 4, 1), _mat("pearl"))
		_box(Vector3(-41, 2, z), Vector3(10, 4, 1), _mat("pearl"))
		_box(Vector3(41, 2, z), Vector3(10, 4, 1), _mat("pearl"))
		_glow_strip(Vector3(-20, 4.05, z), Vector3(16, 0.1, 1.05), TEAM_GLOW[team])
		_glow_strip(Vector3(20, 4.05, z), Vector3(16, 0.1, 1.05), TEAM_GLOW[team])

		# lane dividers between centre and flanks
		_box(Vector3(-18, 1.75, 22 * side), Vector3(1.2, 3.5, 18), _mat("chrome"))
		_box(Vector3(18, 1.75, 22 * side), Vector3(1.2, 3.5, 18), _mat("chrome"))

		# perch: raised platform on the left flank of each side, ramp facing the centre
		var perch_x := -32.0 * side
		_box(Vector3(perch_x, 1.5, 30 * side), Vector3(10, 3, 8), _mat("pearl"))
		_ramp(Vector3(perch_x, 0, 26 * side), side, 9.0, 3.0, 4.0)

		# centre-lane cover
		_box(Vector3(-5, 0.8, 24 * side), Vector3(3, 1.6, 1.4), _mat("crate_a"))
		_box(Vector3(6, 0.8, 30 * side), Vector3(2, 1.6, 2), _mat("crate_b"))
		_box(Vector3(0, 1.2, 38 * side), Vector3(6, 2.4, 1), _mat("pearl"))
		# flank cover
		_box(Vector3(34, 0.8, 20 * side), Vector3(2.4, 1.6, 2.4), _mat("crate_c"))
		_box(Vector3(28, 1.4, 36 * side), Vector3(6, 2.8, 1), _mat("pearl"))
		_box(Vector3(-40, 0.8, 14 * side), Vector3(2, 1.6, 3), _mat("crate_a"))
		_box(Vector3(-26, 0.8, 12 * side), Vector3(2.4, 1.6, 2.4), _mat("crate_b"))

	# central control zone: four low cover blocks and a pillar pair to break the long sightline
	for p in [Vector2(6, 6), Vector2(-6, 6), Vector2(6, -6), Vector2(-6, -6)]:
		_box(Vector3(p.x, 0.7, p.y), Vector3(2.2, 1.4, 2.2), _mat("crate_c"))
	_box(Vector3(-14, 2.5, 0), Vector3(2, 5, 2), _mat("chrome"))
	_box(Vector3(14, 2.5, 0), Vector3(2, 5, 2), _mat("chrome"))
	_box(Vector3(-32, 1.2, 0), Vector3(1.2, 2.4, 8), _mat("pearl"))
	_box(Vector3(32, 1.2, 0), Vector3(1.2, 2.4, 8), _mat("pearl"))
	_zone_ring()


# ------------------------------------------------------------------ helpers
func _box(center: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	body.rotation = rot
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat
	body.add_child(mesh)
	region.add_child(body)
	return body


func _ramp(top_edge: Vector3, side: int, length: float, rise: float, width: float) -> void:
	# A sloped slab that climbs from the floor to `rise` at `top_edge`. The foot lies
	# `length` metres back towards the centre of the map (towards -side on z).
	var angle := atan2(rise, length)
	var slab_len := sqrt(length * length + rise * rise)
	var center := top_edge + Vector3(0, rise * 0.5, -side * length * 0.5)
	_box(center, Vector3(width, 0.3, slab_len), _mat("ramp"), Vector3(-side * angle, 0, 0))


func _glow_strip(center: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 3.0
	mesh.material_override = m
	mesh.position = center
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
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("67e8f9")
	m.emission_enabled = true
	m.emission = Color("67e8f9")
	m.emission_energy_multiplier = 2.5
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = m
	region.add_child(ring)


func _mat(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	match kind:
		"deck":
			m.albedo_color = Color("f4f0fb")
			m.roughness = 0.55
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.25, 0.25, 0.25)
		"pearl":
			m.albedo_color = Color("fbf9ff")
			m.roughness = 0.25
			m.metallic = 0.2
			m.clearcoat_enabled = true
			m.clearcoat = 0.6
		"chrome":
			m.albedo_color = Color("d7d9e6")
			m.roughness = 0.12
			m.metallic = 0.85
		"ramp":
			m.albedo_color = Color("e6defa")
			m.roughness = 0.4
		"crate_a":
			m.albedo_color = Color("ff9ec4")
			m.roughness = 0.35
		"crate_b":
			m.albedo_color = Color("9fd8ff")
			m.roughness = 0.35
		"crate_c":
			m.albedo_color = Color("b9a2ff")
			m.roughness = 0.35
	_mats[kind] = m
	return m
