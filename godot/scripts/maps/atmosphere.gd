class_name Atmosphere
extends Node3D
## The living layer over a map: time of day, rain, volumetric fog, reflection
## probes, drifting particles (petals, light motes, dust) and background life
## (air traffic over the skyline, sweeping stage spotlights, a hologram).
## Tuned per map in data/atmosphere.json; the player picks time of day and
## weather in Settings > Video > Atmosphere. Built after the map, on top of the
## map's own WorldEnvironment and lights, which stay the "dusk" baseline.

const TIMES := ["default", "golden", "dusk", "night"]
const TIME_NAMES := ["Map default", "Golden hour", "Dusk", "Night"]
const WEATHER_NAMES := ["Clear", "Ambient life", "Rain"]

var map_id := ""
var cfg: Dictionary
var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var lamps: Array[Light3D] = []
var map: MapBase

var _base := {}
var _sky_base := {}
var _lamp_base: Array[float] = []
var _mat_rough := {}
var _probes: Array[ReflectionProbe] = []
var _particles: GPUParticles3D
var _rain: GPUParticles3D
var _rain_collider: GPUParticlesCollisionHeightField3D
var _rain_audio: AudioStreamPlayer
var _traffic: MultiMeshInstance3D
var _traffic_data: Array = []
var _spots: Array[SpotLight3D] = []
var _holo: Node3D
var _time := 0.0
var _raining := false
var _wear: Array[Decal] = []  # soft grime patches that break up the tiling
var _puddles: Array[Decal] = []  # glossy puddles, shown only in the rain


static func load_config(id: String) -> Dictionary:
	var f := FileAccess.open("res://data/atmosphere.json", FileAccess.READ)
	if f == null:
		return {}
	var all = JSON.parse_string(f.get_as_text())
	return all.get(id, {}) if all is Dictionary else {}


func setup(p_map: MapBase, map_root: Node3D) -> void:
	name = "Atmosphere"
	map = p_map
	map_id = map.id
	cfg = load_config(map_id)
	for n in map_root.get_children():
		if n is WorldEnvironment:
			env = n.environment
		elif n is DirectionalLight3D:
			if sun == null and n.shadow_enabled:
				sun = n
			elif fill == null:
				fill = n
	_collect_lamps(map_root)
	if env:
		_base = {
			"ambient": env.ambient_light_energy, "exposure": env.tonemap_exposure, "fog": env.fog_light_color,
			"fog_density": env.fog_density, "glow": env.glow_intensity, "saturation": env.adjustment_saturation,
		}
		if env.sky and env.sky.sky_material is ShaderMaterial:
			sky_mat = env.sky.sky_material
			for k in ["zenith_color", "upper_color", "horizon_color", "sun_glow_color", "aurora_strength", "star_strength", "energy"]:
				var v = sky_mat.get_shader_parameter(k)
				if v == null:
					v = RenderingServer.shader_get_parameter_default(sky_mat.shader.get_rid(), k)
				_sky_base[k] = v
	if sun:
		_base.sun_color = sun.light_color
		_base.sun_energy = sun.light_energy
		_base.sun_rot = sun.rotation_degrees
	if fill:
		_base.fill_color = fill.light_color
		_base.fill_energy = fill.light_energy
	for l in lamps:
		_lamp_base.append(l.light_energy)
	if DisplayServer.get_name() == "headless":
		return
	_build_probes()
	_build_particles()
	if cfg.get("outdoor", false):
		_build_rain()
		_build_traffic()
	_build_spotlights()
	_build_hologram()
	_build_wear.call_deferred()


func _collect_lamps(n: Node) -> void:
	for c in n.get_children():
		if c is OmniLight3D or c is SpotLight3D:
			lamps.append(c)
		_collect_lamps(c)


