extends Node
## Player-hosted online play (autoload "Net"). One player hosts and is
## authoritative; up to five others join. Bots fill every empty slot up to 3v3.
## No dedicated game servers. Two ways to connect:
##   - LAN and IP: ENet on UDP 7777 (UPnP, or a manual port forward, for internet play);
##   - invite code: WebRTC peer to peer with NAT punchthrough and a relay fallback,
##     codes swapped through the web hub (InviteLink, scripts/net/invite.gd).
##
## This node owns the connection and the lobby. In-match traffic lives in
## NetMatch (scripts/net/net_match.gd), a child of the match scene.

signal lobby_changed
signal match_starting(config: Dictionary)
signal status_changed(text: String)

const DEFAULT_PORT := 7777
const DISCOVERY_PORT := 7778
const MAX_PLAYERS := 6
const TEAM_SIZE := 3
const PROTOCOL := 4  # 2: players send their web hub id (_hub_hello); 3: the lobby carries the map and mode; 4: _bye
const INVITE_JOIN_TIMEOUT := 40.0
const BEACON_EVERY := 1.0
const LAN_TIMEOUT := 4.0

var active := false
var is_host := false
var in_match := false
var my_name := "Player"
var my_hero := ""
var port := DEFAULT_PORT
var players := {}  # peer id -> {"name": String, "hero": String, "team": String}
var hub_ids := {}  # host only: peer id -> the public web hub id that player sent (see Hub)
var status := ""
var public_address := ""  # set when UPnP opens the port on the host's router
var lan_games := {}  # "ip:port" -> {"name", "players", "in_match", "seen"}
var use_upnp := true
var via_invite := false  # this session runs over an invite code (WebRTC), not ENet
var invite_code := ""  # host: the code to share; guest: the code being joined
var invite: InviteLink
var match_map := "lumen_terrace"  # the host's pick, shown to everyone in the lobby
var match_mode := "tdm"

var _beacon: PacketPeerUDP
var _sent_hub_id := "-"
var _HUB_ID_RE := RegEx.create_from_string("^[A-Za-z0-9_-]*$")
var _listener: PacketPeerUDP
var _beacon_t := 0.0
var _upnp: UPNP
var _upnp_thread: Thread
var _lingering_peer: MultiplayerPeer  # an invite guest's peer, kept open briefly after its goodbye
var _invite_wait := 0.0  # guest: seconds left to reach the host by invite code


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	if DisplayServer.get_name() == "headless":
		use_upnp = false
	invite = InviteLink.new()
	invite.name = "Invite"
	invite.process_priority = -100  # prune closed peers before anything sends this frame
	invite.process_physics_priority = -100
	add_child(invite)
	invite.code_ready.connect(_on_invite_code)
	invite.failed.connect(_on_invite_failed)
	Settings.changed.connect(_on_settings_changed)


## The host's map and mode follow its menu pick; clients hear about it in the lobby.
func _on_settings_changed() -> void:
	if active and is_host and not in_match and (Settings.map_id != match_map or Settings.mode_id != match_mode):
		match_map = Settings.map_id
		match_mode = Settings.mode_id
		_broadcast_lobby()


func my_id() -> int:
	return multiplayer.get_unique_id() if active else 1


# ------------------------------------------------------------------ host and join
func host_game(p_port := DEFAULT_PORT) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p_port, MAX_PLAYERS - 1)
	if err != OK:
		_set_status("Could not open port %d (error %d). Is another game using it?" % [p_port, err])
		return false
	multiplayer.multiplayer_peer = peer
	port = p_port
	active = true
	is_host = true
	in_match = false
	match_map = Settings.map_id
	match_mode = Settings.mode_id
	players = {1: {"name": my_name, "hero": my_hero, "team": "blue"}}
	_start_beacon()
	if use_upnp:
		_upnp_thread = Thread.new()
		_upnp_thread.start(_open_upnp.bind(p_port))
	_set_status("Hosting on port %d. Friends on your network see you under LAN games." % p_port)
	lobby_changed.emit()
	return true


func join_game(address: String, p_port := DEFAULT_PORT) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, p_port)
	if err != OK:
		_set_status("Could not reach %s:%d (error %d)" % [address, p_port, err])
		return false
	multiplayer.multiplayer_peer = peer
	port = p_port
	active = true
	is_host = false
	in_match = false
	players = {}
	_set_status("Connecting to %s:%d…" % [address, p_port])
	lobby_changed.emit()
	return true


