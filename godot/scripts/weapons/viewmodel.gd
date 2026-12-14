class_name Viewmodel
extends Node3D
## The player's first-person weapon and arms. Each hero gets their own gun, built
## from simple shapes in the same pearl, suit-colour and glow scheme as their
## third-person model. Everything moves procedurally: sway with the mouse, bob
## with steps, a sprint pose, aim-down-sights, a recoil spring, per-weapon
## mechanics (pump, rail charge, spinning drum, floating crystal), a reload
## animation timed to the weapon's reload, and an equip raise after spawning.
##
## The parts draw with viewmodel.gdshader: a fixed field of view and a depth pull
## toward the near plane, so the gun never clips into walls.

const SHADER := preload("res://scripts/weapons/viewmodel.gdshader")
const FX_SHADER := preload("res://scripts/weapons/viewmodel_fx.gdshader")
const VM_FOV := 70.0
const PEARL := Color("f4f1fb")
const GLOVE := Color("2a2838")
const GUNMETAL := Color("2b2d3c")
const GRAPHITE := Color("464a5e")

var player: Node3D  # Player
var feel: Dictionary
var style := ""
var suit := Color.WHITE
var glow := Color.WHITE

var rig: Node3D  # everything; sway, bob and recoil move this
var guns: Array[Node3D] = []
var muzzles: Array[Node3D] = []
var flashes: Array[MeshInstance3D] = []
var mags: Array[Node3D] = []  # parts that leave during a reload
var _mag_rest: Array[Transform3D] = []
var pump: Node3D  # Bulwark's sliding fore-grip
var drum: Node3D  # Gearwork's rivet drum
var crystal: Node3D  # Cinder's floating focus crystal
var coils: Array[ShaderMaterial] = []  # Prism's rail coils, glow with charge
var _glow_mats: Array[ShaderMaterial] = []

var _rest := Vector3(0.16, -0.17, -0.34)
var _ads := Vector3(0.0, -0.105, -0.28)
var _kick_pos := Vector3.ZERO
var _kick_vel := Vector3.ZERO
var _kick_rot := Vector3.ZERO
var _kick_rot_vel := Vector3.ZERO
var _sway := Vector2.ZERO
var _look := Vector2.ZERO
var _bob_t := 0.0
var _bob_amt := 0.0
var _sprint_k := 0.0
var _ads_k := 0.0
var _crouch_k := 0.0
var _land_dip := 0.0
var _flash_t := 0.0
var _reload_t := 0.0
var _reload_len := 1.0
var _reload_cues: Array = []
var _equip_t := 0.0
var _mech_t := 0.0
var _mech_len := 0.0
var _charge := 1.0
var _next_muzzle := 0
var _time := 0.0
var _fx_tex: Texture2D


func setup(p: Node3D, hero: Dictionary, p_feel: Dictionary) -> void:
	player = p
	feel = p_feel
	style = feel.get("model", "scattergun")
	suit = Color(hero.get("color", "#ffffff"))
	glow = Color(hero.get("glow", "#ffffff"))
	name = "Viewmodel"
	rig = Node3D.new()
	add_child(rig)
	_fx_tex = _flash_texture()
	match style:
		"scattergun": _build_scattergun()
		"twin_vectors": _build_twin()
		"longview_rail": _build_rail()
		"ember_lance": _build_lance()
		"caduceus": _build_caduceus()
		"rivet_driver": _build_rivet()
		_: _build_scattergun()
	rig.scale = Vector3.ONE * 0.72
	_rest += Vector3(0.02, -0.015, -0.1)
	_ads += Vector3(0.0, 0.0, -0.07)
	for m in mags:
		_mag_rest.append(m.transform)
	equip()


# ------------------------------------------------------------------ events
func equip() -> void:
	_equip_t = 0.45
	_reload_t = 0.0
	_charge = 1.0
	for i in mags.size():
		mags[i].transform = _mag_rest[i]
		mags[i].visible = true


