class_name NeonVault
extends MapBase
## Neon Vault: an indoor esports arena. A dark hall lit by neon, a round stage in
## the middle under a hanging light halo, catwalks down both sides and a packed
## crowd behind glass. Close and mid range; the stage is king.
##
## Layout (blue spawns at +z, red at -z; the map mirrors across z = 0):
##   spawn rooms  behind the end walls, three doors each
##   stage        a round platform (1 m) in the middle with six ramps and a holo
##                pillar; Prism Control's zone sits on it
##   catwalks     4 m high along the east and west walls, ramps at both ends
##   floor        crates and low walls on the west, the escort track on the east
##   launch pads  four, from the floor up onto the catwalks through the rail gap

const HALL_X := 38.0
const HALL_Z := 58.0
const CEILING := 14.0
const STAGE_R := 10.0
const STAGE_H := 1.0
const WALK_X := 28.0
const WALK_TOP := 4.0
const WALK_LEN := 32.0  # catwalk runs from -WALK_LEN to WALK_LEN
const NEON_PINK := Color("ff4fd8")
const NEON_CYAN := Color("39e6ff")
const NEON_VIOLET := Color("8a5cff")


func _init() -> void:
	id = "neon_vault"
	display_name = "Neon Vault"
	spawns = {"blue": Vector3(0, 0, 51), "red": Vector3(0, 0, -51)}
	spawn_spread = Vector2(10, 3)
	health_spots = [
		Vector3(WALK_X, 0, 0), Vector3(-WALK_X, 0, 0),
		Vector3(0, 0, 22), Vector3(0, 0, -22),
		Vector3(-20, 0, 18), Vector3(-20, 0, -18),
		Vector3(24, 0, 20), Vector3(24, 0, -20),
	]
	zone_center = Vector3(0, STAGE_H, 0)
	zone_radius = 8.5
	payload_half = [Vector3(16, 0, 0), Vector3(16, 0, 14), Vector3(10, 0, 26), Vector3(10, 0, 39)]
	fly_radius = 31.0
	fly_height = 9.5
	fly_target = Vector3(0, 1.5, 0)
	overview = [Vector3(34, 12.5, 42), Vector3(0, 0, 4)]


func build_environment(root: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0a0716")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("6c5ad0")
	env.ambient_light_energy = 1.1
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 1.0
	env.glow_strength = 1.1
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.8
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color("2a1a4a")
	env.fog_density = 0.004
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.2
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	# The roof's light rigs: a soft key from above that still casts shadows.
	var key := DirectionalLight3D.new()
	key.light_color = Color("c9b8ff")
	key.light_energy = 1.25
	key.shadow_enabled = true
	key.shadow_blur = 2.0
	key.directional_shadow_max_distance = 120.0
	key.rotation_degrees = Vector3(-72, 25, 0)
	key.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	root.add_child(key)


# ------------------------------------------------------------------ layout
func _build_layout() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(HALL_X * 2 + 2, 1, HALL_Z * 2 + 2), _mat("dark_floor"))
	_floor_lines()
	_walls()
	for side: int in [1, -1]:
		_spawn_room(side)
		_catwalk(side)
		_floor_cover(side)
		# launch pads from the floor up onto each catwalk, through the rail gap
		for sx: int in [1, -1]:
			_launch_pad(Vector3(19.5 * sx, 0, 6 * side), Vector3(28 * sx, WALK_TOP, 6 * side), 2.0, NEON_PINK if sx == side else NEON_CYAN)
	_stage()


func _floor_lines() -> void:
	# neon lane lines and a big ring round the stage, inlaid in the floor
	for x in [-20.0, 20.0]:
		_trim(Vector3(x, 0.005, 0), Vector3(0.12, 0.01, 84), NEON_VIOLET, 1.6)
	for z in [-36.0, 36.0]:
		_trim(Vector3(0, 0.005, z), Vector3(56, 0.01, 0.12), NEON_VIOLET, 1.6)
	_floor_ring(Vector3(0, -0.02, 0), STAGE_R + 4.0, NEON_CYAN, 1.5, 0.15)
	for p in [Vector3(-18, 4, 18), Vector3(18, 4, -18), Vector3(18, 4, 18), Vector3(-18, 4, -18)]:
		_light(p, NEON_PINK if p.x * p.z > 0 else NEON_CYAN, 1.4, 18.0)


