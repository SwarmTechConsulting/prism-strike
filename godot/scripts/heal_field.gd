class_name HealField
extends Node3D
## Aegis's Bloom Field: heals allies inside 9 m for 12 per second over five seconds.

const RADIUS := 9.0
const HEAL_PER_SECOND := 12.0
const LIFE := 5.0

var game: Node
var team := "blue"
var life := LIFE
var _mat: StandardMaterial3D
var puppet := false  # online client copy: the host does the healing
var owner_c: Combatant  # the Aegis who placed it, credited with the healing


func setup(p_game: Node, p_owner: Combatant, at: Vector3) -> void:
	game = p_game
	owner_c = p_owner
	team = p_owner.team
	position = at + Vector3(0, 0.06, 0)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = RADIUS
	cm.bottom_radius = RADIUS
	cm.height = 0.04
	cm.radial_segments = 48
	disc.mesh = cm
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(0.13, 0.83, 0.66, 0.25)
	disc.material_override = _mat
	add_child(disc)
	if game.fx_enabled:
		Vfx.motes(self, Vector3.ZERO, Color("22d3a8"), RADIUS * 0.85, 60, LIFE - 0.4)


func _physics_process(delta: float) -> void:
	if game.state != "playing":
		return
	life -= delta
	_mat.albedo_color.a = 0.25 * maxf(0.0, life / LIFE)
	for c in game.combatants:
		if not puppet and c.alive and c.team == team and c.global_position.distance_to(global_position) <= RADIUS:
			c.heal(HEAL_PER_SECOND * delta, owner_c)
	if life <= 0.0:
		queue_free()
