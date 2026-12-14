extends Node
## Telemetry (autoload "Telemetry"): crash and error reports to GlitchTip (any
## Sentry-compatible server) and match and balance stats to PostHog.
## See docs/telemetry.md for setup and privacy.
##
## Off unless configured: with no keys nothing is sent. Keys come from, in order
## (later wins): res://telemetry.cfg (baked into builds by CI, never committed),
## user://telemetry.cfg, telemetry.cfg next to the executable, then environment
## variables PRISMSTRIKE_POSTHOG_KEY, PRISMSTRIKE_POSTHOG_HOST and
## PRISMSTRIKE_GLITCHTIP_DSN.
##
## Opt-out: Settings > Gameplay > "Share crash reports and match stats", the
## --no-telemetry flag, PRISMSTRIKE_TELEMETRY=0 or DO_NOT_TRACK=1. Headless runs
## and the editor send nothing unless PRISMSTRIKE_TELEMETRY=1.
##
## Every finished match is also appended to user://telemetry/matches.jsonl on this
## machine (or --match-log=<path>), whether or not sharing is on, for
## tools/telemetry/balance_report.py. That file never leaves the machine by itself.

const DIR := "user://telemetry/"
const OUTBOX := DIR + "outbox/"
const MARKER := DIR + "running.json"
const ID_FILE := DIR + "install_id"
const MATCH_LOG := DIR + "matches.jsonl"
const MATCH_LOG_MAX := 8 * 1024 * 1024
const OUTBOX_MAX := 100
const RETRY_EVERY := 90.0
const MAX_ERRORS_PER_SESSION := 25
const CLIENT := "prismstrike-godot"

var install_id := ""
var session_id := ""
var posthog_key := ""
var posthog_host := "https://eu.i.posthog.com"
var glitchtip_dsn := ""
var environment := "release"
var match_log_path := MATCH_LOG
var forced := ""  # "1" or "0" from PRISMSTRIKE_TELEMETRY / --no-telemetry, "" when not set
var errors_sent := 0
var last_send_error := ""

var _logger: TelemetryLogger
var _seen_errors := {}
var _retry_t := 0.0
var _in_flight := {}  # outbox file -> true
var _started_msec := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_started_msec = Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(OUTBOX)
	install_id = _load_or_make_id()
	session_id = MatchReport.uuid4()
	_load_config()
	for arg in OS.get_cmdline_user_args():
		if arg == "--no-telemetry":
			forced = "0"
		elif arg.begins_with("--match-log="):
			match_log_path = arg.get_slice("=", 1)
		elif arg == "--telemetry-test":  # sends one test error, to check the GlitchTip setup
			get_tree().create_timer(1.0).timeout.connect(func(): push_error("PrismStrike telemetry test error (safe to ignore)"))
		elif arg == "--telemetry-crash-test":  # crashes on purpose; the next launch reports it
			get_tree().create_timer(1.0).timeout.connect(func(): OS.crash("PrismStrike telemetry crash test"))
	if OS.has_feature("editor"):
		environment = "editor"
	elif DisplayServer.get_name() == "headless":
		environment = "headless"
	_logger = TelemetryLogger.new()
	OS.add_logger(_logger)
	_check_last_session()
	_write_marker()
	capture("app_started", _session_props())
	_flush_outbox()


func _exit_tree() -> void:
	# a clean exit: the next launch should not report a crash
	DirAccess.remove_absolute(MARKER)
	if _logger:
		OS.remove_logger(_logger)


# ------------------------------------------------------------------ consent and config
## True when this player and build allow sending anything.
func sharing_allowed() -> bool:
	if forced == "0":
		return false
	if forced == "1":
		return true
	if environment != "release":
		return false
	return Settings.telemetry


func has_endpoints() -> bool:
	return posthog_key != "" or glitchtip_dsn != ""


func enabled() -> bool:
	return sharing_allowed() and has_endpoints()