## Hosts with an invite code: friends anywhere join by typing it, no port forwarding.
func host_invite() -> bool:
	leave()
	if not InviteLink.available():
		_set_status("Invite codes need the WebRTC add-on, which this build lacks. Host on LAN or by IP instead.")
		return false
	invite.start_host(my_name, PROTOCOL)
	multiplayer.multiplayer_peer = invite.rtc
	active = true
	is_host = true
	via_invite = true
	in_match = false
	invite_code = ""
	match_map = Settings.map_id
	match_mode = Settings.mode_id
	players = {1: {"name": my_name, "hero": my_hero, "team": "blue"}}
	_set_status("Getting an invite code…")
	lobby_changed.emit()
	return true


## Joins a friend's game by invite code.
func join_invite(code: String) -> bool:
	leave()
	if code.strip_edges().length() < 6:
		_set_status("Type the 6-letter invite code first.")
		return false
	if not InviteLink.available():
		_set_status("Invite codes need the WebRTC add-on, which this build lacks.")
		return false
	invite.start_join(code, my_name, PROTOCOL)
	active = true
	is_host = false
	via_invite = true
	in_match = false
	invite_code = invite.code
	players = {}
	_invite_wait = INVITE_JOIN_TIMEOUT
	_set_status("Looking up code %s…" % invite_code)
	lobby_changed.emit()
	return true


func _on_invite_code(code: String) -> void:
	invite_code = code
	if is_host:
		_set_status("Invite code %s is ready. It works until you leave." % code)
	else:
		multiplayer.multiplayer_peer = invite.rtc
		_set_status("Found the game. Connecting to the host…")
	lobby_changed.emit()


func _on_invite_failed(reason: String) -> void:
	var host := is_host
	leave()
	if host:
		_set_status(reason + " You can still host on LAN or by IP.")
	else:
		_set_status(reason)


## Closes the connection and goes back to offline play.
func leave() -> void:
	if not active:
		return
	_invite_wait = 0.0
	var old_peer := multiplayer.multiplayer_peer
	var linger := false
	if via_invite:
		# Say goodbye first: the other side drops this peer before its data channels
		# close, so it never sends into a closed channel. Close a moment later.
		var others: Array = [1]
		if is_host:
			others = invite.rtc.get_peers().keys() if invite.rtc else []
		for id in others:
			if invite.peer_open(id):
				_bye.rpc_id(id)
				linger = true
	if via_invite:
		invite.stop()
	via_invite = false
	invite_code = ""
	_stop_beacon()
	_close_upnp()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if linger:
		_lingering_peer = old_peer  # a Callable alone would not keep it alive
		get_tree().create_timer(0.5, true, false, true).timeout.connect(func():
			if _lingering_peer == old_peer:
				_lingering_peer.close()
				_lingering_peer = null)
	else:
		old_peer.close()
	active = false
	is_host = false
	in_match = false
	players = {}
	hub_ids.clear()
	public_address = ""
	lobby_changed.emit()


func set_hero(hero_id: String) -> void:
	my_hero = hero_id
	if not active:
		return
	if is_host:
		_set_player_hero(1, hero_id)
	elif _client_connected():
		_request_hero.rpc_id(1, hero_id)
	# still connecting: the hero goes with _hello


func switch_team() -> void:
	if not active:
		return
	if is_host:
		_try_switch(1)
	else:
		_request_switch.rpc_id(1)


## Client: the link to the host is up (an invite join has no peer until the code is found).
func _client_connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return not peer is OfflineMultiplayerPeer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func humans_on(team: String) -> int:
	var n := 0
	for p in players.values():
		if p.team == team:
			n += 1
	return n


## Host only: builds the match from the lobby and starts it on every peer.
func start_match() -> void:
	if not (active and is_host) or in_match:
		return
	var scene := get_tree().current_scene
	var config: Dictionary = scene.build_net_config(players)
	_begin.rpc(config)


## Host only: everyone goes back to the lobby after a match.
func back_to_lobby() -> void:
	if active and is_host:
		_to_lobby.rpc()


# ------------------------------------------------------------------ connection events
func _on_peer_connected(_id: int) -> void:
	pass  # the client introduces itself with _hello


