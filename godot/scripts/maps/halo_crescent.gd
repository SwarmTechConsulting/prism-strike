class_name HaloCrescent
extends MapBase
## Halo Crescent: a ring-shaped terrace high on a white megastructure at dusk,
## wrapped around an open light well. Giant white arches cross the sky overhead.
##
## Layout (blue spawns at +z, red at -z; the map mirrors across z = 0):
##   ring deck    a 37 m wide curved terrace (radius 18 to 55) all the way round
##   light well   the open centre; falling in is the drop
##   hub          a round platform in the well, reached by two glass bridges
##                (east and west); Prism Control's zone sits on it
##   spawn rooms  curved rooms against the outer wall, a front door and two side doors
##   terraces     four raised balconies (3 m) on the outer wall with ramps down
##   escort track around the east side of the ring, past the east bridge
##   launch pads  four on the inner lane that leap the well onto the hub

const RING_IN := 18.0
const RING_OUT := 55.0
const HUB_R := 8.0
const SPAWN_DEG := 90.0
const TERRACE_DEG := [40.0, 140.0]
const TERRACE_TOP := 3.0
const PEARL_GLOW := Color("d8c8ff")


func _init() -> void:
	id = "halo_crescent"
	display_name = "Halo Crescent"
	spawns = {"blue": Vector3(0, 0, 48), "red": Vector3(0, 0, -48)}
	spawn_spread = Vector2(8, 2.5)
	health_spots = [
		polar(24, 0), polar(24, 180),
		polar(42, 55), polar(42, 125), polar(42, -55), polar(42, -125),
	]
	zone_center = Vector3.ZERO
	zone_radius = 7.0
	for deg in [0.0, 14.0, 28.0, 42.0, 56.0, 70.0]:
		payload_half.append(polar(34.0, deg))
	payload_half.append(polar(33.0, 76.0))
	fly_radius = 80.0
	fly_height = 30.0
	fly_target = Vector3(0, 0, 0)
	overview = [Vector3(74, 58, 74), Vector3(0, -4, 0)]


func build_environment(root: Node3D) -> void:
	twilight_environment(root, {
		"sun_rot": Vector3(-16, 150, 0),
		"fill_rot": Vector3(-45, -30, 0),
		"sun_color": Color("ffb8b0"),
		"fog": Color("d5b8e8"),
		"sky": {"horizon_color": Color(1.0, 0.70, 0.80), "upper_color": Color(0.46, 0.34, 0.72), "aurora_strength": 0.4},
	})


# ------------------------------------------------------------------ layout
func _build_layout() -> void:
	# ring deck and the outer wall
	_arc(Vector3.ZERO, RING_IN, RING_OUT, 0, 360, -1.0, 0.0, _mat("floor"))
	_arc(Vector3.ZERO, RING_OUT, RING_OUT + 1.0, 0, 360, 0.0, 8.0, _mat("panel")).visible = false  # tall invisible collider
	_arc(Vector3.ZERO, RING_OUT, RING_OUT + 1.0, 0, 360, 0.0, 1.1, _mat("panel"), false)
	_arc(Vector3.ZERO, RING_OUT + 0.44, RING_OUT + 0.56, 0, 360, 1.1, 3.7, _mat("glass"), false)
	_arc(Vector3.ZERO, RING_OUT + 0.35, RING_OUT + 0.65, 0, 360, 3.7, 3.82, _mat("metal"), false)
	_arc_trim(Vector3.ZERO, RING_OUT - 0.02, 0, 360, 1.13, VIOLET, 2.0, 0.06)
	# inner edge: a glass rail round the well, open where the bridges land
	for span in [[11.0, 169.0], [191.0, 349.0]]:
		_glass_arc(RING_IN, span[0], span[1], 0.0)
	_arc_trim(Vector3.ZERO, RING_IN + 0.1, 0, 360, -0.05, CYAN, 3.0, 0.1)

	_hub()
	for sx: int in [1, -1]:
		_bridge(sx)
	for side: int in [1, -1]:
		_spawn_room(side)
		for deg in TERRACE_DEG:
			_terrace(deg * side)
		_cover(side)
		# trees by the outer wall, either side of the escort end and the far west
		for deg in [8.0, 172.0]:
			_tree(polar(51.0, deg * side), 8.0)
		# team banners on the spawn front
		var team: String = "blue" if side == 1 else "red"
		for off in [-9.5, 9.5]:
			var deg: float = SPAWN_DEG * side + off
			SceneryKit.banner(region, polar(39.35, deg, 5.6), Basis.looking_at(polar(1.0, deg), Vector3.UP), Vector2(3.0, 4.0), TEAM_GLOW[team])
		# launch pads on the inner lane that throw you across the well onto the hub
		for deg in [60.0, 120.0]:
			_launch_pad(polar(21.0, deg * side), polar(4.4, deg * side), 3.0)