func on_fire(aiming: bool) -> void:
	var k := float(feel.get("kick", 0.04)) * (0.55 if aiming else 1.0)
	_kick_vel += Vector3(randf_range(-0.15, 0.15) * k, k * 0.6, k * 9.0)
	_kick_rot_vel += Vector3(k * 55.0, randf_range(-1.0, 1.0) * k * 18.0, randf_range(-1.0, 1.0) * k * 30.0)
	_flash_t = 0.055 if style != "longview_rail" else 0.08
	if flashes.size() > 0:
		var f := flashes[_next_muzzle % flashes.size()]
		f.rotation.z = randf() * TAU
		f.scale = Vector3.ONE * randf_range(0.85, 1.15) * float(feel.get("flash", 1.0))
	if guns.size() > 1:
		_next_muzzle = (_next_muzzle + 1) % guns.size()
	match feel.get("mech", ""):
		"pump":
			_mech_t = 0.0
			_mech_len = 0.5
		"rail_charge":
			_charge = 0.0
	if drum:
		drum.rotation.z += TAU / 10.0


func on_reload(seconds: float) -> void:
	_reload_len = maxf(0.3, seconds)
	_reload_t = 0.0
	match feel.get("reload_style", ""):
		"shells":
			_reload_cues = [[0.2, "shell_in"], [0.4, "shell_in"], [0.6, "shell_in"], [0.85, "pump"]]
		"cell", "crystal":
			_reload_cues = [[0.22, "mag_out"], [0.62, "mag_in"], [0.82, "rail_charge" if style == "longview_rail" else "reload_end"]]
		_:
			_reload_cues = [[0.2, "mag_out"], [0.62, "mag_in"], [0.82, "reload_end"]]


func cancel_reload() -> void:
	_reload_t = 0.0
	_reload_len = 1.0
	_reload_cues.clear()
	for i in mags.size():
		mags[i].transform = _mag_rest[i]
		mags[i].visible = true


func on_land(speed: float) -> void:
	_land_dip = clampf(speed / 14.0, 0.0, 1.0) * 0.05


## Where the current muzzle appears on screen, as a world point one metre ahead,
## so tracers leave the barrel the player sees.
func muzzle_world(cam: Camera3D) -> Vector3:
	if muzzles.is_empty():
		return cam.global_position - cam.global_transform.basis.z
	var m := muzzles[_next_muzzle % muzzles.size()]
	var local := cam.global_transform.affine_inverse() * m.global_position
	if local.z > -0.01:
		return cam.global_position - cam.global_transform.basis.z
	# project with the viewmodel's field of view, then unproject with the camera's
	var f_vm := 1.0 / tan(deg_to_rad(VM_FOV) * 0.5)
	var f_cam := 1.0 / tan(deg_to_rad(cam.fov) * 0.5)
	var s := f_vm / f_cam
	var dir := Vector3(local.x * s / -local.z, local.y * s / -local.z, -1.0).normalized()
	return cam.global_transform * (dir * 0.9)


