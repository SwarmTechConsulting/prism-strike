class_name SnareMine
extends Node3D
## Gearwork's Snare Mine: arms after one second, triggers on an enemy inside 3.4 m,
## bursts for 70 in 5 m and slows anyone caught for two seconds.

const ARM_TIME := 1.0
const TRIGGER := 3.4
const RADIUS := 5.0
const DAMAGE := 70.0
const LIFE := 30.0

var game: Node
var owner_c: Combatant
var arm_t := ARM_TIME
var life := LIFE
var _t := 0.0
var puppet := false  # online client copy: the host triggers it


func setup(p_game: Node, p_owner: Combatant, at: Vector3) -> void:
	game = p_game
	owner_c = p_owner
	position = Vector3(at.x, 0.12, at.z)
	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.36
	cm.bottom_radius = 0.42
	cm.height = 0.16
	mesh.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(owner_c.hero.get("color", "#ffffff"))
	m.metallic = 0.6
	m.roughness = 0.3
	mesh.material_override = m
	add_child(mesh)
	var light := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.08
	sm.height = 0.16
	light.mesh = sm
	light.position.y = 0.12
	var lm := StandardMaterial3D.new()
	var glow := Color(owner_c.hero.get("glow", "#ffffff"))
	lm.albedo_color = glow
	lm.emission_enabled = true
	lm.emission = glow
	lm.emission_energy_multiplier = 5.0
	light.material_override = lm
	add_child(light)


func _physics_process(delta: float) -> void:
	if game.state != "playing":
		return
	_t += delta
	arm_t -= delta
	life -= delta
	rotation.y += delta * 1.5
	if life <= 0.0:
		queue_free()
		return
	if arm_t > 0.0 or puppet:
		if arm_t > 0.0 and arm_t - delta <= 0.0:
			game.play_sfx("countdown", global_position, -14.0)
		return
	for e in game.enemies_of(owner_c):
		if e.global_position.distance_to(global_position) < TRIGGER:
			game.explode(global_position + Vector3(0, 0.3, 0), RADIUS, DAMAGE, owner_c, 2.0)
			queue_free()
			return