func _on_peer_disconnected(id: int) -> void:
	if not is_host or not players.has(id):
		return
	var who: String = players[id].name
	players.erase(id)
	hub_ids.erase(id)
	if in_match:
		var scene := get_tree().current_scene
		if scene.get("net") and scene.net:
			scene.net.host_player_left(id)
	_broadcast_lobby()
	_announce("%s left" % who)


func _on_connected() -> void:
	_set_status("Connected. Waiting for the host…")
	_hello.rpc_id(1, PROTOCOL, my_name, my_hero)
	_sent_hub_id = "-"
	send_hub_id()


func _on_connection_failed() -> void:
	if via_invite:
		_set_status("Could not connect to the host. Try again, or play over LAN or by IP.")
	else:
		_set_status("Could not connect. Check the address, and that the host's port %d (UDP) is open." % port)
	leave()


func _on_server_disconnected() -> void:
	var was_in_match := in_match
	leave()
	_set_status("The host closed the game.")
	if was_in_match and get_tree().current_scene.get("state") == "playing":
		get_tree().reload_current_scene()


# ------------------------------------------------------------------ lobby rpcs
@rpc("any_peer", "call_remote", "reliable")
func _hello(protocol: int, p_name: String, hero: String) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	if protocol != PROTOCOL:
		_rejected.rpc_id(id, "Version mismatch: the host runs a different build.")
		return
	if players.size() >= MAX_PLAYERS:
		_rejected.rpc_id(id, "The lobby is full.")
		return
	var team := "blue" if humans_on("blue") <= humans_on("red") else "red"
	players[id] = {"name": _clean_name(p_name, id), "hero": hero if HeroDB.heroes.has(hero) else "", "team": team}
	_broadcast_lobby()
	_announce("%s joined" % players[id].name)
	if in_match:
		var scene := get_tree().current_scene
		scene.net.host_late_join(id)


## Client: tells the host this player's hub id (again if they link while connected).
func send_hub_id() -> void:
	if active and not is_host and _client_connected() and _sent_hub_id != Hub.linked_id():
		_sent_hub_id = Hub.linked_id()
		_hub_hello.rpc_id(1, _sent_hub_id)


## A joining player's public web hub id, so the host's match report credits their
## career. Sent right after _hello (same channel, so it arrives after their slot exists).
@rpc("any_peer", "call_remote", "reliable")
func _hub_hello(hub_id: String) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	if hub_id.length() > 64 or not _HUB_ID_RE.search(hub_id):
		hub_id = ""
	hub_ids[id] = hub_id
	var scene := get_tree().current_scene
	if scene and scene.get("net") and scene.net:
		for c in scene.combatants:
			if scene.net.peer_of(c) == id:
				c.hub_id = hub_id


## The other side of an invite-code link is leaving on purpose (see leave()).
@rpc("any_peer", "call_remote", "reliable")
func _bye() -> void:
	var id := multiplayer.get_remote_sender_id()
	if via_invite and (is_host or id == 1):
		invite.drop(id)


@rpc("authority", "call_remote", "reliable")
func _rejected(reason: String) -> void:
	leave()
	_set_status(reason)


@rpc("authority", "call_remote", "reliable")
func _lobby(p_players: Dictionary, p_in_match: bool, p_map: String, p_mode: String) -> void:
	players = p_players
	in_match = p_in_match
	match_map = p_map
	match_mode = p_mode
	if players.has(my_id()) and not in_match:
		_set_status("In lobby. Pick a hero; the host starts the match.")
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _notice(text: String) -> void:
	_set_status(text)


@rpc("any_peer", "call_remote", "reliable")
func _request_hero(hero: String) -> void:
	if is_host:
		_set_player_hero(multiplayer.get_remote_sender_id(), hero)


@rpc("any_peer", "call_remote", "reliable")
func _request_switch() -> void:
	if is_host:
		_try_switch(multiplayer.get_remote_sender_id())


@rpc("authority", "call_local", "reliable")
func _begin(config: Dictionary) -> void:
	in_match = true
	match_starting.emit(config)


@rpc("authority", "call_local", "reliable")
func _to_lobby() -> void:
	in_match = false
	get_tree().reload_current_scene()


func _set_player_hero(id: int, hero: String) -> void:
	if players.has(id) and HeroDB.heroes.has(hero):
		players[id].hero = hero
		_broadcast_lobby()