# ------------------------------------------------------------------ per frame
## `look` is this frame's mouse movement in pixels.
func update(delta: float, look: Vector2, flat_speed: float, on_floor: bool, sprinting: bool, aiming: bool, crouching: bool, reloading: bool, scoped: bool) -> void:
	_time += delta
	visible = not scoped
	_look = _look.lerp(look, 1.0 - exp(-20.0 * delta))
	_sway = _sway.lerp(Vector2(clampf(-_look.x * 0.0009, -0.05, 0.05), clampf(_look.y * 0.0009, -0.04, 0.04)), 1.0 - exp(-10.0 * delta))
	var moving := on_floor and flat_speed > 0.5
	_bob_amt = lerpf(_bob_amt, clampf(flat_speed / 7.0, 0.0, 1.4) if moving else 0.0, 1.0 - exp(-8.0 * delta))
	_bob_t += delta * (11.0 if sprinting else 8.5) * (1.0 if moving else 0.3)
	_sprint_k = lerpf(_sprint_k, 1.0 if sprinting and not reloading else 0.0, 1.0 - exp(-10.0 * delta))
	_ads_k = lerpf(_ads_k, 1.0 if aiming and not sprinting else 0.0, 1.0 - exp(-16.0 * delta))
	_crouch_k = lerpf(_crouch_k, 1.0 if crouching else 0.0, 1.0 - exp(-10.0 * delta))
	_land_dip = move_toward(_land_dip, 0.0, delta * 0.25)

	# recoil spring: kicks back, then settles
	_kick_vel += (-_kick_pos * 260.0 - _kick_vel * 22.0) * delta
	_kick_pos += _kick_vel * delta
	_kick_rot_vel += (-_kick_rot * 240.0 - _kick_rot_vel * 20.0) * delta
	_kick_rot += _kick_rot_vel * delta

	var ads_scale := 1.0 - _ads_k * 0.75
	var bob := Vector3(sin(_bob_t) * 0.012, -absf(cos(_bob_t)) * 0.010, 0.0) * _bob_amt * ads_scale
	var breathe := Vector3(sin(_time * 1.3) * 0.0015, sin(_time * 1.7) * 0.002, 0.0) * ads_scale
	var pos := _rest.lerp(_ads if guns.size() == 1 else _rest * Vector3(0.75, 0.85, 0.95), _ads_k)
	pos += bob + breathe + Vector3(_sway.x, _sway.y, 0.0) * ads_scale
	pos += Vector3(-0.02, -0.03, 0.02) * _sprint_k + Vector3(-0.01, 0.012, 0.0) * _crouch_k
	pos += Vector3(0, -_land_dip, 0) + Vector3(0, 0, _kick_pos.z) + Vector3(_kick_pos.x, _kick_pos.y, 0) * 0.3
	var rot := Vector3(_kick_rot.x, _kick_rot.y, _kick_rot.z) * Vector3(1, 1, 1)
	rot += Vector3(-14.0, 32.0, 10.0) * _sprint_k + Vector3(0, 0, -4.0) * _crouch_k
	rot += Vector3(_sway.y * 120.0, _sway.x * 160.0, _sway.x * 120.0) * ads_scale

	# equip: rises in from below
	if _equip_t > 0.0:
		_equip_t = maxf(0.0, _equip_t - delta)
		var e := ease(_equip_t / 0.45, 2.0)
		pos += Vector3(0, -0.22 * e, 0.05 * e)
		rot += Vector3(-40.0 * e, 0, 12.0 * e)

	# reload: tilt the gun, pull the mag down and away, seat it, settle back
	if reloading:
		_reload_t += delta
		var k := clampf(_reload_t / _reload_len, 0.0, 1.0)
		var tilt := sin(clampf(k / 0.92, 0.0, 1.0) * PI)
		rot += Vector3(12.0, -8.0, 28.0) * tilt
		pos += Vector3(-0.03, -0.03, 0.02) * tilt
		_animate_mags(k)
		while not _reload_cues.is_empty() and k >= float(_reload_cues[0][0]):
			Audio.sfx2d(_reload_cues[0][1], -4.0, randf_range(0.97, 1.03))
			_reload_cues.pop_front()
	elif _reload_t > 0.0:
		cancel_reload()

	rig.position = pos
	rig.rotation_degrees = rot
	_update_mechanics(delta)
	_update_flash(delta)


func _animate_mags(k: float) -> void:
	for i in mags.size():
		var rest: Transform3D = _mag_rest[i]
		var m := mags[i]
		var out := 0.0
		if k < 0.25:
			out = 0.0
		elif k < 0.45:
			out = (k - 0.25) / 0.2
		elif k < 0.6:
			out = 1.0
		elif k < 0.75:
			out = 1.0 - (k - 0.6) / 0.15
		m.visible = out < 0.98
		m.transform = rest.translated_local(Vector3(0, -0.22 * out, 0.06 * out))
		if feel.get("reload_style", "") == "crystal":
			m.visible = true
			m.scale = Vector3.ONE * maxf(0.05, 1.0 - out)


func _update_mechanics(delta: float) -> void:
	if pump and _mech_len > 0.0:
		_mech_t += delta
		var k := clampf((_mech_t - 0.12) / (_mech_len - 0.12), 0.0, 1.0)
		pump.position.z = -0.30 + sin(k * PI) * 0.09
		if _mech_t - delta < 0.2 and _mech_t >= 0.2:
			Audio.sfx2d("pump", -5.0, randf_range(0.97, 1.03))
		if _mech_t >= _mech_len:
			_mech_len = 0.0
	if not coils.is_empty():
		var cd := float(player.weapon.get("cooldown", 1.0))
		var was := _charge
		_charge = minf(1.0, _charge + delta / maxf(0.2, cd))
		if was < 0.55 and _charge >= 0.55:
			Audio.sfx2d("rail_charge", -12.0)
		for i in coils.size():
			var lit := clampf(_charge * coils.size() - i, 0.0, 1.0)
			coils[i].set_shader_parameter("emission_energy", 0.3 + lit * 5.0)
	if drum:
		drum.rotation.z = lerp_angle(drum.rotation.z, snappedf(drum.rotation.z, TAU / 10.0), 1.0 - exp(-12.0 * delta))
	if crystal:
		crystal.rotation.y += delta * 2.2
		crystal.position.y = 0.035 + sin(_time * 3.0) * 0.006
	var pulse := 2.2 + sin(_time * 4.0) * 0.4
	for m in _glow_mats:
		m.set_shader_parameter("emission_energy", pulse)


