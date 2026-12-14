extends Node
## Hub autoload: links this game install to a PrismStrike web hub account and
## uploads finished matches to the player's career (docs/hub-api.md).
##
## Linking is a device code flow: link() asks the hub for a code, opens the hub's
## /link page in the browser, and polls until the player approves the code while
## signed in. The hub then hands out a private game token, kept in user://hub.cfg.
##
## The host of an online match (or the solo player) uploads the MatchReport once,
## with its own token. Every human's public hub id travels in the report: the
## local player's from here, remote players' from Net (they send it on joining).
## Unsent reports wait in user://hub_outbox/ and are retried on the next start.
##
## Hub URL: --hub-url=<url>, env PRISMSTRIKE_HUB_URL, hub.cfg [hub] url, else DEFAULT_URL.
## Test: tools/hub_test.sh runs a solo and an online match against tools/hub_mock.py.

signal changed  # state, player or status text changed

const DEFAULT_URL := "https://vegan-prism-strike-arena.base44.app"
const CFG := "user://hub.cfg"
const OUTBOX := "user://hub_outbox/"
const MAX_OUTBOX := 20
const LINK_TIMEOUT := 600.0

var base_url := DEFAULT_URL
var state := "unlinked"  # unlinked | linking | linked
var player := {}  # public profile: id, display_name, level, matches_played, wins, …
var link_code := ""
var verify_url := ""
var status := ""
var last_upload := ""  # "", "ok" or an error, for tests and the results screen

var _token := ""
var _poll_secret := ""
var _poll_t := 0.0
var _poll_interval := 3.0
var _link_left := 0.0
var _polling := false
var _sending := {}
var _ephemeral := false  # --hub-link: link at start and keep nothing on disk (headless tests)


func _ready() -> void:
	_ephemeral = OS.get_cmdline_user_args().has("--hub-link")
	if not _ephemeral:
		_load()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hub-url="):
			base_url = arg.get_slice("=", 1)
	if OS.get_environment("PRISMSTRIKE_HUB_URL") != "":
		base_url = OS.get_environment("PRISMSTRIKE_HUB_URL")
	base_url = base_url.trim_suffix("/")
	if _ephemeral:
		link()
	elif _token != "":
		state = "linked"
		_refresh()
		_flush_outbox()


func linked_id() -> String:
	return str(player.get("id", "")) if state == "linked" else ""


func auth_headers() -> PackedStringArray:
	if _token == "":
		return PackedStringArray()
	return PackedStringArray(["Authorization: Bearer " + _token])


func career_url() -> String:
	return base_url + ("/players/" + linked_id() if linked_id() != "" else "/profile")


func open_hub(path := "") -> void:
	OS.shell_open(base_url + path)


# ------------------------------------------------------------------ linking
func link() -> void:
	if state == "linking":
		return
	state = "linking"
	link_code = ""
	_set_status("Asking the hub for a link code…")
	var body := {"device_name": "%s PC" % OS.get_name(), "platform": OS.get_name()}
	_request("link-start", "/api/public-routes/game/link-start", HTTPClient.METHOD_POST, body, false, func(code: int, data: Dictionary):
		if code != 200 or not data.has("code"):
			state = "unlinked"
			_set_status("Could not reach the hub (%s)." % _why(code))
			return
		link_code = str(data.code)
		verify_url = str(data.verify_url)
		_poll_secret = str(data.poll_secret)
		_poll_interval = clampf(float(data.get("interval", 3)), 2.0, 10.0)
		_link_left = minf(float(data.get("expires_in", LINK_TIMEOUT)), LINK_TIMEOUT)
		_poll_t = _poll_interval
		_set_status("Approve code %s in your browser." % link_code)
		if DisplayServer.get_name() != "headless":
			OS.shell_open(verify_url))


func cancel_link() -> void:
	if state == "linking":
		state = "unlinked"
		link_code = ""
		_poll_secret = ""
		_set_status("")


func unlink() -> void:
	if _token != "":
		_request("unlink", "/api/public-routes/game/unlink", HTTPClient.METHOD_POST, {}, true, func(_c, _d): pass)
	_token = ""
	player = {}
	state = "unlinked"
	_save()
	_set_status("Signed out of the hub on this PC.")


func _process(delta: float) -> void:
	if state != "linking" or _poll_secret == "":
		return
	_link_left -= delta
	if _link_left <= 0.0:
		cancel_link()
		_set_status("The link code expired. Try again.")
		return
	_poll_t -= delta
	if _poll_t > 0.0 or _polling:
		return
	_poll_t = _poll_interval
	_polling = true
	_request("link-poll", "/api/public-routes/game/link-poll", HTTPClient.METHOD_POST, {"code": link_code, "poll_secret": _poll_secret}, false, func(code: int, data: Dictionary):
		_polling = false
		if state != "linking":
			return
		if code == 200 and str(data.get("token", "")) != "":
			_token = str(data.token)
			player = data.get("player", {}) if data.get("player") is Dictionary else {}
			state = "linked"
			link_code = ""
			_poll_secret = ""
			_save()
			_set_status("Linked as %s." % player.get("display_name", "player"))
			_flush_outbox()
		elif code == 410 or code == 404:
			cancel_link()
			_set_status("The link code expired. Try again."))