func _try_switch(id: int) -> void:
	if not players.has(id) or in_match:
		return
	var other := "red" if players[id].team == "blue" else "blue"
	if humans_on(other) < TEAM_SIZE:
		players[id].team = other
		_broadcast_lobby()


func _broadcast_lobby() -> void:
	if not is_host:
		return
	_lobby.rpc(players, in_match, match_map, match_mode)
	lobby_changed.emit()


func _announce(text: String) -> void:
	_set_status(text)
	if is_host:
		_notice.rpc(text)


func _set_status(text: String) -> void:
	status = text
	status_changed.emit(text)
	print("NET %s" % text)


func _clean_name(n: String, id: int) -> String:
	n = n.strip_edges().left(16)
	return n if n != "" else "Player %d" % (id % 1000)


# ------------------------------------------------------------------ LAN discovery
## The host broadcasts a small beacon every second; the menu lists what it hears.
func _start_beacon() -> void:
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon.set_dest_address("255.255.255.255", DISCOVERY_PORT)


func _stop_beacon() -> void:
	if _beacon:
		_beacon.close()
	_beacon = null


func listen_for_lan(on: bool) -> void:
	if on and _listener == null:
		_listener = PacketPeerUDP.new()
		if _listener.bind(DISCOVERY_PORT) != OK:
			_listener = null  # another copy of the game owns the port; LAN list stays empty
	elif not on and _listener:
		_listener.close()
		_listener = null
		lan_games.clear()


func _process(delta: float) -> void:
	if _invite_wait > 0.0:
		if players.has(my_id()):
			_invite_wait = 0.0
		else:
			_invite_wait -= delta
			if _invite_wait <= 0.0:
				_on_invite_failed("Could not connect to the host. Try again, or play over LAN or by IP.")
	if _beacon and is_host:
		_beacon_t -= delta
		if _beacon_t <= 0.0:
			_beacon_t = BEACON_EVERY
			var msg := JSON.stringify({"g": "prismstrike", "v": PROTOCOL, "name": my_name, "port": port, "players": players.size(), "in_match": in_match})
			_beacon.put_packet(msg.to_utf8_buffer())
	if _listener:
		var changed := false
		while _listener.get_available_packet_count() > 0:
			var data = JSON.parse_string(_listener.get_packet().get_string_from_utf8())
			var ip := _listener.get_packet_ip()
			if data is Dictionary and data.get("g") == "prismstrike" and int(data.get("v", 0)) == PROTOCOL:
				lan_games["%s:%d" % [ip, int(data.port)]] = {"ip": ip, "port": int(data.port), "name": str(data.name), "players": int(data.players), "in_match": bool(data.in_match), "seen": Time.get_ticks_msec()}
				changed = true
		var now := Time.get_ticks_msec()
		for k in lan_games.keys():
			if now - lan_games[k].seen > LAN_TIMEOUT * 1000:
				lan_games.erase(k)
				changed = true
		if changed:
			lobby_changed.emit()


# ------------------------------------------------------------------ UPnP
## Asks the host's router to forward the game port, so friends outside the LAN
## can join by public IP. Runs on a thread because discovery blocks for ~2 s.
func _open_upnp(p_port: int) -> void:
	var upnp := UPNP.new()
	if upnp.discover(2000, 2) != UPNP.UPNP_RESULT_SUCCESS or upnp.get_gateway() == null or not upnp.get_gateway().is_valid_gateway():
		call_deferred("_upnp_done", null, "", "No UPnP router found. For internet play, forward UDP port %d to this PC." % p_port)
		return
	var ok := upnp.add_port_mapping(p_port, p_port, "PrismStrike", "UDP") == UPNP.UPNP_RESULT_SUCCESS
	var ip := upnp.query_external_address() if ok else ""
	if ok:
		call_deferred("_upnp_done", upnp, ip, "Port %d opened. Friends can join at %s" % [p_port, ip])
	else:
		call_deferred("_upnp_done", null, "", "The router refused UPnP. For internet play, forward UDP port %d to this PC." % p_port)


func _upnp_done(upnp: UPNP, ip: String, msg: String) -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if not active:
		if upnp:
			upnp.delete_port_mapping(port, "UDP")
		return
	_upnp = upnp
	public_address = ip
	_set_status(msg)
	lobby_changed.emit()


func _close_upnp() -> void:
	if _upnp:
		_upnp.delete_port_mapping(port, "UDP")
		_upnp = null


func _exit_tree() -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
	leave()