## Re-applies the player's time of day, weather and quality. Called by the game
## after the graphics preset, so this has the last word on fog and probes.
func apply() -> void:
	if env == null:
		return
	var t: String = TIMES[clampi(Settings.time_of_day, 0, TIMES.size() - 1)]
	if t == "default":
		t = cfg.get("default_time", "dusk")
	var o: Dictionary = cfg.get("times", {}).get(t, {})
	_raining = Settings.weather == 2 and cfg.get("outdoor", false)
	var rain: Dictionary = cfg.get("rain", {}) if _raining else {}

	env.ambient_light_energy = float(o.get("ambient", _base.ambient)) * float(rain.get("ambient_mult", 1.0))
	env.tonemap_exposure = float(o.get("exposure", _base.exposure)) + float(rain.get("exposure_add", 0.0))
	env.fog_light_color = _col(o.get("fog", null), _base.fog)
	env.fog_density = float(o.get("fog_density", _base.fog_density)) * float(rain.get("fog_mult", 1.0))
	env.glow_intensity = float(o.get("glow", _base.glow))
	env.adjustment_saturation = float(o.get("saturation", _base.saturation)) * (0.85 if _raining else 1.0)
	if sun:
		sun.light_color = _col(o.get("sun_color", null), _base.sun_color)
		sun.light_energy = float(o.get("sun_energy", _base.sun_energy)) * float(rain.get("sun_mult", 1.0))
		var r = o.get("sun_rot", null)
		sun.rotation_degrees = Vector3(r[0], r[1], r[2]) if r is Array else _base.sun_rot
	if fill:
		fill.light_color = _col(o.get("fill_color", null), _base.fill_color)
		fill.light_energy = float(o.get("fill_energy", _base.fill_energy))
	if sky_mat:
		var so: Dictionary = o.get("sky", {})
		for k in _sky_base:
			var v = so.get(k, null)
			if v == null:
				sky_mat.set_shader_parameter(k, _sky_base[k])
			elif v is String:
				sky_mat.set_shader_parameter(k, Color(v))
			else:
				sky_mat.set_shader_parameter(k, float(v))
		if _raining:
			sky_mat.set_shader_parameter("energy", float(so.get("energy", _sky_base.get("energy", 1.0))) * float(rain.get("sky_energy", 1.0)))
			sky_mat.set_shader_parameter("star_strength", 0.0)
			sky_mat.set_shader_parameter("aurora_strength", 0.15)
	var lamp_mult := float(o.get("lamps", 1.0))
	for i in lamps.size():
		if is_instance_valid(lamps[i]):
			lamps[i].light_energy = _lamp_base[i] * lamp_mult
	_set_wet(_raining)

	# volumetric fog: High and Ultra, when the player leaves it on
	var vol: Dictionary = cfg.get("volumetric", {})
	var vol_on := Settings.volumetric_fog and Settings.quality >= 2 and not vol.is_empty()
	env.volumetric_fog_enabled = vol_on
	if vol_on:
		env.volumetric_fog_density = float(vol.get("density", 0.01)) * (2.2 if _raining else 1.0)
		env.volumetric_fog_albedo = Color(vol.get("albedo", "#ffffff"))
		env.volumetric_fog_emission = Color(vol.get("emission", "#000000"))
		env.volumetric_fog_anisotropy = float(vol.get("anisotropy", 0.4))
		env.volumetric_fog_length = float(vol.get("length", 96))
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_ambient_inject = 0.25
	for p in _probes:
		p.visible = Settings.quality >= 1
	var life := Settings.weather >= 1
	if _particles:
		_particles.emitting = life
		_particles.visible = life
		_particles.amount_ratio = [0.35, 0.6, 1.0, 1.0][Settings.quality]
	if _rain:
		_rain.emitting = _raining
		_rain.visible = _raining
		_rain.amount_ratio = [0.3, 0.55, 0.85, 1.0][Settings.quality]
		if _raining and not _rain_audio.playing:
			_rain_audio.play()
		elif not _raining:
			_rain_audio.stop()
	if _traffic:
		_traffic.visible = life
	if _holo:
		_holo.visible = life
	for s in _spots:
		s.visible = life
		s.shadow_enabled = Settings.quality >= 3


