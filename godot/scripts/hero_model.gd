class_name HeroModel
extends RefCounted
## Swaps a hero's placeholder body for a real model when one exists at
## res://art/heroes/<hero_id>.glb (or .gltf). The model is scaled to HEIGHT,
## stood on the ground, and turned to face -Z, which is Godot's forward.
## Animations are matched by name (Quaternius, Mixamo and Meshy names all work):
## idle, run or walk, shooting while idle or running, hit reaction, death and an
## emote. Locomotion picks itself from speed; one-shot clips (hit, death, emote)
## play over it and hand back when they finish.

const HEIGHT := 1.8
const FOLDER := "res://art/heroes/"

var root: Node3D
var anim: AnimationPlayer
var _idle := ""
var _run := ""
var _idle_shoot := ""
var _run_shoot := ""
var _hit := ""
var _death := ""
var _emote := ""
var _current := ""
var _lock_t := 0.0  # a one-shot clip owns the skeleton until this runs out
var _fire_t := 0.0  # recently fired: use the shooting variants of idle and run
var _dead := false
var _meshes: Array[GeometryInstance3D] = []
var _flash_mat: StandardMaterial3D
var _flash_tween: Tween


static func path_for(hero_id: String) -> String:
	for ext in ["glb", "gltf"]:
		var p := "%s%s.%s" % [FOLDER, hero_id, ext]
		if ResourceLoader.exists(p):
			return p
	return ""


## Returns null when the hero has no model yet, so the caller keeps its placeholder.
static func try_load(hero_id: String, yaw_offset_deg := 0.0) -> HeroModel:
	var p := path_for(hero_id)
	if p == "":
		return null
	var scene := load(p) as PackedScene
	if scene == null:
		push_warning("HeroModel: %s is not a scene" % p)
		return null
	var m := HeroModel.new()
	m._build(scene.instantiate(), yaw_offset_deg)
	return m


func _build(model: Node3D, yaw_offset_deg: float) -> void:
	root = Node3D.new()
	root.name = "HeroModel"
	root.add_child(model)
	var box := _bounds(model, Transform3D.IDENTITY)
	if box.size.y > 0.01:
		var s := HEIGHT / box.size.y
		model.scale = Vector3.ONE * s
		var centre := box.get_center()
		model.position = Vector3(-centre.x * s, -box.position.y * s, -centre.z * s)
	# Most generators export models facing +Z; turn them to face -Z.
	root.rotation_degrees.y = 180.0 + yaw_offset_deg
	_collect_meshes(model)
	_upgrade_materials()
	anim = _find_anim(model)
	if anim:
		var names: Array = Array(anim.get_animation_list())
		_idle = _pick(names, ["idle"], ["gun", "sword", "neutral", "shoot"])
		_run = _pick(names, ["run"], ["back", "left", "right", "shoot", "jump"])
		if _run == "":
			_run = _pick(names, ["walk"], [])
		_idle_shoot = _pick(names, ["idle_gun_shoot"], [])
		_run_shoot = _pick(names, ["run_shoot"], [])
		_hit = _pick(names, ["hitrecieve"], ["_2"])
		if _hit == "":
			_hit = _pick(names, ["hit"], [])
		_death = _pick(names, ["death"], [])
		_emote = _pick(names, ["wave"], [])
		if _emote == "":
			_emote = _pick(names, ["clapping"], [])
		for a in [_idle, _run, _idle_shoot, _run_shoot]:
			if a != "":
				anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		for a in [_hit, _death, _emote]:
			if a != "":
				anim.get_animation(a).loop_mode = Animation.LOOP_NONE
		play_for_speed(0.0)


## First clip whose lower-case name contains every word in `want` and none in `avoid`.
static func _pick(names: Array, want: Array, avoid: Array) -> String:
	for a in names:
		var n := String(a).to_lower()
		var ok := true
		for w in want:
			ok = ok and w in n
		for w in avoid:
			ok = ok and not w in n
		if ok:
			return a
	return ""


## Picks idle or run (or their shooting variants) from horizontal speed in m/s.
func play_for_speed(speed: float, delta := 0.0) -> void:
	_lock_t = maxf(0.0, _lock_t - delta)
	_fire_t = maxf(0.0, _fire_t - delta)
	if anim == null or _dead or _lock_t > 0.0:
		return
	var moving := speed > 0.8
	var want := _idle
	if moving and _run != "":
		want = _run_shoot if _fire_t > 0.0 and _run_shoot != "" else _run
	elif _fire_t > 0.0 and _idle_shoot != "":
		want = _idle_shoot
	if want != "" and want != _current:
		anim.play(want, 0.15)
		_current = want
	anim.speed_scale = clampf(speed / 6.0, 0.8, 1.5) if moving else 1.0


