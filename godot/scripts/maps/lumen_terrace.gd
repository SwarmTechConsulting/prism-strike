class_name LumenTerrace
extends MapBase
## Lumen Terrace: the first PrismStrike map. A rooftop arena on a white
## megastructure at twilight, looking out over a neon city.
##
## Layout (blue spawns at +z, red at -z; the map mirrors across z = 0):
##   spawn rooms   roofed, three exits each (centre door, two side doors)
##   west skywalk  a raised bridge (3.5 m) the length of the map, ramps at both
##                 ends and a balcony with a ramp down into the centre
##   east hall     a roofed colonnade with windows onto the centre: close range
##   centre        control ring around a prism monolith, planters for cover
##   perches       a raised platform per side overlooking the centre lane
##   escort track  west of the monolith, down the left of the centre lane
##   launch pads   centre-west up to the skywalk, centre lane up to each perch

const ZONE_RADIUS := 11.0
const BRIDGE_X := -38.0
const BRIDGE_TOP := 3.5


func _init() -> void:
	id = "lumen_terrace"
	display_name = "Lumen Terrace"
	spawns = {"blue": Vector3(0, 0, 54), "red": Vector3(0, 0, -54)}
	health_spots = [
		Vector3(39, 0, 0), Vector3(-38, 0, 0),
		Vector3(0, 0, 32), Vector3(0, 0, -32),
		Vector3(-30, 0, 18), Vector3(-30, 0, -18),
		Vector3(20, 0, 14), Vector3(20, 0, -14),
	]
	zone_center = Vector3.ZERO
	zone_radius = ZONE_RADIUS
	payload_half = [Vector3(-3.6, 0, 0), Vector3(-3.6, 0, 9.5), Vector3(-8.8, 0, 15), Vector3(-8.8, 0, 30), Vector3(-8.8, 0, 42)]
	fly_radius = 58.0
	fly_height = 22.0
	overview = [Vector3(60, 42, 78), Vector3(0, 0, 8)]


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
		_pads(side)
		_greenery(side)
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


## Launch pads: one from the west of the centre up onto the skywalk, one from the
## centre lane up onto the perch, so high ground is a quick jump, not a long walk.
func _pads(side: int) -> void:
	_launch_pad(Vector3(-21, 0, 8 * side), Vector3(-37, BRIDGE_TOP, 8 * side), 2.5)
	_launch_pad(Vector3(13, 0, 27 * side), Vector3(13, 3, 38 * side), 2.0, VIOLET)


## Blossom trees behind the skywalk and on the east flank, and team banners on
## the spawn fronts.
func _greenery(side: int) -> void:
	for at in [Vector3(-46, 0, 8), Vector3(-46, 0, 21), Vector3(45, 0, 36)]:
		_tree(Vector3(at.x, 0, at.z * side), 7.5 + absf(at.z) * 0.04)
	var team: String = "blue" if side == 1 else "red"
	var face := Basis(Vector3.UP, PI) if side == 1 else Basis()
	for x in [-15.0, 15.0]:
		SceneryKit.banner(region, Vector3(x, 5.7, 46.0 * side - 0.62 * side), face, Vector2(3.0, 4.2), TEAM_GLOW[team])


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

	_skyline(7)
	_city_life()
	# Two curved white stadium shells with glowing seams, echoing the arena.
	_stadium_shell(Vector3(-300, -40, -260), 120.0)
	_stadium_shell(Vector3(340, -50, 200), 95.0)


## Holo billboards floating over the city and two airships circling the arena.
func _city_life() -> void:
	var ads := [
		[20.0, 130.0, 18.0, 0, "PRISM LEAGUE"], [80.0, 150.0, 30.0, 2, "LUMEN CITY"], [140.0, 125.0, 12.0, 1, "SEASON ONE"],
		[205.0, 160.0, 36.0, 0, "STAY BRIGHT"], [262.0, 135.0, 20.0, 2, "HALO TRANSIT"], [322.0, 150.0, 26.0, 1, "LIVE TONIGHT"],
	]
	for i in ads.size():
		var a: Array = ads[i]
		var col_a: Color = [CYAN, MAGENTA, VIOLET][i % 3]
		var col_b: Color = [MAGENTA, VIOLET, CYAN][i % 3]
		SceneryKit.billboard(_scenery, polar(a[1], a[0], a[2]), Vector3.ZERO, Vector2(34, 17), a[3], col_a, col_b, a[4], float(i), _mat("panel_far"))
	SceneryKit.airship(_scenery, 150.0, 42.0, 170.0, 0.0, 44.0, _mat("panel_far"), CYAN, MAGENTA, 3.0)
	SceneryKit.airship(_scenery, 210.0, 62.0, 240.0, PI, 56.0, _mat("panel_far"), MAGENTA, VIOLET, 7.0)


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


