class_name MatchReport
## Builds the match result: one Dictionary per finished match, schema
## "prismstrike.match/1" (docs/match-result-schema.md). The host of an online
## match, or the player of a solo match, builds it once in game._end_match()
## and game emits it as `match_reported(report)`. Telemetry and the web hub
## both send this same Dictionary, so it is built in one place.
##
## Fields are additive: adding a field keeps /1, a rename or removal bumps to /2.

const SCHEMA := "prismstrike.match/1"


static func build(game: Node) -> Dictionary:
	var mvp: Combatant = null
	for c in game.combatants:
		if mvp == null or c.kills > mvp.kills or (c.kills == mvp.kills and c.damage_dealt > mvp.damage_dealt):
			mvp = c
	var players := []
	var i := 0
	for c in game.combatants:
		players.append(player_line(game, c, i, c == mvp, false))
		i += 1
	for line in game.departed:  # humans who left mid-match (a bot took their slot)
		players.append(line)
	var winner := "draw"
	if game.score.blue != game.score.red:
		winner = "blue" if game.score.blue > game.score.red else "red"
	var rules = game.get("rules")  # per-mode rules (control, payload, elim), when the game has them
	var mode_stats: Dictionary = rules.stats() if rules != null and rules.has_method("stats") else {}
	return {
		"schema": SCHEMA,
		"match_id": game.match_id,
		"game_version": str(ProjectSettings.get_setting("application/config/version", "0")),
		"platform": OS.get_name(),
		"online": game.net != null,
		"mode": str(game.mode.get("id", "tdm")),
		"map": str(game.get("map_id") if game.get("map_id") else "lumen_terrace"),
		"started_at": game.started_at,
		"ended_at": iso_now(),
		"duration_s": snappedf(game.elapsed, 0.1),
		"score": {"blue": int(game.score.blue), "red": int(game.score.red)},
		"winner": winner,
		"reporter_id": Telemetry.install_id if Telemetry else "",
		"mode_stats": mode_stats,
		"players": players,
	}


## One player line. Also used for a human who leaves mid-match (left_early).
static func player_line(game: Node, c: Combatant, slot: int, mvp: bool, left_early: bool) -> Dictionary:
	var is_bot := c is Bot
	return {
		"slot": c.net_id if c.net_id >= 0 else slot,
		"name": c.display_name,
		"team": c.team,
		"hero": str(c.hero.get("id", "")),
		"role": str(c.hero.get("className", "")),
		"bot": is_bot,
		"bot_difficulty": c.difficulty if is_bot else null,
		"hub_id": "" if is_bot else c.hub_id,
		"kills": c.kills,
		"deaths": c.deaths,
		"damage": roundi(c.damage_dealt),
		"healing": roundi(c.healing_done),
		"ultimates": c.ultimates_used,
		"mvp": mvp,
		"abilities": c.abilities_used,
		"damage_taken": roundi(c.damage_taken),
		"damage_by": {"weapon": roundi(c.damage_by.weapon), "ability": roundi(c.damage_by.ability), "ultimate": roundi(c.damage_by.ultimate)},
		"headshot_kills": c.headshot_kills,
		"ult_kills": c.ult_kills,
		"ult_charge_s": snappedf(_mean(c.ult_charge_times), 0.1),  # average seconds to charge an ultimate; 0 if none charged
		"ults_charged": c.ult_charge_times.size(),
		"seconds_played": snappedf(maxf(0.0, game.elapsed - c.joined_at), 0.1),
		"left_early": left_early,
	}


static func iso_now() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"


## Random version 4 UUID.
static func uuid4() -> String:
	var b := Crypto.new().generate_random_bytes(16)
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	var h := b.hex_encode()
	return "%s-%s-%s-%s-%s" % [h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20, 12)]


static func _mean(xs: Array) -> float:
	if xs.is_empty():
		return 0.0
	var t := 0.0
	for x in xs:
		t += float(x)
	return t / xs.size()