func _walls() -> void:
	# side walls: a low dark base, then glass onto the crowd; a tall collider keeps everyone in
	for sx: int in [1, -1]:
		var x := (HALL_X + 0.5) * sx
		_collider(Vector3(x, CEILING * 0.5, 0), Vector3(1, CEILING, HALL_Z * 2))
		_deco(Vector3(x, 1.0, 0), Vector3(1, 2, HALL_Z * 2), _mat("dark_panel"))
		_deco(Vector3(x, 5.5, 0), Vector3(0.12, 7, HALL_Z * 2), _mat("glass"))
		_trim(Vector3(x - 0.55 * sx, 2.02, 0), Vector3(0.06, 0.06, HALL_Z * 2), NEON_PINK, 3.0)
		_trim(Vector3(x - 0.1 * sx, 9.0, 0), Vector3(0.3, 0.12, HALL_Z * 2), NEON_CYAN, 2.5)
		_box(Vector3(x, 11.5, 0), Vector3(1, 5, HALL_Z * 2), _mat("dark_panel"))
	# end walls above the spawn rooms carry the big screens
	for sz: int in [1, -1]:
		_box(Vector3(0, CEILING * 0.5, (HALL_Z + 0.5) * sz), Vector3(HALL_X * 2 + 2, CEILING, 1), _mat("dark_panel"))
	# ceiling with light rigs
	_box(Vector3(0, CEILING + 0.5, 0), Vector3(HALL_X * 2 + 50, 1, HALL_Z * 2 + 2), _mat("ceiling"))
	for z in [-40.0, -20.0, 0.0, 20.0, 40.0]:
		_deco(Vector3(0, CEILING - 1.2, z), Vector3(HALL_X * 2, 0.5, 0.6), _mat("graphite"))
		_trim(Vector3(0, CEILING - 1.5, z), Vector3(HALL_X * 2, 0.08, 0.3), NEON_VIOLET if int(z) % 40 == 0 else NEON_CYAN, 3.0)
	for z in [-30.0, 30.0]:
		_light(Vector3(0, CEILING - 2.5, z), Color("b49cff"), 1.6, 26.0)
	for x in [-20.0, 20.0]:
		_light(Vector3(x, CEILING - 3.0, 0), Color("8f7bff"), 1.2, 22.0)


