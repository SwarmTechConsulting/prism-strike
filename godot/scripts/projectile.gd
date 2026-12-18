class_name Projectile
extends Node3D
## Slow projectiles: Cinder's homing Seeker Orb and the Meteor Chorus meteors.
## Bursts on contact with the world, an enemy, or when its life runs out.

var game: Node
var owner_c: Combatant
var vel := Vector3.ZERO
var damage := 50.0
var radius := 4.5
var homing := false
var gravity := 0.0
var life := 6.0
var source := "ability"  # Seeker Orb is an ability, meteors are an ultimate
var cap_group := ""  # Meteor Chorus: one id per cast, so a target is hit by at most cap_hits meteors
var cap_hits := 0
var puppet := false  # online client copy: flies, but the host decides where it bursts


func setup(p_game: Node, p_owner: Combatant, at: Vector3, p_vel: Vector3, p_damage: float, p_radius: float, p_homing: bool, p_gravity: float, size := 0.3) -> void:
	game = p_game
	owner_c = p_owner
	position = at
	vel = p_vel
	damage = p_damage
	radius = p_radius
	homing = p_homing
	gravity = p_gravity
	var mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	mesh.mesh = sm
	var c := Color(owner_c.hero.get("color", "#ffffff"))
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 4.0
	mesh.material_override = m
	add_child(mesh)
	if game.fx_enabled:
		Vfx.projectile_trail(self, c, size)


func _physics_process(delta: float) -> void:
	if game.state != "playing":
		return
	life -= delta
	if homing:
		var best: Combatant = null
		var best_d := 26.0
		for e in game.enemies_of(owner_c):
			var d := global_position.distance_to(e.global_position)
			if d < best_d:
				best = e
				best_d = d
		if best and best == game.player and game.hud:
			game.hud.threat("SEEKER ORB", global_position)
		if best:
			var steer := (best.global_position + Vector3(0, 1, 0) - global_position).normalized() * 30.0
			vel = vel.lerp(steer, minf(1.0, delta * 2.2))
	vel.y -= gravity * delta
	var next := global_position + vel * delta
	if puppet:
		global_position = next
		if life <= -2.0:
			queue_free()  # the host's despawn normally arrives long before this
		return
	var q := PhysicsRayQueryParameters3D.create(global_position, next, Combatant.WORLD_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_burst(hit.position)
		return
	global_position = next
	for e in game.enemies_of(owner_c):
		if (e.global_position + Vector3(0, 0.9, 0)).distance_to(global_position) < 1.3:
			_burst(global_position)
			return
	if life <= 0.0 or global_position.y < -5.0:
		_burst(global_position)


func _burst(at: Vector3) -> void:
	game.explode(at, radius, damage, owner_c, 0.0, source, cap_group, cap_hits)
	queue_free()
