class_name InviteLink
extends Node
## Invite codes: online play without port forwarding (docs/invite-codes.md).
##
## The host opens a room on the web hub and gets a short code. A friend types the
## code; both games swap WebRTC connection details (offer, answer, ICE candidates)
## through the hub's small mailbox (api/public-routes/game/invite-*), then talk
## peer to peer. STUN finds each side's public address, so most home routers
## connect directly; where they cannot, a TURN relay carries the traffic (when the
## hub has a TURN key). Match traffic never touches the hub.
##
## Net owns this node. The multiplayer peer is a WebRTCMultiplayerPeer, so the
## lobby and match code (rpcs, peer ids) is the same as for LAN and IP play.

signal code_ready(code: String)
signal failed(reason: String)

const API := "/api/public-routes/game/"
const CONNECT_TIMEOUT := 25.0  # a guest that is not connected by then is dropped
const SEND_EVERY := 0.2
const IDLE_POLL := 3.0  # host polling once nobody is mid-connection

var code := ""
var role := ""  # "", "host" or "guest"
var rtc: WebRTCMultiplayerPeer

var _secret := ""
var _ice := []
var _poll_every := 1.0
var _poll_t := 0.0
var _polling := false
var _send_t := 0.0
var _outbox := {}  # target peer id -> Array of messages waiting to be sent
var _sending := {}  # target peer id -> true while a send is in flight
var _seen := {}  # peer id -> how many of its mailbox messages were handled
var _pending := {}  # peer id -> seconds left to connect
var _gen := 0  # bumped on stop(), so late HTTP answers from an old room are ignored


## True when this build has the WebRTC extension (addons/webrtc_native).
static func available() -> bool:
	return ClassDB.class_exists("WebRTCLibPeerConnection")


# ------------------------------------------------------------------ host
func start_host(p_name: String, protocol: int) -> void:
	stop()
	role = "host"
	rtc = WebRTCMultiplayerPeer.new()
	rtc.create_server()
	var gen := _gen
	_call("invite-create", {"name": p_name, "protocol": protocol}, func(status: int, data: Dictionary):
		if gen != _gen:
			return
		if status != 200 or str(data.get("code", "")) == "":
			_fail("Could not get an invite code (%s)." % _why(status, data))
			return
		code = str(data.code)
		_secret = str(data.secret)
		_ice = _ice_config(data.get("ice_servers", []))
		_poll_every = clampf(float(data.get("poll_interval", 1)), 0.5, 5.0)
		_poll_t = 0.0
		code_ready.emit(code))


# ------------------------------------------------------------------ guest
func start_join(p_code: String, p_name: String, protocol: int) -> void:
	stop()
	role = "guest"
	code = p_code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	var my_id := randi_range(2, 2147483647)
	var gen := _gen
	_call("invite-join", {"code": code, "name": p_name, "protocol": protocol, "peer_id": my_id}, func(status: int, data: Dictionary):
		if gen != _gen:
			return
		if status != 200:
			_fail(str(data.get("error", "")) if data.has("error") else "Could not reach the hub (%s)." % _why(status, data))
			return
		_secret = str(data.secret)
		_ice = _ice_config(data.get("ice_servers", []))
		_poll_every = clampf(float(data.get("poll_interval", 1)), 0.5, 5.0)
		rtc = WebRTCMultiplayerPeer.new()
		rtc.create_client(my_id)
		var conn := _new_connection(1)
		if conn == null:
			return
		rtc.add_peer(conn, 1)
		_pending[1] = CONNECT_TIMEOUT
		conn.create_offer()
		code_ready.emit(code))


func stop() -> void:
	if role == "host" and _secret != "":
		_call("invite-close", {"code": code, "secret": _secret}, func(_s, _d): pass)
	_gen += 1
	role = ""
	code = ""
	_secret = ""
	rtc = null
	_outbox.clear()
	_sending.clear()
	_seen.clear()
	_pending.clear()
	_polling = false