func _spawn_room(side: int) -> void:
	var team: String = "blue" if side == 1 else "red"
	var glow: Color = TEAM_GLOW[team]
	var zf := 44.0 * side
	# front wall, full height, with three doors (centre and two sides)
	for seg in [[-HALL_X, -20.0], [-14.0, -4.0], [4.0, 14.0], [20.0, HALL_X]]:
		var x0: float = seg[0]
		var x1: float = seg[1]
		_box(Vector3((x0 + x1) * 0.5, CEILING * 0.5, zf), Vector3(x1 - x0, CEILING, 1), _mat("dark_panel"))
	for door in [[-20.0, -14.0], [-4.0, 4.0], [14.0, 20.0]]:
		var x0: float = door[0]
		var x1: float = door[1]
		var cx := (x0 + x1) * 0.5
		_box(Vector3(cx, (4.5 + CEILING) * 0.5, zf), Vector3(x1 - x0, CEILING - 4.5, 1), _mat("dark_panel"))
		_trim(Vector3(cx, 4.45, zf - 0.55 * side), Vector3(x1 - x0 + 0.2, 0.16, 0.08), glow, 5.0)
		for ex in [x0, x1]:
			_trim(Vector3(ex, 2.2, zf - 0.55 * side), Vector3(0.16, 4.4, 0.08), glow, 5.0)
	# the big screen over the doors, and the team's name
	_trim(Vector3(0, 9.0, zf - 0.56 * side), Vector3(40, 6, 0.05), glow.darkened(0.55), 1.2)
	var face := Basis(Vector3.UP, PI) if side == 1 else Basis()
	SceneryKit.holo_screen(region, Vector3(0, 9.0, zf - 0.62 * side), face, Vector2(39.6, 5.8), 1, glow, NEON_VIOLET, float(side), 1.1, 1.0)
	_trim(Vector3(0, 12.15, zf - 0.6 * side), Vector3(40.4, 0.14, 0.1), glow, 5.0)
	_trim(Vector3(0, 5.85, zf - 0.6 * side), Vector3(40.4, 0.14, 0.1), glow, 5.0)
	var label := Label3D.new()
	label.text = "%s  SIDE" % team.to_upper()
	label.font_size = 220
	label.pixel_size = 0.012
	label.outline_size = 0
	label.modulate = Color(glow.r * 2.2, glow.g * 2.2, glow.b * 2.2)
	label.shaded = false
	label.double_sided = false
	label.position = Vector3(0, 9.0, zf - 0.7 * side)
	label.rotation.y = PI if side == 1 else 0.0  # readable from the hall
	region.add_child(label)
	# inside: roof, emblem, light
	_box(Vector3(0, 6.2, (HALL_Z + 44.0) * 0.5 * side), Vector3(HALL_X * 2, 0.4, HALL_Z - 44.0), _mat("dark_panel"))
	var emblem := MeshInstance3D.new()
	var hex := CylinderMesh.new()
	hex.top_radius = 5.0
	hex.bottom_radius = 5.0
	hex.height = 0.02
	hex.radial_segments = 6
	emblem.mesh = hex
	emblem.material_override = _glow_mat(glow, 0.9, 0.35)
	emblem.position = Vector3(0, 0.02, 51 * side)
	region.add_child(emblem)
	_light(Vector3(0, 5, 51 * side), glow, 1.2, 20.0)
	for i in 3:
		_trim(Vector3(0, 5.97, (47.0 + i * 4.0) * side), Vector3(60, 0.06, 0.25), glow, 3.0)
	# shield wall outside the centre door
	_box(Vector3(0, 0.7, 40.0 * side), Vector3(8, 1.4, 1), _mat("graphite"))
	_trim(Vector3(0, 1.43, 40.0 * side), Vector3(8.02, 0.05, 1.02), glow, 3.0)


func _catwalk(sx: int) -> void:
	var x := WALK_X * sx
	_box(Vector3(x, WALK_TOP - 0.2, 0), Vector3(6, 0.4, WALK_LEN * 2), _mat("dark_hex"))
	for sz: int in [1, -1]:
		_ramp(Vector3(x, WALK_TOP, WALK_LEN * sz), Vector3(0, 0, sz), 9.5, WALK_TOP, 6.0, _mat("dark_tread"), NEON_PINK)
	# supports, leaving a walkable lane underneath
	for z in [-26.0, -12.0, 12.0, 26.0]:
		_box(Vector3(x, (WALK_TOP - 0.4) * 0.5, z), Vector3(1.2, WALK_TOP - 0.4, 1.2), _mat("graphite"))
	# outer rail full length; inner rail with a gap in the middle to drop to the stage
	_rail(Vector3(x + 2.95 * sx, WALK_TOP, 0), Vector3(0.1, 0, WALK_LEN * 2))
	for sz: int in [1, -1]:
		_rail(Vector3(x - 2.95 * sx, WALK_TOP, 21 * sz), Vector3(0.1, 0, 22))
	for ex in [-3.02, 3.02]:
		_trim(Vector3(x + ex, WALK_TOP - 0.42, 0), Vector3(0.06, 0.06, WALK_LEN * 2), NEON_CYAN if sx == 1 else NEON_PINK, 4.0)
	# chest-high cover on the catwalk
	_box(Vector3(x, WALK_TOP + 0.6, 0), Vector3(2.2, 1.2, 1.4), _mat("graphite"))
	_trim(Vector3(x, WALK_TOP + 1.22, 0), Vector3(2.22, 0.04, 1.42), NEON_PINK, 2.5)
	_light(Vector3(x, WALK_TOP + 4.0, 0), NEON_CYAN if sx == 1 else NEON_PINK, 1.2, 14.0)


