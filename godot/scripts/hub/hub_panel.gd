class_name HubPanel
extends PanelContainer
## Title-screen card for the web hub account: link this PC, show the code to
## approve, or show who is signed in with a link to their career.

var _title: Label
var _body: Label
var _code: Label
var _buttons: HBoxContainer


func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.panel(UiKit.BG, UiKit.CYAN, 0.0, 18))
	custom_minimum_size = Vector2(440, 0)
	var col := UiKit.vbox(self, 6)
	_title = UiKit.label(col, "", 22, UiKit.PEARL, "display")
	_code = UiKit.label(col, "", 40, UiKit.GOLD, "display")
	_body = UiKit.label(col, "", 17, UiKit.QUIET, "body")
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(400, 0)
	UiKit.spacer(col, 4)
	_buttons = UiKit.hbox(col, 10)


func _ready() -> void:
	Hub.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	for b in _buttons.get_children():
		b.queue_free()
	_code.visible = Hub.state == "linking" and Hub.link_code != ""
	match Hub.state:
		"linked":
			var p: Dictionary = Hub.player
			_title.text = "HUB  ·  %s" % str(p.get("display_name", "Player")).to_upper()
			_body.text = "Level %d  ·  %d matches  ·  %d wins. Matches you play or host count toward your career." % [
				int(p.get("level", 1)), int(p.get("matches_played", 0)), int(p.get("wins", 0))]
			UiKit.button(_buttons, "CAREER", func(): OS.shell_open(Hub.career_url()), Vector2(150, 44), 18)
			UiKit.button(_buttons, "SIGN OUT", Hub.unlink, Vector2(150, 44), 18)
		"linking":
			_title.text = "LINK TO THE WEB HUB"
			_code.text = Hub.link_code
			_body.text = Hub.status if Hub.link_code == "" else "Your browser opened the hub. Sign in and approve this code. Waiting…"
			if Hub.verify_url != "":
				UiKit.button(_buttons, "OPEN AGAIN", func(): OS.shell_open(Hub.verify_url), Vector2(170, 44), 18)
			UiKit.button(_buttons, "CANCEL", Hub.cancel_link, Vector2(150, 44), 18)
		_:
			_title.text = "WEB HUB"
			_body.text = Hub.status if Hub.status != "" else "Link this PC to your hub account to keep a career, climb the leaderboards and feed the hero stats."
			UiKit.button(_buttons, "LINK ACCOUNT", Hub.link, Vector2(200, 44), 18, true)
			UiKit.button(_buttons, "OPEN HUB", func(): Hub.open_hub(), Vector2(160, 44), 18)