func _load_config() -> void:
	var exe_dir := OS.get_executable_path().get_base_dir()
	for path in ["res://telemetry.cfg", "user://telemetry.cfg", exe_dir.path_join("telemetry.cfg")]:
		var cfg := ConfigFile.new()
		if cfg.load(path) != OK:
			continue
		posthog_key = str(cfg.get_value("telemetry", "posthog_key", posthog_key))
		posthog_host = str(cfg.get_value("telemetry", "posthog_host", posthog_host))
		glitchtip_dsn = str(cfg.get_value("telemetry", "glitchtip_dsn", glitchtip_dsn))
	posthog_key = OS.get_environment("PRISMSTRIKE_POSTHOG_KEY") if OS.has_environment("PRISMSTRIKE_POSTHOG_KEY") else posthog_key
	posthog_host = OS.get_environment("PRISMSTRIKE_POSTHOG_HOST") if OS.has_environment("PRISMSTRIKE_POSTHOG_HOST") else posthog_host
	glitchtip_dsn = OS.get_environment("PRISMSTRIKE_GLITCHTIP_DSN") if OS.has_environment("PRISMSTRIKE_GLITCHTIP_DSN") else glitchtip_dsn
	posthog_key = posthog_key.strip_edges()
	posthog_host = posthog_host.strip_edges().trim_suffix("/")
	glitchtip_dsn = glitchtip_dsn.strip_edges()
	var t := OS.get_environment("PRISMSTRIKE_TELEMETRY").strip_edges().to_lower()
	if t in ["0", "false", "off", "no"]:
		forced = "0"
	elif t in ["1", "true", "on", "yes"]:
		forced = "1"
	var dnt := OS.get_environment("DO_NOT_TRACK").strip_edges().to_lower()
	if dnt != "" and not dnt in ["0", "false"]:
		forced = "0"


func _load_or_make_id() -> String:
	var f := FileAccess.open(ID_FILE, FileAccess.READ)
	if f:
		var id := f.get_as_text().strip_edges()
		if id.length() == 36:
			return id
	var new_id := MatchReport.uuid4()
	f = FileAccess.open(ID_FILE, FileAccess.WRITE)
	if f:
		f.store_string(new_id)
	return new_id


func _session_props() -> Dictionary:
	return {
		"game_version": str(ProjectSettings.get_setting("application/config/version", "0")),
		"platform": OS.get_name(),
		"os_version": OS.get_version(),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"gpu": RenderingServer.get_video_adapter_name(),
		"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"cpu": OS.get_processor_name(),
		"cpu_cores": OS.get_processor_count(),
		"ram_gb": snappedf(OS.get_memory_info().get("physical", 0) / 1073741824.0, 0.1),
		"session_id": session_id,
	}


# ------------------------------------------------------------------ match stats
## Called by game._end_match on the host (or solo player) with the MatchReport.
func match_finished(report: Dictionary) -> void:
	_append_match_log(report)
	if posthog_key == "" or not sharing_allowed():
		return
	var base := {
		"match_id": report.match_id, "mode": report.mode, "map": report.map, "online": report.online,
		"game_version": report.game_version, "platform": report.platform,
	}
	var humans := 0
	for p in report.players:
		if not p.bot:
			humans += 1
	var match_props := base.duplicate()
	match_props.merge({"duration_s": report.duration_s, "score_blue": report.score.blue, "score_red": report.score.red,
		"winner": report.winner, "humans": humans, "players": report.players.size()})
	var events := [_event("match_completed", match_props, report.ended_at)]
	for p in report.players:
		var props := base.duplicate()
		props.merge(p)
		props.erase("name")  # player names stay out of analytics
		props.erase("hub_id")
		props["result"] = "draw" if report.winner == "draw" else ("win" if p.team == report.winner else "loss")
		props["minutes"] = snappedf(float(p.seconds_played) / 60.0, 0.01)
		events.append(_event("hero_result", props, report.ended_at))
	_queue({"kind": "posthog", "body": {"api_key": "", "batch": events}})


## A single analytics event, for anything else worth counting.
func capture(event_name: String, props := {}) -> void:
	if posthog_key == "" or not sharing_allowed():
		return
	_queue({"kind": "posthog", "body": {"api_key": "", "batch": [_event(event_name, props, MatchReport.iso_now())]}})


func _event(event_name: String, props: Dictionary, timestamp: String) -> Dictionary:
	var p := props.duplicate()
	p["distinct_id"] = install_id
	p["$process_person_profile"] = false  # anonymous: no person profiles
	p["$lib"] = CLIENT
	return {"event": event_name, "properties": p, "timestamp": timestamp}