func _col(v, fallback: Color) -> Color:
	return Color(v) if v is String else fallback


## Rain darkens and polishes the open floors and walls.
func _set_wet(wet: bool) -> void:
	for key in map._mats:
		var m = map._mats[key]
		if not (m is StandardMaterial3D) or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.emission_enabled:
			continue
		if not _mat_rough.has(key):
			_mat_rough[key] = [m.roughness, m.albedo_color]
		var base: Array = _mat_rough[key]
		m.roughness = base[0] * (0.28 if wet else 1.0)
		m.albedo_color = (base[1] as Color).darkened(0.18) if wet else base[1]
	for d in _puddles:
		d.visible = wet and Settings.decals >= 1
	for d in _wear:
		d.visible = Settings.decals >= 1


# ------------------------------------------------------------------ build
func _build_probes() -> void:
	for p in cfg.get("probes", []):
		var probe := ReflectionProbe.new()
		probe.position = Vector3(p[0][0], p[0][1], p[0][2])
		probe.size = Vector3(p[1][0], p[1][1], p[1][2])
		probe.box_projection = true
		probe.interior = not cfg.get("outdoor", false)
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.intensity = 0.8
		probe.max_distance = 200.0
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		add_child(probe)
		_probes.append(probe)


func _particle_quad(size: Vector2, mat: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	q.material = mat
	return q


func _soft_mat(billboard := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Vfx.glow_texture()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Petals over the rooftop gardens, light motes rising from the ring's light well,
## or dust hanging in the stage lights. They follow the camera.
func _build_particles() -> void:
	var kind: String = cfg.get("particles", "")
	if kind == "":
		return
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	var draw: Material
	match kind:
		"petals":
			p.amount = 260
			p.lifetime = 9.0
			pm.emission_box_extents = Vector3(28, 8, 28)
			pm.direction = Vector3(1, -0.3, 0.4)
			pm.spread = 25.0
			pm.initial_velocity_min = 0.6
			pm.initial_velocity_max = 1.6
			pm.gravity = Vector3(0, -0.35, 0)
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 1.4
			pm.turbulence_noise_scale = 6.0
			pm.angular_velocity_min = -160.0
			pm.angular_velocity_max = 160.0
			pm.angle_min = 0.0
			pm.angle_max = 360.0
			pm.scale_min = 0.6
			pm.scale_max = 1.3
			var g := Gradient.new()
			g.set_color(0, Color(1.0, 0.86, 0.94, 0.0))
			g.add_point(0.1, Color(1.0, 0.82, 0.92, 0.95))
			g.add_point(0.85, Color(0.98, 0.9, 1.0, 0.9))
			g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
			var gt := GradientTexture1D.new()
			gt.gradient = g
			pm.color_ramp = gt
			var petal := StandardMaterial3D.new()
			petal.vertex_color_use_as_albedo = true
			petal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			petal.cull_mode = BaseMaterial3D.CULL_DISABLED
			petal.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			petal.albedo_texture = _petal_texture()
			petal.roughness = 0.6
			petal.emission_enabled = true
			petal.emission = Color("ff9ed0")
			petal.emission_energy_multiplier = 0.25
			draw = petal
			p.draw_pass_1 = _particle_quad(Vector2(0.09, 0.06), draw)
		"motes":
			p.amount = 220
			p.lifetime = 8.0
			pm.emission_box_extents = Vector3(30, 6, 30)
			pm.direction = Vector3.UP
			pm.spread = 20.0
			pm.initial_velocity_min = 0.3
			pm.initial_velocity_max = 1.0
			pm.gravity = Vector3(0, 0.12, 0)
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 0.6
			pm.scale_min = 0.5
			pm.scale_max = 1.4
			var g2 := Gradient.new()
			g2.set_color(0, Color(0.6, 0.9, 1.0, 0.0))
			g2.add_point(0.3, Color(0.75, 0.9, 1.0, 0.9))
			g2.set_color(g2.get_point_count() - 1, Color(0.85, 0.7, 1.0, 0.0))
			var gt2 := GradientTexture1D.new()
			gt2.gradient = g2
			pm.color_ramp = gt2
			var mm := _soft_mat()
			mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mm.albedo_color = Color(2.5, 2.5, 2.5)
			p.draw_pass_1 = _particle_quad(Vector2(0.12, 0.12), mm)
		"dust":
			p.amount = 400
			p.lifetime = 12.0
			pm.emission_box_extents = Vector3(24, 7, 24)
			pm.direction = Vector3.UP
			pm.spread = 180.0
			pm.initial_velocity_min = 0.02
			pm.initial_velocity_max = 0.15
			pm.gravity = Vector3(0, -0.01, 0)
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 0.25
			var g3 := Gradient.new()
			g3.set_color(0, Color(1, 1, 1, 0.0))
			g3.add_point(0.5, Color(0.9, 0.85, 1.0, 0.35))
			g3.set_color(g3.get_point_count() - 1, Color(1, 1, 1, 0.0))
			var gt3 := GradientTexture1D.new()
			gt3.gradient = g3
			pm.color_ramp = gt3
			var dm := _soft_mat()
			p.draw_pass_1 = _particle_quad(Vector2(0.05, 0.05), dm)
	p.process_material = pm
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 40, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.preprocess = p.lifetime * 0.8
	add_child(p)
	_particles = p


static func _petal_texture() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var u := (x - 15.5) / 15.5
			var v := (y - 15.5) / 15.5
			var d := u * u + pow(v * 1.6 - 0.25 * u * u, 2.0)
			var a := clampf((1.0 - d) * 3.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1 - 0.1 * absf(v), 1, a))
	return ImageTexture.create_from_image(img)


func _build_rain() -> void:
	var p := GPUParticles3D.new()
	p.amount = 4000
	p.lifetime = 1.1
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26, 0.5, 26)
	pm.direction = Vector3(0.12, -1, 0.05)
	pm.spread = 3.0
	pm.initial_velocity_min = 26.0
	pm.initial_velocity_max = 32.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	pm.color = Color(0.8, 0.85, 1.0, 0.32)
	pm.particle_flag_align_y = true
	p.process_material = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.albedo_texture = Vfx.glow_texture()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	p.draw_pass_1 = _particle_quad(Vector2(0.018, 0.7), m)
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 40, 60))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	p.visible = false
	add_child(p)
	_rain = p
	# rain stops at roofs and floors: a height map of the level that follows the camera
	_rain_collider = GPUParticlesCollisionHeightField3D.new()
	_rain_collider.size = Vector3(60, 60, 60)
	_rain_collider.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	_rain_collider.follow_camera_enabled = true
	_rain_collider.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	add_child(_rain_collider)
	_rain_audio = AudioStreamPlayer.new()
	_rain_audio.stream = _rain_loop()
	_rain_audio.bus = "SFX"
	_rain_audio.volume_db = -14.0
	add_child(_rain_audio)