func _floor_cover(side: int) -> void:
	var s := float(side)
	# west: crates and a low wall (the east floor is the escort track)
	for spec in [[Vector3(-18, 0, 10), 2.4], [Vector3(-22, 0, 30), 2.0], [Vector3(-9, 0, 18), 1.6], [Vector3(22, 0, 12), 2.2]]:
		var at: Vector3 = spec[0]
		var size: float = spec[1]
		at.z *= s
		_box(at + Vector3(0, size * 0.5, 0), Vector3(size, size, size), _mat("graphite"))
		_trim(at + Vector3(0, size + 0.02, 0), Vector3(size + 0.02, 0.04, size + 0.02), NEON_PINK, 2.5)
	_box(Vector3(-14, 0.65, 24 * s), Vector3(5, 1.3, 1), _mat("dark_panel"))
	_trim(Vector3(-14, 1.33, 24 * s), Vector3(5.02, 0.05, 1.02), NEON_CYAN, 2.5)
	_box(Vector3(0, 0.65, 30 * s), Vector3(6, 1.3, 1), _mat("dark_panel"))
	_trim(Vector3(0, 1.33, 30 * s), Vector3(6.02, 0.05, 1.02), NEON_CYAN, 2.5)
	_box(Vector3(23, 0.75, 27 * s), Vector3(1, 1.5, 5), _mat("dark_panel"))
	_trim(Vector3(23, 1.53, 27 * s), Vector3(1.02, 0.05, 5.02), NEON_PINK, 2.5)
	# speaker stacks by the spawn doors
	for x in [-34.5, 34.5]:
		_box(Vector3(x, 1.5, 38 * s), Vector3(2.4, 3, 2.4), _mat("graphite"))
		_trim(Vector3(x, 3.02, 38 * s), Vector3(2.42, 0.05, 2.42), NEON_VIOLET, 3.0)


func _stage() -> void:
	_cylinder(Vector3(0, STAGE_H * 0.5, 0), STAGE_R, STAGE_H, _mat("stage"), 48)
	_arc_trim(Vector3.ZERO, STAGE_R + 0.02, 0, 360, STAGE_H - 0.04, NEON_CYAN, 4.0, 0.08)
	_arc_trim(Vector3.ZERO, STAGE_R + 0.02, 0, 360, 0.06, NEON_PINK, 3.0, 0.08)
	for deg in [0.0, 60.0, 120.0, 180.0, 240.0, 300.0]:
		var radial := polar(1.0, deg)
		_ramp(polar(STAGE_R - 0.1, deg), radial, 4.2, STAGE_H, 4.0, _mat("dark_tread"), NEON_CYAN)
	# low barriers on the stage between the ramps
	for deg in [30.0, 150.0, 210.0, 330.0]:
		_box_on_ring(6.0, deg, STAGE_H + 0.6, Vector3(0.8, 1.2, 3.2), _mat("graphite"))
		_trim(polar(6.0, deg, STAGE_H + 1.22), Vector3(0.82, 0.04, 3.22), NEON_PINK, 2.5, Vector3(0, -deg_to_rad(deg), 0))
	# holo pillar with a floating prism and a light shaft
	_cylinder(Vector3(0, STAGE_H + 2.5, 0), 1.4, 5.0, _mat("graphite"), 6, 1.1)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		_trim(Vector3(cos(a) * 1.2, STAGE_H + 2.5, sin(a) * 1.2), Vector3(0.07, 4.6, 0.07), NEON_CYAN, 3.5)
	var prism := MeshInstance3D.new()
	var gem := SphereMesh.new()
	gem.radius = 1.0
	gem.height = 2.8
	gem.radial_segments = 6
	gem.rings = 2
	prism.mesh = gem
	prism.material_override = _glow_mat(Color("ff9df0"), 4.0)
	prism.position = Vector3(0, STAGE_H + 7.2, 0)
	region.add_child(prism)
	var spin := region.create_tween().set_loops()
	spin.tween_property(prism, "rotation:y", TAU, 10.0).from(0.0)
	var shaft := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 2.0
	sm.bottom_radius = 0.6
	sm.height = CEILING - STAGE_H - 5.0
	shaft.mesh = sm
	shaft.material_override = _glow_mat(Color("b28cff"), 1.0, 0.08)
	shaft.position = Vector3(0, STAGE_H + 5.0 + sm.height * 0.5, 0)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	region.add_child(shaft)
	_light(Vector3(0, STAGE_H + 6.5, 0), NEON_PINK, 2.5, 18.0)
	# the hanging halo rig over the stage
	for i in 2:
		var halo := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 11.5 - i * 2.0
		tm.outer_radius = 11.9 - i * 2.0
		tm.rings = 96
		halo.mesh = tm
		halo.material_override = _glow_mat(NEON_CYAN if i == 0 else NEON_PINK, 4.0)
		halo.position = Vector3(0, 11.0 - i * 0.6, 0)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		region.add_child(halo)
	for deg in [45.0, 135.0, 225.0, 315.0]:
		_deco(polar(11.7, deg, 12.6), Vector3(0.06, 2.6, 0.06), _mat("graphite"))
	_floor_ring(zone_center, zone_radius, NEON_CYAN, 1.2, 0.12)