func _hub() -> void:
	_arc(Vector3.ZERO, 0.05, HUB_R, 0, 360, -1.0, 0.0, _mat("marble"))
	for span in [[23.0, 157.0], [203.0, 337.0]]:
		_glass_arc(HUB_R - 0.15, span[0], span[1], 0.0)
	_arc_trim(Vector3.ZERO, HUB_R, 0, 360, -0.05, CYAN, 3.5, 0.1)
	# the spire: a white column that runs from deep in the well to high above
	_cylinder(Vector3(0, 3.5, 0), 1.9, 7.0, _mat("panel"), 6, 1.5)
	var spire := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.4
	sm.bottom_radius = 1.5
	sm.height = 46.0
	sm.radial_segments = 6
	spire.mesh = sm
	spire.material_override = _mat("panel")
	spire.position = Vector3(0, 30.0, 0)
	region.add_child(spire)
	var shaft := MeshInstance3D.new()
	var shm := CylinderMesh.new()
	shm.top_radius = 1.9
	shm.bottom_radius = 5.0
	shm.height = 80.0
	shm.radial_segments = 6
	shaft.mesh = shm
	shaft.material_override = _mat("panel_far")
	shaft.position = Vector3(0, -41.0, 0)
	_scenery.add_child(shaft)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		_trim(Vector3(cos(a) * 1.68, 3.5, sin(a) * 1.68), Vector3(0.08, 6.4, 0.08), CYAN, 3.0)
	# floating halos around the spire
	for i in 3:
		var halo := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 3.2 + i * 1.3
		tm.outer_radius = 3.4 + i * 1.3
		tm.rings = 64
		halo.mesh = tm
		halo.material_override = _glow_mat(CYAN if i == 1 else PEARL_GLOW, 3.0)
		halo.position = Vector3(0, 9.0 + i * 2.2, 0)
		halo.rotation = Vector3(0.25 * (i - 1), 0, 0.2)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		region.add_child(halo)
		var spin := region.create_tween().set_loops()
		spin.tween_property(halo, "rotation:y", TAU * (1 if i % 2 == 0 else -1), 16.0 + i * 5.0).from(0.0)
	_light(Vector3(0, 9, 0), CYAN, 2.0, 16.0)
	# zone inlay on the hub floor
	_floor_ring(Vector3.ZERO, zone_radius, Color("67e8f9"), 2.0, 0.2)


func _bridge(sx: int) -> void:
	var cx := (HUB_R + RING_IN) * 0.5 * sx
	var length := RING_IN - HUB_R + 1.4
	_box(Vector3(cx, -0.5, 0), Vector3(length, 1.0, 6.0), _mat("hex"))
	for sz: int in [1, -1]:
		_rail(Vector3(cx, 0, 3.05 * sz), Vector3(length - 1.2, 0, 0.1))
		_trim(Vector3(cx, -0.98, 3.02 * sz), Vector3(length, 0.06, 0.06), CYAN, 4.0)
	# light posts at the ring end
	for sz: int in [1, -1]:
		var at := Vector3((RING_IN + 1.2) * sx, 0, 3.6 * sz)
		_box(at + Vector3(0, 1.6, 0), Vector3(0.5, 3.2, 0.5), _mat("metal"))
		_trim(at + Vector3(0, 3.25, 0), Vector3(0.52, 0.1, 0.52), CYAN, 5.0)


