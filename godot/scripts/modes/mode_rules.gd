class_name ModeRules
extends Node3D
## How a match is scored and won. One node per match, a child of the match
## scene named "Rules". The base class is Respawn Clash (team deathmatch); the
## objective modes extend it:
##   ControlRules   Prism Control: capture and hold the zone to bank points
##   PayloadRules   Prism Escort: push the core into the enemy gate
##   ElimRules      Elimination: no respawns, rounds, first to three
##
## Only the host (or an offline match) runs tick(); everyone runs _process() for
## visuals and banners. Objective state reaches clients in each snapshot through
## sync_state() / apply_state().

var game: Node
var map: MapBase
var mode: Dictionary
var respawn_time := 3.0


static func create(mode_id: String) -> ModeRules:
	match mode_id:
		"control":
			return ControlRules.new()
		"payload":
			return PayloadRules.new()
		"elim":
			return ElimRules.new()
	return ModeRules.new()


func setup(p_game: Node, p_map: MapBase, p_mode: Dictionary) -> void:
	game = p_game
	map = p_map
	mode = p_mode
	name = "Rules"
	_build()


## Mode visuals (zone ring, core, track). Called once when the match is set up.
func _build() -> void:
	pass


## Called on every peer when the match starts.
func start() -> void:
	pass


## Host or offline only, every physics tick while playing.
func tick(_delta: float) -> void:
	pass


## A kill happened (host or offline only).
func on_kill(killer: Combatant, victim: Combatant) -> void:
	if killer and killer != victim and killer.team != victim.team:
		game.score[killer.team] += 1


func can_respawn(_c: Combatant) -> bool:
	return true


func is_over() -> bool:
	var target := int(mode.get("target", 25))
	if game.score.blue >= target or game.score.red >= target:
		return true
	return int(mode.get("duration", 0)) > 0 and game.time_left <= 0.0


## The winning team, or "draw".
func winner() -> String:
	if game.score.blue == game.score.red:
		return "draw"
	return "blue" if game.score.blue > game.score.red else "red"


## Line under the score boxes: the mode and how to win.
func label() -> String:
	return "%s · FIRST TO %d" % [mode.get("name", "").to_upper(), int(mode.get("target", 25))]


## Objective line for the HUD: {"text": String, "color": Color}. Empty text hides it.
func status(_my_team: String) -> Dictionary:
	return {"text": "", "color": UiKit.PEARL}


## World position of the objective for the on-screen marker, or Vector3.INF.
func marker() -> Vector3:
	return Vector3.INF


## Where a bot with nothing better to do should stand, or Vector3.INF to hunt.
func bot_goal(_bot: Combatant) -> Vector3:
	return Vector3.INF


## How close a bot must be to its objective goal before it fights in place.
## True when `team` is losing the objective right now (enemy holds or is taking it,
## or it is contested), so bots should drop chases and go fight for it.
func needs_contest(_team: String) -> bool:
	return false


func hold_radius() -> float:
	return 3.0


## Text on the death screen.
func death_text(c: Combatant) -> String:
	return "RESPAWNING IN %.1f" % maxf(0.0, c.respawn_t)


## Objective state for online clients (sent with every snapshot).
func sync_state() -> Array:
	return []


func apply_state(_s: Array) -> void:
	pass


## Headless test: did the bots actually play this mode?
func autotest_ok() -> bool:
	return true


func autotest_report() -> String:
	return ""


## Per-mode numbers for match reports.
func stats() -> Dictionary:
	return {}


# ------------------------------------------------------------------ helpers
func alive_near(center: Vector3, radius: float, team: String, max_dy := 3.0) -> int:
	var n := 0
	for c in game.combatants:
		if c.alive and c.team == team:
			var d: Vector3 = c.global_position - center
			if Vector2(d.x, d.z).length() <= radius and absf(d.y) <= max_dy:
				n += 1
	return n


func team_color(team: String) -> Color:
	return MapBase.TEAM_GLOW.get(team, Color("e8e2ff"))


func banner(title: String, sub: String, color: Color) -> void:
	if game.hud and not game._autotest:
		game.hud.banner(title, sub, color)


## A stable per-bot offset so bots spread out instead of stacking on one spot.
func spread_for(c: Combatant, radius: float) -> Vector3:
	var h := absi(hash(c.display_name + c.team))
	var a := float(h % 360) * PI / 180.0
	var r := radius * (0.35 + float((h / 360) % 65) / 100.0)
	return Vector3(cos(a) * r, 0, sin(a) * r)