# ------------------------------------------------------------------ scenery
func _build_scenery() -> void:
	# stands behind the glass on both sides, with a crowd in team colours
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var blue := MultiMesh.new()
	var red := MultiMesh.new()
	var seats_b: Array[Transform3D] = []
	var seats_r: Array[Transform3D] = []
	for sx: int in [1, -1]:
		for row in 7:
			var x := (HALL_X + 3.0 + row * 2.6) * sx
			var y := 1.0 + row * 1.5
			var step := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(2.6, y, HALL_Z * 2 - 4)
			step.mesh = bm
			step.position = Vector3(x, y * 0.5, 0)
			step.material_override = _mat("dark_panel")
			_scenery.add_child(step)
			var strip := MeshInstance3D.new()
			var sbm := BoxMesh.new()
			sbm.size = Vector3(0.05, 0.05, HALL_Z * 2 - 4)
			strip.mesh = sbm
			strip.position = Vector3(x - 1.3 * sx, y + 0.02, 0)
			strip.material_override = _glow_mat(NEON_VIOLET, 2.0)
			_scenery.add_child(strip)
			var z := -HALL_Z + 4.0
			while z < HALL_Z - 4.0:
				z += rng.randf_range(0.7, 1.4)
				if rng.randf() < 0.18:
					continue
				var t := Transform3D(Basis.from_scale(Vector3(0.5, rng.randf_range(0.8, 1.1), 0.45)), Vector3(x + rng.randf_range(-0.4, 0.4), y + 0.5, z))
				if (z > 0) == (rng.randf() < 0.8):
					seats_b.append(t)
				else:
					seats_r.append(t)
	for pair in [[blue, seats_b, "crowd_blue"], [red, seats_r, "crowd_red"]]:
		var mm: MultiMesh = pair[0]
		var list: Array[Transform3D] = pair[1]
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = BoxMesh.new()
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.material_override = SceneryKit.crowd_material(TEAM_GLOW.blue if pair[2] == "crowd_blue" else TEAM_GLOW.red)
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_scenery.add_child(inst)
	for sx: int in [1, -1]:
		_light(Vector3((HALL_X + 10) * sx, 10, 0), NEON_VIOLET, 1.5, 30.0, _scenery)
		# long screens above the stands
		if SceneryKit.enabled:
			SceneryKit.holo_screen(_scenery, Vector3((HALL_X + 20) * sx, 12.4, 0), Basis(Vector3.UP, -PI / 2.0 * sx), Vector2(60, 3.0), 2, NEON_CYAN if sx == 1 else NEON_PINK, NEON_VIOLET, 20.0 + sx, 1.8, 1.0)
		else:
			var screen := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.1, 2.2, 60)
			screen.mesh = sm
			screen.position = Vector3((HALL_X + 20) * sx, 12.4, 0)
			screen.material_override = _glow_mat(NEON_CYAN if sx == 1 else NEON_PINK, 1.4)
			_scenery.add_child(screen)
		# hanging team banners over the side walls
		for z in [-24.0, -8.0, 8.0, 24.0]:
			var team: String = "blue" if z > 0 else "red"
			SceneryKit.banner(region, Vector3((HALL_X - 0.2) * sx, 12.9, z), Basis(Vector3.UP, -PI / 2.0 * sx), Vector2(2.6, 3.4), TEAM_GLOW[team], Color("eef2ff"), 0.08)