func on_fired() -> void:
	_fire_t = 0.5


## A short flinch and a white flash. The flinch is skipped while another one-shot plays.
func on_hit(heavy: bool) -> void:
	flash(Color(1, 1, 1), 0.6 if heavy else 0.38)
	if anim == null or _dead or _hit == "" or _lock_t > 0.0:
		return
	anim.play(_hit, 0.05)
	anim.speed_scale = 1.6
	_current = _hit
	_lock_t = 0.28


func play_death() -> void:
	_dead = true
	if anim and _death != "":
		anim.speed_scale = 1.25
		anim.play(_death, 0.08)
		_current = _death


func play_emote() -> bool:
	if anim == null or _emote == "":
		return false
	anim.speed_scale = 1.0
	anim.play(_emote, 0.2)
	_current = _emote
	_lock_t = anim.get_animation(_emote).length
	return true


func reset_alive() -> void:
	_dead = false
	_lock_t = 0.0
	_current = ""
	set_dissolve(0.0)
	play_for_speed(0.0)


## Additive colour flash over the whole model (hit flash, heal glow, spawn shimmer).
func flash(color: Color, strength: float, time := 0.16) -> void:
	if _meshes.is_empty():
		return
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		for m in _meshes:
			m.material_overlay = _flash_mat
	_flash_mat.albedo_color = Color(color, strength)
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = root.create_tween()
	_flash_tween.tween_property(_flash_mat, "albedo_color:a", 0.0, time)


## 0 = solid, 1 = gone. Fades a body out after its death clip.
## Team rim light over every mesh (see team_rim.gdshader); one material per team.
static var _rim_mats := {}


func set_team_rim(team_color: Color) -> void:
	var key := team_color.to_html()
	if not _rim_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://scripts/team_rim.gdshader")
		m.set_shader_parameter("team_color", team_color)
		_rim_mats[key] = m
	for mi in _meshes:
		mi.material_overlay = _rim_mats[key]


func set_dissolve(amount: float) -> void:
	for m in _meshes:
		m.transparency = amount


## PBR pass on the imported materials: a fine plastic grain and clear coat on the
## pearl armour, woven fabric on the undersuit, brushed metal on guns and trim,
## and a soft rim so heroes read against bright skies. Materials are shared by
## every copy of a hero, so each is upgraded once.
func _upgrade_materials() -> void:
	for mi in _meshes:
		if not (mi is MeshInstance3D) or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null or m.has_meta("ps_pbr"):
				continue
			m.set_meta("ps_pbr", true)
			var n := m.resource_name
			if n in ["PS_glow", "PS_visor"]:
				m.emission_energy_multiplier = maxf(m.emission_energy_multiplier, 2.5)
				continue
			if n == "PS_pearl":
				MaterialLibrary.apply(m, "pearl", 0.35, false)
				m.albedo_texture = null  # keep the pearl white; only the grain and sheen
				m.clearcoat_enabled = true
				m.clearcoat = 0.7
				m.clearcoat_roughness = 0.2
				m.roughness = 0.6
			elif n in ["PS_gun", "PS_trim"]:
				MaterialLibrary.apply(m, "metal", 0.3, false)
				m.metallic = maxf(m.metallic, 0.45)
				m.roughness = 0.9
			else:
				MaterialLibrary.apply(m, "suit", 0.12, false)
				m.normal_scale = 0.6
				m.roughness = 1.0
			m.rim_enabled = true
			m.rim = 0.25
			m.rim_tint = 0.6


func _collect_meshes(n: Node) -> void:
	if n is GeometryInstance3D:
		_meshes.append(n)
	for c in n.get_children():
		_collect_meshes(c)


static func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var a := _find_anim(c)
		if a:
			return a
	return null


static func _bounds(n: Node, xform: Transform3D) -> AABB:
	var t := xform
	if n is Node3D:
		t = xform * (n as Node3D).transform
	var box := AABB()
	var has := false
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		box = t * (n as MeshInstance3D).mesh.get_aabb()
		has = true
	for c in n.get_children():
		var cb := _bounds(c, t)
		if cb.size != Vector3.ZERO:
			box = cb if not has else box.merge(cb)
			has = true
	return box
