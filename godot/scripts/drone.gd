class_name WispDrone
extends Node3D
## Prism's Wisp Drone and Gearwork's Cogstorm Turret: hover (or sit) where deployed
## and fire at the nearest visible enemy. The drone's damage and lifetime come from
## Prism's hero data; the turret keeps its twelve seconds.
## Counterplay: it only fires with line of sight, and before the first shot at a new
## target it locks on for LOCK_TIME (a thin laser to the target and a HUD warning for
## the target), so breaking line of sight or moving off resets it. The halo shrinks as
## its lifetime runs out.

const RANGE := 34.0
const LOCK_TIME := 0.45

var cadence := 0.62
var damage := 12.0
var fixed := false

var owner_c: Combatant
var game: Node
var life := 12.0
var fire_cd := 0.8
var _home := Vector3.ZERO
var _t := 0.0
var puppet := false  # online client copy: hovers; the host fires its shots
var max_life := 12.0
var locked: Combatant = null
var _lock_t := 0.0
var _scan_t := 0.0
var _halo: MeshInstance3D


func setup(p_game: Node, p_owner: Combatant, at: Vector3, turret := false) -> void:
	game = p_game
	owner_c = p_owner
	_home = at
	position = at
	if not turret:
		# Wisp Drone numbers live in the hero data (data/heroes.json)
		var ab: Dictionary = owner_c.hero.get("ability", {})
		damage = float(ab.get("damage", damage))
		life = float(ab.get("duration", life))
	max_life = life if not turret else 12.0
	if turret:
		fixed = true
		cadence = 0.4
		damage = 11.0
		fire_cd = 0.5
		var base := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.34
		cyl.bottom_radius = 0.52
		cyl.height = 0.9
		base.mesh = cyl
		base.position.y = -0.75
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color("f4f1ff")
		bm.metallic = 0.55
		bm.roughness = 0.28
		base.material_override = bm
		add_child(base)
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
	_halo = halo
	# range ring on the floor for the stationary turret, so you can see where it reaches
	if turret:
		var ring := MeshInstance3D.new()
		var rt := TorusMesh.new()
		rt.inner_radius = RANGE - 0.15
		rt.outer_radius = RANGE
		rt.rings = 96
		ring.mesh = rt
		ring.scale = Vector3(1, 0.15, 1)
		ring.position.y = -1.1
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_color = Color(glow, 0.22)
		ring.material_override = rm
		add_child(ring)


func _physics_process(delta: float) -> void:
	if game.state != "playing":
		return
	_t += delta
	life -= delta
	fire_cd -= delta
	rotation.y += delta * (0.8 if fixed else 2.0)
	if not fixed:
		position.y = _home.y + sin(_t * 3.0) * 0.18
	if life <= 0.0:
		queue_free()
		return
	# halo shrinks with the time left
	var left := clampf(life / maxf(max_life, 0.01), 0.0, 1.0)
	_halo.scale = Vector3.ONE * (0.45 + 0.55 * left)
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.1
		_retarget()
	if locked != null and not is_instance_valid(locked):
		locked = null  # its combatant left the match
	if locked and locked == game.player and game.hud:
		game.hud.threat("TURRET" if fixed else "DRONE", global_position)
	if fire_cd > 0.0 or puppet or locked == null:
		return
	if _lock_t > 0.0:
		_lock_t -= delta
		return
	var best := locked
	if best:
		fire_cd = cadence
		var aim := best.global_position + Vector3(0, 1.1, 0)
		game.spawn_tracer(global_position, aim, Color(owner_c.hero.get("glow", "#ffffff")))
		game.play_sfx("drone", global_position)
		best.take_damage(damage, owner_c, false, "ultimate" if fixed else "ability")


## Nearest visible enemy in range. A new target starts the lock-on delay; online
## clients run this too, only for the lock laser and the HUD warning.
func _retarget() -> void:
	# stay on the current target while it is still alive, in range and in sight
	if is_instance_valid(locked) and locked.alive and global_position.distance_to(locked.global_position) < RANGE \
			and game.has_line_of_sight(global_position, locked.global_position + Vector3(0, 1.1, 0)):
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
	if best != locked:
		locked = best
		_lock_t = LOCK_TIME
		if best and not game._headless:
			game._spawn_line(global_position, best.global_position + Vector3(0, 1.1, 0), Color("ff3b5c"), 0.025, LOCK_TIME)