static func _rain_loop() -> AudioStream:
	var s = Sfx.get_stream("rain_loop")
	if s is AudioStreamWAV:
		var w: AudioStreamWAV = s.duplicate()
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = w.data.size() / (4 if w.stereo else 2)
		return w
	return s


## Little glowing craft that loop round the skyline at different heights.
func _build_traffic() -> void:
	var t: Dictionary = cfg.get("traffic", {})
	var n := int(t.get("count", 0))
	if n <= 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_id)
	var r: Array = t.get("radius", [150, 300])
	var h: Array = t.get("height", [0, 60])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var cap := CapsuleMesh.new()
	cap.radius = 0.6
	cap.height = 4.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	cap.material = m
	mm.mesh = cap
	mm.instance_count = n
	for i in n:
		var col: Color = [Color(4.0, 3.2, 2.2), Color(1.6, 3.2, 4.2), Color(3.6, 1.6, 3.4)][rng.randi() % 3]
		mm.set_instance_color(i, col)
		_traffic_data.append([rng.randf_range(r[0], r[1]), rng.randf_range(h[0], h[1]), rng.randf() * TAU, rng.randf_range(0.02, 0.06) * (1 if rng.randf() < 0.5 else -1), rng.randf_range(-12, 12)])
	_traffic = MultiMeshInstance3D.new()
	_traffic.multimesh = mm
	_traffic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_traffic)