## Guest: true once the link to the host is up (nothing more to swap).
func connected() -> bool:
	return rtc != null and rtc.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Removes a peer from the WebRTC peer, which reports it as disconnected.
func drop(id: int) -> void:
	if rtc and rtc.has_peer(id):
		rtc.remove_peer(id)
	_pending.erase(id)


## True when peer `id` is connected and every data channel to it is open.
func peer_open(id: int) -> bool:
	if rtc == null or not rtc.has_peer(id):
		return false
	var info: Dictionary = rtc.get_peer(id)
	if not info.get("connected", false):
		return false
	for ch in info.get("channels", []):
		if ch == null or ch.get_ready_state() != WebRTCDataChannel.STATE_OPEN:
			return false
	return true


## Drops peers whose connection or data channels are closing, before the next send
## writes into a closed channel (WebRTCMultiplayerPeer only notices on its own poll,
## and the WebRTC library closes channels on its own thread). Runs before NetMatch.
func _prune() -> void:
	if rtc == null:
		return
	var peers := rtc.get_peers()
	for id in peers:
		var info: Dictionary = peers[id]
		var conn: WebRTCPeerConnection = info.get("connection")
		var gone := conn == null or conn.get_connection_state() > WebRTCPeerConnection.STATE_CONNECTED
		if not gone and info.get("connected", false):
			for ch in info.get("channels", []):
				if ch == null or ch.get_ready_state() >= WebRTCDataChannel.STATE_CLOSING:
					gone = true
					break
		if gone:
			drop(id)


func _physics_process(_delta: float) -> void:
	_prune()


func _process(delta: float) -> void:
	_prune()
	if role == "" or _secret == "":
		return
	for id in _pending.keys():
		if rtc.has_peer(id) and rtc.get_peer(id).connected:
			_pending.erase(id)
			continue
		_pending[id] -= delta
		if _pending[id] <= 0.0:
			_pending.erase(id)
			if role == "guest":
				_fail("Could not connect to the host. Their network or yours blocks direct connections; try again, or play over LAN or by IP.")
				return
			if rtc.has_peer(id):
				rtc.remove_peer(id)
	_send_t -= delta
	if _send_t <= 0.0:
		_send_t = SEND_EVERY
		for target in _outbox.keys():
			_flush(target)
	# the guest stops polling once connected; the host keeps listening for joiners
	if role == "guest" and _pending.is_empty():
		return
	_poll_t -= delta
	if _poll_t <= 0.0 and not _polling:
		_poll_t = _poll_every if (role == "guest" or not _pending.is_empty()) else IDLE_POLL
		_poll()


func _poll() -> void:
	_polling = true
	var gen := _gen
	_call("invite-poll", {"code": code, "secret": _secret}, func(status: int, data: Dictionary):
		if gen != _gen:
			return
		_polling = false
		if status == 410 and role == "host":
			# the room lapsed (e.g. the PC slept): open a fresh one, players already in stay
			_reopen()
			return
		if status != 200:
			return  # try again next tick
		if role == "host":
			for g in data.get("guests", []):
				if g is Dictionary:
					_host_handle(int(g.get("peer_id", 0)), g.get("messages", []))
		else:
			_handle(1, data.get("messages", [])))


func _reopen() -> void:
	var gen := _gen
	_secret = ""
	_call("invite-create", {"name": Net.my_name, "protocol": Net.PROTOCOL}, func(status: int, data: Dictionary):
		if gen != _gen or status != 200:
			return
		code = str(data.code)
		_secret = str(data.secret)
		_seen.clear()
		code_ready.emit(code))


func _host_handle(id: int, messages) -> void:
	if id < 2 or not messages is Array or messages.is_empty():
		return
	if not rtc.has_peer(id):
		if _seen.has(id):
			return  # gave up on this one (timed out)
		if Net.players.size() >= Net.MAX_PLAYERS:
			return
		var conn := _new_connection(id)
		if conn == null:
			return
		rtc.add_peer(conn, id)
		_pending[id] = CONNECT_TIMEOUT
		_seen[id] = 0
	_handle(id, messages)