func _append_match_log(report: Dictionary) -> void:
	if match_log_path == "":
		return
	DirAccess.make_dir_recursive_absolute(match_log_path.get_base_dir())
	if FileAccess.file_exists(match_log_path) and FileAccess.open(match_log_path, FileAccess.READ).get_length() > MATCH_LOG_MAX:
		DirAccess.rename_absolute(match_log_path, match_log_path + ".old")
	var f := FileAccess.open(match_log_path, FileAccess.READ_WRITE if FileAccess.file_exists(match_log_path) else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line(JSON.stringify(report))


# ------------------------------------------------------------------ errors and crashes
func _process(delta: float) -> void:
	if _logger:
		for e in _logger.drain():
			_report_error(e)
	_retry_t += delta
	if _retry_t >= RETRY_EVERY:
		_retry_t = 0.0
		_flush_outbox()


func _report_error(e: Dictionary) -> void:
	var key := "%s:%d:%s" % [e.file, e.line, e.code]
	if _seen_errors.has(key) or errors_sent >= MAX_ERRORS_PER_SESSION:
		return
	_seen_errors[key] = true
	if glitchtip_dsn == "" or not sharing_allowed():
		return
	errors_sent += 1
	var frames := []
	for fr in e.frames:
		frames.append({"function": fr.function, "filename": fr.file, "lineno": fr.line, "in_app": true})
	if frames.is_empty():
		frames.append({"function": e.function, "filename": e.file, "lineno": e.line, "in_app": false})
	frames.reverse()  # Sentry wants the innermost frame last
	var message := str(e.rationale) if str(e.rationale) != "" else str(e.code)
	send_error_event({
		"level": "error",
		"exception": {"values": [{"type": e.type, "value": message.left(1000), "stacktrace": {"frames": frames}}]},
		"tags": {"kind": e.type},
	})


## Reports an unclean end of the previous run (crash, freeze or force quit) with
## the end of its log, which holds Godot's crash backtrace when it crashed.
func _check_last_session() -> void:
	if not FileAccess.file_exists(MARKER):
		return
	var prev := {}
	var f := FileAccess.open(MARKER, FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			prev = parsed
	var log_tail := _previous_log_tail(120)
	var crashed := log_tail.contains("Program crashed") or log_tail.contains("CrashHandler") or log_tail.contains("handle_crash")
	capture("app_crashed" if crashed else "app_unclean_exit", {"previous_version": prev.get("version", ""), "previous_session": prev.get("session", "")})
	if glitchtip_dsn == "" or not sharing_allowed():
		return
	var title := "Game crashed" if crashed else "Game exited without shutting down"
	var crash_line := ""
	for line in log_tail.split("\n"):
		if line.contains("crashed") or line.contains("signal"):
			crash_line = line.strip_edges()
			break
	send_error_event({
		"level": "fatal" if crashed else "warning",
		"message": {"formatted": title + (": " + crash_line if crash_line != "" else "")},
		"tags": {"kind": "crash" if crashed else "unclean_exit", "previous_version": str(prev.get("version", ""))},
		"extra": {"log_tail": log_tail.right(12000), "previous_session": prev.get("session", ""), "previous_started": prev.get("started", "")},
		"fingerprint": [title, crash_line],
	})


func _previous_log_tail(lines: int) -> String:
	# Godot renames the last run's godot.log to godot<timestamp>.log at startup
	var dir := DirAccess.open("user://logs")
	if dir == null:
		return ""
	var newest := ""
	for name in dir.get_files():
		if name.begins_with("godot") and name.ends_with(".log") and name != "godot.log" and name > newest:
			newest = name
	if newest == "":
		return ""
	var text := FileAccess.get_file_as_string("user://logs/" + newest)
	var all := text.split("\n")
	return "\n".join(all.slice(maxi(0, all.size() - lines)))


func _write_marker() -> void:
	var f := FileAccess.open(MARKER, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"session": session_id, "version": ProjectSettings.get_setting("application/config/version", "0"), "started": MatchReport.iso_now()}))


## Sends one Sentry-protocol event to GlitchTip. `fields` is merged over the common context.
func send_error_event(fields: Dictionary) -> void:
	if glitchtip_dsn == "" or not sharing_allowed():
		return
	var props := _session_props()
	var event := {
		"event_id": MatchReport.uuid4().replace("-", ""),
		"timestamp": MatchReport.iso_now(),
		"platform": "other",
		"logger": "godot",
		"release": "prismstrike@" + props.game_version,
		"environment": environment,
		"user": {"id": install_id},
		"tags": {"os": props.platform, "renderer": props.renderer, "gpu_vendor": props.gpu_vendor},
		"contexts": {
			"os": {"name": props.platform, "version": props.os_version},
			"gpu": {"name": props.gpu, "vendor_name": props.gpu_vendor},
			"device": {"processor_count": props.cpu_cores, "cpu_description": props.cpu, "memory_size": int(props.ram_gb * 1073741824)},
			"runtime": {"name": "Godot", "version": Engine.get_version_info().get("string", "")},
		},
		"extra": {"session_id": session_id, "uptime_s": (Time.get_ticks_msec() - _started_msec) / 1000.0},
	}
	for k in fields:
		if fields[k] is Dictionary and event.get(k) is Dictionary:
			event[k].merge(fields[k], true)
		else:
			event[k] = fields[k]
	_queue({"kind": "glitchtip", "event": event})