func _spawn_room(side: int) -> void:
	var team: String = "blue" if side == 1 else "red"
	var glow: Color = TEAM_GLOW[team]
	var c := SPAWN_DEG * side
	var a0 := c - 15.0
	var a1 := c + 15.0
	# front wall at r 40 with a centre door
	_arc(Vector3.ZERO, 40.0, 41.0, a0, c - 4.0, 0.0, 6.0, _mat("panel"))
	_arc(Vector3.ZERO, 40.0, 41.0, c + 4.0, a1, 0.0, 6.0, _mat("panel"))
	_arc(Vector3.ZERO, 40.0, 41.0, c - 4.0, c + 4.0, 4.0, 6.0, _mat("panel"))
	_arc_trim(Vector3.ZERO, 39.96, c - 4.0, c + 4.0, 3.95, glow, 4.0, 0.14)
	_arc_trim(Vector3.ZERO, 39.96, a0, a1, 5.8, glow, 3.0, 0.1)
	# radial side walls, each with a door between r 44 and 48
	for edge in [a0, a1]:
		_box_on_ring(42.5, edge, 3.0, Vector3(3.0, 6.0, 1.0), _mat("panel"))
		_box_on_ring(51.5, edge, 3.0, Vector3(7.0, 6.0, 1.0), _mat("panel"))
		_box_on_ring(46.0, edge, 5.0, Vector3(4.0, 2.0, 1.0), _mat("panel"))
		_trim(polar(46.0, edge, 3.95), Vector3(4.2, 0.16, 1.1), glow, 4.0, Vector3(0, -deg_to_rad(edge), 0))
	# roof with light strips
	_arc(Vector3.ZERO, 40.0, RING_OUT, a0 - 0.6, a1 + 0.6, 6.0, 6.4, _mat("panel"))
	for r in [44.0, 48.0, 52.0]:
		_arc_trim(Vector3.ZERO, r, a0 + 1.0, a1 - 1.0, 5.95, glow, 3.0, 0.2)
	# emblem, team light, threshold line and a shield wall outside the door
	var emblem := MeshInstance3D.new()
	var hex := CylinderMesh.new()
	hex.top_radius = 4.0
	hex.bottom_radius = 4.0
	hex.height = 0.02
	hex.radial_segments = 6
	emblem.mesh = hex
	emblem.material_override = _glow_mat(glow, 0.8, 0.35)
	emblem.position = polar(48.0, c, 0.02)
	region.add_child(emblem)
	_light(polar(48.0, c, 5.0), glow, 1.6, 16.0)
	_arc_trim(Vector3.ZERO, 38.8, c - 6.0, c + 6.0, 0.01, glow, 2.5, 0.2)
	_arc(Vector3.ZERO, 35.6, 36.6, c - 5.0, c + 5.0, 0.0, 1.4, _mat("panel"))
	_arc_trim(Vector3.ZERO, 36.1, c - 5.0, c + 5.0, 1.43, glow, 3.0, 1.0)


## A raised balcony on the outer wall with a ramp down towards the well.
func _terrace(deg: float) -> void:
	var half := 12.0
	_arc(Vector3.ZERO, 47.0, RING_OUT, deg - half, deg + half, 0.0, TERRACE_TOP, _mat("panel"))
	_arc_trim(Vector3.ZERO, 46.98, deg - half, deg + half, TERRACE_TOP - 0.05, VIOLET, 3.0, 0.08)
	var gap := rad_to_deg(asin(2.6 / 47.0))
	_glass_arc(47.0, deg - half, deg - gap, TERRACE_TOP)
	_glass_arc(47.0, deg + gap, deg + half, TERRACE_TOP)
	var radial := polar(1.0, deg)
	_ramp(polar(47.0, deg), -radial, 8.0, TERRACE_TOP, 4.4)
	# a tall planter on top so the perch is not a free sightline
	_planter(polar(51.5, deg + 6.0, TERRACE_TOP), Vector3(2.0, 1.2, 3.0), -deg_to_rad(deg + 6.0))
	_light(polar(50.0, deg, TERRACE_TOP + 3.0), Color("c7a4ff"), 1.0, 10.0)