func _update_flash(delta: float) -> void:
	_flash_t = maxf(0.0, _flash_t - delta)
	for i in flashes.size():
		var on := _flash_t > 0.0 and i == (_next_muzzle - 1 + flashes.size()) % flashes.size() if flashes.size() > 1 else _flash_t > 0.0
		flashes[i].visible = on


# ------------------------------------------------------------------ materials
func _mat(color: Color, rough := 0.5, metal := 0.0, em := 0.0, coat := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("metallic", metal)
	m.set_shader_parameter("vm_fov", VM_FOV)
	m.set_shader_parameter("clearcoat_amount", coat)
	if em > 0.0:
		m.set_shader_parameter("emission", color)
		m.set_shader_parameter("emission_energy", em)
	var detail := MaterialLibrary.detail_normal()
	if detail:
		m.set_shader_parameter("detail_normal", detail)
		m.set_shader_parameter("detail_strength", 0.35 if metal > 0.3 else 0.2)
	return m


func _pearl() -> ShaderMaterial:
	return _mat(PEARL, 0.28, 0.05, 0.0, 0.6)


func _gunmetal() -> ShaderMaterial:
	return _mat(GUNMETAL, 0.38, 0.65)


func _graphite() -> ShaderMaterial:
	return _mat(GRAPHITE, 0.45, 0.5)


func _glow() -> ShaderMaterial:
	var m := _mat(glow, 0.3, 0.0, 2.4)
	_glow_mats.append(m)
	return m


# ------------------------------------------------------------------ shape helpers
func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(parent, b, pos, mat, rot)


func _cyl(parent: Node3D, r_top: float, r_bot: float, length: float, pos: Vector3, mat: Material, rot := Vector3(90, 0, 0), sides := 16) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = length
	c.radial_segments = sides
	c.rings = 1
	return _add(parent, c, pos, mat, rot)


func _ring(parent: Node3D, r: float, thick: float, pos: Vector3, mat: Material, rot := Vector3(90, 0, 0)) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r - thick
	t.outer_radius = r
	t.rings = 24
	t.ring_segments = 8
	return _add(parent, t, pos, mat, rot)


func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2.0
	parent.add_child(mi)
	return mi


## A capsule-ish limb between two points (sleeve), in `parent` space.
func _limb(parent: Node3D, from: Vector3, to: Vector3, r_from: float, r_to: float, mat: Material) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_to
	c.bottom_radius = r_from
	c.height = from.distance_to(to)
	c.radial_segments = 14
	var mi := _add(parent, c, (from + to) * 0.5, mat, Vector3.ZERO)
	var up := (to - from).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.basis = Basis(side, up, side.cross(up))
	return mi


## Gloved hand gripping at `at`, with a pearl gauntlet and suit sleeve running back to `elbow`.
func _arm(parent: Node3D, at: Vector3, elbow: Vector3, left := false) -> void:
	var glove := _mat(GLOVE, 0.75, 0.0)
	var dir := (elbow - at).normalized()
	_box(parent, Vector3(0.055, 0.075, 0.09), at + Vector3(0, -0.01, 0.0), glove, Vector3(0, 0, 0))
	_box(parent, Vector3(0.05, 0.03, 0.05), at + Vector3(-0.025 if not left else 0.025, 0.02, -0.03), glove)  # thumb over the grip
	var wrist := at + dir * 0.07
	var cuff := at + dir * 0.2
	_limb(parent, wrist, cuff, 0.036, 0.042, _pearl())
	_limb(parent, cuff - dir * 0.01, elbow, 0.04, 0.05, _mat(suit, 0.6, 0.0))
	var band := _ring(parent, 0.044, 0.008, cuff, _glow(), Vector3.ZERO)
	band.basis = Basis(dir.cross(Vector3.UP).normalized(), dir, dir.cross(Vector3.UP).normalized().cross(dir)).orthonormalized()


func _gun_root(pos: Vector3) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	rig.add_child(g)
	guns.append(g)
	return g


func _muzzle(gun: Node3D, pos: Vector3) -> void:
	var m := Node3D.new()
	m.position = pos
	gun.add_child(m)
	muzzles.append(m)
	# star flash: three crossed quads along the barrel plus a front-facing disc
	var flash := MeshInstance3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = FX_SHADER
	mat.set_shader_parameter("tex", _fx_tex)
	mat.set_shader_parameter("color", Color(glow.lightened(0.55), 1.0))
	mat.set_shader_parameter("energy", 5.0)
	mat.set_shader_parameter("vm_fov", VM_FOV)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in [0.0, 60.0, 120.0]:
		var r := Basis(Vector3.FORWARD, deg_to_rad(a))
		_quad(st, r * Vector3(-0.05, 0, 0.0), r * Vector3(0.05, 0, 0.0), r * Vector3(0.03, 0, -0.16), r * Vector3(-0.03, 0, -0.16))
	_quad(st, Vector3(-0.06, -0.06, -0.01), Vector3(0.06, -0.06, -0.01), Vector3(0.06, 0.06, -0.01), Vector3(-0.06, 0.06, -0.01))
	flash.mesh = st.commit()
	flash.material_override = mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.visible = false
	flash.extra_cull_margin = 2.0
	m.add_child(flash)
	flashes.append(flash)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [[a, Vector2(0, 1)], [b, Vector2(1, 1)], [c, Vector2(1, 0)], [a, Vector2(0, 1)], [c, Vector2(1, 0)], [d, Vector2(0, 0)]]:
		st.set_uv(v[1])
		st.add_vertex(v[0])


static func _flash_texture() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := Vector2(x - 31.5, y - 31.5) / 31.5
			var r := p.length()
			var star := pow(maxf(0.0, 1.0 - absf(p.x * p.y) * 9.0), 3.0) * maxf(0.0, 1.0 - r)
			var a := clampf(pow(maxf(0.0, 1.0 - r), 2.2) + star * 0.8, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ guns
## Bulwark's Breach Scattergun: chunky pump-action with a wide double barrel.
func _build_scattergun() -> void:
	var g := _gun_root(Vector3.ZERO)
	_box(g, Vector3(0.085, 0.1, 0.30), Vector3(0, 0.03, -0.10), _pearl())
	_box(g, Vector3(0.09, 0.03, 0.26), Vector3(0, 0.085, -0.10), _graphite())
	_cyl(g, 0.026, 0.026, 0.46, Vector3(0, 0.05, -0.42), _gunmetal())
	_cyl(g, 0.02, 0.02, 0.40, Vector3(0, 0.0, -0.40), _gunmetal())
	_ring(g, 0.032, 0.008, Vector3(0, 0.05, -0.64), _glow())
	_box(g, Vector3(0.092, 0.012, 0.18), Vector3(0, 0.03, -0.12), _glow())
	_box(g, Vector3(0.06, 0.12, 0.07), Vector3(0, -0.06, 0.0), _graphite(), Vector3(-15, 0, 0))  # grip
	_box(g, Vector3(0.07, 0.08, 0.1), Vector3(0, 0.0, 0.08), _pearl(), Vector3(-8, 0, 0))  # stock
	pump = Node3D.new()
	pump.position = Vector3(0, 0, -0.30)
	g.add_child(pump)
	_box(pump, Vector3(0.07, 0.06, 0.14), Vector3(0, -0.005, 0), _pearl())
	for i in 3:
		_box(pump, Vector3(0.074, 0.008, 0.012), Vector3(0, -0.005, -0.04 + i * 0.04), _graphite())
	mags.append(_box(g, Vector3(0.03, 0.03, 0.06), Vector3(0, -0.03, -0.16), _mat(Color("ff9a3c"), 0.4, 0.3, 1.2)))  # shell going in
	_muzzle(g, Vector3(0, 0.05, -0.66))
	_arm(rig, Vector3(0, -0.07, 0.01), Vector3(0.12, -0.22, 0.42))
	_arm(pump, Vector3(0, -0.045, 0.0), Vector3(-0.2, -0.2, 0.25), true)
	_rest = Vector3(0.15, -0.16, -0.36)
	_ads = Vector3(0.0, -0.115, -0.30)


## Nova's Twin Vectors: two compact SMGs, one per hand, firing alternately.
func _build_twin() -> void:
	for side in [1.0, -1.0]:
		var g := _gun_root(Vector3(0.0 if side > 0 else -0.30, 0, 0))
		_box(g, Vector3(0.055, 0.08, 0.24), Vector3(0, 0.03, -0.08), _pearl())
		_box(g, Vector3(0.058, 0.012, 0.18), Vector3(0, 0.07, -0.08), _graphite())
		_box(g, Vector3(0.06, 0.03, 0.02), Vector3(0, 0.03, -0.15), _glow())
		_cyl(g, 0.014, 0.016, 0.12, Vector3(0, 0.035, -0.25), _gunmetal())
		_box(g, Vector3(0.045, 0.1, 0.05), Vector3(0, -0.05, 0.0), _graphite(), Vector3(-12, 0, 0))
		mags.append(_box(g, Vector3(0.035, 0.13, 0.04), Vector3(0, -0.06, -0.12), _gunmetal()))
		_box(g, Vector3(0.008, 0.05, 0.1), Vector3(0.03 * side, 0.03, -0.06), _glow())
		_muzzle(g, Vector3(0, 0.035, -0.32))
		_arm(g, Vector3(0, -0.06, 0.01), Vector3(0.1 * side, -0.2, 0.4), side < 0)
	_rest = Vector3(0.15, -0.17, -0.34)


## Prism's Longview Rail: long twin-rail rifle with a scope and charge coils.
func _build_rail() -> void:
	var g := _gun_root(Vector3.ZERO)
	_box(g, Vector3(0.07, 0.09, 0.36), Vector3(0, 0.03, -0.08), _pearl())
	_box(g, Vector3(0.016, 0.02, 0.62), Vector3(0, 0.065, -0.48), _gunmetal())
	_box(g, Vector3(0.016, 0.02, 0.62), Vector3(0, -0.005, -0.48), _gunmetal())
	for i in 5:
		var m := _mat(glow, 0.3, 0.0, 3.0)
		coils.append(m)
		_ring(g, 0.05, 0.01, Vector3(0, 0.03, -0.30 - i * 0.1), m)
	_cyl(g, 0.026, 0.026, 0.2, Vector3(0, 0.125, -0.08), _graphite())
	_ring(g, 0.03, 0.008, Vector3(0, 0.125, -0.18), _glow())
	_box(g, Vector3(0.02, 0.04, 0.03), Vector3(0, 0.09, -0.08), _graphite())
	_box(g, Vector3(0.05, 0.12, 0.06), Vector3(0, -0.06, 0.02), _graphite(), Vector3(-15, 0, 0))
	_box(g, Vector3(0.06, 0.1, 0.2), Vector3(0, 0.0, 0.16), _pearl(), Vector3(-6, 0, 0))
	mags.append(_box(g, Vector3(0.04, 0.05, 0.09), Vector3(0, -0.035, -0.12), _mat(glow, 0.3, 0.0, 2.5)))
	_muzzle(g, Vector3(0, 0.03, -0.80))
	_arm(rig, Vector3(0, -0.07, 0.03), Vector3(0.12, -0.22, 0.42))
	_arm(rig, Vector3(0, -0.02, -0.26), Vector3(-0.2, -0.2, 0.12), true)
	_rest = Vector3(0.14, -0.16, -0.38)
	_ads = Vector3(0.0, -0.12, -0.32)


## Cinder's Ember Lance: a pearl casting gauntlet with a floating ember crystal.
func _build_lance() -> void:
	var g := _gun_root(Vector3.ZERO)
	_cyl(g, 0.04, 0.05, 0.22, Vector3(0, 0.02, -0.08), _pearl())
	for i in 3:
		var a := deg_to_rad(90.0 + i * 120.0)
		var o := Vector3(cos(a) * 0.04, sin(a) * 0.04 + 0.02, -0.23)
		_box(g, Vector3(0.014, 0.014, 0.12), o, _graphite(), Vector3(-sin(a) * 10.0, cos(a) * 10.0, 0))
	_ring(g, 0.052, 0.01, Vector3(0, 0.02, -0.18), _glow())
	crystal = Node3D.new()
	crystal.position = Vector3(0, 0.035, -0.31)
	g.add_child(crystal)
	var gem := _cyl(crystal, 0.0, 0.03, 0.08, Vector3(0, 0, 0), _mat(glow.lightened(0.2), 0.1, 0.0, 4.0), Vector3(90, 0, 0), 6)
	_cyl(crystal, 0.03, 0.0, 0.04, Vector3(0, 0, 0.06), gem.material_override, Vector3(90, 0, 0), 6)
	mags.append(crystal)
	_box(g, Vector3(0.05, 0.11, 0.05), Vector3(0, -0.055, 0.02), _graphite(), Vector3(-10, 0, 0))
	_muzzle(g, Vector3(0, 0.035, -0.37))
	_arm(rig, Vector3(0, -0.06, 0.03), Vector3(0.12, -0.22, 0.42))
	_rest = Vector3(0.15, -0.16, -0.34)
	_ads = Vector3(0.02, -0.11, -0.30)


## Aegis's Caduceus Sidearm: sleek pistol with a glowing halo round the barrel.
func _build_caduceus() -> void:
	var g := _gun_root(Vector3.ZERO)
	_box(g, Vector3(0.045, 0.055, 0.2), Vector3(0, 0.04, -0.08), _pearl())
	_box(g, Vector3(0.04, 0.03, 0.16), Vector3(0, 0.0, -0.07), _graphite())
	_box(g, Vector3(0.047, 0.008, 0.14), Vector3(0, 0.07, -0.08), _glow())
	_ring(g, 0.04, 0.007, Vector3(0, 0.04, -0.2), _glow())
	_cyl(g, 0.012, 0.012, 0.06, Vector3(0, 0.04, -0.2), _gunmetal())
	_box(g, Vector3(0.04, 0.11, 0.05), Vector3(0, -0.05, 0.0), _graphite(), Vector3(-14, 0, 0))
	mags.append(_box(g, Vector3(0.03, 0.1, 0.035), Vector3(0, -0.06, 0.0), _gunmetal(), Vector3(-14, 0, 0)))
	_muzzle(g, Vector3(0, 0.04, -0.24))
	_arm(rig, Vector3(0, -0.06, 0.02), Vector3(0.12, -0.22, 0.42))
	_arm(rig, Vector3(-0.025, -0.08, 0.0), Vector3(-0.18, -0.22, 0.3), true)
	_rest = Vector3(0.13, -0.15, -0.32)
	_ads = Vector3(0.0, -0.1, -0.26)


## Gearwork's Rivet Driver: industrial nail-gun with a side drum that clicks round.
func _build_rivet() -> void:
	var g := _gun_root(Vector3.ZERO)
	_box(g, Vector3(0.09, 0.11, 0.3), Vector3(0, 0.03, -0.1), _mat(Color("e9e4f2"), 0.45, 0.2))
	_box(g, Vector3(0.05, 0.05, 0.16), Vector3(0, 0.03, -0.31), _gunmetal())
	_box(g, Vector3(0.06, 0.06, 0.03), Vector3(0, 0.03, -0.39), _graphite())
	_box(g, Vector3(0.095, 0.02, 0.12), Vector3(0, 0.09, -0.06), _mat(suit, 0.5, 0.2))
	_box(g, Vector3(0.096, 0.012, 0.2), Vector3(0, -0.015, -0.1), _glow())
	drum = Node3D.new()
	drum.position = Vector3(-0.07, 0.01, -0.12)
	g.add_child(drum)
	_cyl(drum, 0.06, 0.06, 0.04, Vector3.ZERO, _gunmetal(), Vector3(0, 0, 90))
	for i in 10:
		var a := TAU * i / 10.0
		_box(drum, Vector3(0.045, 0.012, 0.012), Vector3(0, cos(a) * 0.045, sin(a) * 0.045), _mat(Color("c9a46a"), 0.35, 0.8))
	mags.append(drum)
	_box(g, Vector3(0.055, 0.12, 0.06), Vector3(0, -0.07, 0.01), _graphite(), Vector3(-12, 0, 0))
	_muzzle(g, Vector3(0, 0.03, -0.41))
	_arm(rig, Vector3(0, -0.075, 0.02), Vector3(0.12, -0.22, 0.42))
	_arm(rig, Vector3(0, -0.02, -0.24), Vector3(-0.2, -0.2, 0.12), true)
	_rest = Vector3(0.15, -0.16, -0.34)
	_ads = Vector3(0.0, -0.11, -0.29)
