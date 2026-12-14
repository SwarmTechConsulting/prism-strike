class_name LobbyPanel
extends PanelContainer
## Minimal online panel on the hero select screen: host, join by address or from
## the LAN list, then a lobby with teams, a team switch and the host's Start button.
## Kept self-contained so the menu redesign can restyle or move it freely.

const INK := Color("f5f3ff")
const QUIET := Color("c4b5fd")
const WIDTH := 236.0  # fits beside the 1080 px hero select panel at 1600 px wide

var game: Node
var _offline: VBoxContainer
var _online: VBoxContainer
var _name: LineEdit
var _address: LineEdit
var _lan: VBoxContainer
var _status: Label
var _share: Label
var _roster: Label
var _match_line: Label
var _change: Button
var _start: Button
var _switch: Button


func build(p_game: Node) -> void:
	game = p_game
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -WIDTH - 12.0
	offset_right = -12.0
	offset_top = 130.0
	custom_minimum_size = Vector2(WIDTH, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.07, 0.20, 0.88)
	sb.border_color = Color("a78bfa")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(12)
	add_theme_stylebox_override("panel", sb)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_label(box, "PLAY ONLINE", 20, INK)

	_offline = VBoxContainer.new()
	_offline.add_theme_constant_override("separation", 6)
	box.add_child(_offline)
	_label(_offline, "Your name", 13, QUIET)
	_name = LineEdit.new()
	_name.text = Net.my_name
	_name.max_length = 16
	_name.add_theme_font_size_override("font_size", 14)
	_name.text_changed.connect(func(t): Net.my_name = t)
	_offline.add_child(_name)
	_button(_offline, "Host a game", func(): Net.host_game())
	_label(_offline, "Join by address (IP or IP:port)", 13, QUIET)
	_address = LineEdit.new()
	_address.placeholder_text = "192.168.1.20"
	_address.add_theme_font_size_override("font_size", 14)
	_offline.add_child(_address)
	_button(_offline, "Join", _join_typed)
	_label(_offline, "Games on your network", 13, QUIET)
	_lan = VBoxContainer.new()
	_offline.add_child(_lan)

	_online = VBoxContainer.new()
	_online.add_theme_constant_override("separation", 6)
	box.add_child(_online)
	_share = _label(_online, "", 13, QUIET)
	_match_line = _label(_online, "", 14, Color("67e8f9"))
	_change = _button(_online, "Change mode or map", func(): game.menu.show_screen("match"))
	_roster = _label(_online, "", 14, INK)
	_switch = _button(_online, "Switch team", func(): Net.switch_team())
	_start = _button(_online, "Start match", func(): Net.start_match())
	_button(_online, "Leave", func():
		Net.leave()
		Net._set_status(""))

	_status = _label(box, "", 13, QUIET)
	Net.lobby_changed.connect(_refresh)
	Net.status_changed.connect(func(_t): _refresh())
	_refresh()


func _process(_delta: float) -> void:
	var on_menu: bool = game.state == "menu" and game._view.size() != 6
	visible = on_menu
	Net.listen_for_lan(visible and not Net.active)
	# headless host for tests: start once enough players have joined and picked
	if Net.is_host and on_menu and game._wait_players > 0 and Net.players.size() > game._wait_players:
		if Net.players.values().all(func(p): return p.hero != ""):
			Net.start_match()


func _join_typed() -> void:
	var t := _address.text.strip_edges()
	if t == "":
		Net._set_status("Type the host's address first.")
		return
	var host := t.get_slice(":", 0)
	var port := int(t.get_slice(":", 1)) if ":" in t else Net.DEFAULT_PORT
	Net.join_game(host, port)


func _refresh() -> void:
	if not is_inside_tree():
		return
	_offline.visible = not Net.active
	_online.visible = Net.active
	_status.text = Net.status
	if not Net.active:
		for ch in _lan.get_children():
			ch.queue_free()
		if Net.lan_games.is_empty():
			_label(_lan, "None found yet.", 13, QUIET)
		for g in Net.lan_games.values():
			var info: Dictionary = g
			_button(_lan, "%s  ·  %d/6%s" % [info.name, info.players, "  ·  in match" if info.in_match else ""],
				func(): Net.join_game(info.ip, info.port))
		return

	var lines := []
	if Net.is_host:
		var addrs := Array(IP.get_local_addresses()).filter(func(a): return a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."))
		lines.append("Friends on your network join at: %s" % ", ".join(addrs) if not addrs.is_empty() else "Hosting on port %d" % Net.port)
		if Net.public_address != "":
			lines.append("Over the internet: %s" % Net.public_address)
		if Net.port != Net.DEFAULT_PORT:
			lines.append("Port %d" % Net.port)
	_share.text = "\n".join(lines)
	_match_line.text = "%s on %s" % [HeroDB.get_mode(Net.match_mode).get("name", ""), Maps.info(Net.match_map).name]
	_change.visible = Net.is_host and not Net.in_match
	var roster := []
	for team in ["blue", "red"]:
		roster.append("%s  ·  %d/3 players" % [team.to_upper(), Net.humans_on(team)])
		for id in Net.players:
			var p: Dictionary = Net.players[id]
			if p.team == team:
				var hero: String = HeroDB.get_hero(p.hero).get("callsign", "?") if p.hero != "" else "picking…"
				roster.append("  %s%s  ·  %s" % [p.name, " (you)" if id == Net.my_id() else "", hero])
	_roster.text = "\n".join(roster)
	_start.visible = Net.is_host
	_switch.disabled = Net.in_match


func _label(parent: Node, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(WIDTH - 24, 0)
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 14)
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