func _cover(side: int) -> void:
	var s := float(side)
	# curved low walls on the inner lane
	for deg in [62.0, 118.0, 16.0, 164.0]:
		_arc(Vector3.ZERO, 28.6, 29.6, deg * s - 5.0, deg * s + 5.0, 0.0, 1.3, _mat("panel"))
		_arc_trim(Vector3.ZERO, 29.1, deg * s - 5.0, deg * s + 5.0, 1.33, CYAN, 2.5, 1.02)
	# pillars on the outer lane
	for deg in [22.0, 158.0]:
		_cylinder(polar(42.0, deg * s, 3.0), 1.0, 6.0, _mat("metal"), 12)
		_trim(polar(42.0, deg * s, 5.9), Vector3(2.05, 0.08, 2.05), MAGENTA, 2.5)
	# planters near the bridge feet
	for deg in [35.0, 145.0]:
		_planter(polar(23.5, deg * s), Vector3(2.4, 1.2, 5.0), -deg_to_rad(deg * s))
	# graphite crates on the west arc (the east arc is the escort track)
	for spec in [[34.0, 168.0, 2.2], [37.0, 156.0, 1.6], [33.0, 140.0, 1.8], [40.0, 32.0, 2.0], [26.0, 66.0, 1.6]]:
		var at := polar(spec[0], spec[1] * s)
		var size: float = spec[2]
		_box(at + Vector3(0, size * 0.5, 0), Vector3(size, size, size), _mat("metal"), Vector3(0, -deg_to_rad(spec[1] * s), 0))
		_trim(at + Vector3(0, size + 0.02, 0), Vector3(size + 0.02, 0.04, size + 0.02), MAGENTA, 2.5, Vector3(0, -deg_to_rad(spec[1] * s), 0))


## A waist-high curved glass rail with a metal cap.
func _glass_arc(r: float, from_deg: float, to_deg: float, y: float) -> void:
	_arc(Vector3.ZERO, r, r + 0.12, from_deg, to_deg, y, y + 1.0, _mat("glass"))
	_arc(Vector3.ZERO, r - 0.03, r + 0.15, from_deg, to_deg, y + 1.0, y + 1.07, _mat("metal"), false)


