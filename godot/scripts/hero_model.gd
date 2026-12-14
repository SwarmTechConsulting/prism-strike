class_name HeroModel
extends RefCounted
## Swaps a hero's placeholder body for a real model when one exists at
## res://art/heroes/<hero_id>.glb (or .gltf). The model is scaled to HEIGHT,
## stood on the ground, and turned to face -Z, which is Godot's forward.
## Animations are matched by name: idle, run or walk, and death if present.

const HEIGHT := 1.8
const FOLDER := "res://art/heroes/"

var root: Node3D
var anim: AnimationPlayer
var _idle := ""
var _run := ""
var _current := ""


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
	anim = _find_anim(model)
	if anim:
		for a in anim.get_animation_list():
			var n := String(a).to_lower()
			if _idle == "" and "idle" in n:
				_idle = a
			if _run == "" and ("run" in n or "walk" in n):
				_run = a
		for a in [_idle, _run]:
			if a != "":
				anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		play_for_speed(0.0)


## Picks idle or run from horizontal speed in metres per second.
func play_for_speed(speed: float) -> void:
	if anim == null:
		return
	var want := _run if speed > 0.8 and _run != "" else _idle
	if want != "" and want != _current:
		anim.play(want, 0.2)
		_current = want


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
