extends Node
## Audio buses, music and interface sounds (autoload "Audio").
## Buses: Master > Music, SFX, UI. Volumes come from Settings.
## Music crossfades between the menu and match loops in art/audio/music/.

const MUSIC := {
	"menu": "res://art/audio/music/menu.ogg",
	"match": "res://art/audio/music/match.ogg",
}
const FADE := 1.2

var headless := DisplayServer.get_name() == "headless"
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _current := ""
var _duck_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	_music_a = _make_music_player()
	_music_b = _make_music_player()


func ensure_buses() -> void:
	for bus in ["Music", "SFX", "UI"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	# a gentle limiter on the master keeps stacked explosions from clipping
	var master := AudioServer.get_bus_index("Master")
	if AudioServer.get_bus_effect_count(master) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(master, lim)


func _make_music_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.volume_db = -80.0
	add_child(p)
	return p


## Crossfades to the named loop ("menu", "match"), or to silence with "".
func play_music(track: String) -> void:
	if track == _current or headless:
		return
	_current = track
	var old := _music_a if _music_a.playing else _music_b
	var new := _music_b if old == _music_a else _music_a
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -60.0, FADE)
		tw.tween_callback(old.stop)
	if track == "" or not MUSIC.has(track) or not ResourceLoader.exists(MUSIC[track]):
		return
	var stream = load(MUSIC[track])
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	new.stream = stream
	new.volume_db = -40.0
	new.play()
	create_tween().tween_property(new, "volume_db", 0.0, FADE)


## Lowers the music for a moment (round start, victory stinger).
func duck(seconds: float, depth_db := -12.0) -> void:
	if headless:
		return
	var i := AudioServer.get_bus_index("Music")
	if _duck_tween:
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_method(func(v): AudioServer.set_bus_volume_db(i, v), linear_to_db(maxf(Settings.music_volume, 0.0001)) + depth_db, linear_to_db(maxf(Settings.music_volume, 0.0001)), seconds).set_ease(Tween.EASE_IN)


## Interface and announcer sounds: not positional, on the UI bus.
func ui(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if headless:
		return
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.get_stream(sound)
	p.bus = "UI"
	p.volume_db = volume_db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## Non-positional gameplay sounds that belong to the player (hit confirms, hurt).
func sfx2d(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if headless:
		return
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.get_stream(sound)
	p.bus = "SFX"
	p.volume_db = volume_db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