# ------------------------------------------------------------------ scenery
func _build_scenery() -> void:
	# the deck's underside: a white bowl that tapers into the megastructure
	_arc(Vector3.ZERO, RING_IN, RING_OUT + 1.0, 0, 360, -4.0, -1.0, _mat("panel"), false, _scenery)
	_arc_trim(Vector3.ZERO, RING_OUT + 1.02, 0, 360, -2.5, VIOLET, 3.0, 0.12)
	_city_life()
	for i in 4:
		var r_out := RING_OUT - 4.0 - i * 6.0
		_arc(Vector3.ZERO, r_out - 7.0, r_out, 0, 360, -14.0 - i * 10.0, -4.0 - i * 10.0, _mat("panel_far"), false, _scenery)
		_arc_trim(Vector3.ZERO, r_out + 0.05, 0, 360, -4.5 - i * 10.0, CYAN if i % 2 == 0 else VIOLET, 3.0, 0.3)
	# a glowing pool far down the well
	var pool := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 16.0
	pm.bottom_radius = 16.0
	pm.height = 0.5
	pool.mesh = pm
	pool.material_override = _glow_mat(Color("7ad7ff"), 2.0)
	pool.position = Vector3(0, -60, 0)
	_scenery.add_child(pool)
	_light(Vector3(0, -20, 0), Color("7ad7ff"), 3.0, 40.0, _scenery)

	# three white arches crossing the sky, legs lost in the city below
	for spec in [[20.0, 300.0, 140.0], [80.0, 340.0, 175.0], [-45.0, 270.0, 115.0]]:
		var arch := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = spec[1] - 7.0
		tm.outer_radius = spec[1] + 7.0
		tm.rings = 200
		tm.ring_segments = 20
		arch.mesh = tm
		arch.material_override = _mat("panel_far")
		arch.rotation = Vector3(PI / 2.0, deg_to_rad(spec[0]), 0)
		arch.position = Vector3(0, spec[2] - spec[1], 0)
		arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_scenery.add_child(arch)
		var seam := MeshInstance3D.new()
		var sm := TorusMesh.new()
		sm.inner_radius = spec[1] + 6.8
		sm.outer_radius = spec[1] + 7.5
		sm.rings = 160
		seam.mesh = sm
		seam.material_override = _glow_mat(CYAN, 4.0)
		seam.rotation = arch.rotation
		seam.position = arch.position
		_scenery.add_child(seam)

	# curved white towers on the horizon
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for i in 7:
		var a := TAU * i / 7.0 + rng.randf() * 0.4
		var r := rng.randf_range(240.0, 380.0)
		var h := rng.randf_range(150.0, 230.0)
		var petal := MeshInstance3D.new()
		var pm2 := SphereMesh.new()
		pm2.radius = 1.0
		pm2.height = 2.0
		pm2.radial_segments = 24
		petal.mesh = pm2
		petal.scale = Vector3(rng.randf_range(18, 28), h * 0.5, rng.randf_range(14, 22))
		petal.position = Vector3(cos(a) * r, -70.0 + h * 0.35, sin(a) * r)
		petal.rotation.y = rng.randf() * TAU
		petal.material_override = _mat("panel_far")
		petal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_scenery.add_child(petal)
		var band := MeshInstance3D.new()
		var bt := TorusMesh.new()
		bt.inner_radius = 0.98
		bt.outer_radius = 1.02
		band.mesh = bt
		band.scale = Vector3(petal.scale.x * 0.9, 2.0, petal.scale.z * 0.9)
		band.position = petal.position + Vector3(0, h * 0.18, 0)
		band.rotation.y = petal.rotation.y
		band.material_override = _glow_mat(MAGENTA if i % 2 else CYAN, 4.0)
		_scenery.add_child(band)

	_skyline(11, -90.0, 220.0, 950.0)
	_stadium_shell(Vector3(-360, -60, 220), 110.0)


## Holo billboards between the towers and two airships circling the ring.
func _city_life() -> void:
	var ads := [
		[45.0, 120.0, 14.0, 0, "PRISM LEAGUE"], [110.0, 140.0, 28.0, 1, "HALO CRESCENT"], [170.0, 118.0, 8.0, 2, "SKYWARD"],
		[235.0, 135.0, 22.0, 0, "SEASON ONE"], [300.0, 125.0, 34.0, 2, "STAY BRIGHT"],
	]
	for i in ads.size():
		var a: Array = ads[i]
		var col_a: Color = [CYAN, PEARL_GLOW, MAGENTA][i % 3]
		var col_b: Color = [VIOLET, CYAN, VIOLET][i % 3]
		SceneryKit.billboard(_scenery, polar(a[1], a[0], a[2]), Vector3.ZERO, Vector2(32, 16), a[3], col_a, col_b, a[4], float(i) + 10.0, _mat("panel_far"))
	SceneryKit.airship(_scenery, 140.0, 36.0, 180.0, 1.0, 42.0, _mat("panel_far"), CYAN, PEARL_GLOW, 13.0)
	SceneryKit.airship(_scenery, 200.0, 58.0, 250.0, 4.0, 54.0, _mat("panel_far"), MAGENTA, CYAN, 17.0)