func _refresh() -> void:
	_request("me", "/api/public-routes/game/me", HTTPClient.METHOD_GET, null, true, func(code: int, data: Dictionary):
		if code == 200 and data.get("player") is Dictionary:
			player = data.player
			_save()
			changed.emit()
		elif code == 401:
			_token = ""
			player = {}
			state = "unlinked"
			_save()
			_set_status("This PC was signed out of the hub. Link it again to keep recording matches."))


# ------------------------------------------------------------------ match upload
## Called with game.match_reported on the host or solo player.
func submit_match(report: Dictionary) -> void:
	if state != "linked" or report.is_empty():
		return
	var name := "%s.json" % str(report.get("match_id", Time.get_ticks_usec()))
	if not _ephemeral:
		DirAccess.make_dir_recursive_absolute(OUTBOX)
		var f := FileAccess.open(OUTBOX + name, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(report))
			f.close()
		_trim_outbox()
	_send_report(name, report)


func _send_report(name: String, report: Dictionary) -> void:
	if _sending.has(name):
		return
	_sending[name] = true
	_request("match-" + name, "/api/public-routes/game/match-results", HTTPClient.METHOD_POST, report, true, func(code: int, data: Dictionary):
		_sending.erase(name)
		if code == 200 or code == 409:
			DirAccess.remove_absolute(OUTBOX + name)
			last_upload = "ok"
			if code == 200:
				_refresh()
		elif code == 401:
			last_upload = "HTTP 401"
			_refresh()  # signs this PC out if the token was revoked
		elif code >= 400 and code < 500 and code != 429:
			DirAccess.remove_absolute(OUTBOX + name)  # rejected: retrying will not help
			last_upload = "HTTP %d %s" % [code, data.get("error", "")]
		else:
			last_upload = _why(code)
		changed.emit())


func _flush_outbox() -> void:
	if _ephemeral:
		return
	var dir := DirAccess.open(OUTBOX)
	if dir == null:
		return
	for file in dir.get_files():
		var data = JSON.parse_string(FileAccess.get_file_as_string(OUTBOX + file))
		if data is Dictionary:
			_send_report(file, data)
		else:
			DirAccess.remove_absolute(OUTBOX + file)


func _trim_outbox() -> void:
	var dir := DirAccess.open(OUTBOX)
	if dir == null:
		return
	var files := Array(dir.get_files())
	files.sort()
	while files.size() > MAX_OUTBOX:
		DirAccess.remove_absolute(OUTBOX + files.pop_front())


## Waits for in-flight uploads (the headless test quits right after a match).
func wait_for_uploads(timeout := 5.0) -> void:
	var left := timeout
	while not _sending.is_empty() and left > 0.0:
		await get_tree().create_timer(0.1).timeout
		left -= 0.1


# ------------------------------------------------------------------ http
func _request(key: String, path: String, method: int, body, auth: bool, done: Callable) -> void:
	var req := HTTPRequest.new()
	req.timeout = 15.0
	add_child(req)
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if auth:
		headers.append_array(auth_headers())
	req.request_completed.connect(func(result: int, code: int, _h, raw: PackedByteArray):
		req.queue_free()
		var data = JSON.parse_string(raw.get_string_from_utf8()) if raw.size() > 0 else null
		if result != HTTPRequest.RESULT_SUCCESS:
			code = -result if result > 0 else -1
		done.call(code, data if data is Dictionary else {}))
	var err := req.request(base_url + path, headers, method, "" if body == null else JSON.stringify(body))
	if err != OK:
		req.queue_free()
		push_warning("Hub request %s failed to start (%d)" % [key, err])
		done.call(-1, {})


func _why(code: int) -> String:
	return "no connection" if code < 0 else "HTTP %d" % code


func _set_status(text: String) -> void:
	status = text
	changed.emit()


# ------------------------------------------------------------------ storage
func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG) != OK:
		return
	base_url = str(cfg.get_value("hub", "url", DEFAULT_URL))  # set by hand to use another hub
	_token = str(cfg.get_value("hub", "token", ""))
	var p = cfg.get_value("hub", "player", {})
	player = p if p is Dictionary else {}


func _save() -> void:
	if _ephemeral:
		return
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("hub", "token", _token)
	cfg.set_value("hub", "player", player)
	cfg.save(CFG)