## Applies the messages from peer `id` that were not handled yet.
func _handle(id: int, messages) -> void:
	if not messages is Array or rtc == null or not rtc.has_peer(id):
		return
	var conn: WebRTCPeerConnection = rtc.get_peer(id).connection
	var from: int = _seen.get(id, 0)
	for i in range(from, messages.size()):
		var m = messages[i]
		if not m is Dictionary:
			continue
		match str(m.get("t", "")):
			"offer", "answer":
				conn.set_remote_description(str(m.t), str(m.get("sdp", "")))
			"cand":
				conn.add_ice_candidate(str(m.get("mid", "")), int(m.get("index", 0)), str(m.get("cand", "")))
	_seen[id] = messages.size()


func _new_connection(id: int) -> WebRTCPeerConnection:
	var conn := WebRTCPeerConnection.new()
	if conn.initialize({"iceServers": _ice}) != OK:
		_fail("This build cannot make invite connections (WebRTC add-on missing).")
		return null
	conn.session_description_created.connect(func(type: String, sdp: String):
		conn.set_local_description(type, sdp)
		_queue(id, {"t": type, "sdp": sdp}))
	conn.ice_candidate_created.connect(func(mid: String, index: int, cand: String):
		_queue(id, {"t": "cand", "mid": mid, "index": index, "cand": cand}))
	return conn


func _queue(target: int, msg: Dictionary) -> void:
	if not _outbox.has(target):
		_outbox[target] = []
	_outbox[target].append(msg)


## Sends what waits for `target`, one request at a time per target so order holds.
func _flush(target: int) -> void:
	if _sending.get(target, false) or _outbox.get(target, []).is_empty() or _secret == "":
		return
	var batch: Array = _outbox[target].slice(0, 20)
	_outbox[target] = _outbox[target].slice(20)
	var body := {"code": code, "secret": _secret, "messages": batch}
	if role == "host":
		body.peer_id = target
	_sending[target] = true
	var gen := _gen
	_call("invite-send", body, func(status: int, _data: Dictionary):
		if gen != _gen:
			return
		_sending.erase(target)
		if status < 0 or status >= 500 or status == 429:
			_outbox[target] = batch + _outbox.get(target, [])  # retry next tick
		elif status != 200:
			_outbox.erase(target))


## Hub ICE servers -> WebRTCPeerConnection config. The WebRTC library speaks STUN and
## TURN over UDP, so TCP/TLS relay addresses are left out.
static func _ice_config(servers) -> Array:
	var out := []
	if not servers is Array:
		return out
	for s in servers:
		if not s is Dictionary:
			continue
		var urls := []
		for u in (s.get("urls", []) if s.get("urls") is Array else [s.get("urls", "")]):
			var url := str(u)
			if (url.begins_with("stun:") or url.begins_with("turn:")) and not "transport=tcp" in url:
				urls.append(url)
		if urls.is_empty():
			continue
		var entry := {"urls": urls}
		if s.has("username"):
			entry.username = str(s.username)
			entry.credential = str(s.get("credential", ""))
		out.append(entry)
	return out


func _fail(reason: String) -> void:
	failed.emit(reason)


func _call(endpoint: String, body: Dictionary, done: Callable) -> void:
	var req := HTTPRequest.new()
	req.timeout = 15.0
	add_child(req)
	req.request_completed.connect(func(result: int, status: int, _h, raw: PackedByteArray):
		req.queue_free()
		var data = JSON.parse_string(raw.get_string_from_utf8()) if raw.size() > 0 else null
		if result != HTTPRequest.RESULT_SUCCESS:
			status = -1
		done.call(status, data if data is Dictionary else {}))
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if req.request(Hub.base_url + API + endpoint, headers, HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		req.queue_free()
		done.call(-1, {})


static func _why(status: int, data: Dictionary) -> String:
	if data.has("error"):
		return str(data.error)
	return "no connection" if status < 0 else "HTTP %d" % status
