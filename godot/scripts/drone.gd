class_name WispDrone
extends Node3D
## Prism's Wisp Drone: hovers where it was deployed and fires at the nearest
## visible enemy for twelve seconds (numbers from the web prototype).

const LIFE := 12.0
const RANGE := 34.0
const CADENCE := 0.62
const DAMAGE := 12.0

var owner_c: Combatant
var game: Node
var life := LIFE
var fire_cd := 0.8
var _home := Vector3.ZERO
var _t := 0.0


func setup(p_game: Node, p_owner: Combatant, at: Vector3) -> void:
	game = p_game
	owner_c = p_owner
	_home = at
	position = at
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	core.mesh = sm
	var glow := Color(owner_c.hero.get("glow", "#ffffff"))
	var m := StandardMaterial3D.new()
	m.albedo_color = glow
	m.emission_enabled = true
	m.emission = glow
	m.emission_energy_multiplier = 3.0
	core.material_override = m
	add_child(core)
	var halo := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.38
	tm.outer_radius = 0.46
	halo.mesh = tm
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(owner_c.hero.get("color", "#ffffff"))
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.material_override = hm
	add_child(halo)


func _physics_process(delta: float) -> void:
	if game.state != "playing":
		return
	_t += delta
	life -= delta
	fire_cd -= delta
	rotation.y += delta * 2.0
	position.y = _home.y + sin(_t * 3.0) * 0.18
	if life <= 0.0:
		queue_free()
		return
	if fire_cd > 0.0:
		return
	var best: Combatant = null
	var best_d := RANGE
	for e in game.combatants:
		if not e.alive or e.team == owner_c.team:
			continue
		var d := global_position.distance_to(e.global_position)
		if d < best_d and game.has_line_of_sight(global_position, e.global_position + Vector3(0, 1.1, 0)):
			best = e
			best_d = d
	if best:
		fire_cd = CADENCE
		var aim := best.global_position + Vector3(0, 1.1, 0)
		game.spawn_tracer(global_position, aim, Color(owner_c.hero.get("glow", "#ffffff")))
		best.take_damage(DAMAGE, owner_c, false)