## Neon Vault: moving spotlights in the rafters, sweeping the hall like a show.
func _build_spotlights() -> void:
	var n := int(cfg.get("spotlights", 0))
	var b: Array = cfg.get("bounds", [[0, 0, 0], [0, 10, 0]])
	var top := float(b[1][1]) - 1.0
	var colors := [Color("ff4fd8"), Color("39e6ff"), Color("8a5cff")]
	for i in n:
		var s := SpotLight3D.new()
		var side := -1.0 if i % 2 == 0 else 1.0
		s.position = Vector3(side * float(b[1][0]) * 0.55, top, lerpf(float(b[0][2]) * 0.6, float(b[1][2]) * 0.6, float(i / 2) / maxf(1.0, n / 2 - 1)))
		s.light_color = colors[i % colors.size()]
		s.light_energy = 6.0
		s.spot_range = 30.0
		s.spot_angle = 9.0
		s.spot_angle_attenuation = 0.6
		s.light_volumetric_fog_energy = 3.0
		s.set_meta("phase", float(i) * 1.7)
		add_child(s)
		_spots.append(s)


## Neon Vault: a slowly turning holographic prism over the stage.
func _build_hologram() -> void:
	var at = cfg.get("hologram", null)
	if not at is Array:
		return
	_holo = Node3D.new()
	_holo.position = Vector3(at[0], at[1], at[2])
	add_child(_holo)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.5, 0.9, 1.6, 0.35)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var prism := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(3.0, 3.4, 3.0)
	prism.mesh = pm
	prism.material_override = m
	prism.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo.add_child(prism)
	for i in 2:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 2.6 + i * 0.8
		tm.outer_radius = 2.7 + i * 0.8
		tm.rings = 64
		ring.mesh = tm
		var rm: StandardMaterial3D = m.duplicate()
		rm.albedo_color = Color(1.6, 0.6, 1.5, 0.5) if i == 0 else Color(0.6, 1.4, 1.8, 0.4)
		ring.material_override = rm
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.set_meta("tilt", 18.0 + i * 14.0)
		_holo.add_child(ring)


## Surface wear: soft grime patches scattered over the walkable floors so big
## tiled areas stop looking freshly printed, plus puddles that appear in the rain
## (glossy, darker patches that pick up the reflections). Projected with decals,
## so they follow ramps and decks; placed by casting down onto the map.
func _build_wear() -> void:
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var b: Array = cfg.get("bounds", [])
	if b.size() < 2:
		return
	var lo := Vector3(b[0][0], b[0][1], b[0][2])
	var hi := Vector3(b[1][0], b[1][1], b[1][2])
	var space := get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_id)
	var outdoor: bool = cfg.get("outdoor", false)
	var grime := _wear_texture(false)
	var puddle := _wear_texture(true)
	var orm := _puddle_orm()
	var tint := Color("6a5f86") if outdoor else Color("05030c")
	var spots := 0
	var tries := 0
	var want_wear := 34 if outdoor else 26
	var want_puddles := 16 if outdoor else 0
	while spots < want_wear + want_puddles and tries < 600:
		tries += 1
		var x := rng.randf_range(lo.x, hi.x)
		var z := rng.randf_range(lo.z, hi.z)
		# mirror the map: place pairs at z and -z so neither side looks dirtier
		for mz in [z, -z]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, hi.y + 2.0, mz), Vector3(x, lo.y - 2.0, mz), 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty() or (hit.normal as Vector3).y < 0.97:
				continue
			var is_puddle := spots >= want_wear
			var d := Decal.new()
			var s := rng.randf_range(2.0, 4.5) if is_puddle else rng.randf_range(3.0, 7.5)
			d.size = Vector3(s, 0.6, s * rng.randf_range(0.6, 1.0))
			d.rotation.y = rng.randf() * TAU
			d.position = hit.position
			d.texture_albedo = puddle if is_puddle else grime
			d.modulate = Color("2a2438") if is_puddle else tint
			d.albedo_mix = 1.0
			if is_puddle:
				d.texture_orm = orm
				d.normal_fade = 0.5
			d.upper_fade = 0.3
			d.lower_fade = 0.3
			d.cull_mask = 1
			add_child(d)
			(_puddles if is_puddle else _wear).append(d)
			spots += 1
	_set_wet(_raining)


