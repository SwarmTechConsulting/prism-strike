class_name ElimRules
extends ModeRules
## Elimination: one life per round. Wipe the other team to take the round; the
## first team to three rounds wins. Each round has a clock: when it runs out,
## the team with more heroes standing takes it (then more total health).
## Fallen heroes watch until the next round, which restores everyone.

const ROUND_TIME := 75.0
const BREAK_TIME := 4.0
const MATCH_CAP := 900.0  # safety net: a match never runs longer than this

var round_no := 1
var phase := "fight"  # fight | break
var rounds_played := 0
var round_winners: Array[String] = []
var _break_t := 0.0
var _seen_score := 0
var _seen_blue := 0


func start() -> void:
	respawn_time = 0.0
	round_no = 1
	phase = "fight"
	game.time_left = ROUND_TIME
	_seen_score = 0
	_seen_blue = 0
	if not game._autotest:
		banner("ROUND 1", "ONE LIFE · WIPE THE OTHER TEAM", Color("c4b5fd"))


func tick(delta: float) -> void:
	if phase == "break":
		_break_t -= delta
		if _break_t <= 0.0 and not is_over():
			_next_round()
		return
	game.time_left = maxf(0.0, game.time_left - delta)
	var blue := _alive("blue")
	var red := _alive("red")
	if blue == 0 or red == 0:
		_end_round("blue" if red == 0 and blue > 0 else ("red" if blue == 0 and red > 0 else ""))
	elif game.time_left <= 0.0:
		if blue != red:
			_end_round("blue" if blue > red else "red")
		else:
			var hb := _health("blue")
			var hr := _health("red")
			_end_round("" if absf(hb - hr) < 1.0 else ("blue" if hb > hr else "red"))


func on_kill(_killer: Combatant, _victim: Combatant) -> void:
	pass  # rounds score, not kills


func can_respawn(_c: Combatant) -> bool:
	return false


func is_over() -> bool:
	var target := int(mode.get("target", 3))
	return game.score.blue >= target or game.score.red >= target or game.elapsed >= MATCH_CAP


func label() -> String:
	return "%s · FIRST TO %d ROUNDS" % [mode.get("name", "ELIMINATION").to_upper(), int(mode.get("target", 3))]


func status(my_team: String) -> Dictionary:
	var mine := _alive(my_team)
	var theirs := _alive("red" if my_team == "blue" else "blue")
	if phase == "break":
		return {"text": "ROUND %d COMPLETE · NEXT ROUND SOON" % round_no, "color": Color("c4b5fd")}
	return {"text": "ROUND %d  ·  %d ALIVE  VS  %d ALIVE" % [round_no, mine, theirs], "color": Color("e8e2ff")}


func death_text(_c: Combatant) -> String:
	return "OUT FOR THE ROUND · BACK NEXT ROUND"


func sync_state() -> Array:
	return [round_no, phase]


func apply_state(st: Array) -> void:
	if st.size() >= 2:
		round_no = st[0]
		phase = st[1]


func _process(_delta: float) -> void:
	if game == null or game.state != "playing":
		return
	# round banners on every peer, driven by the score
	if game.score.blue + game.score.red != _seen_score:
		var winner := "blue" if game.score.blue > _seen_blue else "red"
		_seen_score = game.score.blue + game.score.red
		_seen_blue = game.score.blue
		var mine: bool = game.player != null and game.player.team == winner
		banner("ROUND WON" if mine else "ROUND LOST", "%s TAKES THE ROUND · %d - %d" % [winner.to_upper(), game.score.blue, game.score.red], team_color(winner))


func autotest_ok() -> bool:
	return rounds_played >= 1


func autotest_report() -> String:
	return "rounds=%d winners=%s" % [rounds_played, ",".join(round_winners)]


func stats() -> Dictionary:
	return {"rounds": rounds_played, "round_winners": round_winners}


# ------------------------------------------------------------------ rounds
func _end_round(winner: String) -> void:
	phase = "break"
	_break_t = BREAK_TIME
	rounds_played += 1
	round_winners.append(winner if winner != "" else "draw")
	if winner != "":
		game.score[winner] += 1
	elif not game._autotest:
		banner("ROUND DRAWN", "NOBODY SCORES", Color("e8e2ff"))


func _next_round() -> void:
	round_no += 1
	phase = "fight"
	game.time_left = ROUND_TIME
	for c in game.combatants:
		var at: Vector3 = game.spawn_point(c.team)
		c.respawn(at, (Vector3(0, at.y, 0) - at).normalized())
		c.spawn_guard_t = 0.0
	if not game._autotest:
		banner("ROUND %d" % round_no, "%d - %d" % [game.score.blue, game.score.red], Color("c4b5fd"))


func _alive(team: String) -> int:
	var n := 0
	for c in game.combatants:
		if c.alive and c.team == team:
			n += 1
	return n


func _health(team: String) -> float:
	var t := 0.0
	for c in game.combatants:
		if c.alive and c.team == team:
			t += c.hp / c.max_hp
	return t