## "https://KEY@host/PROJECT" -> {url, key}, or {} when the DSN is malformed.
static func parse_dsn(dsn: String) -> Dictionary:
	var scheme_end := dsn.find("://")
	var at := dsn.find("@")
	var slash := dsn.rfind("/")
	if scheme_end < 0 or at < 0 or slash <= at:
		return {}
	var key := dsn.substr(scheme_end + 3, at - scheme_end - 3).get_slice(":", 0)
	var host := dsn.substr(at + 1, slash - at - 1)
	var project := dsn.substr(slash + 1)
	if key == "" or host == "" or project == "":
		return {}
	return {"url": "%s://%s/api/%s/envelope/" % [dsn.substr(0, scheme_end), host, project], "key": key}


# ------------------------------------------------------------------ outbox
## Everything goes through a small on-disk outbox, so reports made offline, or
## just before a quit, go out on a later launch.
func _queue(item: Dictionary) -> void:
	var name := "%d-%s.json" % [Time.get_unix_time_from_system() * 1000, MatchReport.uuid4().left(8)]
	var f := FileAccess.open(OUTBOX + name, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(item))
	f.close()
	_trim_outbox()
	_send(name, item)


func _trim_outbox() -> void:
	var files := Array(DirAccess.get_files_at(OUTBOX))
	files.sort()
	while files.size() > OUTBOX_MAX:
		DirAccess.remove_absolute(OUTBOX + files.pop_front())


func _flush_outbox() -> void:
	if not enabled():
		return
	for name in DirAccess.get_files_at(OUTBOX):
		if _in_flight.has(name):
			continue
		var item = JSON.parse_string(FileAccess.get_file_as_string(OUTBOX + name))
		if item is Dictionary:
			_send(name, item)
		else:
			DirAccess.remove_absolute(OUTBOX + name)


func _send(name: String, item: Dictionary) -> void:
	if not sharing_allowed() or _in_flight.has(name):
		return
	var url := ""
	var headers := PackedStringArray(["Content-Type: application/json", "User-Agent: %s/%s" % [CLIENT, ProjectSettings.get_setting("application/config/version", "0")]])
	var body := ""
	match item.get("kind", ""):
		"posthog":
			if posthog_key == "":
				return
			url = posthog_host + "/batch/"
			var b: Dictionary = item.body
			b.api_key = posthog_key
			body = JSON.stringify(b)
		"glitchtip":
			var dsn := parse_dsn(glitchtip_dsn)
			if dsn.is_empty():
				return
			url = dsn.url
			headers[0] = "Content-Type: application/x-sentry-envelope"
			headers.append("X-Sentry-Auth: Sentry sentry_version=7, sentry_key=%s, sentry_client=%s" % [dsn.key, CLIENT])
			var ev: Dictionary = item.event
			body = "%s\n%s\n%s\n" % [JSON.stringify({"event_id": ev.event_id, "sent_at": MatchReport.iso_now()}),
				JSON.stringify({"type": "event"}), JSON.stringify(ev)]
		_:
			DirAccess.remove_absolute(OUTBOX + name)
			return
	var req := HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	_in_flight[name] = true
	req.request_completed.connect(func(result: int, code: int, _h, _b):
		_in_flight.erase(name)
		req.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
			DirAccess.remove_absolute(OUTBOX + name)
			last_send_error = ""
		elif result == HTTPRequest.RESULT_SUCCESS and code >= 400 and code < 500 and code != 429:
			DirAccess.remove_absolute(OUTBOX + name)  # rejected (bad key or payload): retrying will not help
			last_send_error = "HTTP %d from %s" % [code, url.get_slice("/", 2)]
		else:
			last_send_error = "result %d, HTTP %d from %s" % [result, code, url.get_slice("/", 2)])
	if req.request(url, headers, HTTPClient.METHOD_POST, body) != OK:
		_in_flight.erase(name)
		req.queue_free()


## Waits (up to `timeout` seconds) for reports in flight, for a quit right after a match.
func wait_for_sends(timeout := 3.0) -> void:
	var t := 0.0
	while not _in_flight.is_empty() and t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()