## Grime: a soft fbm blotch; puddle: a crisper rounded blob. Alpha carries the shape.
static func _wear_texture(is_puddle: bool) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 77 if is_puddle else 31
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_octaves = 2 if is_puddle else 5
	n.frequency = 0.008 if is_puddle else 0.02
	var size := 256
	# no mipmaps: the decal atlas makes its own, and a mipmapped Image renders blank here
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var u := (x - size * 0.5) / (size * 0.5)
			var v := (y - size * 0.5) / (size * 0.5)
			var r := sqrt(u * u + v * v)
			var nv := n.get_noise_2d(x, y) * 0.5 + 0.5
			var a: float
			if is_puddle:
				a = smoothstep(0.42, 0.6, nv + (1.0 - r) * 0.6 - 0.3)
			else:
				a = clampf((nv - 0.25) * 2.4, 0.0, 1.0) * pow(clampf(1.0 - r, 0.0, 1.0), 0.6) * 0.85
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Packed occlusion/roughness/metal for puddles: full occlusion, mirror smooth.
static func _puddle_orm() -> ImageTexture:
	var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
	img.fill(Color(1.0, 0.1, 0.0))
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ per frame
func _process(delta: float) -> void:
	_time += delta
	var cam := get_viewport().get_camera_3d()
	if cam:
		var c := cam.global_position
		if _particles:
			_particles.global_position = c + Vector3(0, 2.0, 0)
		if _rain:
			_rain.global_position = c + Vector3(0, 16.0, 0)
	if _traffic and _traffic.visible:
		var mm := _traffic.multimesh
		for i in _traffic_data.size():
			var d: Array = _traffic_data[i]
			var a: float = d[2] + _time * d[3]
			var pos := Vector3(cos(a) * d[0], d[1] + sin(a * 2.0 + d[4]) * 2.0, sin(a) * d[0])
			var tangent := Vector3(-sin(a), 0, cos(a)) * signf(d[3])
			var basis := Basis.looking_at(tangent, Vector3.UP).rotated(tangent.normalized(), 0.0)
			basis = basis * Basis(Vector3.RIGHT, PI / 2)
			mm.set_instance_transform(i, Transform3D(basis, pos))
	for s in _spots:
		if not s.visible:
			continue
		var ph: float = s.get_meta("phase")
		var tx := sin(_time * 0.35 + ph) * 22.0
		var tz := cos(_time * 0.27 + ph * 1.3) * 40.0
		s.look_at(Vector3(tx, 0, tz), Vector3.UP)
	if _holo and _holo.visible:
		_holo.rotation.y += delta * 0.4
		var i := 0
		for c in _holo.get_children():
			if c.has_meta("tilt"):
				c.rotation_degrees = Vector3(c.get_meta("tilt"), _time * (25.0 if i % 2 == 0 else -35.0), 0)
			i += 1
		_holo.position.y = float(cfg.hologram[1]) + sin(_time * 0.8) * 0.25
