class_name PauseMenu
extends CanvasLayer
## Esc during a match: pauses the game (bots included, since it is offline) and
## offers resume, settings, leave match and quit to desktop.

signal leave_requested

var game: Node
var _root: Control
var _main: Control
var _summary: Label
var _settings: SettingsPanel


func _ready() -> void:
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiKit.theme()
	add_child(_root)

	_main = Control.new()
	_main.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_main)
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.02, 0.1, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_main.add_child(dim)
	UiKit.side_shade(_main, true, 0.9)

	var col := VBoxContainer.new()
	col.position = Vector2(96, 150)
	col.add_theme_constant_override("separation", 14)
	_main.add_child(col)
	var title := UiKit.label(col, "PAUSED", 72, UiKit.PEARL, "display")
	visibility_changed.connect(func(): title.text = "MENU" if Net.active else "PAUSED")
	_summary = UiKit.label(col, "", 20, UiKit.CYAN, "display_semi")
	UiKit.spacer(col, 18)
	UiKit.button(col, "RESUME", close, Vector2(340, 64), 26, true)
	UiKit.button(col, "SETTINGS", _open_settings, Vector2(320, 54), 21)
	UiKit.button(col, "LEAVE MATCH", func():
		close()
		leave_requested.emit(), Vector2(320, 54), 21)
	UiKit.button(col, "QUIT TO DESKTOP", func(): get_tree().quit(), Vector2(320, 54), 21)

	_settings = SettingsPanel.new()
	_settings.visible = false
	_settings.closed.connect(func():
		_settings.visible = false
		_main.visible = true)
	_root.add_child(_settings)


func open() -> void:
	if visible:
		return
	visible = true
	_main.visible = true
	_settings.visible = false
	# offline the whole match stops; online the match keeps running for everyone else
	get_tree().paused = not Net.active
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.ui("ui_back")
	if game:
		var p: Combatant = game.player
		var kd := "  ·  YOU %d / %d" % [p.kills, p.deaths] if p else ""
		_summary.text = "BLUE %d  ·  RED %d  ·  %d:%02d LEFT%s" % [game.score.blue, game.score.red, int(ceil(game.time_left)) / 60, int(ceil(game.time_left)) % 60, kd]
	UiKit.intro(_main, Vector2(-30, 0), 0.0, 0.2)


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	Audio.ui("ui_click")
	if game and game.state == "playing" and game.player:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_settings() -> void:
	_main.visible = false
	_settings.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel") and not _settings.visible:
		get_viewport().set_input_as_handled()
		close()
