class_name SnareMine
extends Node3D
## Gearwork's Snare Mine: arms after one second, triggers on an enemy inside 3.4 m,
## then after a short fuse (beep and a red warning circle) bursts for 70 in 5 m and
## slows anyone caught by 40% for two seconds.
## Counterplay: enemies within SHOW_RING metres see the mine's trigger ring pulse,
## and the fuse gives a fast reaction time to step out of the blast.

const ARM_TIME := 1.0
const TRIGGER := 3.4
const RADIUS := 5.0
const DAMAGE := 70.0
const LIFE := 30.0
const FUSE := 0.45  # seconds from trigger to burst: 6 m/s * 0.45 s takes you from the trigger edge out of the blast
const SHOW_RING := 11.0  # enemies this close see the trigger ring

var game: Node
var owner_c: Combatant
var arm_t := ARM_TIME
var life := LIFE
var _t := 0.0
var puppet := false  # online client copy: the host triggers it
var fuse_t := -1.0
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _light_mat: StandardMaterial3D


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
	_light_mat = lm
	# trigger ring, shown to nearby enemies of the owner (see _update_ring)
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = TRIGGER - 0.07
	tm.outer_radius = TRIGGER + 0.07
	tm.rings = 48
	_ring.mesh = tm
	_ring.scale = Vector3(1, 0.25, 1)
	_ring.position.y = -0.08
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(1.0, 0.3, 0.38, 0.0)
	_ring.material_override = _ring_mat
	_ring.visible = false
	add_child(_ring)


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
	_update_ring()
	if arm_t > 0.0 or puppet:
		if arm_t > 0.0 and arm_t - delta <= 0.0:
			game.play_sfx("countdown", global_position, -14.0)
		return
	if fuse_t >= 0.0:
		fuse_t -= delta
		if fuse_t <= 0.0:
			game.explode(global_position + Vector3(0, 0.3, 0), RADIUS, DAMAGE, owner_c, 2.0)
			queue_free()
		return
	for e in game.enemies_of(owner_c):
		if e.global_position.distance_to(global_position) < TRIGGER:
			fuse_t = FUSE
			game.play_sfx("countdown", global_position, -2.0, true)
			game.telegraph(Vector3(global_position.x, global_position.y - 0.1, global_position.z), RADIUS, Color("ff3b5c"), FUSE)
			return


## The local player sees the trigger ring pulse once they are close to an enemy
## mine, and the core blinks faster; the owner's team always sees a faint ring.
func _update_ring() -> void:
	var p: Combatant = game.player
	if p == null or not p.alive or arm_t > 0.0:
		_ring.visible = false
		return
	var d := p.global_position.distance_to(global_position)
	var enemy := p.team != owner_c.team
	var a := 0.0
	if enemy and d < SHOW_RING:
		a = lerpf(0.9, 0.35, clampf((d - TRIGGER) / (SHOW_RING - TRIGGER), 0.0, 1.0)) * (0.65 + 0.35 * sin(_t * 9.0))
	elif not enemy:
		a = 0.18
	_ring.visible = a > 0.01
	_ring_mat.albedo_color.a = a
	_light_mat.emission_energy_multiplier = 5.0 + (6.0 * (0.5 + 0.5 * sin(_t * 14.0)) if enemy and d < SHOW_RING else 0.0)
	if enemy and d < SHOW_RING and game.hud:
		game.hud.threat("MINE", global_position)
